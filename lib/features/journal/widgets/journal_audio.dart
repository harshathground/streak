import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:record/record.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/utils/app_dirs.dart';

const journalAudioExtensions = [
  'mp3',
  'm4a',
  'wav',
  'ogg',
  'aac',
  'flac',
  'opus',
];

Future<String> journalAudioTargetPath([String extension = 'm4a']) async {
  final dir = await appDataDir();
  final folder = Directory('${dir.path}/journal_audio');
  if (!folder.existsSync()) folder.createSync(recursive: true);
  return '${folder.path}/${DateTime.now().millisecondsSinceEpoch}.$extension';
}

Future<String?> pickJournalAudioFile() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: journalAudioExtensions,
  );
  final source = result?.files.single.path;
  if (source == null || source.isEmpty) return null;
  final ext = source.split('.').last.toLowerCase();
  final safeExt = journalAudioExtensions.contains(ext) ? ext : 'm4a';
  final dest = await journalAudioTargetPath(safeExt);
  await File(source).copy(dest);
  return dest;
}

class JournalAudioRecorderBar extends StatefulWidget {
  const JournalAudioRecorderBar({
    super.key,
    required this.onSaved,
    required this.onCancel,
    required this.onError,
  });

  final ValueChanged<String> onSaved;
  final VoidCallback onCancel;
  final ValueChanged<String> onError;

  @override
  State<JournalAudioRecorderBar> createState() =>
      _JournalAudioRecorderBarState();
}

class _JournalAudioRecorderBarState extends State<JournalAudioRecorderBar> {
  final _recorder = AudioRecorder();
  Timer? _timer;
  int _seconds = 0;
  String? _path;
  bool _started = false;
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  Future<void> _begin() async {
    try {
      final allowed = await _recorder.hasPermission(request: true);
      if (!mounted) return;
      if (!allowed) {
        widget.onError(context.l10n.journal_audio_permission);
        widget.onCancel();
        return;
      }
      final dest = await journalAudioTargetPath('m4a');
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: dest,
      );
      if (!mounted) return;
      setState(() {
        _path = dest;
        _started = true;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _seconds++);
      });
    } catch (_) {
      if (!mounted) return;
      widget.onError(context.l10n.journal_audio_failed);
      widget.onCancel();
    }
  }

  Future<void> _stop() async {
    if (_stopping) return;
    _stopping = true;
    _timer?.cancel();
    try {
      final out = await _recorder.stop();
      final saved = out ?? _path;
      if (saved != null && File(saved).existsSync()) {
        widget.onSaved(saved);
      } else {
        widget.onCancel();
      }
    } catch (_) {
      if (mounted) widget.onError(context.l10n.journal_audio_failed);
      widget.onCancel();
    }
  }

  Future<void> _cancel() async {
    if (_stopping) return;
    _stopping = true;
    _timer?.cancel();
    try {
      await _recorder.stop();
    } catch (_) {}
    final p = _path;
    if (p != null) {
      try {
        final f = File(p);
        if (f.existsSync()) await f.delete();
      } catch (_) {}
    }
    widget.onCancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  String _format(int total) {
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.tokens.danger.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.tokens.danger.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.mic, size: 18, color: context.tokens.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _started
                  ? '${context.l10n.journal_audio_recording}  ${_format(_seconds)}'
                  : context.l10n.journal_audio_recording,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
          IconButton(
            tooltip: context.l10n.cancel,
            icon: Icon(LucideIcons.x, size: 18, color: context.tokens.muted),
            onPressed: _cancel,
          ),
          FilledButton(
            onPressed: _started ? _stop : null,
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.danger,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            child: Text(context.l10n.journal_audio_stop),
          ),
        ],
      ),
    );
  }
}

class JournalAudioTile extends StatefulWidget {
  const JournalAudioTile({
    super.key,
    required this.path,
    this.onRemove,
  });

  final String path;
  final VoidCallback? onRemove;

  @override
  State<JournalAudioTile> createState() => _JournalAudioTileState();
}

class _JournalAudioTileState extends State<JournalAudioTile> {
  final _player = AudioPlayer();
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  @override
  void initState() {
    super.initState();
    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (mounted) setState(() => _playing = state == PlayerState.playing);
    });
    _posSub = _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _durSub = _player.onDurationChanged.listen((dur) {
      if (mounted) setState(() => _duration = dur);
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
    } else {
      await _player.play(DeviceFileSource(widget.path));
    }
  }

  String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final muted = context.tokens.muted;
    final name = widget.path.replaceAll(r'\', '/').split('/').last;
    final maxMs = _duration.inMilliseconds.clamp(1, 1 << 30);
    final posMs = _position.inMilliseconds.clamp(0, maxMs);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: _playing
                ? context.l10n.journal_audio_pause
                : context.l10n.journal_audio_play,
            icon: Icon(
              _playing ? LucideIcons.pause : LucideIcons.play,
              size: 18,
              color: scheme.primary,
            ),
            onPressed: _toggle,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                if (_duration > Duration.zero)
                  Row(
                    children: [
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 2.5,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 12,
                            ),
                          ),
                          child: Slider(
                            value: posMs.toDouble(),
                            max: maxMs.toDouble(),
                            onChanged: (v) => _player.seek(
                              Duration(milliseconds: v.round()),
                            ),
                          ),
                        ),
                      ),
                      Text(
                        _format(_position),
                        style: TextStyle(fontSize: 10.5, color: muted),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (widget.onRemove != null)
            IconButton(
              tooltip: context.l10n.journal_audio_remove,
              icon: Icon(LucideIcons.x, size: 17, color: muted),
              onPressed: () {
                _player.stop();
                widget.onRemove!();
              },
            ),
        ],
      ),
    );
  }
}
