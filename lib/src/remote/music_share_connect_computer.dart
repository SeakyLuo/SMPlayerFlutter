part of 'music_share_connect.dart';

extension _ComputerConnectionForm on _MusicShareConnectState {
  List<Widget> _computerConnectionFields(bool mobile) {
    final i18n = context.smPlayerI18n;
    final colors = PopupDialogColors.resolve(context);
    return [
      SizedBox(
        height: 42,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: PopupDialogTextField(
                controller: _address,
                enabled: !_connecting,
                prefixIcon:
                    mobile
                        ? IconButton(
                          tooltip: i18n.t(
                            _connectingFromScan
                                ? 'share.connecting'
                                : 'share.scanToConnect',
                          ),
                          onPressed: _connecting ? null : _scan,
                          icon:
                              _connectingFromScan
                                  ? const SizedBox.square(
                                    dimension: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : const Icon(
                                    FluentIcons.scan_camera_24_regular,
                                  ),
                        )
                        : null,
                placeholder: mobile ? null : i18n.t('share.addressPlaceholder'),
                onSubmitted: _connecting ? null : _connect,
              ),
            ),
            const SizedBox(width: 10),
            MusicShareConnectButton(
              label: i18n.t('share.connect'),
              loading:
                  _connecting &&
                  _connectingPeerId == null &&
                  !_connectingFromScan,
              enabled: !_connecting,
              onPressed: () => _connect(_address.text),
            ),
          ],
        ),
      ),
      if (mobile) ...[
        const SizedBox(height: 8),
        Text(
          i18n.t('share.addressPlaceholder'),
          style: TextStyle(color: colors.textMuted, fontSize: 13, height: 1.5),
        ),
      ],
    ];
  }
}
