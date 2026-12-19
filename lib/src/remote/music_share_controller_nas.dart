part of 'music_share_controller.dart';

extension MusicShareNas on MusicShareController {
  Future<void> connectNas({
    required String address,
    required String displayName,
    required NasMusicCredentials credentials,
    required bool Function() isConnecting,
    MusicPeer? editing,
  }) async {
    await ready;
    final uri = Uri.tryParse(address.trim());
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const MusicShareException('share.nasInvalidAddress');
    }
    final endpoint =
        uri.path.endsWith('/')
            ? uri
            : uri.replace(pathSegments: [...uri.pathSegments, '']);
    if ((credentials.protocol == NasMusicProtocol.openSubsonic ||
            credentials.password.isNotEmpty) &&
        credentials.username.isEmpty) {
      throw const MusicShareException('share.nasUsernameRequired');
    }
    final id =
        'nas-${shareDigest('${credentials.protocol.name}|$endpoint|${credentials.username}').substring(0, 32)}';
    final previous = peers.where((peer) => peer.id == id).firstOrNull;
    // A different endpoint/account gets its own identity and never reuses queue paths.
    if (editing != null && editing != previous) {
      throw const MusicShareException('share.nasConnectAsNew');
    }
    final peer = MusicPeer(
      id: id,
      name: displayName.trim().isEmpty ? uri.host : displayName.trim(),
      address: endpoint.toString(),
      fingerprint: '',
      token: '',
      nas: credentials,
    );
    final catalog = await _fetchNasCatalog(peer);
    if (!isConnecting()) return;
    if (_disposed || previous != null && !peers.contains(previous)) {
      throw const MusicShareException('share.deviceForgotten');
    }
    final index = previous == null ? peers.length : peers.indexOf(previous);
    final previousConnection = lastConnectedPeerId;
    if (previous != null) {
      _releaseNasPeer(previous);
      peers[index] = peer;
    } else {
      peers.add(peer);
    }
    try {
      final library = _importNasLibrary(peer, catalog);
      _nasLibraries[peer] = library;
      await library;
      peer.status = MusicPeerStatus.online;
      await selectSource(peer.id);
      onCatalogChanged(peer.id);
      _scheduleConnectionCheck();
    } catch (_) {
      _releaseNasPeer(peer);
      lastConnectedPeerId = previousConnection;
      peers.remove(peer);
      if (previous != null) peers.insert(index, previous);
      rethrow;
    } finally {
      _notify();
    }
  }

  Future<NasMusicCatalog> _fetchNasCatalog(MusicPeer peer) async {
    final client = NasMusicClient(peer);
    try {
      await client.ping();
      return await client.catalog();
    } on MusicShareException {
      rethrow;
    } on Exception {
      throw const MusicShareException('share.nasConnectionFailed');
    } finally {
      client.close();
    }
  }

  Future<_NasLibrary> _loadNasLibrary(MusicPeer peer) =>
      _nasLibraries.putIfAbsent(peer, () async {
        try {
          return await _importNasLibrary(peer, await _fetchNasCatalog(peer));
        } catch (_) {
          _nasLibraries.remove(peer);
          rethrow;
        }
      });

  Future<_NasLibrary> _importNasLibrary(
    MusicPeer peer,
    NasMusicCatalog catalog,
  ) async {
    bool active() => !_disposed && peers.contains(peer);
    await importMusicShareCatalog(
      databasePath,
      peer.id,
      catalog.tracks.values.map((track) => track.toCatalogRow()).toList(),
      isCurrent: active,
    );
    if (!active()) throw const MusicShareException('share.deviceForgotten');
    final localIds = await repository.readNasCatalogReferences(peer.id);
    if (!active()) throw const MusicShareException('share.deviceForgotten');
    peer.catalogLoaded = true;
    return _NasLibrary(catalog, {
      for (final entry in catalog.tracks.entries)
        localIds[entry.key]!: entry.value,
    });
  }

  void _releaseNasPeer(MusicPeer peer) {
    _songRequests[peer.id]?.invalidate();
    _nasLibraries.remove(peer);
    for (final entry
        in _nasStreams.entries.where((entry) => entry.value == peer).toList()) {
      _nasStreams.remove(entry.key);
      entry.key.close();
    }
  }

  Future<void> _syncNas(
    MusicPeer peer, {
    required bool heartbeat,
    required bool remember,
  }) async {
    final previous = peer.status;
    final client = NasMusicClient(peer);
    try {
      if (heartbeat) {
        await client.ping();
      } else {
        if (peer.catalogLoaded) {
          peer.catalogLoaded = false;
          _nasLibraries.remove(peer);
        }
        await _loadNasLibrary(peer);
      }
      if (_disposed || !peers.contains(peer)) return;
      peer.status = MusicPeerStatus.online;
      if (remember) {
        lastConnectedPeerId = peer.id;
        await save();
      }
      if (!heartbeat || previous != peer.status) onCatalogChanged(peer.id);
    } catch (error) {
      if (_disposed || !peers.contains(peer)) return;
      peer.status =
          error is MusicShareException &&
                  error.messageKey == 'share.authorizationRequired'
              ? MusicPeerStatus.unauthorized
              : MusicPeerStatus.offline;
      throw error is MusicShareException
          ? error
          : const MusicShareException('share.nasConnectionFailed');
    } finally {
      client.close();
      _requestRecoveryPeers.remove(peer.id);
      if (previous != peer.status) _notify();
    }
  }

  Future<HttpClientResponse> _openNasCover(MusicPeer peer, String path) async {
    final library = await _loadNasLibrary(peer);
    final id = int.parse(Uri.parse(path).pathSegments.single);
    final cover = library.catalog.tracks[id]?.cover;
    if (cover == null) {
      throw const MusicShareException('share.nasConnectionFailed');
    }
    final client = NasMusicClient(peer);
    // Close the client after the artwork response has finished streaming.
    try {
      final response = await client.cover(cover);
      client.finishResponse();
      return response;
    } catch (_) {
      client.close();
      throw const MusicShareException('share.nasConnectionFailed');
    }
  }

  Future<Map<String, dynamic>> nasDownloadManifest(
    MusicPeer peer, {
    String? folder,
    List<int>? songs,
  }) async {
    final library = await _loadNasLibrary(peer);
    final selected = songs?.toSet();
    final prefix = folder == null || folder.isEmpty ? '' : '$folder/';
    final files = <Map<String, dynamic>>[];
    final directories = <String>{};
    for (final entry in library.catalog.tracks.entries) {
      final track = entry.value;
      if (selected != null && !selected.contains(entry.key)) continue;
      if (folder != null &&
          track.folder != folder &&
          !track.folder.startsWith(prefix)) {
        continue;
      }
      final relativeFolder =
          folder == null || track.folder == folder
              ? ''
              : track.folder.substring(prefix.length);
      final names = [
        if (relativeFolder.isNotEmpty)
          ...relativeFolder.split('/').map(Uri.decodeComponent),
        track.fileName,
      ];
      if (names.any(
        (name) =>
            name.isEmpty ||
            name.contains('/') ||
            name.contains('\\') ||
            name == '.' ||
            name == '..',
      )) {
        throw const MusicShareException('share.fileOutsideLibrary');
      }
      if (names.length > 1) {
        directories.add(names.take(names.length - 1).join('/'));
      }
      files.add({'song': entry.key, 'path': names.join('/')});
    }
    return {
      'name':
          folder == null || folder.isEmpty
              ? peer.name
              : Uri.decodeComponent(folder.split('/').last),
      'folders': directories.toList(),
      'files': files,
    };
  }

  Future<Map<String, dynamic>> _nasDirectoryIndex(String device) async {
    await ready;
    final peer = peerFor(remoteMusicPath(device, 0));
    final library = await _loadNasLibrary(peer);
    final folders = library.catalog.folders.toList()..sort();
    return {
      'rootName': peer.name,
      'folders': folders,
      'folderInfo': {
        for (final (index, path) in folders.indexed)
          path: {'id': index + 1, 'criterion': 0},
      },
    };
  }

  Future<LibraryDataQuery> _nasScopedQuery(
    String device,
    LibraryDataQuery query,
  ) async {
    await ready;
    final library = await _loadNasLibrary(peerFor(remoteMusicPath(device, 0)));
    return library.scope(device, query);
  }

  Future<LibraryContentData> _queryNasLibrary(
    String device,
    LibraryDataQuery query,
  ) async {
    await ready;
    final library = await _loadNasLibrary(peerFor(remoteMusicPath(device, 0)));
    final directoryQuery =
        query.kind == LibraryQueryKind.folders ||
        query.kind == LibraryQueryKind.directoryIndex ||
        query.directWindows.isNotEmpty;
    final data = await repository.readCachedRemoteCatalog(
      query.directWindows.isEmpty
          ? library.scope(device, query)
          : query.withPage(source: device),
      remoteDirectories: directoryQuery ? library.directories(device) : null,
    );
    return data.withPage(
      songFolderPaths: {
        for (final song in data.songs)
          song.id: library.path(device, library.byLocalId[song.id]!.folder),
      },
    );
  }
}

