part of 'music_dialog.dart';

extension _MusicDialogStateTabBuilders on _MusicDialogState {
  Widget _buildPropertiesControl({
    required bool canPause,
    required bool canPlay,
  }) {
    return Consumer(
      builder: (context, ref, child) {
        final view = ref.watch(
          musicDialogPropertiesStateProvider(_dialogSessionKey).select(
            (state) => (
              loading: state.loading,
              saving: state.operation == MusicDialogOperation.saveProperties,
              revision: state.revision,
            ),
          ),
        );
        if (_failedModes.contains(SongDialogMode.properties)) {
          return _loadRetry(SongDialogMode.properties);
        }
        return MusicInfoControl(
          readOnly: !_canEditSong,
          sessionKey: _dialogSessionKey,
          loading: view.loading,
          saving: view.saving,
          properties: _properties,
          artistControllers: _artistControllers,
          titleController: _titleController,
          renameFileWithTitle: _renameFileWithTitle,
          onRenameFileWithTitleChanged: (value) {
            _renameFileWithTitle = value;
            ref
                .read(
                  musicDialogPropertiesStateProvider(
                    _dialogSessionKey,
                  ).notifier,
                )
                .refresh(dirty: _propertiesDirty);
          },
          subtitleController: _subtitleController,
          albumController: _albumController,
          albumArtistController: _albumArtistController,
          playCountController: _playCountController,
          publisherController: _publisherController,
          trackNumberController: _trackNumberController,
          yearController: _yearController,
          bitrateController: _bitrateController,
          composersController: _composersController,
          dateCreatedController: _dateCreatedController,
          dateModifiedController: _dateModifiedController,
          durationController: _durationController,
          fileSizeController: _fileSizeController,
          fileTypeController: _fileTypeController,
          genreController: _genreController,
          pathController: _pathController,
          canPause: canPause,
          onPlay: canPlay ? _play : null,
          onSave: _saveProperties,
          onReset: _resetProperties,
          onClearPlayCount: _clearPlayCount,
          onAddArtistCell: _addArtistCell,
          onRemoveArtistCell: _removeArtistCell,
          hidePath: isRemoteMusicPath(widget.song.path),
          onReveal:
              isRemoteMusicPath(widget.song.path) ? null : widget.onReveal,
        );
      },
    );
  }

  Widget _buildLyricsControl() {
    return Consumer(
      builder: (context, ref, child) {
        final view = ref.watch(
          musicDialogLyricsStateProvider(_dialogSessionKey).select(
            (state) => (
              loading: state.loading,
              operation: state.operation,
              revision: state.revision,
            ),
          ),
        );
        if (_failedModes.contains(SongDialogMode.lyrics)) {
          return _loadRetry(SongDialogMode.lyrics);
        }
        return MusicLyricsControl(
          readOnly: !_canEditSong,
          sessionKey: _dialogSessionKey,
          loading: view.loading,
          operation: view.operation,
          lyrics: _lyrics,
          lyricsController: _lyricsController,
          lyricsScrollController: _lyricsScrollController,
          onSearch: _searchLyrics,
          onImport: _importLyrics,
          onSave: _saveLyrics,
          onReset: _resetLyrics,
          onToggleTimestamps: _toggleLyricsTimestamps,
        );
      },
    );
  }

  Widget _buildAlbumArtControl() {
    return Consumer(
      builder: (context, ref, child) {
        final view = ref.watch(
          musicDialogArtworkStateProvider(_dialogSessionKey).select(
            (state) => (
              loading: state.loading,
              operation: state.operation,
              dirty: state.dirty,
              revision: state.revision,
            ),
          ),
        );
        if (_failedModes.contains(SongDialogMode.albumArt)) {
          return _loadRetry(SongDialogMode.albumArt);
        }
        return MusicAlbumArtControl(
          readOnly: !_canEditSong,
          song: widget.song,
          loading: view.loading,
          operation: view.operation,
          artworkUrl: _displayArtworkUrl,
          artworkDirty: view.dirty,
          recommendation: _artworkMissing ? _artworkRecommendation : null,
          onApplyRecommendation: _applyAlbumArtRecommendation,
          onChangeArtwork: _changeArtwork,
          onChooseArtworkFromLibrary: () {
            _updateDialogStructure(() {
              _libraryArtworkPickerOpen = true;
            });
          },
          onSaveArtwork: _saveArtwork,
          onResetArtwork: _resetArtwork,
          onRequestDelete: _deleteArtwork,
        );
      },
    );
  }

  Widget _loadRetry(SongDialogMode mode) => Center(
    child: PopupDialogActionButton(
      label: context.smPlayerI18n.t('share.retryDirectory'),
      onPressed:
          () => unawaited(
            _loadMode(
              mode,
              ref.read(libraryRepositoryProvider),
              widget.song.id,
              _loadGeneration,
            ),
          ),
    ),
  );
}
