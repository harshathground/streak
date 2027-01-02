import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/app_lock.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/features/ai/pages/ai_chat_sheet.dart';
import 'package:streak/features/ai/state/ai_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

/// Tracks how many editor/modal screens are currently asking to hide the AI dot.
class AiBubbleSuppressor {
  const AiBubbleSuppressor._();

  static final count = ValueNotifier<int>(0);

  static void hide() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      count.value++;
    });
  }

  static void show() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (count.value > 0) count.value--;
    });
  }
}

/// Wrap any editor or distraction-free screen with [AiHideBubble] so the
/// floating AI dot automatically hides while that screen is mounted.
class AiHideBubble extends StatefulWidget {
  const AiHideBubble({super.key, required this.child});

  final Widget child;

  @override
  State<AiHideBubble> createState() => _AiHideBubbleState();
}

class _AiHideBubbleState extends State<AiHideBubble> {
  @override
  void initState() {
    super.initState();
    AiBubbleSuppressor.hide();
  }

  @override
  void dispose() {
    AiBubbleSuppressor.show();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AiBubbleHost extends StatefulWidget {
  const AiBubbleHost({super.key, required this.child});

  final Widget child;

  @override
  State<AiBubbleHost> createState() => _AiBubbleHostState();
}

class _AiBubbleHostState extends State<AiBubbleHost> {
  static const _size = 50.0;
  static const _edgeMargin = 14.0;
  static const _minYFraction = 0.14;
  static const _maxYFraction = 0.86;

  double? _dragY;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final ai = context.watch<AiController>();
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final onboardingPending = !settings.onboardingDone;

    return Stack(
      children: [
        widget.child,
        if (settings.aiEnabled && !onboardingPending && !keyboardOpen && !ai.isChatOpen)
          Positioned.fill(
            child: ValueListenableBuilder<bool>(
              valueListenable: AppLockGate.locked,
              builder: (context, locked, _) {
                if (locked) return const SizedBox.shrink();
                return ValueListenableBuilder<int>(
                  valueListenable: AiBubbleSuppressor.count,
                  builder: (context, hiddenCount, _) {
                    if (hiddenCount > 0) return const SizedBox.shrink();
                    return LayoutBuilder(
                      builder: (context, box) {
                        final safe = MediaQuery.viewPaddingOf(context);
                        final usableTop = safe.top + 8;
                        final usableBottom = (box.maxHeight - safe.bottom - _size - 8)
                            .clamp(usableTop, double.infinity);
                        final range = (usableBottom - usableTop).clamp(1.0, double.infinity);
                        final fraction = (_dragY ?? settings.aiBubbleY)
                            .clamp(_minYFraction, _maxYFraction);
                        final top = usableTop + range * fraction;

                        return Stack(
                          children: [
                            Positioned(
                              right: _edgeMargin + safe.right,
                              top: top,
                              child: _DotButton(
                                hasKey: settings.aiApiKey.trim().isNotEmpty,
                                busy: ai.isBusy,
                                onTap: () => showAiChatSheet(context),
                                onDragUpdate: (deltaY) {
                                  setState(() {
                                    final nextTop = (top + deltaY).clamp(
                                      usableTop,
                                      usableBottom,
                                    );
                                    _dragY = ((nextTop - usableTop) / range)
                                        .clamp(_minYFraction, _maxYFraction);
                                  });
                                },
                                onDragEnd: () {
                                  final saved = _dragY;
                                  _dragY = null;
                                  if (saved != null) settings.setAiBubbleY(saved);
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

class _DotButton extends StatelessWidget {
  const _DotButton({
    required this.hasKey,
    required this.busy,
    required this.onTap,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final bool hasKey;
  final bool busy;
  final VoidCallback onTap;
  final ValueChanged<double> onDragUpdate;
  final VoidCallback onDragEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Semantics(
      button: true,
      label: context.l10n.ai_assistant,
      child: GestureDetector(
        onTap: onTap,
        onVerticalDragUpdate: (details) => onDragUpdate(details.delta.dy),
        onVerticalDragEnd: (_) => onDragEnd(),
        onVerticalDragCancel: onDragEnd,
        child: Material(
          color: scheme.primary,
          shape: const CircleBorder(),
          elevation: 6,
          shadowColor: scheme.primary.withValues(alpha: 0.4),
          child: SizedBox(
            width: 50,
            height: 50,
            child: Center(
              child: busy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: scheme.onPrimary,
                      ),
                    )
                  : Icon(
                      hasKey ? LucideIcons.sparkles : LucideIcons.bot,
                      size: 22,
                      color: scheme.onPrimary,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