class _NasLibrary {
  _NasLibrary(this.catalog, this.byLocalId);

  final NasMusicCatalog catalog;
  final Map<int, NasMusicTrack> byLocalId;

  String path(String device, String folder) =>
      '$remoteMusicScheme://$device${folder.isEmpty ? '' : '/$folder'}';

  LibraryDataQuery scope(String device, LibraryDataQuery query) {
    final direct = {
      ...query.directFolders,
      if (query.folder case final folder?) folder,
    };
    final recursive = query.recursiveFolders;
    if (direct.isEmpty && recursive.isEmpty) {
      return query.withPage(source: device);
    }
    final selected = query.songIds.toSet();
    final ids = [
      for (final entry in byLocalId.entries)
        if ((selected.isEmpty || selected.contains(entry.key)) &&
            (direct.contains(path(device, entry.value.folder)) ||
                recursive.any((root) {
                  final folder = path(device, entry.value.folder);
                  return folder == root || folder.startsWith('$root/');
                })))
          entry.key,
    ];
    return LibraryDataQuery(
      query.kind,
      source: device,
      album: query.album,
      artists: query.artists,
      albumNames: query.albumNames,
      unknownAlbumArtistGroups: query.unknownAlbumArtistGroups,
      songIds: ids,
      useSongIds: true,
      anchorSongId: query.anchorSongId,
      offset: query.offset,
      limit: query.limit,
      text: query.text,
      order: query.order,
      descending: query.descending,
      libraryIndex: query.libraryIndex,
      relevance: query.relevance,
      substringSearch: query.substringSearch,
      unknownArtist: query.unknownArtist,
      unknownAlbum: query.unknownAlbum,
    );
  }

  Map<String, String>? _directories;

  Map<String, String> directories(String device) =>
      _directories ??= {
        for (final track in catalog.tracks.entries)
          remoteMusicPath(device, track.key): path(device, track.value.folder),
      };
}
