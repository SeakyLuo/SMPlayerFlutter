import 'desktop_lyrics_line_stack.dart';
import '../platform/desktop_feature_service.dart'
    show desktopLyricsText, desktopLyricsLineIndex;
import '../app/button_action_progress.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:smplayer_flutter/src/app/smplayer_vector_icons.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_repository.dart';
import 'package:smplayer_flutter/src/lyrics/lyric_text_resolver.dart';
import 'package:smplayer_flutter/src/settings/settings_model.dart';

bool usesNativeDesktopLyricsWindow() {
  return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
}

class DesktopLyricsOverlay extends StatefulWidget {
  const DesktopLyricsOverlay({
    super.key,
    required this.song,
    required this.settings,
    required this.repository,
    required this.i18n,
    required this.progressSeconds,
    required this.isPlaying,
    required this.onPrevious,
    required this.onNext,
    required this.onTogglePlayPause,
    required this.onSeekOffset,
    required this.onResetOffset,
    required this.onToggleLock,
    required this.onClose,
    required this.onOpenSettings,
  });

  final LibrarySong song;
  final SettingsSnapshot settings;
  final LibraryRepository repository;
  final SmPlayerI18n i18n;
  final double progressSeconds;
  final bool isPlaying;
  final Future<void> Function() onPrevious;
  final Future<void> Function() onNext;
  final VoidCallback onTogglePlayPause;
  final Future<void> Function(int) onSeekOffset;
  final Future<void> Function() onResetOffset;
  final VoidCallback onToggleLock;
  final VoidCallback onClose;
  final VoidCallback onOpenSettings;

  @override
  State<DesktopLyricsOverlay> createState() => _DesktopLyricsOverlayState();
}

class _DesktopLyricsOverlayState extends State<DesktopLyricsOverlay> {
  LyricsSnapshot? _lyrics;
  var _loadingSongId = 0;

  @override
  void initState() {
    super.initState();
    _loadLyrics();
  }

