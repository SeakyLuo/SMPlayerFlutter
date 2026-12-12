import 'vinyl_swipe_target.dart';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'media_control_provider.dart';

import 'package:flutter/material.dart';
import 'package:smplayer_flutter/src/app/shrink_to_fit_text.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/ui/default_album_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/song_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/song_display_helpers.dart'
    as song_display;
import 'package:smplayer_flutter/src/playback/immersive_mode_theme.dart';
import 'immersive_vinyl_turntable.dart';

class ImmersiveModeSongInfo extends ConsumerWidget {
  const ImmersiveModeSongInfo({
    super.key,
    required this.song,
    required this.artworkPath,
    required this.coverColor,
    required this.artworkSize,
    required this.compact,
    this.onOpenArtist,
    this.onOpenAlbum,
    this.onOpenArtwork,
    this.onRecordSwipe,
    this.vinyl = false,
    this.playing = false,
  });

  final LibrarySong? song;
  final String artworkPath;
  final Color coverColor;
  final double artworkSize;
  final bool compact;
  final VoidCallback? onOpenArtist;
  final VoidCallback? onOpenAlbum;
  final VoidCallback? onOpenArtwork;
  final ResolveVinylSwipe? onRecordSwipe;
  final bool vinyl;
  final bool playing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = context.smPlayerI18n;
    final colors = ImmersiveModeThemeColors.of(context);
    final night = colors.artworkShadowOpacity > 0.3;
    final artworkRadius = compact ? 16.0 : 18.0;
    final artworkShadows = _immersiveArtworkShadows(
      compact: compact,
      night: night,
    );

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox.square(
          dimension: artworkSize,
          child: Semantics(
            label: i18n.t('context.seeAlbumArt'),
            child: InkWell(
              onTap: onOpenArtwork,
              splashFactory: NoSplash.splashFactory,
              child:
                  vinyl
                      ? ImmersiveVinylTurntable(
                        songId: song?.id,
                        onRecordSwipe: onRecordSwipe,
                        previous:
                            ref.read(previousQueueTargetProvider) == song?.id,
                        artworkPath: artworkPath,
                        coverColor: coverColor,
                        playing: playing,
                        dark: night,
                      )
                      : DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(artworkRadius),
                          boxShadow: artworkShadows,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(artworkRadius),
                          child: SongArtwork(
                            artworkPath: artworkPath,
                            fallback: const DefaultAlbumArtwork(
                              logoOpacity: 0.9,
                            ),
                          ),
                        ),
                      ),
            ),
          ),
        ),
        SizedBox(height: compact ? 22 : 28),
        ShrinkToFitText(
          text: song?.title ?? i18n.t('nowPlaying.noActiveTrack'),
          minimumFontSize: compact ? 20 : 24,
          maxLines: 2,
          textAlign: TextAlign.start,
          style: TextStyle(
            color: colors.text,
            fontSize:
                compact
                    ? 28.48
                    : clampDouble(
                      MediaQuery.sizeOf(context).width * 0.0215,
                      24.8,
                      40,
                    ),
            fontWeight: const FontWeight(760),
            height: compact ? 1.14 : 1.16,
            shadows:
                night
                    ? const [
                      Shadow(
                        color: Color(0x70000000),
                        offset: Offset(0, 12),
                        blurRadius: 40,
                      ),
                    ]
                    : null,
          ),
        ),
        SizedBox(height: compact ? 7 : 8),
        _metadataLabel(
          song == null
              ? i18n.t('common.artistUnknown')
              : song_display.displayArtists(song!, i18n),
          color: colors.muted,
          maxLines: 2,
          onPressed: onOpenArtist,
        ),
        SizedBox(height: compact ? 7 : 8),
        _metadataLabel(
          song == null
              ? i18n.t('common.albumUnknown')
              : song_display.displayAlbum(song!, i18n),
          color: colors.subtle,
          maxLines: 3,
          onPressed: onOpenAlbum,
        ),
      ],
    );
  }

  Widget _metadataLabel(
    String label, {
    required Color color,
    required int maxLines,
    required VoidCallback? onPressed,
  }) {
    final style = TextStyle(
      fontSize: compact ? 14 : 18,
      fontWeight: const FontWeight(550),
      height: compact ? 1.35 : 1.28,
    );
    final text = Text(
      label,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.start,
    );
    if (onPressed == null) {
      return DefaultTextStyle.merge(
        style: style.copyWith(color: color),
        child: text,
      );
    }

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        alignment: AlignmentDirectional.centerStart,
      ).copyWith(
        textStyle: WidgetStateProperty.resolveWith(
          (states) => style.copyWith(
            decoration:
                states.contains(WidgetState.hovered) ||
                        states.contains(WidgetState.focused)
                    ? TextDecoration.underline
                    : TextDecoration.none,
            decorationColor: color,
          ),
        ),
      ),
      child: text,
    );
  }
}

List<BoxShadow> _immersiveArtworkShadows({
  required bool compact,
  required bool night,
}) {
  return switch ((compact, night)) {
    (true, true) => const [
      BoxShadow(
        color: Color(0x52000000),
        blurRadius: 88,
        offset: Offset(0, 34),
      ),
      BoxShadow(
        color: Color(0x2e000000),
        blurRadius: 26,
        offset: Offset(0, 12),
      ),
    ],
    (true, false) => const [
      BoxShadow(
        color: Color(0x47665870),
        blurRadius: 88,
        offset: Offset(0, 34),
      ),
      BoxShadow(
        color: Color(0x29665870),
        blurRadius: 26,
        offset: Offset(0, 12),
      ),
    ],
    (false, true) => const [
      BoxShadow(
        color: Color(0x61000000),
        blurRadius: 86,
        offset: Offset(0, 28),
      ),
    ],
    (false, false) => const [
      BoxShadow(
        color: Color(0x38665870),
        blurRadius: 76,
        offset: Offset(0, 28),
      ),
    ],
  };
}
