/// Wait for the mixer, not a fixed wall-clock delay, before removing a voice.
/// All callbacks must address the same captured handle, never the whole engine.
Future<void> releaseAudioVoice({
  required bool Function() isValid,
  required bool Function() isPaused,
  required void Function(Duration) fadeOut,
  required void Function(Duration) scheduleStop,
  required Future<void> Function() stopVoice,
  Future<void> Function(Duration)? wait,
}) async {
  final delay = wait ?? (duration) => Future<void>.delayed(duration);
  try {
    if (!isValid() || isPaused()) return;
    fadeOut(const Duration(milliseconds: 25));
    scheduleStop(const Duration(milliseconds: 30));
    for (
      var elapsed = 0;
      elapsed < 500 && isValid() && !isPaused();
      elapsed += 10
    ) {
      await delay(const Duration(milliseconds: 10));
    }
  } finally {
    // Usually already ended on the audio clock. A paused/stalled device or a
    // native error still needs bounded cleanup, without leaving a looping voice.
    await stopVoice();
  }
}

/// Silence a live stream before pausing it, retaining its source and cursor.
/// The caller serializes this with resume/stop so no stale pause can fire later.
Future<void> pauseAudioVoice({
  required bool Function() isValid,
  required bool Function() isPaused,
  required bool Function() isSilent,
  required void Function(Duration) fadeOut,
  required void Function() pauseVoice,
  Future<void> Function(Duration)? wait,
}) async {
  final delay = wait ?? (duration) => Future<void>.delayed(duration);
  try {
    if (!isValid() || isPaused()) return;
    fadeOut(const Duration(milliseconds: 25));
    // Read the engine's completed volume ramp. schedulePause on this mixer can
    // skip the final ramp when fade and pause fall in the same audio quantum.
    // No pending pause timer is left behind when the user resumes quickly.
    for (
      var elapsed = 0;
      elapsed < 500 && isValid() && !isPaused() && !isSilent();
      elapsed += 10
    ) {
      await delay(const Duration(milliseconds: 10));
    }
  } finally {
    if (isValid()) pauseVoice();
  }
}
