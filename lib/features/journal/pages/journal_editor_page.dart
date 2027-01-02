import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/shortcuts/app_shortcuts.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/core/widgets/photo_deck.dart';
import 'package:streak/core/widgets/photo_viewer.dart';
import 'package:streak/features/ai/widgets/ai_bubble.dart';
import 'package:streak/features/habits/widgets/scale_faces.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/features/journal/state/journal_controller.dart';
import 'package:streak/features/journal/widgets/journal_audio.dart';
import 'package:streak/features/journal/widgets/journal_widgets.dart';

const _kMaxBodyLength = 10000;
const _kMaxTitleLength = 120;

class JournalEditorPage extends StatefulWidget {
  const JournalEditorPage({
    super.key,
    this.entry,
    this.initialDate,
  });

  final JournalEntry? entry;
  final DateTime? initialDate;

  @override
  State<JournalEditorPage> createState() => _JournalEditorPageState();
}

class _JournalEditorPageState extends State<JournalEditorPage> with ShortcutHost {
  @override
  Map<AppShortcut, VoidCallback> get shortcuts => {
        AppShortcut.save: _save,
        AppShortcut.create: () {},
        AppShortcut.createFolder: () {},
        AppShortcut.find: () {},
      };

  late DateTime _date = widget.entry != null
      ? parseDayKey(widget.entry!.date)
      : (widget.initialDate ?? AppClock.today()).atMidnight;
  late int _mood = widget.entry?.mood ?? 3;
  late final TextEditingController _title =
      TextEditingController(text: widget.entry?.title ?? '');
  late final TextEditingController _body =
      TextEditingController(text: widget.entry?.body ?? '');
  late final List<String> _selectedTags = [...?widget.entry?.tags];
  late final List<String> _photos = [...?widget.entry?.photos];
  late final List<String> _audioPaths = [...?widget.entry?.audioPaths];
  bool _recording = false;
  bool _saving = false;

