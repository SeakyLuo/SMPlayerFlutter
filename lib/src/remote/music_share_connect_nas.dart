part of 'music_share_connect.dart';

extension _NasConnectionForm on _MusicShareConnectState {
  Widget _connectionTypeSelector() {
    final i18n = context.smPlayerI18n;
    return TwoWaySwitch<bool>(
      mode: _showNas,
      labels: {false: i18n.t('share.device'), true: 'NAS'},
      onChanged: _connecting ? null : _changeConnectionType,
    );
  }

  void _editNas(MusicPeer peer) {
    _loadNasForm(peer);
    unawaited(
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      ),
    );
  }

  void _removeNas(MusicPeer peer) {
    unawaited(
      runMusicShareAction(context, () async {
        await ref.read(musicShareProvider).forget(peer);
        if (!mounted) return;
        if (_editingNas == peer) _loadNasForm(null);
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t('share.disconnectedComputer'),
        );
      }),
    );
  }

  Future<void> _connectNas(
    String address,
    String name,
    NasMusicCredentials credentials,
  ) async {
    _setNasConnecting(true);
    try {
      await runMusicShareAction(context, () async {
        await ref
            .read(musicShareProvider)
            .connectNas(
              address: address,
              displayName: name,
              credentials: credentials,
              isConnecting: () => mounted,
              editing: _editingNas,
            );
        if (mounted) widget.onConnected();
      }, failureMessageKey: 'share.nasConnectionFailed');
    } finally {
      if (mounted) _setNasConnecting(false);
    }
  }
}

class _NasConnectionFields extends StatefulWidget {
  const _NasConnectionFields({
    super.key,
    required this.editing,
    required this.busy,
    required this.onCancel,
    required this.onConnect,
  });

  final MusicPeer? editing;
  final bool busy;
  final VoidCallback onCancel;
  final Future<void> Function(String, String, NasMusicCredentials) onConnect;

  @override
  State<_NasConnectionFields> createState() => _NasConnectionFieldsState();
}

class _NasConnectionFieldsState extends State<_NasConnectionFields> {
  late final _address = TextEditingController(text: widget.editing?.address);
  late final _name = TextEditingController(text: widget.editing?.name);
  late final _username = TextEditingController(
    text: widget.editing?.nas!.username,
  );
  late final _password = TextEditingController(
    text: widget.editing?.nas!.password,
  );
  late var _protocol = widget.editing?.nas!.protocol ?? NasMusicProtocol.webDav;

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    unawaited(
      widget.onConnect(
        _address.text,
        _name.text,
        NasMusicCredentials(_protocol, _username.text.trim(), _password.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final colors = PopupDialogColors.resolve(context);
    final editing = widget.editing != null;
    final canChangeEndpoint = !widget.busy && !editing;

    Widget field(
      String label,
      TextEditingController controller, {
      bool enabled = true,
      bool password = false,
      bool autofocus = false,
      String? placeholder,
      TextInputType? keyboardType,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: colors.textMuted, fontSize: 13)),
        const SizedBox(height: 4),
        SizedBox(
          height: 42,
          child: PopupDialogTextField(
            controller: controller,
            enabled: enabled,
            obscureText: password,
            autofocus: autofocus,
            placeholder: placeholder,
            keyboardType: keyboardType,
            onSubmitted: widget.busy ? null : (_) => _submit(),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        RadioGroup<NasMusicProtocol>(
          groupValue: _protocol,
          onChanged: (value) => setState(() => _protocol = value!),
          child: Wrap(
            spacing: 16,
            children: [
              for (final protocol in NasMusicProtocol.values)
                MergeSemantics(
                  child: InkWell(
                    onTap:
                        canChangeEndpoint
                            ? () => setState(() => _protocol = protocol)
                            : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Radio<NasMusicProtocol>(
                          value: protocol,
                          enabled: canChangeEndpoint,
                          visualDensity: VisualDensity.compact,
                        ),
                        Text(
                          protocol.label,
                          style: TextStyle(
                            color:
                                canChangeEndpoint
                                    ? colors.textStrong
                                    : colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        field(
          i18n.t('share.nasAddress'),
          _address,
          enabled: canChangeEndpoint,
          autofocus: !editing && !Platform.isIOS && !Platform.isAndroid,
          placeholder:
              _protocol == NasMusicProtocol.webDav
                  ? 'https://nas.example.com/music/'
                  : 'https://music.example.com/',
          keyboardType: TextInputType.url,
        ),
        field(
          i18n.t('share.nasUsername'),
          _username,
          enabled: canChangeEndpoint,
        ),
        field(
          i18n.t('account.password'),
          _password,
          enabled: !widget.busy,
          password: true,
          autofocus: editing && !Platform.isIOS && !Platform.isAndroid,
        ),
        field(i18n.t('share.nasName'), _name, enabled: !widget.busy),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 8,
            children: [
              if (editing)
                MusicShareConnectButton(
                  label: i18n.t('common.cancel'),
                  enabled: !widget.busy,
                  onPressed: widget.onCancel,
                ),
              MusicShareConnectButton(
                label: i18n.t(editing ? 'common.save' : 'share.connect'),
                loading: widget.busy,
                enabled: !widget.busy,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
