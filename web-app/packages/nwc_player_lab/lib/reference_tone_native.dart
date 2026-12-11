import 'package:flutter_soloud/flutter_soloud.dart';
import 'reference_tone_backend.dart';
import 'reference_tone_sample.dart';
import 'reference_tone_release.dart';
import 'audio_engine.dart';
import 'playback_session.dart';

ReferenceToneBackend createReferenceToneBackend() => _NativeReferenceTone();

class _NativeReferenceTone implements ReferenceToneBackend {
  SoLoud get audio => SoLoud.instance;
  AudioSource? _source;
  ReferenceToneSample? _prepared;
  SoundHandle? _handle;
  int _sequence = 0;
  final _session = PlaybackSession();
  bool _focusLost = false;
  @override
  void unlock() {}
  @override
  Future<void> prepare(ReferenceToneSample sample) async {
    if (identical(sample, _prepared) && _source != null) return;
    await AudioEngine.ensureReady().timeout(const Duration(seconds: 15));
    // No focus request, foreground service, wake lock or silent playing voice.
    await stop();
    final previous = _source;
    _source = null;
    _prepared = null;
    if (previous != null) await audio.disposeSource(previous);
    _source = await audio.loadMem(
      'nwc-reference-${++_sequence}.wav',
      sample.toWav(),
    );
    _prepared = sample;
  }

  @override
  Future<void> play(
    ReferenceToneSample sample,
    bool Function() cancelled,
  ) async {
    await prepare(sample);
    if (cancelled()) return;
    _focusLost = false;
    _session.onFocus = (event) {
      if (event == PlaybackFocus.gained) return;
      _focusLost = true;
      final voice = _handle;
      if (voice != null && audio.getIsValidVoiceHandle(voice)) {
        audio.setPause(voice, true);
      }
    };
    try {
      if (!await _session.begin('NWC Player', background: false)) {
        throw PlaybackFocusUnavailable();
      }
      if (cancelled() || _focusLost) {
        await stop();
        return;
      }
      _handle = audio.play(
        _source!,
        looping: true,
        loopingStartAt: Duration(
          microseconds: (sample.loopStart * 1000000).round(),
        ),
      );
      try {
        await audio.startAudioDevice().timeout(const Duration(seconds: 5));
      } catch (_) {
        await stop();
        rethrow;
      }
      if (cancelled() || _focusLost) await stop();
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    final handle = _handle;
    _handle = null;
    try {
      if (handle != null) {
        await releaseReferenceVoice(
          isValid: () => audio.getIsValidVoiceHandle(handle),
          isPaused: () => _focusLost || audio.getPause(handle),
          fadeOut: (duration) => audio.fadeVolume(handle, 0, duration),
          scheduleStop: (duration) => audio.scheduleStop(handle, duration),
          stopVoice: () => audio.stop(handle),
        );
      }
    } finally {
      await _session.end();
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
    final source = _source;
    _source = null;
    _prepared = null;
    if (source != null) await audio.disposeSource(source);
    // Never deinitialize the shared score engine.
  }
}