  bool get _canSave =>
      _body.text.trim().isNotEmpty ||
      _title.text.trim().isNotEmpty ||
      _photos.isNotEmpty ||
      _audioPaths.isNotEmpty;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = AppClock.today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _date = picked.atMidnight);
    }
  }

  Future<void> _addPhoto({bool fromCamera = false}) async {
    final path = await CoverStorage.store(
      folder: 'journal',
      fromCamera: fromCamera,
    );
    if (path != null && mounted) {
      setState(() => _photos.add(path));
    }
  }

  Future<void> _uploadAudio() async {
    final path = await pickJournalAudioFile();
    if (path != null && mounted) {
      setState(() => _audioPaths.add(path));
    }
  }

  void _showMoodSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.journal_mood,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: sheet.colors.onSurface,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (var level = JournalEntry.minMood;
                      level <= JournalEntry.maxMood;
                      level++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: level == _mood,
                        label: journalMoodLabel(sheet, level),
                        excludeSemantics: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() => _mood = level);
                            Navigator.of(sheet).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedScale(
                                  scale: level == _mood ? 1.12 : 1,
                                  duration: const Duration(milliseconds: 180),
                                  child: Opacity(
                                    opacity: level == _mood ? 1 : 0.5,
                                    child: ScaleFace(level: level, size: 38),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  journalMoodLabel(sheet, level),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: level == _mood
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    color: level == _mood
                                        ? sheet.colors.onSurface
                                        : sheet.tokens.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTagsSheet() {
    final tagInput = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final journal = context.watch<JournalController>();
          final allTags = JournalEntry.normalizeTags([
            ...journal.availableTags,
            ..._selectedTags,
          ]);
          Future<void> addCustom() async {
            final raw = tagInput.text.trim();
            if (raw.isEmpty) return;
            tagInput.clear();
            final key = raw.toLowerCase();
            if (!_selectedTags.any((t) => t.toLowerCase() == key)) {
              setState(() => _selectedTags.add(raw));
              setSheetState(() {});
            }
            await context.read<JournalController>().addCustomTag(raw);
          }

          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                4,
                18,
                18 + MediaQuery.viewInsetsOf(sheetContext).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.journal_tags,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: sheetContext.colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in allTags)
                        JournalSelectableTag(
                          label: journalTagLabel(sheetContext, tag),
                          selected: _selectedTags.any(
                            (t) => t.toLowerCase() == tag.toLowerCase(),
                          ),
                          onTap: () {
                            final key = tag.toLowerCase();
                            setState(() {
                              final idx = _selectedTags.indexWhere(
                                (t) => t.toLowerCase() == key,
                              );
                              if (idx >= 0) {
                                _selectedTags.removeAt(idx);
                              } else {
                                _selectedTags.add(tag);
                              }
                            });
                            setSheetState(() {});
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: tagInput,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => addCustom(),
                          decoration: InputDecoration(
                            hintText: context.l10n.journal_tag_hint,
                            filled: true,
                            fillColor:
                                sheetContext.colors.surfaceContainerHighest,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: addCustom,
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: Text(context.l10n.journal_add_tag),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(tagInput.dispose);
  }

  void _showPhotoSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isMobile)
              ListTile(
                leading: const Icon(LucideIcons.camera),
                title: Text(context.l10n.note_take_photo),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _addPhoto(fromCamera: true);
                },
              ),
            ListTile(
              leading: const Icon(LucideIcons.image),
              title: Text(context.l10n.note_pick_photo),
              onTap: () {
                Navigator.of(sheet).pop();
                _addPhoto();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showAudioSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.mic),
              title: Text(context.l10n.journal_audio_record),
              onTap: () {
                Navigator.of(sheet).pop();
                setState(() => _recording = true);
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.upload),
              title: Text(context.l10n.journal_audio_upload),
              onTap: () {
                Navigator.of(sheet).pop();
                _uploadAudio();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _save() {
    if (!_canSave || _saving) return;
    _saving = true;
    _store().whenComplete(() => _saving = false);
  }

  Future<void> _store() async {
    final journal = context.read<JournalController>();
    final existing = widget.entry;
    if (existing == null) {
      await journal.create(
        date: _date.dayKey,
        title: _title.text,
        body: _body.text,
        mood: _mood,
        tags: _selectedTags,
        photos: _photos,
        audioPaths: _audioPaths,
      );
    } else {
      await journal.update(
        existing.copyWith(
          date: _date.dayKey,
          title: _title.text.trim(),
          body: _body.text.trim(),
          mood: _mood,
          tags: _selectedTags,
          photos: _photos,
          audioPaths: _audioPaths,
        ),
      );
    }
    if (mounted) AppNavigator.close(context);
  }

  Future<void> _confirmDelete() async {
    final existing = widget.entry;
    if (existing == null) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: context.l10n.journal_delete_title,
      message: context.l10n.journal_delete_message,
      confirmLabel: context.l10n.delete,
      icon: LucideIcons.trash2,
    );
    if (confirmed != true || !mounted) return;
    await context.read<JournalController>().remove(existing.id);
    if (!mounted) return;
    AppSnackbar.success(context, context.l10n.journal_deleted);
    AppNavigator.close(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final muted = context.tokens.muted;
    final locale = Localizations.localeOf(context).toString();
    final isNew = widget.entry == null;

    return AiHideBubble(
      child: Scaffold(
        backgroundColor: scheme.surface,
        appBar: AppBar(
          leading: IconButton(
            tooltip: context.l10n.cancel,
            icon: const Icon(LucideIcons.arrowLeft),
            onPressed: () => AppNavigator.pop(),
          ),
          centerTitle: false,
          titleSpacing: 0,
          title: Semantics(
            button: true,
            label:
                '${context.l10n.journal_date}, ${DateFormat.yMMMMd(locale).format(_date)}',
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: _pickDate,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.calendar, size: 15, color: muted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        DateFormat.MMMd(locale).format(_date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            if (!isNew)
              IconButton(
                tooltip: context.l10n.delete,
                icon: Icon(LucideIcons.trash2, color: context.tokens.danger),
                onPressed: _confirmDelete,
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Text(context.l10n.journal_save),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_selectedTags.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final tag in _selectedTags)
                              JournalTagPill(
                                label: journalTagLabel(context, tag),
                                selected: true,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                      TextField(
                        controller: _title,
                        maxLength: _kMaxTitleLength,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        buildCounter: (_,
                                {required currentLength,
                                required isFocused,
                                maxLength}) =>
                            null,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          color: scheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: context.l10n.journal_title_hint,
                          hintStyle: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: muted.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _body,
                        autofocus: isNew,
                        maxLines: null,
                        minLines: 14,
                        maxLength: _kMaxBodyLength,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        buildCounter: (_,
                                {required currentLength,
                                required isFocused,
                                maxLength}) =>
                            null,
                        style: TextStyle(
                          fontSize: 16.5,
                          height: 1.55,
                          color: scheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: context.l10n.journal_body_hint,
                          hintStyle: TextStyle(
                            fontSize: 16.5,
                            color: muted.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      if (_recording)
                        JournalAudioRecorderBar(
                          onSaved: (path) {
                            if (mounted) {
                              setState(() {
                                _recording = false;
                                _audioPaths.add(path);
                              });
                            }
                          },
                          onCancel: () {
                            if (mounted) setState(() => _recording = false);
                          },
                          onError: (msg) {
                            if (mounted) AppSnackbar.error(context, msg);
                          },
                        ),
                      if (_audioPaths.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        for (final path in _audioPaths)
                          JournalAudioTile(
                            key: ValueKey(path),
                            path: path,
                            onRemove: () =>
                                setState(() => _audioPaths.remove(path)),
                          ),
                      ],
                      if (_photos.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: PhotoDeck(
                            shots: [
                              for (final path in _photos) PhotoShot(path: path),
                            ],
                            onRemove: (index) =>
                                setState(() => _photos.removeAt(index)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  border: Border(
                    top: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: context.l10n.journal_mood_label(
                        journalMoodLabel(context, _mood),
                      ),
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: _showMoodSheet,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ScaleFace(level: _mood, size: 24),
                              const SizedBox(width: 6),
                              Text(
                                journalMoodLabel(context, _mood),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: context.l10n.journal_tags,
                      icon: Badge(
                        isLabelVisible: _selectedTags.isNotEmpty,
                        label: Text('${_selectedTags.length}'),
                        child: Icon(LucideIcons.tag, size: 20, color: muted),
                      ),
                      onPressed: _showTagsSheet,
                    ),
                    IconButton(
                      tooltip: context.l10n.journal_photos,
                      icon: Badge(
                        isLabelVisible: _photos.isNotEmpty,
                        label: Text('${_photos.length}'),
                        child: Icon(LucideIcons.image, size: 20, color: muted),
                      ),
                      onPressed: _showPhotoSheet,
                    ),
                    IconButton(
                      tooltip: context.l10n.journal_audio_add,
                      icon: Badge(
                        isLabelVisible: _audioPaths.isNotEmpty,
                        label: Text('${_audioPaths.length}'),
                        child: Icon(
                          _recording ? LucideIcons.micOff : LucideIcons.mic,
                          size: 20,
                          color: _recording ? context.tokens.danger : muted,
                        ),
                      ),
                      onPressed: _recording ? null : _showAudioSheet,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
