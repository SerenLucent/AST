import 'reference_tone_sample.dart';

abstract class ReferenceToneBackend {
  /// Called synchronously from the pointer/key gesture, before synthesis awaits.
  void unlock();

  /// Silent preparation only: never claim audio focus or start a voice.
  Future<void> prepare(ReferenceToneSample sample);
  Future<void> play(ReferenceToneSample sample, bool Function() cancelled);
  Future<void> stop();
  Future<void> dispose();
}
