import 'package:flutter/services.dart';
import 'playback_notification.dart';

enum PlaybackFocus { gained, transientLoss, permanentLoss, stop }

class PlaybackSession {
  void Function(PlaybackFocus)? onFocus;
  bool _active = false;

  Future<bool> begin(String title, {bool background = true}) async {
    _active = true;
    PlaybackNotification.channel.setMethodCallHandler((call) async {
      if (call.method == 'focus') {
        final event = switch (call.arguments) {
          'gain' => PlaybackFocus.gained,
          'transient' => PlaybackFocus.transientLoss,
          'stop' => PlaybackFocus.stop,
          _ => PlaybackFocus.permanentLoss,
        };
        onFocus?.call(event);
      }
    });
    try {
      return await PlaybackNotification.channel.invokeMethod<bool>('begin', {
            'title': title,
            'background': background,
          }) ??
          true;
    } on MissingPluginException {
      return true; // Desktop previews and tests have no Android session.
    }
  }

  Future<void> update(String title, bool paused) =>
      PlaybackNotification.show(title, paused: paused);
  Future<void> end() async {
    if (!_active) return;
    _active = false;
    await PlaybackNotification.clear();
  }
}

class PlaybackFocusUnavailable implements Exception {
  @override
  String toString() => 'Audio focus unavailable';
}
