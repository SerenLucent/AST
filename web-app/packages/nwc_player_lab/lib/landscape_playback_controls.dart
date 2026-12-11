import 'package:flutter/material.dart';

import 'player_localizations.dart';

/// Compact transport using the same callbacks as the main playback menu.
class LandscapePlaybackControls extends StatelessWidget {
  const LandscapePlaybackControls({
    super.key,
    required this.hasParts,
    required this.busy,
    required this.playing,
    required this.paused,
    required this.onPlay,
    required this.onPause,
    required this.onStop,
    this.playAllParts = false,
  });

  final bool hasParts, busy, playing, paused;
  final bool playAllParts;
  final VoidCallback onPlay, onPause, onStop;

  @override
  Widget build(BuildContext context) {
    final strings = playerStrings(context);
    final label =
        playing
            ? (paused ? strings.resume : strings.pause)
            : strings.playAction;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message:
              playing
                  ? label
                  : (playAllParts ? strings.playAll : strings.playSelected),
          child: FilledButton.icon(
            key: const ValueKey('landscape-play-pause'),
            onPressed: !hasParts || busy ? null : (playing ? onPause : onPlay),
            icon: Icon(playing && !paused ? Icons.pause : Icons.play_arrow),
            label: Text(label),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          key: const ValueKey('landscape-stop'),
          onPressed: hasParts && (playing || busy) ? onStop : null,
          icon: const Icon(Icons.stop),
          label: Text(strings.stop),
        ),
      ],
    );
  }
}
