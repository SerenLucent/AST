import 'package:flutter_soloud/flutter_soloud.dart';

/// The score and reference note share one native engine. Never reinitialize it
/// while the other caller is still completing its asynchronous initialization.
class AudioEngine {
  static Future<void>? _initializing;

  static Future<void> ensureReady() {
    final pending = _initializing;
    if (pending != null) return pending;
    if (SoLoud.instance.isInitialized) return Future.value();
    final task = SoLoud.instance.init(
      lowLatency: false,
      androidAAudioAttributes: AndroidAAudioAttributes.mediaMusic,
    );
    _initializing = task;
    return task.whenComplete(() {
      if (identical(_initializing, task)) _initializing = null;
    });
  }
}