  @override
  void didUpdateWidget(covariant DesktopLyricsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id ||
        oldWidget.settings.playerLyricsSource !=
            widget.settings.playerLyricsSource) {
      _loadLyrics();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final textColor = _parseShellHexColor(
      settings.desktopLyricsColor,
    ).withValues(alpha: settings.desktopLyricsOpacity / 100);
    final strokeColor = _parseShellHexColor(
      settings.desktopLyricsStrokeColor,
    ).withValues(alpha: settings.desktopLyricsOpacity / 100);
    final lyricText = _resolveDesktopLyricText(
      lyrics: _lyrics,
      song: widget.song,
      progressSeconds: widget.progressSeconds,
    );

    return IgnorePointer(
      ignoring: settings.desktopLyricsLocked,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xcc101820),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x30ffffff)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 24,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!settings.desktopLyricsLocked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          _DesktopLyricsIconButton(
                            tooltip: widget.i18n.t('player.previous'),
                            icon: Icons.skip_previous_rounded,
                            onPressed: widget.onPrevious,
                          ),
                          _DesktopLyricsIconButton(
                            tooltip:
                                widget.isPlaying
                                    ? widget.i18n.t('player.pause')
                                    : widget.i18n.t('player.play'),
                            icon:
                                widget.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                            onPressed: widget.onTogglePlayPause,
                          ),
                          _DesktopLyricsIconButton(
                            tooltip: widget.i18n.t('player.next'),
                            icon: Icons.skip_next_rounded,
                            onPressed: widget.onNext,
                          ),
                          const SizedBox(width: 8),
                          _DesktopLyricsTextButton(
                            label: '-0.1s',
                            tooltip: widget.i18n.t(
                              'settings.desktopLyricsDelay',
                            ),
                            onPressed: () => widget.onSeekOffset(-100),
                          ),
                          _DesktopLyricsTextButton(
                            label: '+0.1s',
                            tooltip: widget.i18n.t(
                              'settings.desktopLyricsAdvance',
                            ),
                            onPressed: () => widget.onSeekOffset(100),
                          ),
                          _DesktopLyricsIconButton(
                            tooltip: widget.i18n.t(
                              'settings.desktopLyricsResetOffset',
                            ),
                            icon: Icons.restart_alt_rounded,
                            onPressed: widget.onResetOffset,
                          ),
                          const Spacer(),
                          _DesktopLyricsIconButton(
                            tooltip: widget.i18n.t(
                              'settings.desktopLyricsLockAction',
                            ),
                            icon: Icons.lock_open_rounded,
                            onPressed: widget.onToggleLock,
                          ),
                          _DesktopLyricsIconButton(
                            tooltip: widget.i18n.t('common.settings'),
                            icon: Icons.settings_rounded,
                            onPressed: widget.onOpenSettings,
                          ),
                          _DesktopLyricsIconButton(
                            tooltip: widget.i18n.t('common.close'),
                            icon: Icons.close_rounded,
                            onPressed: widget.onClose,
                          ),
                        ],
                      ),
                    ),
                  if (settings.desktopLyricsDoubleLine)
                    DesktopLyricsLineStack(
                      current: lyricText,
                      next: desktopLyricsText(
                        lyrics: _lyrics,
                        progressSeconds:
                            widget.progressSeconds +
                            widget.song.lyricsOffsetMs / 1000,
                        progressRatio:
                            widget.song.duration > 0
                                ? (widget.progressSeconds +
                                        widget.song.lyricsOffsetMs / 1000) /
                                    widget.song.duration
                                : 0,
                        nextLine: true,
                      ),
                      songKey: widget.song.path,
                      index: desktopLyricsLineIndex(
                        lyrics: _lyrics,
                        progressSeconds:
                            widget.progressSeconds +
                            widget.song.lyricsOffsetMs / 1000,
                        progressRatio:
                            widget.song.duration > 0
                                ? (widget.progressSeconds +
                                        widget.song.lyricsOffsetMs / 1000) /
                                    widget.song.duration
                                : 0,
                      ),
                      progress: widget.progressSeconds,
                      playing: widget.isPlaying,
                      fontSize: settings.desktopLyricsFontSize.toDouble(),
                      lineBuilder:
                          (text, scale) => _ScrollingStrokeText(
                            text: text,
                            isPlaying: widget.isPlaying,
                            textColor: textColor,
                            strokeColor: strokeColor,
                            fontFamily:
                                settings.desktopLyricsFontFamily == 'system'
                                    ? null
                                    : settings.desktopLyricsFontFamily,
                            fontSize: settings.desktopLyricsFontSize * scale,
                            fontWeight: FontWeight.w600,
                          ),
                    )
                  else
                    _ScrollingStrokeText(
                      text: lyricText,
                      isPlaying: widget.isPlaying,
                      textColor: textColor,
                      strokeColor: strokeColor,
                      fontFamily:
                          settings.desktopLyricsFontFamily == 'system'
                              ? null
                              : settings.desktopLyricsFontFamily,
                      fontSize: settings.desktopLyricsFontSize.toDouble(),
                      fontWeight: FontWeight.w600,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _loadLyrics() async {
    final songId = widget.song.id;
    _loadingSongId = songId;
    final lyrics = await widget.repository.getSongLyrics(
      songId,
      mode: widget.settings.playerLyricsSource,
    );
    if (!mounted || _loadingSongId != songId) {
      return;
    }
    setState(() {
      _lyrics = lyrics;
    });
  }
}

class _StrokeText extends StatelessWidget {
  const _StrokeText({
    required this.text,
    required this.textColor,
    required this.strokeColor,
    required this.fontSize,
    required this.fontWeight,
    this.fontFamily,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign = TextAlign.center,
  });

  final String text;
  final Color textColor;
  final Color strokeColor;
  final double fontSize;
  final FontWeight fontWeight;
  final String? fontFamily;
  final TextOverflow overflow;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: 1.15,
    );
    return Stack(
      alignment:
          textAlign == TextAlign.left ? Alignment.centerLeft : Alignment.center,
      children: [
        Text(
          text,
          maxLines: 1,
          overflow: overflow,
          textAlign: textAlign,
          style: baseStyle.copyWith(
            foreground:
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 3
                  ..color = strokeColor,
          ),
        ),
        Text(
          text,
          maxLines: 1,
          overflow: overflow,
          textAlign: textAlign,
          style: baseStyle.copyWith(color: textColor),
        ),
      ],
    );
  }
}

class _ScrollingStrokeText extends StatefulWidget {
  const _ScrollingStrokeText({
    required this.text,
    required this.isPlaying,
    required this.textColor,
    required this.strokeColor,
    required this.fontSize,
    required this.fontWeight,
    this.fontFamily,
  });

  final String text;
  final bool isPlaying;
  final Color textColor;
  final Color strokeColor;
  final double fontSize;
  final FontWeight fontWeight;
  final String? fontFamily;

  @override
  State<_ScrollingStrokeText> createState() => _ScrollingStrokeTextState();
}

