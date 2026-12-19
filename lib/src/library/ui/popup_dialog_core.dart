part of 'popup_dialog.dart';

class PopupDialog extends StatefulWidget {
  const PopupDialog({
    super.key,
    required this.navLabel,
    required this.onClose,
    required this.navChildren,
    required this.child,
    this.className = '',
    this.navClassName = '',
    this.ariaLabel,
    this.overlayClassName = '',
    this.afterNav,
    this.mobileTitleActions,
    this.footer,
    this.closeOnBackdrop = false,
    this.canClose = true,
    this.fitContent = false,
    this.fullscreenOnNarrow = true,
    this.width = 780,
    this.height = 760,
    this.horizontalInset = 48,
    this.verticalInset = 48,
    this.borderRadius = 12,
    this.onWindowDragStart,
    this.onWindowDragEnd,
    this.closeTarget,
  });

  final String className;
  final String navClassName;
  final String navLabel;
  final String? ariaLabel;
  final String overlayClassName;
  final List<Widget> navChildren;
  final Widget? afterNav;
  final Widget? mobileTitleActions;
  final Widget child;
  final Widget? footer;
  final VoidCallback onClose;
  final bool closeOnBackdrop;
  final bool canClose;
  final bool fitContent;
  final bool fullscreenOnNarrow;
  final double width;
  final double height;
  final double horizontalInset;
  final double verticalInset;
  final double borderRadius;
  final VoidCallback? onWindowDragStart;
  final VoidCallback? onWindowDragEnd;
  final Rect? Function()? closeTarget;

  @override
  State<PopupDialog> createState() => _PopupDialogState();
}

class _PopupDialogState extends State<PopupDialog> {
  late final PopupDialogCloseHandler _closeHandler;
  final _surfaceKey = GlobalKey();
  var _closingAnimationStarted = false;
  Rect? _closingSource;
  Rect? _closingTarget;

