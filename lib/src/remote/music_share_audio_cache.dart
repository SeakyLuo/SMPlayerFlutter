import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../platform/system_log.dart';
import 'music_share_identity.dart';
import 'music_share_server.dart' show sendMusicShareFile;

class MusicShareAudioCache {
  static const _limitKey = 'music-share-audio-cache-limit-mib';
  final limitMB = ValueNotifier<int>(1024);
  static const unlimitedMB = 0;
  bool _exceedsLimit(int size, int mb) =>
      mb != unlimitedMB && size > mb * 1024 * 1024;

  Future<void> setLimitMB(int value) async {
    await _directory;
    if (value == limitMB.value) return;
    await MusicShareIdentity.storage.write(
      key: _limitKey,
      value: value.toString(),
    );
    if (_exceedsLimit(_reserved, value)) _cancelWrites();
    limitMB.value = value;
    await _trim();
  }

  void _cancelWrites() {
    _generation++;
    _reserved = 0;
  }

  final bytes = ValueNotifier<int>(0);
  final _entries = <String, _AudioEntry>{};
  final _removing = <String>{};
  final _backgroundWrites = <String, Future<void>>{};
  final _writers = <String>{};
  int _generation = 0;
  int _reserved = 0;
  late final Future<Directory?> _directory = _restore();

  String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

  Future<void> initialize() async {
    await _directory;
  }

  Future<Directory?> _restore() async {
    try {
      final stored = await MusicShareIdentity.storage.read(key: _limitKey);
      if (stored != null) limitMB.value = int.parse(stored);
      final root = await getApplicationCacheDirectory();
      final dir = await Directory(
        p.join(root.path, 'remote-audio'),
      ).create(recursive: true);
      final files = <_AudioEntry>[];
      await for (final file in dir.list(followLinks: false)) {
        if (file is! File) continue;
        final parts = p.basename(file.path).split('.');
        final partial = parts.last == 'part';
        if (!partial && parts.last != 'audio') continue;
        if (partial && parts.length != 4) {
          await file.delete();
          continue;
        }
        final stat = await file.stat();
        final total = partial ? int.parse(parts[2]) : stat.size;
        if (stat.size == 0 || stat.size > total) {
          await file.delete();
          continue;
        }
        files.add(_AudioEntry(file, stat.size, stat.modified, total, parts[1]));
      }
      files.sort((a, b) => a.modified.compareTo(b.modified));
      for (final entry in files) {
        _entries[p.basename(entry.file.path).split('.').first] = entry;
        bytes.value += entry.length;
      }
      await _trim();
      return dir;
    } catch (error, stack) {
      SystemLog.error('Cannot initialize remote audio cache', error, stack);
      return null;
    }
  }

  String? _version(HttpClientResponse response) {
    final headers = response.headers;
    final tag =
        headers.value(HttpHeaders.etagHeader) ??
        headers.value(HttpHeaders.lastModifiedHeader);
    return tag == null ? null : _hash(tag);
  }

  bool available(String source, Object session) {
    final entry = _entries[_hash(source)];
    return entry != null && entry.complete && entry.session == session;
  }

  Future<bool> serveSession(
    HttpRequest request,
    String source,
    Object session,
  ) async {
    final key = _hash(source);
    final entry = _entries[key];
    if (entry == null || !entry.complete || entry.session != session)
      return false;
    entry.readers++;
    try {
      if ((await entry.file.stat()).size != entry.length || entry.removed)
        return false;
      _entries.remove(key);
      _entries[key] = entry;
      await sendMusicShareFile(request, entry.file, entry.type);
      return true;
    } finally {
      entry.readers--;
      if (entry.readers == 0 && entry.removed) {
        await _discard(entry.file);
        _removing.remove(key);
      }
    }
  }

