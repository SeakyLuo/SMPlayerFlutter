import 'dart:io';
import '../settings/settings_controller.dart';
import 'folder_watch_host.dart';
import '../remote/music_share_approval_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:smplayer_flutter/src/app/shell_colors.dart';

class SmPlayerShellFrame extends StatefulWidget {
  static const _miniModeTransitionDuration = Duration(milliseconds: 400);

  const SmPlayerShellFrame({
    super.key,
    required this.colors,
    this.watchSettings,
    this.watchBottom,
    required this.isMiniMode,
    required this.miniModeHost,
    required this.children,
    this.extendTrailingBackground = false,
  });

  final ShellThemeColors colors;
  final SettingsController? watchSettings;
  final double? watchBottom;
  final bool isMiniMode;
  final Widget miniModeHost;
  final List<Widget> children;
  final bool extendTrailingBackground;

  @override
  State<SmPlayerShellFrame> createState() => _SmPlayerShellFrameState();
}

class _SmPlayerShellFrameState extends State<SmPlayerShellFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _transition;
  late final Animation<double> _normalScale;
  late final Animation<double> _miniScale;
  late bool _normalModeMounted;
  late bool _miniModeMounted;

  @override
  void initState() {
    super.initState();
    _normalModeMounted = !widget.isMiniMode;
    _miniModeMounted = widget.isMiniMode;
    _controller = AnimationController(
      vsync: this,
      duration: SmPlayerShellFrame._miniModeTransitionDuration,
      value: widget.isMiniMode ? 1 : 0,
    )..addStatusListener(_handleTransitionStatus);
    _transition = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );
    _normalScale = Tween<double>(begin: 1, end: 0.96).animate(_transition);
    _miniScale = Tween<double>(begin: 0.96, end: 1).animate(_transition);
  }

  @override
  void didUpdateWidget(covariant SmPlayerShellFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isMiniMode == oldWidget.isMiniMode) {
      return;
    }
    if (widget.isMiniMode) {
      _miniModeMounted = true;
      _controller.forward();
    } else {
      _normalModeMounted = true;
      _controller.reverse();
    }
  }

  void _handleTransitionStatus(AnimationStatus status) {
    if (!mounted) {
      return;
    }
    if (status == AnimationStatus.completed && _normalModeMounted) {
      setState(() {
        _normalModeMounted = false;
      });
    } else if (status == AnimationStatus.dismissed && _miniModeMounted) {
      setState(() {
        _miniModeMounted = false;
      });
    }
  }

  @override
  void dispose() {
    _controller
      ..removeStatusListener(_handleTransitionStatus)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final systemUiStyle =
        Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemUiStyle.copyWith(
        statusBarColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
      ),
      child: Scaffold(
        // The player is anchored to the window bottom, even during text input.
        resizeToAvoidBottomInset: false,
        backgroundColor: widget.colors.workspaceSolidSurface,
        body: SafeArea(
          top: false,
          bottom: false,
          right: !widget.extendTrailingBackground,
          child: MediaQuery.removePadding(
            context: context,
            removeLeft: true,
            removeRight: true,
            child: Container(
              decoration:
                  widget.extendTrailingBackground
                      ? null
                      : BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            widget.colors.bodyTop,
                            widget.colors.bodyBottom,
                          ],
                        ),
                      ),
              child: Container(
                decoration:
                    widget.extendTrailingBackground
                        ? null
                        : BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              widget.colors.bodyHighlight,
                              Colors.transparent,
                            ],
                            stops: const [0, 0.36],
                          ),
                        ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const MusicShareApprovalHost(),
                    if (_normalModeMounted)
                      IgnorePointer(
                        ignoring: widget.isMiniMode,
                        child: ExcludeSemantics(
                          excluding: widget.isMiniMode,
                          child: TickerMode(
                            enabled: !widget.isMiniMode,
                            child: FadeTransition(
                              opacity: ReverseAnimation(_transition),
                              child: ScaleTransition(
                                scale: _normalScale,
                                child: KeyedSubtree(
                                  key: const ValueKey(
                                    'SmPlayerShellFrame.NormalMode',
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: widget.children,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if ((Platform.isWindows || Platform.isMacOS) &&
                        widget.watchSettings != null)
                      FolderWatchHost(
                        widget.watchSettings!,
                        widget.isMiniMode ? null : widget.watchBottom,
                        key: const ValueKey('folder-watch'),
                      ),
                    if (_miniModeMounted)
                      IgnorePointer(
                        ignoring: !widget.isMiniMode,
                        child: ExcludeSemantics(
                          excluding: !widget.isMiniMode,
                          child: TickerMode(
                            enabled: widget.isMiniMode,
                            child: FadeTransition(
                              opacity: _transition,
                              child: ScaleTransition(
                                scale: _miniScale,
                                child: KeyedSubtree(
                                  key: const ValueKey(
                                    'SmPlayerShellFrame.MiniMode',
                                  ),
                                  child: widget.miniModeHost,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
