import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'library_legacy_tag_encoding.dart';

part 'id3_tag_service_vorbis.dart';
part 'id3_tag_service_containers.dart';
part 'id3_tag_service_properties.dart';
part 'id3_tag_service_id3_frames.dart';
part 'id3_tag_service_binary.dart';
part 'id3_tag_service_models.dart';

class Id3SongTagProperties {
  const Id3SongTagProperties({
    this.title = '',
    this.subtitle = '',
    this.artist = '',
    this.artists = const [],
    this.album = '',
    this.albumArtist = '',
    this.publisher = '',
    this.trackNumber = 0,
    this.year = 0,
    this.genre = '',
    this.composers = '',
  });

  final String title;
  final String subtitle;
  final String artist;
  final List<String> artists;
  final String album;
  final String albumArtist;
  final String publisher;
  final int trackNumber;
  final int year;
  final String genre;
  final String composers;
}

class Id3Picture {
  const Id3Picture({required this.data, required this.format});

  final Uint8List data;
  final String format;
}

class Id3SongMetadata {
  const Id3SongMetadata({
    this.properties = const Id3SongTagProperties(),
    this.embeddedLyrics = '',
    this.picture,
  });

  final Id3SongTagProperties properties;
  final String embeddedLyrics;
  final Id3Picture? picture;
}

class Id3TagService {
  const Id3TagService();

  Future<Id3SongTagProperties> readSongTagProperties(String songPath) async {
    return (await readSongMetadata(songPath)).properties;
  }

  Future<String> readEmbeddedLyrics(String songPath) {
    return Isolate.run(() => _readEmbeddedLyricsInBackground(songPath));
  }

  Future<Id3Picture?> readFirstPicture(String songPath) async {
    return (await readSongMetadata(songPath)).picture;
  }

  Future<Id3SongMetadata> readSongMetadata(String songPath) async {
    final bytes = await File(songPath).readAsBytes();
    return readSongMetadataBytes(songPath, bytes);
  }

  Id3SongMetadata readSongMetadataBytes(String songPath, Uint8List bytes) {
    final extension = p.extension(songPath).toLowerCase();
    if (extension == '.aac' &&
        bytes.length >= 3 &&
        ascii.decode(bytes.sublist(0, 3), allowInvalid: true) == 'ID3') {
      final tag = _readId3Tag(bytes);
      return Id3SongMetadata(
        properties: _propertiesFromId3Tag(tag),
        embeddedLyrics: _embeddedLyricsFromId3Tag(tag),
        picture: _pictureFromId3Tag(tag),
      );
    }
    if (extension == '.flac') {
      final metadata = _readFlacMetadata(bytes);
      return Id3SongMetadata(
        properties: _propertiesFromVorbisComments(metadata.comments),
        embeddedLyrics:
            _firstCommentValue(metadata.comments, [
              'UNSYNCEDLYRICS',
              'LYRICS',
            ]).trim(),
        picture: metadata.picture,
      );
    }
    if (extension == '.ogg' || extension == '.oga' || extension == '.opus') {
      final comments = _readOggComments(bytes);
      return Id3SongMetadata(
        properties: _propertiesFromVorbisComments(comments),
        embeddedLyrics:
            _firstCommentValue(comments, ['UNSYNCEDLYRICS', 'LYRICS']).trim(),
        picture: _pictureFromVorbisComments(comments),
      );
    }
    if (extension == '.m4a' ||
        extension == '.mp4' ||
        extension == '.aac' ||
        extension == '.alac') {
      final metadata = _readMp4Metadata(bytes);
      return Id3SongMetadata(
        properties: _propertiesFromMp4Atoms(metadata),
        picture: metadata.picture,
      );
    }
    if (extension == '.wav') {
      final metadata = _readWavMetadata(bytes);
      return Id3SongMetadata(properties: _propertiesFromWavInfo(metadata.info));
    }
    if (extension == '.aiff' || extension == '.aif') {
      final metadata = _readAiffMetadata(bytes);
      return Id3SongMetadata(
        properties: _propertiesFromId3Tag(metadata.tag),
        embeddedLyrics: _embeddedLyricsFromId3Tag(metadata.tag),
        picture: _pictureFromId3Tag(metadata.tag),
      );
    }
    if (extension == '.ape') {
      final metadata = _readApeMetadata(bytes);
      return Id3SongMetadata(
        properties: _propertiesFromApeValues(metadata.values),
        embeddedLyrics:
            _firstApeValue(metadata.values, [
              'LYRICS',
              'UNSYNCEDLYRICS',
              'UNSYNCED LYRICS',
            ]).trim(),
        picture: metadata.picture,
      );
    }
    if (extension == '.wma') {
      final metadata = _readAsfMetadata(bytes);
      return Id3SongMetadata(
        properties: _propertiesFromAsfMetadata(metadata),
        embeddedLyrics:
            _firstAsfValue(metadata.values, ['WM/LYRICS', 'LYRICS']).trim(),
        picture: metadata.picture,
      );
    }
    if (extension != '.mp3') {
      return const Id3SongMetadata();
    }

    final tag = _readId3Tag(bytes);
    return Id3SongMetadata(
      properties: _propertiesFromId3Tag(tag),
      embeddedLyrics: _embeddedLyricsFromId3Tag(tag),
      picture: _pictureFromId3Tag(tag),
    );
  }