  Future<void> prefetch(
    Object session,
    String source,
    Future<HttpClientResponse> Function(String, String?) open,
  ) async {
    final generation = _generation;
    await _directory;
    final key = _hash(source);
    final entry = _entries[key];
    if (generation != _generation || _writers.contains(key)) return;
    if (entry != null && entry.complete) {
      if (entry.session == session) return;
      final head = await open('HEAD', null);
      await head.drain<void>();
      if (head.statusCode != HttpStatus.ok || generation != _generation) return;
      if (head.contentLength == entry.length &&
          _version(head) == entry.version &&
          (await entry.file.stat()).size == entry.length) {
        entry.session = session;
        entry.type = head.headers.contentType ?? ContentType.binary;
        return;
      }
    }
    final response = await open(
      'GET',
      entry == null || entry.complete ? null : 'bytes=${entry.length}-',
    );
    if (generation != _generation) return;
    final write =
        record(
          source,
          response,
          response.timeout(const Duration(seconds: 15)),
          background: true,
          session: session,
        ).drain<void>();
    _backgroundWrites[key] = write.then<void>((_) {}, onError: (Object _) {});
    try {
      await write;
    } finally {
      _backgroundWrites.remove(key);
    }
  }

  Future<bool> serve(
    Object session,
    HttpRequest request,
    String source,
    Future<HttpClientResponse> Function(String, String?) open,
  ) async {
    await _directory;
    final key = _hash(source);
    // A track switch cancels its prefetch. Wait for the prefix to be committed.
    if (_backgroundWrites[key] case final write?) await write;
    final entry = _entries[key];
    if (entry == null) return false;
    final range = request.headers.value(HttpHeaders.rangeHeader);
    var start = 0;
    var end = entry.total - 1;
    if (!entry.complete && range != null) {
      final match = RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(range);
      if (match == null) return false;
      start = int.parse(match[1]!);
      if (match[2]!.isNotEmpty) end = int.parse(match[2]!).clamp(0, end);
      if (start >= entry.length || end < start) return false;
    }
    // Check authorization and file revision before exposing any cached bytes.
    final metadata = await open('HEAD', null);
    await metadata.drain<void>();
    if (metadata.statusCode != HttpStatus.ok ||
        metadata.contentLength != entry.total ||
        entry.version != _version(metadata) ||
        (await entry.file.stat()).size != entry.length ||
        _entries[key] != entry) {
      return false;
    }
    _entries.remove(key);
    _entries[key] = entry;
    entry.readers++;
    final type = metadata.headers.contentType ?? ContentType.binary;
    final out = request.response;
    try {
      if (entry.complete) {
        entry.session = session;
        entry.type = type;
        await sendMusicShareFile(request, entry.file, type);
        return true;
      }
      out.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      out.headers.contentType = type;
      out.contentLength = end - start + 1;
      if (range != null) {
        out.statusCode = HttpStatus.partialContent;
        out.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/${entry.total}',
        );
      }
      await out.addStream(
        entry.file.openRead(start, end < entry.length ? end + 1 : entry.length),
      );
    } finally {
      entry.readers--;
      if (entry.readers == 0 && entry.removed) {
        await _discard(entry.file);
        _removing.remove(key);
      }
    }
    if (end >= entry.length) {
      final tail = await open('GET', 'bytes=${entry.length}-$end');
      if (tail.statusCode != HttpStatus.partialContent ||
          tail.headers.value(HttpHeaders.contentRangeHeader) !=
              'bytes ${entry.length}-$end/${entry.total}' ||
          _version(tail) != entry.version) {
        throw const HttpException('Remote audio changed during resume');
      }
      await out.addStream(
        record(
          source,
          tail,
          tail.timeout(const Duration(seconds: 30)),
          session: session,
        ),
      );
    }
    return true;
  }

  Future<void> _close(RandomAccessFile file) async {
    try {
      await file.close();
    } on FileSystemException catch (error, stack) {
      SystemLog.error('Cannot close remote audio cache', error, stack);
    }
  }

  Future<void> _discard(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error, stack) {
      SystemLog.error('Cannot remove remote audio cache file', error, stack);
    }
  }

  Future<void> _remove(String key) async {
    final entry = _entries.remove(key)!;
    _removing.add(key);
    entry.removed = true;
    bytes.value -= entry.length;
    if (entry.readers > 0) return;
    try {
      if (await entry.file.exists()) await entry.file.delete();
    } on FileSystemException {
      _entries[key] = entry;
      entry.removed = false;
      bytes.value += entry.length;
      rethrow;
    } finally {
      _removing.remove(key);
    }
  }

  Future<int> clear() async {
    if (await _directory == null) {
      throw const FileSystemException('Remote audio cache unavailable');
    }
    _cancelWrites();
    var cleared = 0;
    for (final entry in _entries.entries.toList()) {
      if (_entries[entry.key] != entry.value) continue;
      await _remove(entry.key);
      cleared += entry.value.length;
    }
    return cleared;
  }

  Future<void> _trim() async {
    while (_exceedsLimit(bytes.value + _reserved, limitMB.value) &&
        _entries.isNotEmpty) {
      await _remove(_entries.keys.first);
    }
  }

  Stream<List<int>> record(
    String source,
    HttpClientResponse response,
    Stream<List<int>> stream, {
    Object? session,
    bool background = false,
  }) async* {
    final generation = _generation;
    final dir = await _directory;
    final version = _version(response);
    final key = _hash(source);
    final range = RegExp(
      r'^bytes (\d+)-(\d+)/(\d+)$',
    ).firstMatch(response.headers.value(HttpHeaders.contentRangeHeader) ?? '');
    final offset = range == null ? 0 : int.parse(range[1]!);
    final length =
        range == null ? response.contentLength : int.parse(range[3]!);
    final previous = _entries[key];
    final resume =
        previous != null &&
        previous.length == offset &&
        previous.total == length &&
        previous.version == version;
    final valid =
        response.statusCode == HttpStatus.ok && range == null ||
        response.statusCode == HttpStatus.partialContent &&
            range != null &&
            int.parse(range[2]!) < length &&
            int.parse(range[2]!) - offset + 1 == response.contentLength;
    if (dir == null ||
        generation != _generation ||
        !valid ||
        (offset != 0 && !resume) ||
        length <= 0 ||
        version == null ||
        _exceedsLimit(_reserved + length, limitMB.value) ||
        _removing.contains(key) ||
        (previous?.readers ?? 0) > 0 ||
        !_writers.add(key)) {
      if (!background) yield* stream;
      return;
    }
    _reserved += length;
    final temp = File(p.join(dir.path, '$key.$version.$length.part'));
    RandomAccessFile? output;
    var written = offset;
    var keep = false;
    try {
      try {
        if (resume) {
          _entries.remove(key);
          bytes.value -= offset;
        } else if (previous != null) {
          await _remove(key);
        }
        await _trim();
        output = await temp.open(
          mode: resume ? FileMode.append : FileMode.write,
        );
      } on FileSystemException catch (error, stack) {
        SystemLog.error('Cannot start remote audio cache', error, stack);
      }
      await for (final chunk in stream) {
        if (!background) yield chunk;
        if (output == null || generation != _generation) {
          if (background) break;
          continue;
        }
        try {
          await output.writeFrom(chunk);
          written += chunk.length;
        } on FileSystemException catch (error, stack) {
          SystemLog.error('Cannot write remote audio cache', error, stack);
          await _close(output);
          output = null;
        }
      }
    } finally {
      if (output != null) {
        await _close(output);
        if (written > 0 && written <= length && generation == _generation) {
          try {
            final file =
                written == length
                    ? await temp.rename(p.join(dir.path, '$key.$version.audio'))
                    : temp;
            if (generation == _generation) {
              _entries[key] =
                  _AudioEntry(file, written, DateTime.now(), length, version)
                    ..session = session
                    ..type = response.headers.contentType ?? ContentType.binary;
              bytes.value += written;
              keep = true;
            } else {
              await _discard(file);
            }
          } on FileSystemException catch (error, stack) {
            SystemLog.error('Cannot finish remote audio cache', error, stack);
          }
        }
      }
      if (!keep) await _discard(temp);
      if (generation == _generation) _reserved -= length;
      _writers.remove(key);
    }
  }
}

class _AudioEntry {
  _AudioEntry(this.file, this.length, this.modified, this.total, this.version);
  final File file;
  final int length;
  final DateTime modified;
  final int total;
  final String version;
  bool get complete => length == total;
  Object? session;
  ContentType type = ContentType.binary;
  int readers = 0;
  bool removed = false;
}
