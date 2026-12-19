import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../library/data/library_audio_file_type.dart';
import 'music_share_models.dart';

const _requestTimeout = Duration(seconds: 15);

int nasCatalogId(String value) =>
    int.parse(shareDigest(value).substring(0, 13), radix: 16);

class NasMusicTrack {
  const NasMusicTrack({
    required this.locator,
    required this.folder,
    required this.title,
    required this.fileName,
    this.artist = '',
    this.artists = const [],
    this.album = '',
    this.duration = 0,
    this.dateAdded = '',
    this.cover,
    this.playCount,
    this.favorite,
  });

  final String locator, folder, title, fileName, artist, album, dateAdded;
  final List<String> artists;
  final int duration;
  final String? cover;
  final int? playCount;
  final bool? favorite;

  int get id => nasCatalogId(locator);

  Map<String, dynamic> toCatalogRow() => {
    'id': id,
    'title': title,
    'artist': artist,
    'artists': artists,
    'album': album,
    'duration': duration,
    'dateAdded': dateAdded,
    'artwork': cover != null,
    if (cover case final value?) 'artworkRevision': shareDigest(value),
    if (playCount != null) 'playCount': playCount,
    if (favorite != null) 'favorite': favorite,
  };
}

class NasMusicCatalog {
  NasMusicCatalog(Iterable<NasMusicTrack> tracks, this.folders)
    : tracks = {for (final track in tracks) track.id: track};

  final Map<int, NasMusicTrack> tracks;
  final Set<String> folders;
}

class NasMusicClient {
  NasMusicClient(MusicPeer peer)
    : endpoint = Uri.parse(peer.address),
      credentials = peer.nas!;

  final Uri endpoint;
  final NasMusicCredentials credentials;
  final _http =
      HttpClient()
        ..connectionTimeout = _requestTimeout
        ..maxConnectionsPerHost = 4;

  bool get _webDav => credentials.protocol == NasMusicProtocol.webDav;

  void close() => _http.close(force: true);

  void finishResponse() => _http.close();

  Future<void> ping() async {
    if (_webDav) {
      final entries = await _properties(endpoint, depth: '0');
      if (!entries.any(
        (entry) => entry.collection && _sameDirectory(entry.uri, endpoint),
      )) {
        throw const MusicShareException('share.nasFolderRequired');
      }
    } else {
      await _subsonicJson('ping');
    }
  }

  Future<NasMusicCatalog> catalog() =>
      _webDav ? _webDavCatalog() : _subsonicCatalog();

  Future<HttpClientResponse> audio(
    NasMusicTrack track, {
    required String method,
    String? range,
  }) => _request(
    _webDav
        ? Uri.parse(track.locator)
        : _subsonicUri('stream', {'id': track.locator, 'format': 'raw'}),
    method: method,
    range: range,
  );

  Future<HttpClientResponse> cover(String id) =>
      _request(_subsonicUri('getCoverArt', {'id': id}));

  Uri _subsonicUri(String method, [Map<String, String> values = const {}]) {
    final salt = newShareSecret();
    final token = md5.convert(utf8.encode('${credentials.password}$salt'));
    return endpoint
        .resolve('rest/$method.view')
        .replace(
          queryParameters: {
            'u': credentials.username,
            's': salt,
            't': '$token',
            'v': '1.16.1',
            'c': 'SMPlayer',
            'f': 'json',
            ...values,
          },
        );
  }

  Future<HttpClientResponse> _request(
    Uri uri, {
    String method = 'GET',
    String? range,
    String? depth,
  }) async {
    final request = await _http.openUrl(method, uri).timeout(_requestTimeout);
    request.followRedirects = false;
    if (_webDav && credentials.username.isNotEmpty) {
      final value = base64Encode(
        utf8.encode('${credentials.username}:${credentials.password}'),
      );
      request.headers.set(HttpHeaders.authorizationHeader, 'Basic $value');
    }
    if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
    if (depth != null) {
      request.headers.set('Depth', depth);
      request.headers.contentType = ContentType('application', 'xml');
      request.write(
        '''<?xml version="1.0" encoding="UTF-8"?>
<D:propfind xmlns:D="DAV:"><D:prop><D:resourcetype/><D:creationdate/></D:prop></D:propfind>''',
      );
    }
    return request.close().timeout(_requestTimeout);
  }