  double _closingProgress(Animation<double> animation) {
    if (!_closingAnimationStarted &&
        animation.status == AnimationStatus.reverse) {
      _closingAnimationStarted = true;
      final box = _surfaceKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        _closingSource = box.localToGlobal(Offset.zero) & box.size;
        _closingTarget = widget.closeTarget!();
      }
    }
    return _closingAnimationStarted
        ? Curves.easeInOutCubic.transform(1 - animation.value)
        : 0;
  }

  Widget _animateClosingSurface(Widget surface, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      child: surface,
      builder: (context, child) {
        final progress = _closingProgress(animation);
        final source = _closingSource;
        final target = _closingTarget;
        if (source == null || target == null) return child!;
        final horizontalScale = target.width / source.width;
        final verticalScale = target.height / source.height;
        final endScale = (horizontalScale < verticalScale
                ? horizontalScale
                : verticalScale)
            .clamp(0.0, 1.0);
        return Transform.translate(
          offset: (target.center - source.center) * progress,
          child: Transform.scale(
            scale: 1 + (endScale - 1) * progress,
            child: child,
          ),
        );
      },
    );
  }

  final _overlayController = OverlayPortalController(debugLabel: 'PopupDialog');

  @override
  void initState() {
    super.initState();
    _closeHandler = () {
      if (widget.canClose) widget.onClose();
    };
    _popupDialogCloseHandlers.add(_closeHandler);
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    _overlayController.show();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _popupDialogCloseHandlers.remove(_closeHandler);
    super.dispose();
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    if (_popupDialogCloseHandlers.lastOrNull != _closeHandler) {
      return false;
    }
    _closeHandler();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.canClose,
      child: OverlayPortal(
        controller: _overlayController,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: _buildOverlay,
        child: const SizedBox.shrink(),
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    final i18n =
        context.maybeSmPlayerI18n ??
        const SmPlayerI18n(locale: smPlayerFallbackLocale, messages: {});
    final colors = PopupDialogColors.resolve(context);
    final dialogClasses = _PopupDialogClassNames(
      className: widget.className,
      navClassName: widget.navClassName,
    );

    final closingAnimation =
        widget.closeTarget == null
            ? null
            : ModalRoute.of(this.context)!.animation!;
    final overlay = Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent ||
            event.logicalKey != LogicalKeyboardKey.escape) {
          return KeyEventResult.ignored;
        }
        if (_popupDialogCloseHandlers.lastOrNull != _closeHandler) {
          return KeyEventResult.ignored;
        }
        _closeHandler();
        return KeyEventResult.handled;
      },
      child: Material(
        color: Colors.transparent,
        child: Semantics(
          label: widget.ariaLabel ?? widget.navLabel,
          namesRoute: true,
          scopesRoute: true,
          explicitChildNodes: true,
          child: _PopupDialogBackdrop(
            colors: colors,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.closeOnBackdrop ? _closeHandler : null,
                  child: const SizedBox.expand(),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final mobile =
                        widget.fullscreenOnNarrow &&
                        constraints.maxWidth <= popupDialogMobileBreakpoint;
                    final useMobileTitle =
                        mobile && (Platform.isAndroid || Platform.isIOS);
                    final titleActions =
                        useMobileTitle ? widget.mobileTitleActions : null;
                    final view = View.of(context);
                    // The root overlay covers the full view, even when its
                    // caller has already consumed the MediaQuery safe padding.
                    final topSafeInset =
                        view.padding.top / view.devicePixelRatio;
                    final dialogWidth =
                        mobile
                            ? constraints.maxWidth
                            : (constraints.maxWidth - widget.horizontalInset)
                                .clamp(0.0, widget.width);
                    final keyboardInset =
                        widget.fitContent
                            ? MediaQuery.viewInsetsOf(context).bottom
                            : 0.0;
                    final dialogHeight =
                        mobile
                            ? constraints.maxHeight
                            : (constraints.maxHeight -
                                    topSafeInset -
                                    widget.verticalInset -
                                    keyboardInset)
                                .clamp(0.0, widget.height);
                    final navChildren = _navChildrenForMode(
                      useMobileTitle
                          ? [
                            for (final child in widget.navChildren)
                              if (child is! PopupDialogTitle &&
                                  !(child is Flexible &&
                                      child.child is PopupDialogTitle))
                                child,
                          ]
                          : widget.navChildren,
                      mobile: mobile,
                      dialogClasses: dialogClasses,
                    );
                    final useTrailingSpacer =
                        !mobile &&
                        !dialogClasses.usesFullWidthNavTitle &&
                        navChildren.every((child) => child is! Flexible);
                    final providerContainer = ProviderScope.containerOf(
                      context,
                    );
                    final windowDragCallbacks = providerContainer.read(
                      smPlayerWindowDragProvider,
                    );
                    final onWindowDragStart =
                        widget.onWindowDragStart ??
                        windowDragCallbacks?.onStart;
                    final onWindowDragEnd =
                        widget.onWindowDragEnd ?? windowDragCallbacks?.onEnd;
                    final windowControls =
                        Platform.isWindows
                            ? providerContainer.read(
                              smPlayerWindowControlsProvider,
                            )
                            : null;
                    final navBar = Semantics(
                      label: widget.navLabel,
                      child: GestureDetector(
                        key: const ValueKey('popup-dialog-nav'),
                        behavior: HitTestBehavior.opaque,
                        onPanStart:
                            onWindowDragStart == null
                                ? null
                                : (_) => onWindowDragStart(),
                        onPanEnd:
                            onWindowDragEnd == null
                                ? null
                                : (_) => onWindowDragEnd(),
                        onPanCancel: onWindowDragEnd,
                        child: Padding(
                          padding:
                              mobile
                                  ? EdgeInsets.fromLTRB(
                                    12,
                                    (titleActions == null ? 44 : 52) +
                                        topSafeInset,
                                    12,
                                    useMobileTitle && navChildren.isEmpty
                                        ? 0
                                        : 10,
                                  )
                                  : const EdgeInsets.fromLTRB(28, 22, 28, 18),
                          child: Row(
                            children: [
                              ...navChildren,
                              if (useTrailingSpacer) const Spacer(),
                              if (!mobile && widget.canClose)
                                _PopupDialogCloseButton(
                                  label: i18n.t('common.close'),
                                  colors: colors,
                                  onClose: widget.onClose,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                    final dialog = GestureDetector(
                      key: _surfaceKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: SizedBox(
                        key: const ValueKey('popup-dialog-shell'),
                        width: dialogWidth,
                        height:
                            widget.fitContent && !mobile ? null : dialogHeight,
                        child: Container(
                          key: const ValueKey('popup-dialog-surface'),
                          constraints: BoxConstraints(maxHeight: dialogHeight),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(
                              mobile ? 0 : widget.borderRadius,
                            ),
                            border:
                                mobile
                                    ? null
                                    : Border.all(color: colors.border),
                            boxShadow:
                                mobile
                                    ? null
                                    : [
                                      BoxShadow(
                                        color: colors.shadow,
                                        blurRadius: 80,
                                        offset: const Offset(0, 26),
                                      ),
                                    ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child:
                              widget.fitContent
                                  ? Column(
                                    mainAxisSize:
                                        mobile
                                            ? MainAxisSize.max
                                            : MainAxisSize.min,
                                    children: [
                                      navBar,
                                      if (widget.afterNav != null)
                                        widget.afterNav!,
                                      Flexible(
                                        fit:
                                            mobile
                                                ? FlexFit.tight
                                                : FlexFit.loose,
                                        child: SingleChildScrollView(
                                          child: widget.child,
                                        ),
                                      ),
                                      if (widget.footer != null) widget.footer!,
                                      if (mobile)
                                        SizedBox(
                                          height:
                                              view.padding.bottom /
                                              view.devicePixelRatio,
                                        ),
                                    ],
                                  )
                                  : mobile
                                  ? Column(
                                    children: [
                                      navBar,
                                      if (widget.afterNav != null)
                                        widget.afterNav!,
                                      Expanded(child: widget.child),
                                      if (widget.footer != null) widget.footer!,
                                    ],
                                  )
                                  : Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Column(
                                        children: [
                                          const SizedBox(height: 80),
                                          if (widget.afterNav != null)
                                            widget.afterNav!,
                                          Expanded(child: widget.child),
                                          if (widget.footer != null)
                                            widget.footer!,
                                        ],
                                      ),
                                      Positioned(
                                        top: 0,
                                        left: 0,
                                        right: 0,
                                        child: navBar,
                                      ),
                                    ],
                                  ),
                        ),
                      ),
                    );

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            top: mobile ? 0 : topSafeInset,
                            bottom: keyboardInset,
                          ),
                          child: Align(
                            alignment:
                                mobile ? Alignment.topCenter : Alignment.center,
                            child:
                                closingAnimation == null
                                    ? dialog
                                    : _animateClosingSurface(
                                      dialog,
                                      closingAnimation,
                                    ),
                          ),
                        ),
                        if (!mobile)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 138,
                            height: 32,
                            child: GestureDetector(
                              key: const ValueKey(
                                'popup-dialog-window-drag-strip',
                              ),
                              behavior: HitTestBehavior.opaque,
                              onPanStart:
                                  onWindowDragStart == null
                                      ? null
                                      : (_) => onWindowDragStart(),
                              onPanEnd:
                                  onWindowDragEnd == null
                                      ? null
                                      : (_) => onWindowDragEnd(),
                              onPanCancel: onWindowDragEnd,
                            ),
                          ),
                        if (mobile)
                          Positioned(
                            top: topSafeInset,
                            left: 0,
                            right: useMobileTitle ? 0 : 138,
                            height: titleActions == null ? 32 : 48,
                            child: _PopupDialogMobileTitleBar(
                              actions: titleActions,
                              title:
                                  useMobileTitle
                                      ? widget.navLabel
                                      : i18n.t('app.shell'),
                              colors: colors,
                              onClose: widget.canClose ? _closeHandler : null,
                              onWindowDragStart: onWindowDragStart,
                              onWindowDragEnd: onWindowDragEnd,
                            ),
                          ),
                        if (windowControls != null)
                          Positioned(
                            top: 0,
                            right: 0,
                            width: WindowsAppTitleBar.controlsWidth,
                            height: SmPlayerShellMetrics.minimalTitlebarHeight,
                            child: WindowsAppTitleBar(
                              isMaximized: windowControls.isMaximized,
                              light: windowControls.light,
                              showDragRegion: false,
                              onWindowDragStart: null,
                              onWindowDragEnd: null,
                              onTitlebarTap: () {},
                              onMinimize: windowControls.onMinimize,
                              onToggleMaximize: windowControls.onToggleMaximize,
                              onClose: windowControls.onClose,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (closingAnimation == null) return overlay;
    return AnimatedBuilder(
      animation: closingAnimation,
      child: overlay,
      builder:
          (context, child) => Opacity(
            opacity: 1 - _closingProgress(closingAnimation),
            child: child,
          ),
    );
  }

  List<Widget> _navChildrenForMode(
    List<Widget> children, {
    required bool mobile,
    required _PopupDialogClassNames dialogClasses,
  }) {
    if (!mobile || !dialogClasses.usesMobileTabGrid) {
      return children;
    }
    return [
      for (final child in children)
        if (child is PopupDialogTab) Expanded(child: child) else child,
    ];
  }
}
