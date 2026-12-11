import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'player_localizations.dart';

bool supportsPlayUpdate({
  required bool embedded,
  required String? flavor,
  required bool web,
  required TargetPlatform platform,
}) =>
    !embedded &&
    !web &&
    flavor == 'general' &&
    platform == TargetPlatform.android;

/// Optional startup check. It neither reads nor modifies Pro entitlements.
class PlayUpdateService {
  static const channel = MethodChannel('nwc/play_update');

  static Future<bool> check() => PlayUpdateCheck().result;

  static Future<bool> _read() async {
    try {
      final info = await channel.invokeMapMethod<String, dynamic>('check');
      final installed = info?['installedVersionCode'];
      final available = info?['availableVersionCode'];
      return info?['available'] == true &&
          installed is int &&
          available is int &&
          installed > 0 &&
          available > installed;
    } catch (_) {
      // An optional update check must never block opening a score or playback.
      return false;
    }
  }

  static Future<bool> openStore() async {
    try {
      return await channel
              .invokeMethod<bool>('openStore')
              .timeout(const Duration(seconds: 5)) ==
          true;
    } catch (_) {
      return false;
    }
  }
}

/// Bound the optional request and release its timer when the screen is closed.
/// Late native replies after timeout/disposal cannot change the UI.
class PlayUpdateCheck {
  PlayUpdateCheck() {
    _timeout = Timer(const Duration(seconds: 8), () => _finish(false));
    unawaited(PlayUpdateService._read().then(_finish));
  }

  final _done = Completer<bool>();
  Timer? _timeout;
  Future<bool> get result => _done.future;

  void _finish(bool available) {
    if (_done.isCompleted) return;
    _timeout?.cancel();
    _done.complete(available);
  }

  void dispose() => _finish(false);
}

/// Stays inside the existing title's width; info/folder/Pro actions never move.
/// The optional future is created once by Lab, not on rebuilds/playback frames.
class PlayerAppTitle extends StatelessWidget {
  const PlayerAppTitle({super.key, required this.title, this.updateAvailable});

  final String title;
  final Future<bool>? updateAvailable;

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: updateAvailable,
    builder:
        (context, snapshot) => LayoutBuilder(
          builder:
              (context, bounds) => Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xff655a83),
                      ),
                    ),
                  ),
                  if (snapshot.data == true) ...[
                    const SizedBox(width: 4),
                    _PlayUpdateButton(
                      compact:
                          bounds.maxWidth <
                          130 * MediaQuery.textScalerOf(context).scale(1),
                    ),
                  ],
                ],
              ),
        ),
  );
}

class _PlayUpdateButton extends StatefulWidget {
  const _PlayUpdateButton({required this.compact});
  final bool compact;

  @override
  State<_PlayUpdateButton> createState() => _PlayUpdateButtonState();
}

class _PlayUpdateButtonState extends State<_PlayUpdateButton> {
  bool opening = false;

  Future<void> open() async {
    if (opening) return;
    setState(() => opening = true);
    final opened = await PlayUpdateService.openStore();
    if (!mounted) return;
    setState(() => opening = false);
    if (!opened) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(playerStrings(context).updateStoreFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = playerStrings(context);
    return Tooltip(
      message: s.updateAvailable,
      child: TextButton(
        key: const ValueKey('play-update-button'),
        onPressed: opening ? null : open,
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xff654fa2),
          backgroundColor: const Color(0xffeee8f8),
          minimumSize: const Size(24, 24),
          padding: const EdgeInsets.symmetric(horizontal: 5),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          textStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        child:
            widget.compact
                ? Icon(
                  Icons.system_update_alt,
                  size: 15,
                  semanticLabel: s.updateAvailable,
                )
                : Text(s.updateAction),
      ),
    );
  }
}
