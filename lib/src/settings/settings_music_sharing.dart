part of 'settings_page.dart';

class _SettingsMusicSharing extends ConsumerStatefulWidget {
  const _SettingsMusicSharing();

  @override
  ConsumerState<_SettingsMusicSharing> createState() =>
      _SettingsMusicSharingState();
}

class _SettingsMusicSharingState extends ConsumerState<_SettingsMusicSharing> {
  var _editingPort = false;
  final _connectionInfoButtonKey = GlobalKey();

  Rect? _connectionInfoCloseTarget() {
    if (!mounted) return null;
    final buttonContext = _connectionInfoButtonKey.currentContext;
    if (buttonContext == null) return null;
    final box = buttonContext.findRenderObject()! as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final viewport = Offset.zero & MediaQuery.sizeOf(context);
    return viewport.overlaps(rect) ? rect : null;
  }

  @override
  Widget build(BuildContext context) {
    final share = ref.watch(musicShareProvider);
    final i18n = context.smPlayerI18n;
    final running =
        share.initialized &&
        (share.server.running ||
            share.updatingBackgroundSharing && share.sharing);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToggleSettingRow(
          label: i18n.t('share.shareLibrary'),
          loading: share.sharingTarget != null,
          hint: i18n.t('share.sharingHint'),
          checked: running,
          enabled:
              share.initialized &&
              !share.busy &&
              !_editingPort &&
              share.sharingTarget == null,
          onChange:
              (enabled) => runMusicShareAction(context, () async {
                await share.setSharing(enabled);
                if (enabled && context.mounted) {
                  await WidgetsBinding.instance.endOfFrame;
                  if (context.mounted) {
                    await showMusicShareConnectionInfo(
                      context,
                      closeTarget: _connectionInfoCloseTarget,
                    );
                  }
                }
              }),
        ),
        if (supportsMusicShareRelayHost)
          Consumer(
            builder: (context, ref, _) {
              final signedIn = ref.watch(
                accountSessionProvider.select(
                  (account) => account.valueOrNull != null,
                ),
              );
              if (!signedIn) return const SizedBox.shrink();
              final colors = SettingsPageColors.of(context);
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 38),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                i18n.t('share.remoteAccess'),
                                style: TextStyle(
                                  color: colors.textStrong,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: i18n.t('share.remoteAccessHint'),
                              child: Icon(
                                FluentIcons.info_24_regular,
                                size: 16,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        i18n.t('share.remoteTrafficFree'),
                        style: TextStyle(color: colors.textMuted, fontSize: 15),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 16),
        if (share.initialized)
          _PortSettingRow(
            label: i18n.t('share.port'),
            value: share.port,
            enabled: !share.busy,
            editTooltip: i18n.t('common.edit'),
            confirmTooltip: i18n.t('settings.saveChanges'),
            cancelTooltip: i18n.t('common.cancel'),
            onEditingChanged:
                (editing) => setState(() => _editingPort = editing),
            onInvalid:
                () => showAppNotification(
                  context: context,
                  message: i18n.t('settings.aiAgentPortInvalid'),
                ),
            onConfirm: (port) async {
              try {
                await share.setPort(port);
                return true;
              } catch (_) {
                if (context.mounted) {
                  showAppNotification(
                    context: context,
                    message: i18n.t('share.portUpdateFailed'),
                  );
                }
                return false;
              }
            },
          ),
        const SizedBox(height: 16),
        SettingsButtonRow(
          children: [
            SettingsActionButton(
              icon: FluentIcons.plug_connected_24_regular,
              onClick: () => showMusicShareDialog(context),
              child: Text(i18n.t('share.connectComputer')),
            ),
            SettingsActionButton(
              icon: FluentIcons.desktop_24_regular,
              disabled: !share.initialized,
              onClick: () => showMusicShareAuthorizedDevices(context),
              child: Text(i18n.t('share.authorizedDevices')),
            ),
            if (running)
              SettingsActionButton(
                key: _connectionInfoButtonKey,
                icon: FluentIcons.qr_code_24_regular,
                onClick:
                    () => showMusicShareConnectionInfo(
                      context,
                      closeTarget: _connectionInfoCloseTarget,
                    ),
                child: Text(i18n.t('share.connectionInfo')),
              ),
          ],
        ),
      ],
    );
  }
}

class _RemoteAudioCacheRow extends ConsumerStatefulWidget {
  const _RemoteAudioCacheRow();

  @override
  ConsumerState<_RemoteAudioCacheRow> createState() =>
      _RemoteAudioCacheRowState();
}

class _RemoteAudioCacheRowState extends ConsumerState<_RemoteAudioCacheRow> {
  bool _clearing = false;

  Future<void> _clear() async {
    setState(() => _clearing = true);
    try {
      await ref.read(musicShareProvider).audioCache.clear();
    } on FileSystemException {
      if (mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t('share.fileOperationFailed'),
        );
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cache = ref.watch(
      musicShareProvider.select((share) => share.audioCache),
    );
    final i18n = context.smPlayerI18n;
    final colors = SettingsPageColors.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: cache.bytes,
      builder:
          (context, size, _) => Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i18n.t('share.audioCache'),
                      style: TextStyle(
                        color: colors.textStrong,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatSettingsBytes(size),
                      style: TextStyle(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SettingsActionButton(
                disabled: size == 0 || _clearing,
                loading: _clearing,
                onClick: _clear,
                child: Text(i18n.t('share.clearCache')),
              ),
            ],
          ),
    );
  }
}

class _RemoteAudioCacheLimit extends ConsumerStatefulWidget {
  const _RemoteAudioCacheLimit();

  @override
  ConsumerState<_RemoteAudioCacheLimit> createState() =>
      _RemoteAudioCacheLimitState();
}

class _RemoteAudioCacheLimitState
    extends ConsumerState<_RemoteAudioCacheLimit> {
  bool _saving = false;

  Future<void> _save(int value) async {
    setState(() => _saving = true);
    try {
      await ref.read(musicShareProvider).audioCache.setLimitMB(value);
    } catch (error, stack) {
      SystemLog.error('Unable to update playback cache limit', error, stack);
      if (mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is FileSystemException
                ? 'share.fileOperationFailed'
                : 'share.cacheLimitFailed',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cache = ref.watch(
      musicShareProvider.select((share) => share.audioCache),
    );
    return ValueListenableBuilder<int>(
      valueListenable: cache.limitMB,
      builder:
          (context, value, _) => IgnorePointer(
            ignoring: _saving,
            child: SelectSettingRow<int>(
              label: context.smPlayerI18n.t('share.cacheLimit'),
              value: value,
              options: [
                for (final mb in [
                  128,
                  256,
                  512,
                  1024,
                  2048,
                  4096,
                  8192,
                  16384,
                  32768,
                  65536,
                ])
                  SelectSettingOption(
                    value: mb,
                    label: mb < 1024 ? '$mb MB' : '${mb ~/ 1024} GB',
                  ),
                SelectSettingOption(
                  value: MusicShareAudioCache.unlimitedMB,
                  label: context.smPlayerI18n.t('share.cacheUnlimited'),
                ),
              ],
              onChange: _save,
            ),
          ),
    );
  }
}
