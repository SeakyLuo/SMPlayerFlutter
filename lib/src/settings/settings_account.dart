part of 'settings_page.dart';

Future<void> showSmPlayerAccountDialog(BuildContext context) {
  final i18n = context.smPlayerI18n;
  return showScopedPopupDialog<void>(
    context: context,
    builder:
        (_) => SmPlayerI18nScope(i18n: i18n, child: const _SettingsAccount()),
  );
}

class _SettingsAccountButton extends ConsumerWidget {
  const _SettingsAccountButton({required this.i18n});

  final SmPlayerI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountSessionProvider);
    final label = i18n.t(
      account.valueOrNull == null
          ? 'account.registerOrSignIn'
          : 'account.title',
    );
    return SettingsActionButton(
      onClick: () => showSmPlayerAccountDialog(context),
      child: Text(label),
    );
  }
}

class _SettingsAccount extends ConsumerStatefulWidget {
  const _SettingsAccount();

  @override
  ConsumerState<_SettingsAccount> createState() => _SettingsAccountState();
}

class _SettingsAccountState extends ConsumerState<_SettingsAccount> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _passwordLogin = false;
  bool _recoveringPassword = false;
  bool _passwordVisible = false;
  bool _settingPassword = false;
  Timer? _cooldown;
  int _remaining = 0;
  bool _busy = false;
  bool _sending = false;

  @override
  void dispose() {
    _cooldown?.cancel();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  String get _address => _email.text.trim().toLowerCase();

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        unawaited(
          showAppNotification(
            context: context,
            message:
                error is AccountServiceException
                    ? error.message ?? context.smPlayerI18n.t('account.error')
                    : context.smPlayerI18n.t('account.error'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _sending = false;
        });
      }
    }
  }

  Future<void> _sendCode() async {
    final address = _address;
    await _run(() async {
      setState(() => _sending = true);
      await ref.read(accountSessionProvider.notifier).sendCode(address);
      if (!mounted) return;
      setState(() {
        _remaining = 60;
        _code.clear();
      });
      _cooldown?.cancel();
      _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() => _remaining--);
        if (_remaining == 0) timer.cancel();
      });
      unawaited(
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t('account.codeSent'),
        ),
      );
    });
  }

  Future<void> _signIn() async {
    await _run(() async {
      final controller = ref.read(accountSessionProvider.notifier);
      if (_passwordLogin) {
        await controller.signInWithPassword(_address, _password.text);
      } else {
        await controller.signIn(
          _address,
          _code.text,
          passwordRecovery: _recoveringPassword,
        );
      }
      if (!mounted) return;
      _cooldown?.cancel();
      setState(() {
        _settingPassword = _recoveringPassword;
        _recoveringPassword = false;
        _remaining = 0;
        _code.clear();
        _passwordVisible = false;
        _password.clear();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final account = ref.watch(accountSessionProvider);
    ref.listen(accountSessionProvider, (_, next) {
      if (next.hasError && !next.isLoading) {
        unawaited(
          showAppNotification(
            context: context,
            message: i18n.t('account.restoreFailed'),
          ),
        );
      }
    });
    final title = i18n.t(
      _recoveringPassword
          ? 'account.forgotPassword'
          : account.valueOrNull == null
          ? 'account.registerOrSignIn'
          : 'account.title',
    );
    final fields = account.when<List<Widget>>(
      loading:
          () => [
            const Align(
              alignment: Alignment.centerLeft,
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ],
      error:
          (_, _) => [
            Align(
              alignment: Alignment.centerLeft,
              child: SettingsActionButton(
                disabled: _busy,
                onClick: () => ref.invalidate(accountSessionProvider),
                child: Text(i18n.t('account.resume')),
              ),
            ),
            Align(alignment: Alignment.centerLeft, child: _signOutButton(i18n)),
          ],
      data:
          (value) =>
              value == null
                  ? _signInFields(i18n)
                  : _signedInFields(i18n, value.email),
    );
    final route = ModalRoute.of(context);
    return PopupDialog(
      navLabel: title,
      navChildren: [Expanded(child: PopupDialogTitle(title))],
      onClose: () {
        if (route?.isCurrent == true) route!.navigator!.pop();
      },
      width: 420,
      fitContent: true,
      fullscreenOnNarrow: false,
      borderRadius: 16,
      horizontalInset: 16,
      verticalInset: 16,
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        itemCount: fields.length,
        itemBuilder: (_, index) => fields[index],
        separatorBuilder: (_, _) => const SizedBox(height: 12),
      ),
    );
  }

  Widget _signOutButton(SmPlayerI18n i18n) => SettingsActionButton(
    disabled: _busy,
    onClick:
        () =>
            unawaited(_run(ref.read(accountSessionProvider.notifier).signOut)),
    child: Text(i18n.t('account.signOut')),
  );

  List<Widget> _signedInFields(SmPlayerI18n i18n, String email) {
    if (!_settingPassword) {
      return [
        Text(email),
        SettingsButtonRow(
          children: [
            SettingsActionButton(
              disabled: _busy,
              onClick: () => setState(() => _settingPassword = true),
              child: Text(i18n.t('account.setPassword')),
            ),
            _signOutButton(i18n),
          ],
        ),
      ];
    }
    final canSave =
        !_busy &&
        _password.text.length >= 8 &&
        _password.text.length <= 20 &&
        _password.text == _confirmation.text;
    return [
      Text(email),
      _passwordField(
        i18n.t('account.newPassword'),
        _password,
        AutofillHints.newPassword,
      ),
      _passwordField(
        i18n.t('account.confirmPassword'),
        _confirmation,
        AutofillHints.newPassword,
      ),
      PopupDialogActionButton(
        primary: true,
        label: i18n.t('settings.saveChanges'),
        loading: _busy,
        onPressed:
            canSave
                ? () => unawaited(
                  _run(() async {
                    await ref
                        .read(accountSessionProvider.notifier)
                        .setPassword(_password.text);
                    if (!mounted) return;
                    _closePasswordForm();
                    unawaited(
                      showAppNotification(
                        context: context,
                        message: i18n.t('account.passwordSaved'),
                      ),
                    );
                  }),
                )
                : null,
      ),
      TextButton(
        onPressed: _busy ? null : _closePasswordForm,
        child: Text(i18n.t('common.cancel')),
      ),
    ];
  }

  void _closePasswordForm() => setState(() {
    _settingPassword = false;
    _passwordVisible = false;
    _password.clear();
    _confirmation.clear();
  });

  Widget _passwordField(
    String label,
    TextEditingController controller,
    String hint,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text(
        label,
        style: TextStyle(
          color: SettingsPageColors.of(context).textStrong,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      Semantics(
        label: label,
        child: SizedBox(
          height: 44,
          child: PopupDialogTextField(
            controller: controller,
            enabled: !_busy,
            outlined: true,
            obscureText: controller != _password || !_passwordVisible,
            suffixIcon:
                controller == _password
                    ? IconButton(
                      tooltip: context.smPlayerI18n.t(
                        _passwordVisible
                            ? 'account.hidePassword'
                            : 'account.showPassword',
                      ),
                      icon: Icon(
                        _passwordVisible
                            ? FluentIcons.eye_off_20_regular
                            : FluentIcons.eye_20_regular,
                        size: 18,
                        color: SettingsPageColors.of(context).textMuted,
                      ),
                      onPressed:
                          _busy
                              ? null
                              : () => setState(
                                () => _passwordVisible = !_passwordVisible,
                              ),
                    )
                    : null,
            autofillHints: [hint],
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
    ],
  );

  List<Widget> _signInFields(SmPlayerI18n i18n) {
    const codeLength = 4;
    final hasAddress = _address.contains('@');
    final canSend = !_busy && _remaining == 0 && hasAddress;
    final canSignIn =
        !_busy &&
        hasAddress &&
        (_passwordLogin
            ? _password.text.isNotEmpty
            : _code.text.length == codeLength);
    const controlHeight = 44.0;
    final colors = SettingsPageColors.of(context);
    final labelStyle = TextStyle(
      color: colors.textStrong,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    final sendCodeButton = PopupDialogActionButton(
      height: controlHeight,
      loading: _sending,
      onPressed: canSend ? () => unawaited(_sendCode()) : null,
      label:
          _remaining > 0
              ? i18n.t('account.resendCountdown', {'seconds': _remaining})
              : i18n.t('account.sendCode'),
    );
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(i18n.t('account.email'), style: labelStyle),
          Semantics(
            label: i18n.t('account.email'),
            child: SizedBox(
              height: controlHeight,
              child: PopupDialogTextField(
                outlined: true,
                placeholder: 'name@example.com',
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                onChanged: (_) => setState(_code.clear),
              ),
            ),
          ),
        ],
      ),
      if (_passwordLogin)
        _passwordField(
          i18n.t('account.password'),
          _password,
          AutofillHints.password,
        )
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(i18n.t('account.code'), style: labelStyle),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  flex: 3,
                  child: Semantics(
                    label: i18n.t('account.code'),
                    child: SizedBox(
                      height: controlHeight,
                      child: PopupDialogTextField(
                        outlined: true,
                        placeholder: i18n.t('account.codePlaceholder'),
                        controller: _code,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(codeLength),
                        ],
                        onChanged: (_) => setState(() {}),
                        onSubmitted:
                            canSignIn ? (_) => unawaited(_signIn()) : null,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child:
                      _remaining > 0
                          ? Semantics(
                            button: true,
                            enabled: false,
                            excludeSemantics: true,
                            label: i18n.t('account.sendAgainIn', {
                              'seconds': _remaining,
                            }),
                            child: sendCodeButton,
                          )
                          : sendCodeButton,
                ),
              ],
            ),
          ],
        ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton(
            onPressed:
                _busy
                    ? null
                    : () => setState(() {
                      _recoveringPassword = false;
                      _passwordLogin = !_passwordLogin;
                      _passwordVisible = false;
                      _password.clear();
                    }),
            child: Text(
              i18n.t(
                _passwordLogin ? 'account.codeLogin' : 'account.passwordLogin',
              ),
            ),
          ),
          if (_passwordLogin)
            TextButton(
              onPressed:
                  _busy
                      ? null
                      : () => setState(() {
                        _recoveringPassword = true;
                        _passwordLogin = false;
                        _passwordVisible = false;
                        _password.clear();
                        _code.clear();
                      }),
              child: Text(i18n.t('account.forgotPassword')),
            ),
        ],
      ),
      PopupDialogActionButton(
        height: controlHeight,
        primary: true,
        loading: _busy && !_sending,
        onPressed: canSignIn ? () => unawaited(_signIn()) : null,
        label: i18n.t(
          _recoveringPassword ? 'account.verifyEmail' : 'account.signIn',
        ),
      ),
      if (!_passwordLogin && !_recoveringPassword)
        Text(
          i18n.t('account.autoRegisterHint'),
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.textMuted, fontSize: 12),
        ),
    ];
  }
}
