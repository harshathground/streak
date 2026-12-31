import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_button.dart';
import 'package:streak/core/express/express_shapes.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/shortcuts/app_shortcuts.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/core/widgets/photo_deck.dart';
import 'package:streak/core/widgets/photo_viewer.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/habits/widgets/express_form_kit.dart';
import 'package:streak/features/habits/widgets/scale_faces.dart';
import 'package:streak/features/journal/data/journal_entry.dart';
import 'package:streak/features/journal/state/journal_controller.dart';
import 'package:streak/features/journal/widgets/journal_widgets.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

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
  final _tagInput = TextEditingController();
  late final List<String> _selectedTags = [...?widget.entry?.tags];
  late final List<String> _photos = [...?widget.entry?.photos];
  bool _saving = false;

  bool get _canSave =>
      _body.text.trim().isNotEmpty || _title.text.trim().isNotEmpty;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _tagInput.dispose();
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

  void _toggleTag(String tag) {
    final key = tag.toLowerCase();
    setState(() {
      final index = _selectedTags.indexWhere((t) => t.toLowerCase() == key);
      if (index >= 0) {
        _selectedTags.removeAt(index);
      } else {
        _selectedTags.add(tag);
      }
    });
  }

  Future<void> _addCustomTag() async {
    final raw = _tagInput.text.trim();
    if (raw.isEmpty) return;
    _tagInput.clear();
    final key = raw.toLowerCase();
    if (!_selectedTags.any((t) => t.toLowerCase() == key)) {
      setState(() => _selectedTags.add(raw));
    }
    await context.read<JournalController>().addCustomTag(raw);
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
    final settings = context.watch<SettingsController>();
    final journal = context.watch<JournalController>();
    final express = settings.isExpressStyle;
    final minimal = settings.isMinimalStyle;
    final scheme = context.colors;
    final muted = context.tokens.muted;
    final locale = Localizations.localeOf(context).toString();
    final isNew = widget.entry == null;
    final title = isNew
        ? context.l10n.journal_new_entry
        : context.l10n.journal_edit_entry;

    final allTags = JournalEntry.normalizeTags([
      ...journal.availableTags,
      ..._selectedTags,
    ]);

    final surfaceColor = minimal
        ? minimalSurface(context)
        : scheme.surfaceContainerHighest;
    final radius = BorderRadius.circular(minimal ? 20 : 16);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      excludeFromSemantics: true,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: express ? 60 : (minimal ? 52 : null),
          leadingWidth: express ? 68 : null,
          title: express || minimal
              ? null
              : FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
          leading: express
              ? Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Center(
                    child: ExpressIconButton(
                      icon: LucideIcons.arrowLeft,
                      onPressed: () => AppNavigator.pop(),
                    ),
                  ),
                )
              : IconButton(
                  icon: Icon(
                    minimal ? LucideIcons.chevronLeft : LucideIcons.arrowLeft,
                  ),
                  onPressed: () => AppNavigator.pop(),
                ),
          actions: [
            if (!isNew)
              IconButton(
                tooltip: context.l10n.delete,
                icon: Icon(LucideIcons.trash2, color: context.tokens.danger),
                onPressed: _confirmDelete,
              ),
            if (!express)
              TextButton(
                onPressed: _canSave ? _save : null,
                child: Text(
                  context.l10n.save,
                  style: sheetActionStyle(context, size: 16),
                ),
              ),
            const SizedBox(width: 8),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: express
            ? ExpressSaveBar(
                label: context.l10n.journal_save,
                onPressed: _canSave ? _save : null,
              )
            : null,
        body: ListView(
          padding: context.pagePadding(
            minimal ? 22 : 16,
            minimal ? 0 : 8,
            minimal ? 22 : 16,
            express ? 120 : 28,
          ),
          children: [
            if (minimal) MinimalTitle(title: title),
            if (express) ...[
              ExpressHeadline(title: title),
              const SizedBox(height: 18),
            ],
            _SectionLabel(context.l10n.journal_date),
            Semantics(
              button: true,
              label:
                  '${context.l10n.journal_date}, ${DateFormat.yMMMMd(locale).format(_date)}',
              child: Material(
                color: surfaceColor,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _pickDate,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 50),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.calendar, size: 18, color: muted),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              DateFormat.yMMMMd(locale).format(_date),
                              style: sheetOptionStyle(context, size: 15),
                            ),
                          ),
                          Icon(LucideIcons.chevronRight, size: 18, color: muted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            _SectionLabel(context.l10n.journal_mood),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: radius,
              ),
              child: _JournalMoodRow(
                selected: _mood,
                onPick: (level) => setState(() => _mood = level),
              ),
            ),
            const SizedBox(height: 22),
            _SectionLabel(context.l10n.journal),
            Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: radius,
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: context.l10n.journal_title_hint,
                      hintStyle: TextStyle(
                        color: muted,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Divider(
                    height: 18,
                    thickness: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                  TextField(
                    controller: _body,
                    autofocus: isNew,
                    minLines: 5,
                    maxLines: 12,
                    maxLength: _kMaxBodyLength,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    buildCounter: (_,
                            {required currentLength,
                            required isFocused,
                            maxLength}) =>
                        null,
                    style: TextStyle(
                      fontSize: 15.5,
                      height: 1.45,
                      color: scheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: context.l10n.journal_body_hint,
                      hintStyle: TextStyle(color: muted, fontSize: 15.5),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${_body.text.characters.length}/$_kMaxBodyLength',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            _SectionLabel(context.l10n.journal_tags),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in allTags)
                  JournalSelectableTag(
                    label: journalTagLabel(context, tag),
                    selected: _selectedTags
                        .any((t) => t.toLowerCase() == tag.toLowerCase()),
                    onTap: () => _toggleTag(tag),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tagInput,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addCustomTag(),
                    style: TextStyle(color: scheme.onSurface, fontSize: 14.5),
                    decoration: InputDecoration(
                      hintText: context.l10n.journal_tag_hint,
                      hintStyle: TextStyle(color: muted, fontSize: 14.5),
                      filled: true,
                      fillColor: surfaceColor,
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
                SizedBox(
                  height: 48,
                  child: FilledButton.tonalIcon(
                    onPressed: _addCustomTag,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: Text(context.l10n.journal_add_tag),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            _SectionLabel(context.l10n.journal_photos),
            Row(
              children: [
                if (isMobile) ...[
                  _PhotoAddTile(
                    icon: LucideIcons.camera,
                    label: context.l10n.note_take_photo,
                    onTap: () => _addPhoto(fromCamera: true),
                  ),
                  const SizedBox(width: 10),
                ],
                _PhotoAddTile(
                  icon: LucideIcons.image,
                  label: context.l10n.note_pick_photo,
                  onTap: () => _addPhoto(),
                ),
                if (_photos.isNotEmpty) ...[
                  const Spacer(),
                  PhotoDeck(
                    shots: [for (final path in _photos) PhotoShot(path: path)],
                    onRemove: (index) => setState(() => _photos.removeAt(index)),
                  ),
                ],
              ],
            ),
            if (!express) ...[
              const SizedBox(height: 28),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: _canSave ? _save : null,
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    context.l10n.journal_save,
                    style: sheetActionStyle(context, size: 16),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _JournalMoodRow extends StatelessWidget {
  const _JournalMoodRow({
    required this.selected,
    required this.onPick,
  });

  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final muted = context.tokens.muted;
    return Row(
      children: [
        for (var level = JournalEntry.minMood;
            level <= JournalEntry.maxMood;
            level++)
          Expanded(
            child: Semantics(
              button: true,
              selected: level == selected,
              label: journalMoodLabel(context, level),
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onPick(level),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 68),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 6,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedScale(
                          scale: level == selected ? 1.12 : 1,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutBack,
                          child: AnimatedOpacity(
                            opacity: level == selected ? 1 : 0.45,
                            duration: const Duration(milliseconds: 160),
                            child: ScaleFace(level: level, size: 36),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          journalMoodLabel(context, level),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: level == selected
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: level == selected ? scheme.onSurface : muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PhotoAddTile extends StatelessWidget {
  const _PhotoAddTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final express = context.watch<SettingsController>().isExpressStyle;
    final accent = context.colors.primary;
    final muted = context.tokens.muted;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: express
          ? ExpressSquish(
              onTap: onTap,
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ExpressBlob(
                      size: 36,
                      color: accent.withValues(alpha: 0.22),
                      shape: ExpressShape.cookie,
                      child: Icon(icon, size: 17, color: accent),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ExpressType.body.at(11, weight: 800, color: accent),
                    ),
                  ],
                ),
              ),
            )
          : Material(
              color: context.colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: 88,
                  height: 88,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 20, color: muted),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final express = context.watch<SettingsController>().isExpressStyle;
    final minimal = context.watch<SettingsController>().isMinimalStyle;
    return Padding(
      padding: EdgeInsets.only(left: express ? 6 : 2, bottom: 10),
      child: Text(
        text,
        style: express
            ? ExpressType.headline.at(
                15,
                weight: 800,
                color: context.colors.primary,
              )
            : minimal
                ? sheetHeadingStyle(context, size: 16)
                : sheetLabelStyle(context),
      ),
    );
  }
}