  Future<void> writeSongTagProperties(
    String songPath,
    Id3SongTagProperties properties,
  ) async {
    if (p.extension(songPath).toLowerCase() != '.mp3') {
      return;
    }

    final fileBytes = await File(songPath).readAsBytes();
    final existingTag = _readId3Tag(fileBytes);
    final audioBytes = _extractCleanAudioBody(fileBytes, existingTag.endOffset);
    final tagVersion = existingTag.version == 4 ? 4 : 3;
    const replacedFrameIds = {
      'TIT2',
      'TIT3',
      'TPE1',
      'TALB',
      'TPE2',
      'TRCK',
      'TDRC',
      'TYER',
      'TCON',
      'TCOM',
      'TPUB',
    };
    final textFrames =
        [
          _createTextId3Frame(tagVersion, 'TIT2', properties.title),
          _createTextId3Frame(tagVersion, 'TIT3', properties.subtitle),
          _createTextId3Frame(tagVersion, 'TPE1', properties.artist),
          _createTextId3Frame(tagVersion, 'TALB', properties.album),
          _createTextId3Frame(tagVersion, 'TPE2', properties.albumArtist),
          _createTextId3Frame(
            tagVersion,
            'TRCK',
            properties.trackNumber == 0
                ? ''
                : properties.trackNumber.toString(),
          ),
          _createTextId3Frame(
            tagVersion,
            tagVersion == 4 ? 'TDRC' : 'TYER',
            properties.year == 0 ? '' : properties.year.toString(),
          ),
          _createTextId3Frame(tagVersion, 'TCON', properties.genre),
          _createTextId3Frame(tagVersion, 'TCOM', properties.composers),
          _createTextId3Frame(tagVersion, 'TPUB', properties.publisher),
        ].where((frame) => frame.isNotEmpty).toList();
    final preservedFrames =
        existingTag.frames
            .where((frame) => !replacedFrameIds.contains(frame.id))
            .map((frame) => frame.raw)
            .toList();

    await _writeTag(
      songPath,
      tagVersion,
      preservedFrames,
      textFrames,
      audioBytes,
      replaceFile: Platform.isMacOS,
    );
  }

  Future<String> _readEmbeddedLyricsDirect(String songPath) async {
    final extension = p.extension(songPath).toLowerCase();
    if (extension == '.m4a' ||
        extension == '.mp4' ||
        extension == '.alac' ||
        extension == '.wav') {
      return '';
    }
    if (extension != '.mp3' && extension != '.aac') {
      return (await readSongMetadata(songPath)).embeddedLyrics;
    }

    return _embeddedLyricsFromId3Tag(await _readId3TagFromPath(songPath));
  }

  Future<_Id3Tag> _readId3TagFromPath(String songPath) async {
    final file = await File(songPath).open();
    try {
      final header = await file.read(10);
      if (header.length < 10 ||
          header[0] != 0x49 ||
          header[1] != 0x44 ||
          header[2] != 0x33) {
        return _readId3Tag(header);
      }
      final tagBody = await file.read(_readSynchsafeSize(header, 6));
      final tagBytes =
          Uint8List(header.length + tagBody.length)
            ..setRange(0, header.length, header)
            ..setRange(header.length, header.length + tagBody.length, tagBody);
      return _readId3Tag(tagBytes);
    } finally {
      await file.close();
    }
  }

  Future<Uint8List> readEmbeddedLyricsBackup(String songPath) async {
    final tag = await _readId3TagFromPath(songPath);
    final body = _lyricsFramesBytes(tag);
    if (body.isEmpty) return Uint8List(0);

    final header =
        Uint8List(10)
          ..setRange(0, 3, ascii.encode('ID3'))
          ..[3] = tag.version;
    _writeSynchsafeSize(header, 6, body.length);
    return Uint8List.fromList([...header, ...body]);
  }

  Future<bool> matchesBatchEmbeddedLyrics(
    String songPath,
    Uint8List backup,
    String targetLyrics,
  ) async {
    final tag = await _readId3TagFromPath(songPath);
    final version = tag.version == 4 ? 4 : 3;
    final current = _lyricsFramesBytes(tag);
    final original = _lyricsFramesBytes(_readId3Tag(backup));
    final target = _createLyricsFrame(version, targetLyrics);
    return _sameId3Bytes(current, original) || _sameId3Bytes(current, target);
  }

