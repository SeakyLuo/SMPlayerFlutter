part of 'music_dialog.dart';

extension _MusicDialogStatePropertyActions on _MusicDialogState {
  void _applyProperties(SongPropertiesSnapshot properties) {
    _updatingControllers = true;
    _properties = properties;
    _originalProperties = properties;
    _titleController.text = properties.title;
    _subtitleController.text = properties.subtitle;
    _albumController.text = properties.album;
    _albumArtistController.text = properties.albumArtist;
    _playCountController.text = properties.playCount.toString();
    _publisherController.text = properties.publisher;
    _trackNumberController.text =
        properties.trackNumber == 0 ? '' : properties.trackNumber.toString();
    _yearController.text =
        properties.year == 0 ? '' : properties.year.toString();
    _bitrateController.text =
        properties.bitrate == 0 ? '' : properties.bitrate.toString();
    _composersController.text = _formatTagList(properties.composers);
    _dateCreatedController.text = _formatDateTime(properties.dateCreated);
    _dateModifiedController.text = _formatDateTime(properties.dateModified);
    _durationController.text = formatDuration(properties.duration.toDouble());
    _fileSizeController.text = _formatBytes(properties.fileSize);
    _fileTypeController.text = properties.fileType;
    _genreController.text = _formatTagList(properties.genre);
    _pathController.text = properties.path;
    for (final controller in _artistControllers) {
      controller.dispose();
    }
    _artistControllers
      ..clear()
      ..addAll(
        (properties.artists.isEmpty ? [''] : properties.artists)
            .take(_MusicDialogState.maxArtistCells)
            .map((artist) {
              final controller = TextEditingController(text: artist);
              controller.addListener(_handleEditorChanged);
              return controller;
            }),
      );
    _updatingControllers = false;
  }

  Future<void> _saveProperties() async {
    if (!_canEditSong) {
      _showMessage(context.smPlayerI18n.t('share.readOnlyPermission'));
      return;
    }
    final sessionKey = _dialogSessionKey;
    final sessionState = ref.read(
      musicDialogPropertiesStateProvider(sessionKey),
    );
    if (sessionState.operation != null ||
        sessionState.loading ||
        _properties == null ||
        _originalProperties == null) {
      return;
    }
    final i18n = context.smPlayerI18n;

    final artists =
        _normalizeArtists(
          _artistControllers.map((controller) => controller.text).toList(),
        ).take(_MusicDialogState.maxArtistCells).toList();
    final nextProperties = _properties!.copyWith(
      title: _titleController.text.trim(),
      subtitle: _subtitleController.text.trim(),
      artist: artists.join(', '),
      artists: artists,
      album: _albumController.text.trim(),
      albumArtist: _albumArtistController.text.trim(),
      publisher: _publisherController.text.trim(),
      trackNumber: _parseElectronNumericField(_trackNumberController.text),
      year: _parseElectronNumericField(_yearController.text),
      playCount: int.tryParse(_playCountController.text) ?? 0,
    );
    final metadataChanged = _isPropertiesModified(
      nextProperties,
      _originalProperties!,
    );
    final renameFile =
        _renameFileWithTitle &&
        !isRemoteMusicPath(nextProperties.path) &&
        nextProperties.title != p.basenameWithoutExtension(nextProperties.path);
    if (!metadataChanged && !renameFile) {
      _applyProperties(nextProperties);
      ref
          .read(musicDialogPropertiesStateProvider(sessionKey).notifier)
          .refresh(dirty: false);
      _showMessage(i18n.t('song.propertiesUpdated'));
      return;
    }
    final notifier = ref.read(
      musicDialogPropertiesStateProvider(sessionKey).notifier,
    );
    notifier.begin(MusicDialogOperation.saveProperties);
    final container = ProviderScope.containerOf(context, listen: false);
    final songId = widget.song.id;
    final source = widget.song.source.deviceId;
    final SongFileRelocation? relocation;
    try {
      relocation = await ref
          .read(libraryRepositoryProvider)
          .updateSongProperties(
            songId,
            metadataChanged
                ? SongPropertiesUpdate(
                  title: nextProperties.title,
                  subtitle: nextProperties.subtitle,
                  artist: nextProperties.artist,
                  artists: nextProperties.artists,
                  album: nextProperties.album,
                  albumArtist: nextProperties.albumArtist,
                  publisher: nextProperties.publisher,
                  trackNumber: nextProperties.trackNumber,
                  year: nextProperties.year,
                  playCount: nextProperties.playCount,
                )
                : null,
            fileName: renameFile ? nextProperties.title : null,
          );
    } catch (error, stack) {
      SystemLog.error('Could not save song properties', error, stack);
      if (mounted && _dialogSessionKey == sessionKey) {
        ref
            .read(musicDialogPropertiesStateProvider(sessionKey).notifier)
            .finish(dirty: _propertiesDirty);
        _showMessage(
          i18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'song.updateFailed',
          ),
        );
      }
      return;
    }

    final savedProperties = nextProperties.copyWith(
      path: relocation?.paths.first.$2,
    );
    if (mounted && _dialogSessionKey == sessionKey) {
      _applyProperties(savedProperties);
      ref
          .read(musicDialogPropertiesStateProvider(sessionKey).notifier)
          .finish(dirty: false, refresh: true);
      _showMessage(i18n.t('song.propertiesUpdated'));
    }
    try {
      if (relocation != null) {
        final (oldPath, newPath) = relocation.paths.first;
        updateLibraryAfterLocalMove(
          container,
          LocalItemsMoveResult(
            songs: [
              LocalSongMove(
                id: relocation.songId,
                oldPath: oldPath,
                newPath: newPath,
              ),
            ],
            folders: const [],
          ),
          undo: false,
        );
      }
    } catch (error, stack) {
      SystemLog.error('Could not refresh renamed song path', error, stack);
    }
    try {
      if (mounted && _dialogSessionKey == sessionKey) {
        _syncSongMutation(_songWithProperties(savedProperties), i18n);
      }
      invalidateSongMetadataQueries(container, source);
      if (mounted && _dialogSessionKey == sessionKey) _notifySaved();
    } catch (error, stack) {
      SystemLog.error(
        'Could not refresh after saving song properties',
        error,
        stack,
      );
    }
  }

  void _clearPlayCount() {
    final state = ref.read(
      musicDialogPropertiesStateProvider(_dialogSessionKey),
    );
    if (state.operation != null || state.loading || _properties == null) {
      return;
    }

    _setPlayCountText('0');
  }
}
