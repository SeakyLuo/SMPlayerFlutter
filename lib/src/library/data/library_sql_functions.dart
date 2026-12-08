import 'package:sqlite3/sqlite3.dart';

import 'library_time_codec.dart';

void registerLibraryTimeSql(Database db) {
  db.createFunction(
    functionName: 'library_time',
    argumentCount: const AllowedArgumentCount(1),
    deterministic: true,
    function:
        (values) =>
            LibraryTimeCodec.toSortMilliseconds(values.single as String),
  );
}

// Use the complete, ordered artist set. Older songs can have only Music.Artist.
const unknownAlbumArtistGroupSql = """
COALESCE((
  SELECT json_group_array(Name) FROM (
    SELECT DISTINCT Name FROM MusicArtist
    WHERE MusicId = Music.Id AND State = 1 AND Name <> '' ORDER BY Name
  ) HAVING COUNT(*) > 0
), CASE WHEN Music.Artist = '' THEN '[]' ELSE json_array(Music.Artist) END)
""";
