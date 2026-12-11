import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'main.dart' show Part;
import 'live_score.dart';
import 'live_audio_backend.dart';
import 'playback_session.dart';

class LivePlayer {
  // The HTML media adapter primes synchronously on a user gesture.
  void prepareGesture() {}
  LivePlayer({LiveAudioBackend? backend, PlaybackSession? session})
    : backend = backend ?? SoLoudLiveAudioBackend(),
      session = session ?? PlaybackSession();
  final LiveAudioBackend backend;
  final PlaybackSession session;
  Future<void>? _tail;
  Future<void>? _recovery;
  bool _resumeAfterFocus = false;
  bool _preparing = false;
  final _progressClock = Stopwatch();
  int _lastConsumed = -1, _recoveryAttempts = 0;
  void Function()? onStateChanged;

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _tail?.then((_) => action()) ?? Future<void>.sync(action);
    _tail = next.catchError((Object _) {});
    return next;
  }

  LiveScore? score;
  AudioSource? source;
  SoundHandle? handle;
  Timer? timer;
  int generation = 0, reportedMillis = -1000;
  bool playing = false, paused = false, dataEnded = false;
  bool looping = false;
  double? loopEndBeat;
  ByteData? _loopFont;
  List<Part>? _loopParts;
  double _loopBpm = 0, _loopStartBeat = 0;
  Map<Part, double> _loopGains = const {};
  Set<int> _loopEnabled = const {};
  String title = 'NWC Player';
  void Function(double seconds, bool ended)? onProgress;
  void Function(Object error)? onError;
  double beatAt(double seconds) {
    final live = score;
    if (live == null) return 0;
    final position =
        looping && live.durationSeconds > 0
            ? seconds % live.durationSeconds
            : seconds;
    return live.beatAtSeconds(position);
  }

  Future<void> play(
    ByteData font,
    List<Part> parts,
    double bpm,
    double startBeat,
    Map<Part, double> gains,
    Set<int> enabled, {
    String title = 'NWC Player',
    double? endBeat,
    bool loop = false,
  }) async {
    final request = ++generation;
    playing = false;
    paused = false;
    timer?.cancel();
    await _enqueue(() async {
      await _release();
      // A back/stop action while old audio is being torn down cancels this play
      // request too; do not start a new generation after that action completes.
      if (request != generation) return;
      this.title = title;
      try {
        await backend.initialize().timeout(const Duration(seconds: 15));
        if (request != generation) return;
        _preparing = true;
        session.onFocus = _onFocus;
        if (!await session.begin(title)) throw PlaybackFocusUnavailable();
        if (request != generation) {
          await session.end();
          return;
        }
        looping = loop;
        loopEndBeat = endBeat;
        _loopFont = font;
        _loopParts = parts;
        _loopBpm = bpm;
        _loopStartBeat = startBeat;
        _loopGains = Map.of(gains);
        _loopEnabled = Set.of(enabled);
        final next = LiveScore(
          font,
          parts,
          bpm,
          startBeat,
          endBeat: endBeat,
          tailSeconds: loop ? 0 : 2,
        );
        for (var i = 0; i < parts.length; i++) {
          next.volume(
            parts[i],
            enabled.contains(i) ? (gains[parts[i]] ?? 1) : 0,
          );
        }
        score = next;
        final stream = backend.createStream();
        source = stream;
        dataEnded = false;
        reportedMillis = -1000;
        _fill();
        handle = backend.play(stream);
        if (paused) backend.pause(handle!, true);
        await backend.startOutput().timeout(const Duration(seconds: 5));
        if (request != generation) {
          await _release();
          return;
        }
        playing = true;
        _preparing = false;
        _lastConsumed = -1;
        _recoveryAttempts = 0;
        _progressClock
          ..reset()
          ..start();
        onProgress?.call(0, false);
        timer = Timer.periodic(
          const Duration(milliseconds: 25),
          (_) => _tick(),
        );
        await session.update(title, paused);
      } catch (_) {
        await _release();
        rethrow;
      }
    });
  }

  void _fill() {
    final stream = source, live = score;
    if (stream == null || live == null || dataEnded) return;
    // Only a quarter-second of future sound is generated, never a whole song.
    final queued = backend.queuedBytes(stream) ~/ 4;
    final desired = (LiveScore.sampleRate * 0.25).round();
    if (queued < desired) {
      final pcm = live.render(desired - queued);
      if (pcm.isNotEmpty) {
        backend.add(stream, pcm.buffer.asUint8List());
      }
    }
    if (live.ended && looping) {
      final next = LiveScore(
        _loopFont!,
        _loopParts!,
        _loopBpm,
        _loopStartBeat,
        endBeat: loopEndBeat,
        tailSeconds: 0,
      );
      for (var i = 0; i < _loopParts!.length; i++) {
        next.volume(
          _loopParts![i],
          _loopEnabled.contains(i) ? (_loopGains[_loopParts![i]] ?? 1) : 0,
        );
      }
      score = next;
      dataEnded = false;
      _fill();
      return;
    }
    if (live.ended) {
      dataEnded = true;
      backend.endData(stream);
    }
  }

  void _tick() {
    if (!playing || paused || source == null) return;
    try {
      _fill();
      final milliseconds = backend.consumedMillis(source!);
      final done = dataEnded && backend.queuedBytes(source!) == 0;
      if (milliseconds != _lastConsumed) {
        _lastConsumed = milliseconds;
        _recoveryAttempts = 0;
        _progressClock.reset();
      } else if (!done && _progressClock.elapsedMilliseconds >= 2000) {
        unawaited(recoverOutput(stalled: true));
      }
      if (done || milliseconds - reportedMillis >= 33) {
        reportedMillis = milliseconds;
        onProgress?.call(milliseconds / 1000, done);
      }
      if (done) unawaited(stop());
    } catch (error) {
      _fail(error);
    }
  }

  void volume(Part part, double value) => score?.volume(part, value);

  void pause() {
    if (handle == null || !playing) return;
    _resumeAfterFocus = false;
    final request = generation;
    final nextPaused = !paused;
    paused = nextPaused;
    onStateChanged?.call();
    unawaited(
      _enqueue(() async {
        if (request != generation || handle == null || paused != nextPaused) {
          return;
        }
        if (!nextPaused) {
          final allowed = await session.begin(title);
          if (request != generation || handle == null) return;
          if (!allowed) {
            paused = true;
            backend.pause(handle!, true);
            onStateChanged?.call();
            // Preserve the paused voice/position for a later Resume retry.
            onError?.call(PlaybackFocusUnavailable());
            return;
          }
        }
        if (request != generation || handle == null || paused != nextPaused) {
          return;
        }
        await backend.transitionPause(handle!, nextPaused);
        // A new tap/stop during the fade supersedes this UI/session update.
        // The queued next action still owns the same voice until release ends.
        if (request != generation || handle == null || paused != nextPaused) {
          return;
        }
        if (!nextPaused) {
          await backend.startOutput().timeout(const Duration(seconds: 5));
          _progressClock.reset();
          _recoveryAttempts = 0;
        }
        if (request == generation) await session.update(title, paused);
      }).catchError((Object error) {
        if (request == generation) _fail(error);
      }),
    );
  }

  void _onFocus(PlaybackFocus event) {
    if (event == PlaybackFocus.stop) {
      unawaited(stop());
      return;
    }
    if (!playing && !_preparing) return;
    final request = generation;
    if (event != PlaybackFocus.gained) {
      _resumeAfterFocus =
          event == PlaybackFocus.transientLoss &&
          (!paused || _resumeAfterFocus);
      paused = true;
      onStateChanged?.call();
      if (_preparing) {
        _pausePreparingVoice(true);
        return;
      }
      unawaited(
        _enqueue(() async {
          if (request != generation || handle == null || !paused) return;
          backend.pause(handle!, true);
          await session.update(title, true);
        }).catchError((Object error) {
          if (request == generation) _fail(error);
        }),
      );
    } else if (_resumeAfterFocus) {
      _resumeAfterFocus = false;
      paused = false;
      onStateChanged?.call();
      if (_preparing) {
        _pausePreparingVoice(false);
        return;
      }
      unawaited(
        _enqueue(() async {
          if (request != generation || handle == null || paused) return;
          backend.pause(handle!, false);
          await backend.startOutput().timeout(const Duration(seconds: 5));
          _progressClock.reset();
          if (request == generation) await session.update(title, paused);
        }).catchError((Object error) {
          if (request == generation) _fail(error);
        }),
      );
    }
  }

  /// Home/app switching alone must NOT pause. Only restart output if the
  /// existing voice should still be playing; never replay the song from zero.
  Future<void> recoverOutput({bool stalled = false}) {
    if (!playing || paused || handle == null) return Future.value();
    if (_recovery != null) return _recovery!;
    final request = generation;
    final task = _enqueue(() async {
      if (request != generation || !playing || paused || handle == null) return;
      if (!backend.valid(handle!) || (stalled && ++_recoveryAttempts > 2)) {
        throw StateError('Audio output stopped. Please play again.');
      }
      await backend.startOutput().timeout(const Duration(seconds: 5));
      _progressClock.reset();
    });
    _recovery = task
        .catchError((Object error) {
          if (request == generation) _fail(error);
        })
        .whenComplete(() {
          _recovery = null;
        });
    return _recovery!;
  }

  void _pausePreparingVoice(bool value) {
    try {
      if (handle != null) backend.pause(handle!, value);
    } catch (error) {
      _fail(error);
    }
  }

  void _fail(Object error) {
    unawaited(stop());
    onError?.call(error);
  }

  Future<void> stop() {
    generation++;
    playing = false;
    paused = false;
    _resumeAfterFocus = false;
    _preparing = false;
    timer?.cancel();
    timer = null;
    onStateChanged?.call();
    return _enqueue(_release);
  }

  Future<void> _release() async {
    playing = false;
    paused = false;
    _resumeAfterFocus = false;
    _preparing = false;
    timer?.cancel();
    timer = null;
    _progressClock.stop();
    final oldHandle = handle, oldSource = source;
    handle = null;
    source = null;
    score = null;
    looping = false;
    // Each resource has exactly one owner. Cleanup errors must not poison the
    // operation queue or leave the UI permanently in the playing/busy state.
    try {
      if (oldHandle != null) await backend.stop(oldHandle);
    } catch (_) {}
    try {
      if (oldSource != null) await backend.dispose(oldSource);
    } catch (_) {}
    await session.end();
  }
}
