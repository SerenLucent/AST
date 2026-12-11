import 'dart:typed_data';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'audio_engine.dart';
import 'audio_voice_transition.dart';

/// Narrow seam for exercising lifecycle races without loading native audio.
abstract class LiveAudioBackend {
  Future<void> initialize();
  AudioSource createStream();
  SoundHandle play(AudioSource source);
  void add(AudioSource source, Uint8List pcm);
  int queuedBytes(AudioSource source);
  int consumedMillis(AudioSource source);
  void endData(AudioSource source);
  bool valid(SoundHandle handle);
  void pause(SoundHandle handle, bool paused);
  Future<void> transitionPause(SoundHandle handle, bool paused) async {
    pause(handle, paused);
  }

  Future<void> startOutput();
  Future<void> stop(SoundHandle handle);
  Future<void> dispose(AudioSource source);
}

class SoLoudLiveAudioBackend implements LiveAudioBackend {
  SoLoud get audio => SoLoud.instance;
  @override
  Future<void> initialize() => AudioEngine.ensureReady();
  @override
  AudioSource createStream() => audio.setBufferStream(
    maxBufferSizeBytes: 22050 * 4 * 2,
    bufferingType: BufferingType.released,
    bufferingTimeNeeds: 0.1,
    sampleRate: 22050,
    channels: Channels.mono,
    format: BufferType.f32le,
  );
  @override
  SoundHandle play(AudioSource source) {
    final handle = audio.play(source, volume: 0, paused: true);
    audio.fadeVolume(handle, 1, const Duration(milliseconds: 15));
    audio.setPause(handle, false);
    return handle;
  }

  @override
  void add(AudioSource source, Uint8List pcm) =>
      audio.addAudioDataStream(source, pcm);
  @override
  int queuedBytes(AudioSource source) => audio.getBufferSize(source);
  @override
  int consumedMillis(AudioSource source) =>
      audio.getStreamTimeConsumed(source).inMilliseconds;
  @override
  void endData(AudioSource source) => audio.setDataIsEnded(source);
  @override
  bool valid(SoundHandle handle) =>
      audio.isInitialized && audio.getIsValidVoiceHandle(handle);
  @override
  void pause(SoundHandle handle, bool paused) {
    if (!valid(handle)) return;
    // Focus loss/startup still pauses immediately. A user pause has already
    // reached zero volume; resuming ramps up that same voice, without seeking.
    if (!paused && audio.getPause(handle)) {
      audio.fadeVolume(handle, 1, const Duration(milliseconds: 15));
    }
    audio.setPause(handle, paused);
  }

  @override
  Future<void> transitionPause(SoundHandle handle, bool paused) async {
    if (!paused) {
      pause(handle, false);
      return;
    }
    await pauseAudioVoice(
      isValid: () => valid(handle),
      isPaused: () => audio.getPause(handle),
      isSilent: () => audio.getVolume(handle).abs() <= 0.00001,
      fadeOut: (duration) => audio.fadeVolume(handle, 0, duration),
      pauseVoice: () => audio.setPause(handle, true),
    );
  }

  @override
  Future<void> startOutput() => audio.startAudioDevice();
  @override
  Future<void> stop(SoundHandle handle) async {
    if (!valid(handle)) return;
    await releaseAudioVoice(
      isValid: () => valid(handle),
      isPaused: () => audio.getPause(handle),
      fadeOut: (duration) => audio.fadeVolume(handle, 0, duration),
      scheduleStop: (duration) => audio.scheduleStop(handle, duration),
      stopVoice: () => audio.stop(handle),
    );
  }

  @override
  Future<void> dispose(AudioSource source) async {
    if (audio.isInitialized) await audio.disposeSource(source);
  }
}