  Future<String> _body(HttpClientResponse response) async {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MusicShareException(
        response.statusCode == 401 || response.statusCode == 403
            ? 'share.authorizationRequired'
            : 'share.nasConnectionFailed',
        httpStatusCode: response.statusCode,
      );
    }
    return utf8.decoder.bind(response.timeout(_requestTimeout)).join();
  }

  Future<Map<String, dynamic>> _subsonicJson(
    String method, [
    Map<String, String> values = const {},
  ]) async {
    final body = await _body(await _request(_subsonicUri(method, values)));
    final result =
        (jsonDecode(body) as Map<String, dynamic>)['subsonic-response']
            as Map<String, dynamic>;
    if (result['status'] != 'ok') {
      final code = (result['error'] as Map?)?['code'];
      throw MusicShareException(
        code == 40 || code == 41 || code == 50
            ? 'share.authorizationRequired'
            : 'share.nasConnectionFailed',
      );
    }
    return result;
  }

  Future<NasMusicCatalog> _subsonicCatalog() async {
    final tracks = <String, NasMusicTrack>{};
    final folders = {''};
    const pageSize = 250;
    var offset = 0;
    while (true) {
      final response = await _subsonicJson('search3', {
        'query': '',
        'albumCount': '0',
        'artistCount': '0',
        'songCount': '$pageSize',
        'songOffset': '$offset',
      });
      final result = response['searchResult3'] as Map<String, dynamic>;
      final songs = (result['song'] as List?) ?? const [];
      if (songs.isEmpty) break;
      final previousCount = tracks.length;
      for (final song in songs.cast<Map<String, dynamic>>()) {
        final locator = song['id'] as String;
        final artist = song['artist'] as String? ?? '';
        final artists = (song['artists'] as List?)?.cast<Map>();
        final relativePath = song['path'] as String?;
        final title = song['title'] as String;
        final suffix = song['suffix'] as String?;
        final names = relativePath?.split('/') ?? const [];
        final directories = names.take(names.isEmpty ? 0 : names.length - 1);
        var folder = '';
        for (final directory in directories.where((name) => name.isNotEmpty)) {
          folder = _childPath(folder, directory);
          folders.add(folder);
        }
        tracks[locator] = NasMusicTrack(
          locator: locator,
          folder: folder,
          title: title,
          fileName:
              names.isEmpty
                  ? (suffix == null ? title : '$title.$suffix')
                  : names.last,
          artist: artist,
          artists:
              artists == null
                  ? [if (artist.isNotEmpty) artist]
                  : [for (final item in artists) item['name'] as String],
          album: song['album'] as String? ?? '',
          duration: song['duration'] as int? ?? 0,
          dateAdded: song['created'] as String? ?? '',
          cover: song['coverArt'] as String?,
          playCount: song['playCount'] as int?,
          favorite: song['starred'] != null,
        );
      }
      if (tracks.length == previousCount) {
        throw const MusicShareException('share.nasConnectionFailed');
      }
      offset += songs.length;
    }
    return NasMusicCatalog(tracks.values, folders);
  }

  Future<NasMusicCatalog> _webDavCatalog() async {
    final folders = {''};
    final tracks = <NasMusicTrack>[];
    final pending =
        Queue<({Uri uri, String path})>()..add((uri: endpoint, path: ''));
    while (pending.isNotEmpty) {
      final folder = pending.removeFirst();
      final segments = _directorySegments(folder.uri);
      for (final entry in await _properties(folder.uri, depth: '1')) {
        final path = _directorySegments(entry.uri);
        if (path.length != segments.length + 1 ||
            !segments.indexed.every(
              (segment) => path[segment.$1] == segment.$2,
            )) {
          continue;
        }
        final name = path.last;
        if (entry.collection) {
          final relative = _childPath(folder.path, name);
          if (folders.add(relative)) {
            pending.add((uri: _asDirectory(entry.uri), path: relative));
          }
        } else if (isScannableAudioFile(name)) {
          tracks.add(
            NasMusicTrack(
              locator: entry.uri.toString(),
              folder: folder.path,
              title: p.basenameWithoutExtension(name),
              fileName: name,
              dateAdded: entry.created,
            ),
          );
        }
      }
    }
    return NasMusicCatalog(tracks, folders);
  }

  Future<List<({Uri uri, bool collection, String created})>> _properties(
    Uri folder, {
    required String depth,
  }) async {
    final body = await _body(
      await _request(folder, method: 'PROPFIND', depth: depth),
    );
    final document = XmlDocument.parse(body);
    if (document.rootElement.name.local != 'multistatus') {
      throw const MusicShareException('share.nasConnectionFailed');
    }
    const dav = 'DAV:';
    final entries = <({Uri uri, bool collection, String created})>[];
    for (final response in document.rootElement.findElements(
      'response',
      namespaceUri: dav,
    )) {
      final uri = folder.resolve(
        response.getElement('href', namespaceUri: dav)!.innerText,
      );
      if (uri.scheme != endpoint.scheme ||
          uri.host != endpoint.host ||
          uri.port != endpoint.port ||
          uri.userInfo.isNotEmpty) {
        continue;
      }
      final properties =
          response
              .findElements('propstat', namespaceUri: dav)
              .where(
                (element) =>
                    element
                        .getElement('status', namespaceUri: dav)!
                        .innerText
                        .split(' ')[1] ==
                    '200',
              )
              .map((element) => element.getElement('prop', namespaceUri: dav)!)
              .toList();
      final type =
          properties
              .expand(
                (element) =>
                    element.findElements('resourcetype', namespaceUri: dav),
              )
              .firstOrNull;
      if (type == null) continue;
      entries.add((
        uri: uri,
        collection: type.getElement('collection', namespaceUri: dav) != null,
        created:
            properties
                .expand(
                  (element) =>
                      element.findElements('creationdate', namespaceUri: dav),
                )
                .firstOrNull
                ?.innerText ??
            '',
      ));
    }
    return entries;
  }
}

Uri _asDirectory(Uri uri) =>
    uri.path.endsWith('/')
        ? uri
        : uri.replace(pathSegments: [...uri.pathSegments, '']);

List<String> _directorySegments(Uri uri) =>
    uri.pathSegments.isNotEmpty && uri.path.endsWith('/')
        ? uri.pathSegments.take(uri.pathSegments.length - 1).toList()
        : uri.pathSegments;

String _childPath(String parent, String name) {
  final segment = Uri.encodeComponent(name);
  return parent.isEmpty ? segment : '$parent/$segment';
}

bool _sameDirectory(Uri left, Uri right) {
  final a = _directorySegments(left);
  final b = _directorySegments(right);
  return a.length == b.length &&
      a.indexed.every((part) => b[part.$1] == part.$2);
}