class _ScrollingStrokeTextState extends State<_ScrollingStrokeText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didUpdateWidget(covariant _ScrollingStrokeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.fontSize != widget.fontSize ||
        oldWidget.fontFamily != widget.fontFamily) {
      _controller.reset();
    }
    if (!widget.isPlaying) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: widget.fontFamily,
      fontSize: widget.fontSize,
      fontWeight: widget.fontWeight,
      height: 1.15,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout();
        final overflowDistance = max(0.0, painter.width - constraints.maxWidth);
        if (overflowDistance <= 0) {
          _controller.stop();
          return _StrokeText(
            text: widget.text,
            textColor: widget.textColor,
            strokeColor: widget.strokeColor,
            fontSize: widget.fontSize,
            fontWeight: widget.fontWeight,
            fontFamily: widget.fontFamily,
          );
        }

        final durationSeconds = min(
          8,
          max(3, (overflowDistance / 44).round() + 2),
        );
        _controller.duration = Duration(seconds: durationSeconds);
        if (widget.isPlaying &&
            !_controller.isAnimating &&
            !_controller.isCompleted) {
          _controller.forward();
        } else if (!widget.isPlaying) {
          _controller.stop();
        }
        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final progress = _controller.value;
              final value =
                  progress <= 0.16
                      ? 0.0
                      : progress >= 0.84
                      ? 1.0
                      : Curves.linear.transform((progress - 0.16) / 0.68);
              return Transform.translate(
                offset: Offset(-overflowDistance * value, 0),
                child: child,
              );
            },
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: SizedBox(
                width: painter.width,
                child: _StrokeText(
                  text: widget.text,
                  textColor: widget.textColor,
                  strokeColor: widget.strokeColor,
                  fontSize: widget.fontSize,
                  fontWeight: widget.fontWeight,
                  fontFamily: widget.fontFamily,
                  overflow: TextOverflow.visible,
                  textAlign: TextAlign.left,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DesktopLyricsIconButton extends StatefulWidget {
  const _DesktopLyricsIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final FutureOr<void> Function() onPressed;

  @override
  State<_DesktopLyricsIconButton> createState() =>
      _DesktopLyricsIconButtonState();
}

class _DesktopLyricsIconButtonState extends State<_DesktopLyricsIconButton>
    with ButtonActionProgress<_DesktopLyricsIconButton> {
  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: widget.tooltip,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        overlayColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ).copyWith(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused)) {
            return const Color(0x85506274);
          }
          return Colors.transparent;
        }),
      ),
      onPressed: actionPending ? null : () => runButtonAction(widget.onPressed),
      icon:
          actionPending
              ? const _DesktopLyricsButtonSpinner()
              : widget.icon == Icons.play_arrow_rounded
              ? const SmPlayerPlayIcon(size: 20, color: Colors.white)
              : Icon(widget.icon, size: 20),
    );
  }
}

class _DesktopLyricsTextButton extends StatefulWidget {
  const _DesktopLyricsTextButton({
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final FutureOr<void> Function() onPressed;

  @override
  State<_DesktopLyricsTextButton> createState() =>
      _DesktopLyricsTextButtonState();
}

class _DesktopLyricsTextButtonState extends State<_DesktopLyricsTextButton>
    with ButtonActionProgress<_DesktopLyricsTextButton> {
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            visualDensity: VisualDensity.compact,
            minimumSize: const Size(46, 34),
            overlayColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(5),
            ),
          ).copyWith(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)) {
                return const Color(0x85506274);
              }
              return Colors.transparent;
            }),
          ),
          onPressed:
              actionPending ? null : () => runButtonAction(widget.onPressed),
          child:
              actionPending
                  ? buttonProgressLabel(Text(widget.label), Colors.white)
                  : Text(widget.label),
        ),
      ),
    );
  }
}

class _DesktopLyricsButtonSpinner extends StatelessWidget {
  const _DesktopLyricsButtonSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 14,
    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
  );
}

String _resolveDesktopLyricText({
  required LyricsSnapshot? lyrics,
  required LibrarySong song,
  required double progressSeconds,
}) {
  final snapshot = lyrics;
  if (snapshot == null || snapshot.lines.isEmpty || song.duration <= 0) {
    return song.title;
  }
  final adjustedProgressSeconds = max(
    0.0,
    progressSeconds + song.lyricsOffsetMs / 1000,
  );
  final lyricText = resolveLyricText(
    lyrics: snapshot,
    progressSeconds: adjustedProgressSeconds,
    progressRatio: adjustedProgressSeconds / song.duration,
  );
  return lyricText.isEmpty ? song.title : lyricText;
}

Color _parseShellHexColor(String value) {
  return Color(0xff000000 + int.parse(value.substring(1), radix: 16));
}