  Uint8List _lyricsFramesBytes(_Id3Tag tag) => Uint8List.fromList([
    for (final frame in tag.frames.where(_isLyricsFrame)) ...frame.raw,
  ]);

  bool _sameId3Bytes(Uint8List first, Uint8List second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i] != second[i]) return false;
    }
    return true;
  }

  Future<void> restoreEmbeddedLyrics(String songPath, Uint8List backup) =>
      Isolate.run(() => _restoreEmbeddedLyricsInBackground(songPath, backup));

  Future<void> _restoreEmbeddedLyricsDirect(
    String songPath,
    Uint8List backup,
  ) async {
    final frames = _readId3Tag(backup).frames;
    final fileBytes = await File(songPath).readAsBytes();
    final tag = _readId3Tag(fileBytes);
    final version = tag.version == 4 ? 4 : 3;
    final restoredFrames = [
      for (final frame in frames) Uint8List.fromList(frame.raw),
    ];
    for (final frame in restoredFrames) {
      if (version == 4) {
        _writeSynchsafeSize(frame, 4, frame.length - 10);
      } else {
        _writeUint32Be(frame, 4, frame.length - 10);
      }
    }
    await _writeTag(
      songPath,
      version,
      tag.frames
          .where((frame) => !_isLyricsFrame(frame))
          .map((frame) => frame.raw)
          .toList(),
      restoredFrames,
      Uint8List.sublistView(fileBytes, tag.endOffset),
    );
  }

  Uint8List _createLyricsFrame(int version, String lyrics) => _createId3Frame(
    version,
    'USLT',
    _createUnsynchronizedLyricsPayload(version, lyrics),
  );

  bool _isLyricsFrame(_Id3Frame frame) =>
      frame.id == 'USLT' || frame.id == 'SYLT';

  Future<void> writeEmbeddedLyrics(String songPath, String rawLyrics) {
    return Isolate.run(
      () => _writeEmbeddedLyricsInBackground(songPath, rawLyrics),
    );
  }

  Future<void> _writeEmbeddedLyricsDirect(
    String songPath,
    String rawLyrics,
  ) async {
    if (p.extension(songPath).toLowerCase() != '.mp3') {
      return;
    }

    final fileBytes = await File(songPath).readAsBytes();
    final existingTag = _readId3Tag(fileBytes);
    final audioBytes = _extractCleanAudioBody(fileBytes, existingTag.endOffset);
    final tagVersion = existingTag.version == 4 ? 4 : 3;
    final preservedFrames =
        existingTag.frames
            .where((frame) => !_isLyricsFrame(frame))
            .map((frame) => frame.raw)
            .toList();
    final lyricsFrames =
        rawLyrics.trim().isEmpty
            ? <Uint8List>[]
            : [_createLyricsFrame(tagVersion, rawLyrics)];

    await _writeTag(
      songPath,
      tagVersion,
      preservedFrames,
      lyricsFrames,
      audioBytes,
    );
  }

  Future<void> writeSongArtwork(String songPath, Id3Picture? picture) async {
    if (p.extension(songPath).toLowerCase() != '.mp3') {
      return;
    }

    final fileBytes = await File(songPath).readAsBytes();
    final existingTag = _readId3Tag(fileBytes);
    final audioBytes = _extractCleanAudioBody(fileBytes, existingTag.endOffset);
    final tagVersion = existingTag.version == 4 ? 4 : 3;
    final preservedFrames =
        existingTag.frames
            .where((frame) => frame.id != 'APIC')
            .map((frame) => frame.raw)
            .toList();
    final artworkFrames =
        picture == null
            ? <Uint8List>[]
            : [
              _createId3Frame(
                tagVersion,
                'APIC',
                Uint8List.fromList([
                  3,
                  ...ascii.encode(picture.format),
                  0,
                  3,
                  0,
                  ...picture.data,
                ]),
              ),
            ];

    await _writeTag(
      songPath,
      tagVersion,
      preservedFrames,
      artworkFrames,
      audioBytes,
    );
  }
}

Future<String> _readEmbeddedLyricsInBackground(String songPath) {
  return const Id3TagService()._readEmbeddedLyricsDirect(songPath);
}

Future<void> _restoreEmbeddedLyricsInBackground(
  String songPath,
  Uint8List backup,
) {
  return const Id3TagService()._restoreEmbeddedLyricsDirect(songPath, backup);
}

Future<void> _writeEmbeddedLyricsInBackground(
  String songPath,
  String rawLyrics,
) {
  return const Id3TagService()._writeEmbeddedLyricsDirect(songPath, rawLyrics);
}
