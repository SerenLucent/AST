import 'dart:js_interop';
import 'reference_tone_backend.dart';
import 'reference_tone_sample.dart';

@JS('AudioContext')
extension type _Context._(JSObject _) implements JSObject {
  external factory _Context();
  external JSPromise<JSAny?> resume();
  external JSPromise<JSAny?> close();
  external double get currentTime;
  external JSObject get destination;
  external _Buffer createBuffer(int channels, int length, int rate);
  external _Source createBufferSource();
  external _Gain createGain();
}
extension type _Buffer(JSObject _) implements JSObject {
  external void copyToChannel(JSFloat32Array data, int channel);
}
extension type _Source(JSObject _) implements JSObject {
  external set buffer(_Buffer value);
  external set loop(bool value);
  external set loopStart(double value);
  external void connect(JSObject node);
  external void disconnect();
  external void start();
  external void stop([double when]);
}
extension type _Gain(JSObject _) implements JSObject {
  external _Param get gain;
  external void connect(JSObject node);
  external void disconnect();
}
extension type _Param(JSObject _) implements JSObject {
  external void setValueAtTime(double value, double time);
  external void linearRampToValueAtTime(double value, double time);
}
@JS('window.addEventListener')
external void _listen(JSString event, JSFunction callback);
@JS('window.removeEventListener')
external void _unlisten(JSString event, JSFunction callback);
@JS('document.addEventListener')
external void _documentListen(JSString event, JSFunction callback);
@JS('document.removeEventListener')
external void _documentUnlisten(JSString event, JSFunction callback);
@JS('document.hidden')
external bool get _hidden;
@JS('document.hasFocus')
external bool _hasFocus();

ReferenceToneBackend createReferenceToneBackend() => _WebReferenceTone();

class _WebReferenceTone implements ReferenceToneBackend {
  _Context? _context;
  Future<JSAny?>? _resume;
  _Source? _source;
  _Gain? _gain;
  int _epoch = 0;
  bool _listening = false;
  @override
  Future<void> prepare(ReferenceToneSample sample) async {
    // Asset/PCM preparation is enough here. Creating/resuming AudioContext
    // before a user gesture would violate autoplay and could steal focus.
  }
  late final _blur =
      ((JSAny? _) {
        stop();
      }).toJS;
  late final _visibility =
      ((JSAny? _) {
        if (_hidden) stop();
      }).toJS;
  @override
  void unlock() {
    final context = _context ??= _Context();
    // Resume here, not after the asynchronous SoundFont work (autoplay policy).
    _resume = context.resume().toDart;
    // Attach a handler immediately; play() still awaits the same result.
    _resume!.catchError((Object _) => null);
    if (!_listening) {
      _listening = true;
      _listen('blur'.toJS, _blur);
      _listen('pagehide'.toJS, _blur);
      _documentListen('visibilitychange'.toJS, _visibility);
    }
  }

  @override
  Future<void> play(
    ReferenceToneSample sample,
    bool Function() cancelled,
  ) async {
    final epoch = _epoch;
    await _resume;
    if (cancelled() || epoch != _epoch || _hidden || !_hasFocus()) return;
    final context = _context!;
    final buffer = context.createBuffer(
      1,
      sample.pcm.length,
      sample.sampleRate,
    );
    buffer.copyToChannel(sample.pcm.toJS, 0);
    final gain = context.createGain();
    final source = context.createBufferSource();
    source.buffer = buffer;
    source.loop = true;
    source.loopStart = sample.loopStart;
    gain.connect(context.destination);
    source.connect(gain);
    _gain = gain;
    _source = source;
    source.start();
  }

  @override
  Future<void> stop() async {
    _epoch++;
    final source = _source, gain = _gain, context = _context;
    _source = null;
    _gain = null;
    if (source == null || context == null) return;
    final now = context.currentTime;
    gain?.gain.setValueAtTime(1, now);
    gain?.gain.linearRampToValueAtTime(0, now + .025);
    source.stop(now + .03);
    await Future<void>.delayed(const Duration(milliseconds: 35));
    source.disconnect();
    gain?.disconnect();
  }

  @override
  Future<void> dispose() async {
    await stop();
    if (_listening) {
      _unlisten('blur'.toJS, _blur);
      _unlisten('pagehide'.toJS, _blur);
      _documentUnlisten('visibilitychange'.toJS, _visibility);
      _listening = false;
    }
    final context = _context;
    _context = null;
    if (context != null) await context.close().toDart;
  }
}
