import 'audio_voice_transition.dart';

/// Reference notes and score stops use the same per-voice audio-clock release.
Future<void> releaseReferenceVoice({
  required bool Function() isValid,
  required bool Function() isPaused,
  required void Function(Duration) fadeOut,
  required void Function(Duration) scheduleStop,
  required Future<void> Function() stopVoice,
  Future<void> Function(Duration)? wait,
}) => releaseAudioVoice(
  isValid: isValid,
  isPaused: isPaused,
  fadeOut: fadeOut,
  scheduleStop: scheduleStop,
  stopVoice: stopVoice,
  wait: wait,
);
