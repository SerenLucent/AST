import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'live_player.dart' as incremental;
import 'live_score.dart';
import 'main.dart' show Part;
import 'score_media_wav.dart';

// AST keeps its existing host-level access logging; no standalone NWC collector.

@JS('nwcMedia.prime')
external void _prime();
@JS('nwcMedia.attach')
external void _attach(JSString title, JSBoolean loop, JSFunction update);
@JS('nwcMedia.load')
external JSPromise<JSAny?> _load(JSUint8Array wav, JSBoolean preservePosition);
@JS('nwcMedia.toggle')
external void _toggle();
@JS('nwcMedia.clear')
external void _clear();

class LivePlayer {
  void Function(double seconds, bool ended)? onProgress;
  void Function(Object error)? onError;
  void Function()? onStateChanged;
  bool playing = false, paused = false;
  int _generation = 0, _mix = 0;
  Timer? _debounce;
  LiveScore? _clock;
  LiveScore Function()? _newMix;
  final _levels = <Part, double>{};
  incremental.LivePlayer? _longScore;

  Future<void> recoverOutput() async {
    await _longScore?.recoverOutput();
  }

  void prepareGesture() => _prime();
  double beatAt(double seconds) =>
      _longScore?.beatAt(seconds) ?? _clock?.beatAtSeconds(seconds) ?? 0;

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
    final request = ++_generation;
    _levels.clear();
    for (var i = 0; i < parts.length; i++) {
      _levels[parts[i]] = enabled.contains(i) ? (gains[parts[i]] ?? 1) : 0;
    }
    LiveScore createMix() {
      final score = LiveScore(
        font,
        parts,
        bpm,
        startBeat,
        endBeat: endBeat,
        tailSeconds: loop ? 0 : 2,
      );
      _levels.forEach(score.volume);
      return score;
    }

    final first = createMix();
    if (first.endFrame > maxMediaFrames) {
      _clear();
      final player = _longScore = incremental.LivePlayer();
      player.onStateChanged = () {
        if (request != _generation) return;
        playing = player.playing;
        paused = player.paused;
        onStateChanged?.call();
      };
      player.onProgress = (seconds, ended) {
        if (request != _generation) return;
        if (ended) {
          playing = false;
          paused = false;
        }
        onProgress?.call(seconds, ended);
      };
      player.onError = (e) {
        if (request != _generation) return;
        playing = paused = false;

        onError?.call(e);
      };
      await player.play(
        font,
        parts,
        bpm,
        startBeat,
        gains,
        enabled,
        title: title,
        endBeat: endBeat,
        loop: loop,
      );
      if (request == _generation) {
        playing = player.playing;
      }
      return;
    }
    _clock = first;
    _newMix = createMix;
    try {
      var revision = _mix;
      var wav = await scoreMediaWav(
        first,
        () => request != _generation || revision != _mix,
      );
      // A slider can be touched even while the first rendition is preparing.
      while (request == _generation && revision != _mix) {
        revision = _mix;
        wav = await scoreMediaWav(
          createMix(),
          () => request != _generation || revision != _mix,
        );
      }
      if (wav == null || request != _generation) return;
      void event(JSString type, JSNumber position, JSBoolean isPaused) {
        if (request != _generation) return;
        final kind = type.toDart;
        if (kind == 'error') {
          unawaited(stop());
          onError?.call(StateError('Audio playback failed'));
          return;
        }
        if (kind == 'ended') {
          playing = paused = false;
          onProgress?.call(position.toDartDouble, true);
          unawaited(stop());
          return;
        }
        final changed = paused != isPaused.toDart;
        paused = isPaused.toDart;
        onProgress?.call(position.toDartDouble, false);
        if (changed) onStateChanged?.call();
      }

      _attach(title.toJS, loop.toJS, event.toJS);
      await _load(wav.toJS, false.toJS).toDart;
      if (request == _generation) {
        playing = true;
        if (revision != _mix) _scheduleMix();
      }
    } catch (_) {
      if (request != _generation) return;
      await stop();
      rethrow;
    }
  }

  void volume(Part part, double value) {
    if (_longScore != null) {
      _longScore!.volume(part, value);
      return;
    }
    if (_newMix == null || _levels[part] == value) return;
    _levels[part] = value;
    _mix++;
    if (playing) _scheduleMix();
  }

  void _scheduleMix() {
    _debounce?.cancel();
    final request = _generation, revision = _mix;
    bool stale() => request != _generation || revision != _mix;
    _debounce = Timer(const Duration(milliseconds: 140), () async {
      if (stale() || !playing) return;
      try {
        final wav = await scoreMediaWav(_newMix!(), stale);
        if (wav != null && !stale()) await _load(wav.toJS, true.toJS).toDart;
      } catch (e) {
        if (!stale()) onError?.call(e);
      }
    });
  }

  void pause() {
    if (!playing) return;
    if (_longScore != null) {
      _longScore!.pause();
      paused = _longScore!.paused;

      return;
    }
    _toggle();
  }

  Future<void> stop() async {
    _generation++;
    _mix++;
    _debounce?.cancel();
    _clock = null;
    _newMix = null;
    playing = paused = false;
    _clear();
    final old = _longScore;
    _longScore = null;
    if (old != null) {
      await old.stop();
    }
  }
}
