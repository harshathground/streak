import 'package:flutter/material.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/ai/data/ai_models.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/features/journal/state/journal_controller.dart';
import 'package:streak/features/todos/data/todo.dart';
import 'package:streak/features/todos/state/todos_controller.dart';
import 'package:uuid/uuid.dart';

class AiToolOutcome {
  const AiToolOutcome({
    required this.response,
    this.action,
    this.pending,
  });

  final Map<String, dynamic> response;
  final AiActionResult? action;
  final AiPendingAction? pending;
}

class AiTools {
  const AiTools._();

  static const _uuid = Uuid();

  static const destructiveTools = {
    'archive_habit',
    'delete_todo',
    'delete_journal_entry',
  };

  static List<Map<String, dynamic>> declarations({
    required bool allowJournal,
    required bool allowHabits,
    required bool allowActions,
  }) =>
      [
        if (allowHabits) ...[
          {
            'name': 'get_habits_and_stats',
            'description':
                'Read the user\'s active habits, current/longest streaks, total completions, and completion status for today.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'includeArchived': {
                  'type': 'BOOLEAN',
                  'description': 'Include archived habits (default false).',
                },
              },
            },
          },
          {
            'name': 'get_todos',
            'description': 'Read the user\'s to-do items.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'includeCompleted': {
                  'type': 'BOOLEAN',
                  'description': 'Include completed to-dos (default false).',
                },
              },
            },
          },
        ],
        if (allowJournal)
          {
            'name': 'get_journal_entries',
            'description':
                'Read and search the user\'s journal entries and 30-day mood summary.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'query': {
                  'type': 'STRING',
                  'description': 'Optional text search in title, body, or tags.',
                },
                'mood': {
                  'type': 'INTEGER',
                  'description': 'Optional mood filter (1 very bad to 5 very good).',
                },
                'tag': {
                  'type': 'STRING',
                  'description': 'Optional tag filter.',
                },
                'limit': {
                  'type': 'INTEGER',
                  'description': 'Maximum entries to return (default 20, max 50).',
                },
              },
            },
          },
        if (allowActions) ...[
          {
            'name': 'create_habit',
            'description': 'Create a new habit in Streak.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'name': {'type': 'STRING', 'description': 'Habit name.'},
                'description': {
                  'type': 'STRING',
                  'description': 'Optional short description.',
                },
                'category': {
                  'type': 'STRING',
                  'description': 'Optional category name.',
                },
                'interval': {
                  'type': 'STRING',
                  'description': 'One of: daily, weekly, monthly.',
                },
                'targetFrequency': {
                  'type': 'INTEGER',
                  'description': 'Times per week/month for weekly/monthly habits.',
                },
                'kind': {
                  'type': 'STRING',
                  'description': 'One of: positive, negative, quantitative.',
                },
                'perDayTarget': {
                  'type': 'NUMBER',
                  'description': 'Target amount per day for quantitative habits.',
                },
                'unitLabel': {
                  'type': 'STRING',
                  'description': 'Unit label for quantitative habits (e.g. pages, glasses).',
                },
              },
              'required': ['name'],
            },
          },
          {
            'name': 'edit_habit',
            'description': 'Edit an existing habit\'s name, description, or category.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'Habit id if known.'},
                'matchName': {
                  'type': 'STRING',
                  'description': 'Existing habit name (case-insensitive match).',
                },
                'name': {'type': 'STRING', 'description': 'New name.'},
                'description': {'type': 'STRING', 'description': 'New description.'},
                'category': {'type': 'STRING', 'description': 'New category.'},
              },
            },
          },
          {
            'name': 'toggle_habit_done',
            'description':
                'Toggle a habit as done/undone for today or a specified YYYY-MM-DD date.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'Habit id if known.'},
                'matchName': {
                  'type': 'STRING',
                  'description': 'Habit name (case-insensitive match).',
                },
                'date': {
                  'type': 'STRING',
                  'description': 'Optional date in YYYY-MM-DD format (default today).',
                },
              },
            },
          },
          {
            'name': 'archive_habit',
            'description':
                'Request archiving (soft-deleting) a habit. Always requires user confirmation.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'Habit id if known.'},
                'matchName': {'type': 'STRING', 'description': 'Habit name.'},
              },
            },
          },
          {
            'name': 'create_todo',
            'description': 'Create a new to-do item in Streak.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'text': {'type': 'STRING', 'description': 'To-do text.'},
                'date': {
                  'type': 'STRING',
                  'description': 'Optional due date in YYYY-MM-DD format.',
                },
                'priority': {
                  'type': 'STRING',
                  'description': 'One of: none, low, medium, high.',
                },
              },
              'required': ['text'],
            },
          },
          {
            'name': 'edit_todo',
            'description': 'Edit an existing to-do item.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'To-do id if known.'},
                'matchText': {
                  'type': 'STRING',
                  'description': 'Existing to-do text substring to match.',
                },
                'text': {'type': 'STRING', 'description': 'New text.'},
                'date': {
                  'type': 'STRING',
                  'description': 'New due date in YYYY-MM-DD format (or empty to clear).',
                },
                'priority': {
                  'type': 'STRING',
                  'description': 'One of: none, low, medium, high.',
                },
              },
            },
          },
          {
            'name': 'toggle_todo_done',
            'description': 'Mark a to-do item done or undone.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'To-do id if known.'},
                'matchText': {
                  'type': 'STRING',
                  'description': 'Existing to-do text substring to match.',
                },
              },
            },
          },
          {
            'name': 'delete_todo',
            'description':
                'Request deleting a to-do item. Always requires user confirmation.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'To-do id if known.'},
                'matchText': {'type': 'STRING', 'description': 'To-do text to match.'},
              },
            },
          },
          {
            'name': 'create_journal_entry',
            'description':
                'Save a new journal entry (for example after refining the user\'s day summary).',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'date': {
                  'type': 'STRING',
                  'description': 'Optional date in YYYY-MM-DD format (default today).',
                },
                'title': {'type': 'STRING', 'description': 'Short optional title.'},
                'body': {'type': 'STRING', 'description': 'Refined journal entry text.'},
                'mood': {
                  'type': 'INTEGER',
                  'description': 'Mood level 1 (very bad) to 5 (very good).',
                },
                'tags': {
                  'type': 'ARRAY',
                  'items': {'type': 'STRING'},
                  'description': 'Optional tags (e.g. calm, focused, tired, grateful).',
                },
              },
              'required': ['body', 'mood'],
            },
          },
          {
            'name': 'edit_journal_entry',
            'description': 'Edit an existing journal entry by id.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'Journal entry id.'},
                'title': {'type': 'STRING', 'description': 'New title.'},
                'body': {'type': 'STRING', 'description': 'New body text.'},
                'mood': {'type': 'INTEGER', 'description': 'New mood level (1..5).'},
                'tags': {
                  'type': 'ARRAY',
                  'items': {'type': 'STRING'},
                  'description': 'New tag list.',
                },
                'date': {
                  'type': 'STRING',
                  'description': 'Optional new date in YYYY-MM-DD format.',
                },
              },
              'required': ['id'],
            },
          },
          {
            'name': 'delete_journal_entry',
            'description':
                'Request deleting a journal entry by id. Always requires user confirmation.',
            'parameters': {
              'type': 'OBJECT',
              'properties': {
                'id': {'type': 'STRING', 'description': 'Journal entry id.'},
              },
              'required': ['id'],
            },
          },
        ],
      ];

  static String buildSystemInstruction({
    required bool allowJournal,
    required bool allowHabits,
    required bool allowWeb,
    required bool allowActions,
  }) {
    final today = AppClock.today();
    final isoToday = _isoDate(today);
    return '''
You are Streak's friendly, concise personal assistant inside a habit tracker & journal app.
Today's date is $isoToday.

Active permissions set by the user:
- Access Journal entries: ${allowJournal ? 'ON' : 'OFF'}
- Access Habits, Streaks & To-dos: ${allowHabits ? 'ON' : 'OFF'}
- Internet / Web search: ${allowWeb ? 'ON' : 'OFF'}
- Edit Habits, To-dos & Journal: ${allowActions ? 'ON' : 'OFF'}

Rules:
1. Keep replies warm, clear, concise, and easy to read on a phone screen.
2. Strictly respect the permissions above. If a permission is OFF and the user asks about it, politely tell them which switch to turn on in Settings → AI Assistant.
3. When web search is OFF, answer ONLY using the user's Streak data and what they write in chat — do not invent personal data.
4. When the user shares a rough summary of their day and asks to add/refine it for their journal, polish the writing faithfully (without inventing events), choose an appropriate mood (1-5) and relevant tags, and call `create_journal_entry`.
5. Never ask for or discuss API keys, PINs, or passwords. You cannot change app Settings or App Lock.
6. For destructive actions (`archive_habit`, `delete_todo`, `delete_journal_entry`), call the tool — the app will show a confirmation card to the user automatically.
''';
  }

  static Future<AiToolOutcome> execute({
    required String name,
    required Map<String, dynamic> args,
    required bool allowJournal,
    required bool allowHabits,
    required bool allowActions,
    required HabitsController habits,
    required TodosController todos,
    required JournalController journal,
  }) async {
    switch (name) {
      case 'get_habits_and_stats':
        if (!allowHabits) {
          return const AiToolOutcome(
            response: {
              'error':
                  'Habit & Stats access is turned OFF in Settings → AI Assistant.',
            },
          );
        }
        return AiToolOutcome(
          response: _readHabits(
            habits,
            includeArchived: args['includeArchived'] == true,
          ),
        );

      case 'get_todos':
        if (!allowHabits) {
          return const AiToolOutcome(
            response: {
              'error':
                  'Habit & Stats access is turned OFF in Settings → AI Assistant.',
            },
          );
        }
        return AiToolOutcome(
          response: _readTodos(
            todos,
            includeCompleted: args['includeCompleted'] == true,
          ),
        );

      case 'get_journal_entries':
        if (!allowJournal) {
          return const AiToolOutcome(
            response: {
              'error':
                  'Journal access is turned OFF in Settings → AI Assistant.',
            },
          );
        }
        return AiToolOutcome(response: _readJournal(journal, args));

      case 'create_habit':
        if (!allowActions) return _actionsOff();
        return _createHabit(habits, args);

      case 'edit_habit':
        if (!allowActions) return _actionsOff();
        return _editHabit(habits, args);

      case 'toggle_habit_done':
        if (!allowActions) return _actionsOff();
        return _toggleHabitDone(habits, args);

      case 'archive_habit':
        if (!allowActions) return _actionsOff();
        final habit = _findHabit(habits, args);
        if (habit == null) {
          return const AiToolOutcome(response: {'error': 'Habit not found.'});
        }
        return AiToolOutcome(
          response: {
            'status': 'awaiting_confirmation',
            'message': 'Asked user to confirm archiving "${habit.name}".',
          },
          pending: AiPendingAction(
            id: _uuid.v4(),
            toolName: 'archive_habit',
            title: 'Archive habit?',
            detail: 'Archive "${habit.name}"? You can restore it later from Archived habits.',
            args: {'id': habit.id},
          ),
        );

      case 'create_todo':
        if (!allowActions) return _actionsOff();
        return _createTodo(todos, args);

      case 'edit_todo':
        if (!allowActions) return _actionsOff();
        return _editTodo(todos, args);

      case 'toggle_todo_done':
        if (!allowActions) return _actionsOff();
        return _toggleTodoDone(todos, args);

      case 'delete_todo':
        if (!allowActions) return _actionsOff();
        final todo = _findTodo(todos, args);
        if (todo == null) {
          return const AiToolOutcome(response: {'error': 'To-do not found.'});
        }
        return AiToolOutcome(
          response: {
            'status': 'awaiting_confirmation',
            'message': 'Asked user to confirm deleting "${todo.text}".',
          },
          pending: AiPendingAction(
            id: _uuid.v4(),
            toolName: 'delete_todo',
            title: 'Delete to-do?',
            detail: 'Permanently delete "${todo.text}"?',
            args: {'id': todo.id},
          ),
        );

      case 'create_journal_entry':
        if (!allowActions) return _actionsOff();
        return _createJournalEntry(journal, args);

      case 'edit_journal_entry':
        if (!allowActions) return _actionsOff();
        if (!allowJournal) {
          return const AiToolOutcome(
            response: {
              'error':
                  'Turn ON "Allow Journal data" in Settings → AI Assistant to edit existing journal entries.',
            },
          );
        }
        return _editJournalEntry(journal, args);

      case 'delete_journal_entry':
        if (!allowActions) return _actionsOff();
        if (!allowJournal) {
          return const AiToolOutcome(
            response: {
              'error':
                  'Turn ON "Allow Journal data" in Settings → AI Assistant to delete existing journal entries.',
            },
          );
        }
        final id = (args['id'] ?? '') as String;
        final matches = journal.all.where((e) => e.id == id).toList();
        if (matches.isEmpty) {
          return const AiToolOutcome(
            response: {'error': 'Journal entry not found.'},
          );
        }
        final entry = matches.first;
        final label = entry.title.isNotEmpty ? entry.title : entry.date;
        return AiToolOutcome(
          response: {
            'status': 'awaiting_confirmation',
            'message': 'Asked user to confirm deleting journal entry "$label".',
          },
          pending: AiPendingAction(
            id: _uuid.v4(),
            toolName: 'delete_journal_entry',
            title: 'Delete journal entry?',
            detail: 'Permanently delete "$label"?',
            args: {'id': entry.id},
          ),
        );

      default:
        return AiToolOutcome(response: {'error': 'Unknown action: $name'});
    }
  }

  static Future<AiActionResult> executeConfirmed({
    required AiPendingAction pending,
    required HabitsController habits,
    required TodosController todos,
    required JournalController journal,
  }) async {
    final id = (pending.args['id'] ?? '') as String;
    switch (pending.toolName) {
      case 'archive_habit':
        final habit = habits.byId(id);
        if (habit == null) {
          return const AiActionResult(
            toolName: 'archive_habit',
            summary: 'Habit was already removed.',
            success: false,
          );
        }
        await habits.archive(id);
        return AiActionResult(
          toolName: 'archive_habit',
          summary: 'Archived habit "${habit.name}"',
        );

      case 'delete_todo':
        final todo = todos.byId(id);
        if (todo == null) {
          return const AiActionResult(
            toolName: 'delete_todo',
            summary: 'To-do was already deleted.',
            success: false,
          );
        }
        await todos.remove(id);
        return AiActionResult(
          toolName: 'delete_todo',
          summary: 'Deleted to-do "${todo.text}"',
        );

      case 'delete_journal_entry':
        final entry = journal.all.where((e) => e.id == id).firstOrNull;
        if (entry == null) {
          return const AiActionResult(
            toolName: 'delete_journal_entry',
            summary: 'Journal entry was already deleted.',
            success: false,
          );
        }
        final label = entry.title.isNotEmpty ? entry.title : entry.date;
        await journal.remove(id);
        return AiActionResult(
          toolName: 'delete_journal_entry',
          summary: 'Deleted journal entry "$label"',
        );

      default:
        return AiActionResult(
          toolName: pending.toolName,
          summary: 'Action not supported.',
          success: false,
        );
    }
  }

  static AiToolOutcome _actionsOff() => const AiToolOutcome(
        response: {
          'error':
              'Editing actions are turned OFF in Settings → AI Assistant.',
        },
      );

  static Map<String, dynamic> _readHabits(
    HabitsController controller, {
    required bool includeArchived,
  }) {
    final today = AppClock.today();
    final list = includeArchived ? controller.withArchived : controller.habits;
    return {
      'today': _isoDate(today),
      'count': list.length,
      'habits': [
        for (final h in list)
          {
            'id': h.id,
            'name': h.name,
            'kind': h.kind.name,
            'category': h.category,
            'archived': h.isArchived,
            'doneToday': h.isCompletedOn(today),
            'currentStreak': h.currentStreak,
            'longestStreak': h.longestStreak,
            'totalCompletions': h.totalCompletions,
            if (h.kind == HabitKind.negative) 'cleanDays': h.cleanDays,
            if (h.kind == HabitKind.quantitative)
              'target': '${h.perDayTarget} ${h.unitLabel}'.trim(),
          },
      ],
    };
  }

  static Map<String, dynamic> _readTodos(
    TodosController controller, {
    required bool includeCompleted,
  }) {
    final list = includeCompleted
        ? controller.all
        : controller.all.where((t) => !t.done).toList();
    return {
      'pendingCount': controller.pendingCount,
      'doneCount': controller.doneCount,
      'todos': [
        for (final t in list.take(50))
          {
            'id': t.id,
            'text': t.text,
            'done': t.done,
            'date': t.date.isEmpty ? '' : _isoDate(parseDayKey(t.date)),
            'priority': t.priority.name,
          },
      ],
    };
  }

  static Map<String, dynamic> _readJournal(
    JournalController controller,
    Map<String, dynamic> args,
  ) {
    final mood = (args['mood'] as num?)?.toInt();
    final tag = args['tag'] as String?;
    final query = (args['query'] as String?) ?? '';
    final limit = ((args['limit'] as num?)?.toInt() ?? 20).clamp(1, 50);
    final entries = controller.filtered(mood: mood, tag: tag, query: query);
    final stats = controller.stats();
    return {
      'totalEntries': stats.totalEntries,
      'countsByMood': {
        for (var i = 1; i <= 5; i++) '$i': stats.countForMood(i),
      },
      'matchingCount': entries.length,
      'entries': [
        for (final e in entries.take(limit))
          {
            'id': e.id,
            'date': _isoDate(parseDayKey(e.date)),
            'title': e.title,
            'body': e.body,
            'mood': e.mood,
            'tags': e.tags,
          },
      ],
    };
  }

  static Future<AiToolOutcome> _createHabit(
    HabitsController habits,
    Map<String, dynamic> args,
  ) async {
    final name = ((args['name'] ?? '') as String).trim();
    if (name.isEmpty) {
      return const AiToolOutcome(response: {'error': 'Habit name is required.'});
    }
    final kind = switch ((args['kind'] as String?)?.toLowerCase()) {
      'negative' => HabitKind.negative,
      'quantitative' => HabitKind.quantitative,
      _ => HabitKind.positive,
    };
    final interval = switch ((args['interval'] as String?)?.toLowerCase()) {
      'weekly' => HabitInterval.weekly,
      'monthly' => HabitInterval.monthly,
      _ => HabitInterval.daily,
    };
    final freq = ((args['targetFrequency'] as num?)?.toInt() ?? 1).clamp(1, 31);
    final target = ((args['perDayTarget'] as num?)?.toDouble() ?? 1)
        .clamp(0.1, 10000.0)
        .toDouble();
    await habits.create(
      name: name,
      icon: 'target',
      category: ((args['category'] ?? '') as String).trim(),
      description: ((args['description'] ?? '') as String).trim(),
      color: const Color(0xFF7C5CFF).toARGB32(),
      interval: interval,
      targetFrequency: freq,
      reminders: const [],
      kind: kind,
      perDayTarget: target,
      unitLabel: ((args['unitLabel'] ?? '') as String).trim(),
    );
    return AiToolOutcome(
      response: {'status': 'created', 'name': name},
      action: AiActionResult(
        toolName: 'create_habit',
        summary: 'Created habit "$name"',
      ),
    );
  }

  static Future<AiToolOutcome> _editHabit(
    HabitsController habits,
    Map<String, dynamic> args,
  ) async {
    final habit = _findHabit(habits, args);
    if (habit == null) {
      return const AiToolOutcome(response: {'error': 'Habit not found.'});
    }
    final updated = habit.copyWith(
      name: (args['name'] as String?)?.trim().isNotEmpty == true
          ? (args['name'] as String).trim()
          : habit.name,
      description: args['description'] is String
          ? (args['description'] as String).trim()
          : habit.description,
      category: args['category'] is String
          ? (args['category'] as String).trim()
          : habit.category,
    );
    await habits.update(updated);
    return AiToolOutcome(
      response: {'status': 'updated', 'id': updated.id, 'name': updated.name},
      action: AiActionResult(
        toolName: 'edit_habit',
        summary: 'Updated habit "${updated.name}"',
      ),
    );
  }

  static Future<AiToolOutcome> _toggleHabitDone(
    HabitsController habits,
    Map<String, dynamic> args,
  ) async {
    final habit = _findHabit(habits, args);
    if (habit == null) {
      return const AiToolOutcome(response: {'error': 'Habit not found.'});
    }
    final date = _parseIsoDate(args['date'] as String?) ?? AppClock.today();
    await habits.toggle(habit.id, date);
    final nowDone = habits.byId(habit.id)?.isCompletedOn(date) ?? false;
    final state = nowDone ? 'done' : 'not done';
    return AiToolOutcome(
      response: {
        'status': 'toggled',
        'name': habit.name,
        'date': _isoDate(date),
        'done': nowDone,
      },
      action: AiActionResult(
        toolName: 'toggle_habit_done',
        summary: 'Marked "${habit.name}" $state',
      ),
    );
  }

  static Future<AiToolOutcome> _createTodo(
    TodosController todos,
    Map<String, dynamic> args,
  ) async {
    final text = ((args['text'] ?? '') as String).trim();
    if (text.isEmpty) {
      return const AiToolOutcome(response: {'error': 'To-do text is required.'});
    }
    final date = _parseIsoDate(args['date'] as String?);
    final priority = _parsePriority(args['priority'] as String?);
    final created = await todos.create(
      text: text,
      date: date == null ? '' : date.dayKey,
      priority: priority,
    );
    return AiToolOutcome(
      response: {'status': 'created', 'id': created.id, 'text': created.text},
      action: AiActionResult(
        toolName: 'create_todo',
        summary: 'Added to-do "${created.text}"',
      ),
    );
  }

  static Future<AiToolOutcome> _editTodo(
    TodosController todos,
    Map<String, dynamic> args,
  ) async {
    final todo = _findTodo(todos, args);
    if (todo == null) {
      return const AiToolOutcome(response: {'error': 'To-do not found.'});
    }
    final hasDate = args.containsKey('date');
    final rawDate = args['date'] as String?;
    final parsedDate = _parseIsoDate(rawDate);
    final updated = todo.copyWith(
      text: (args['text'] as String?)?.trim().isNotEmpty == true
          ? (args['text'] as String).trim()
          : todo.text,
      date: hasDate
          ? (rawDate == null || rawDate.trim().isEmpty
              ? ''
              : (parsedDate?.dayKey ?? todo.date))
          : todo.date,
      priority: args['priority'] is String
          ? _parsePriority(args['priority'] as String)
          : todo.priority,
    );
    await todos.update(updated);
    return AiToolOutcome(
      response: {'status': 'updated', 'id': updated.id, 'text': updated.text},
      action: AiActionResult(
        toolName: 'edit_todo',
        summary: 'Updated to-do "${updated.text}"',
      ),
    );
  }

  static Future<AiToolOutcome> _toggleTodoDone(
    TodosController todos,
    Map<String, dynamic> args,
  ) async {
    final todo = _findTodo(todos, args);
    if (todo == null) {
      return const AiToolOutcome(response: {'error': 'To-do not found.'});
    }
    await todos.toggle(todo.id);
    final nowDone = todos.byId(todo.id)?.done ?? false;
    return AiToolOutcome(
      response: {'status': 'toggled', 'id': todo.id, 'done': nowDone},
      action: AiActionResult(
        toolName: 'toggle_todo_done',
        summary: 'Marked "${todo.text}" ${nowDone ? 'done' : 'open'}',
      ),
    );
  }

  static Future<AiToolOutcome> _createJournalEntry(
    JournalController journal,
    Map<String, dynamic> args,
  ) async {
    final body = ((args['body'] ?? '') as String).trim();
    final title = ((args['title'] ?? '') as String).trim();
    if (body.isEmpty && title.isEmpty) {
      return const AiToolOutcome(
        response: {'error': 'Journal entry text is required.'},
      );
    }
    final date = _parseIsoDate(args['date'] as String?) ?? AppClock.today();
    final mood = JournalEntry.clampMood((args['mood'] as num?)?.round() ?? 3);
    final tags = (args['tags'] as List?)?.whereType<String>().toList() ?? const [];
    final created = await journal.create(
      date: date.dayKey,
      title: title,
      body: body,
      mood: mood,
      tags: tags,
    );
    final label = created.title.isNotEmpty ? created.title : _isoDate(date);
    return AiToolOutcome(
      response: {
        'status': 'created',
        'id': created.id,
        'date': _isoDate(date),
        'mood': created.mood,
      },
      action: AiActionResult(
        toolName: 'create_journal_entry',
        summary: 'Saved journal entry "$label"',
      ),
    );
  }

  static Future<AiToolOutcome> _editJournalEntry(
    JournalController journal,
    Map<String, dynamic> args,
  ) async {
    final id = (args['id'] ?? '') as String;
    final existing = journal.all.where((e) => e.id == id).firstOrNull;
    if (existing == null) {
      return const AiToolOutcome(
        response: {'error': 'Journal entry not found.'},
      );
    }
    final parsedDate = _parseIsoDate(args['date'] as String?);
    final updated = existing.copyWith(
      title: args['title'] is String ? (args['title'] as String).trim() : null,
      body: args['body'] is String ? (args['body'] as String).trim() : null,
      mood: (args['mood'] as num?)?.round(),
      tags: (args['tags'] as List?)?.whereType<String>().toList(),
      date: parsedDate?.dayKey,
    );
    await journal.update(updated);
    final label = updated.title.isNotEmpty ? updated.title : _isoDate(parseDayKey(updated.date));
    return AiToolOutcome(
      response: {'status': 'updated', 'id': updated.id},
      action: AiActionResult(
        toolName: 'edit_journal_entry',
        summary: 'Updated journal entry "$label"',
      ),
    );
  }

  static Habit? _findHabit(HabitsController controller, Map<String, dynamic> args) {
    final id = (args['id'] as String?)?.trim() ?? '';
    if (id.isNotEmpty) {
      final exact = controller.byId(id);
      if (exact != null) return exact;
    }
    final match = (args['matchName'] as String?)?.trim().toLowerCase() ?? '';
    if (match.isEmpty) return null;
    for (final h in controller.withArchived) {
      if (h.name.toLowerCase() == match) return h;
    }
    for (final h in controller.withArchived) {
      if (h.name.toLowerCase().contains(match)) return h;
    }
    return null;
  }

  static Todo? _findTodo(TodosController controller, Map<String, dynamic> args) {
    final id = (args['id'] as String?)?.trim() ?? '';
    if (id.isNotEmpty) {
      final exact = controller.byId(id);
      if (exact != null) return exact;
    }
    final match = (args['matchText'] as String?)?.trim().toLowerCase() ?? '';
    if (match.isEmpty) return null;
    for (final t in controller.all) {
      if (t.text.toLowerCase() == match) return t;
    }
    for (final t in controller.all) {
      if (t.text.toLowerCase().contains(match)) return t;
    }
    return null;
  }

  static TodoPriority _parsePriority(String? raw) => switch (raw?.toLowerCase()) {
        'low' => TodoPriority.low,
        'medium' => TodoPriority.medium,
        'high' => TodoPriority.high,
        _ => TodoPriority.none,
      };

  static DateTime? _parseIsoDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim();
    final iso = DateTime.tryParse(clean);
    if (iso != null) return iso.atMidnight;
    final parts = clean.split('-');
    if (parts.length == 3 && parts[2].length == 4) {
      return parseDayKey(clean);
    }
    return null;
  }

  static String _isoDate(DateTime d) {
    String pad(int v) => v < 10 ? '0$v' : '$v';
    return '${d.year}-${pad(d.month)}-${pad(d.day)}';
  }
}
