import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/features/ai/services/gemini_client.dart';
import 'package:streak/features/ai/widgets/ai_bubble.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:url_launcher/url_launcher.dart';

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  late final TextEditingController _keyController;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(
      text: context.read<SettingsController>().aiApiKey,
    );
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    final settings = context.read<SettingsController>();
    await settings.setAiApiKey(_keyController.text.trim());
    if (!mounted) return;
    AppSnackbar.success(context, context.l10n.ai_key_saved);
  }

  Future<void> _pasteKey() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = (data?.text ?? '').trim();
    if (text.isEmpty) return;
    _keyController.text = text;
    await _saveKey();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final scheme = context.colors;
    final muted = context.tokens.muted;

    return AiHideBubble(
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(LucideIcons.arrowLeft),
            onPressed: () => AppNavigator.pop(),
          ),
          title: Text(context.l10n.ai_assistant),
        ),
        body: ListView(
          padding: context.pagePadding(16, 8, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.keyRound, size: 18, color: scheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.l10n.ai_api_key,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => launchUrl(
                          Uri.parse('https://aistudio.google.com/apikey'),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(LucideIcons.externalLink, size: 14),
                        label: Text(context.l10n.ai_get_key),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.l10n.ai_api_key_sub,
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _keyController,
                    obscureText: _obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      hintText: 'AIza...',
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                          size: 18,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _saveKey,
                        child: Text(context.l10n.save),
                      ),
                      OutlinedButton.icon(
                        onPressed: _pasteKey,
                        icon: const Icon(LucideIcons.clipboardPaste, size: 16),
                        label: Text(context.l10n.ai_paste),
                      ),
                      if (settings.aiApiKey.isNotEmpty)
                        TextButton(
                          onPressed: () async {
                            _keyController.clear();
                            await settings.setAiApiKey('');
                            if (context.mounted) {
                              AppSnackbar.info(context, context.l10n.ai_key_cleared);
                            }
                          },
                          child: Text(
                            context.l10n.clear,
                            style: TextStyle(color: context.tokens.danger),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.sparkles),
                    title: Text(context.l10n.ai_show_button),
                    subtitle: Text(context.l10n.ai_show_button_sub),
                    value: settings.aiEnabled,
                    onChanged: settings.setAiEnabled,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.bookOpen),
                    title: Text(context.l10n.ai_allow_journal),
                    subtitle: Text(context.l10n.ai_allow_journal_sub),
                    value: settings.aiAllowJournal,
                    onChanged: settings.setAiAllowJournal,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.flame),
                    title: Text(context.l10n.ai_allow_habits),
                    subtitle: Text(context.l10n.ai_allow_habits_sub),
                    value: settings.aiAllowHabits,
                    onChanged: settings.setAiAllowHabits,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.globe),
                    title: Text(context.l10n.ai_allow_web),
                    subtitle: Text(context.l10n.ai_allow_web_sub),
                    value: settings.aiAllowWeb,
                    onChanged: settings.setAiAllowWeb,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.wandSparkles),
                    title: Text(context.l10n.ai_allow_actions),
                    subtitle: Text(context.l10n.ai_allow_actions_sub),
                    value: settings.aiAllowActions,
                    onChanged: settings.setAiAllowActions,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.ai_model,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: GeminiClient.supportedModels
                            .contains(GeminiClient.normalizeModel(settings.aiModel))
                        ? GeminiClient.normalizeModel(settings.aiModel)
                        : GeminiClient.defaultModel,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: [
                      for (final model in GeminiClient.supportedModels)
                        DropdownMenuItem(
                          value: model,
                          child: Text(GeminiClient.modelLabels[model] ?? model),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) settings.setAiModel(value);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                context.l10n.ai_privacy_note,
                style: TextStyle(fontSize: 12.5, height: 1.45, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
