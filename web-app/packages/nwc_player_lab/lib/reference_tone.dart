import 'package:flutter/services.dart';
import 'reference_tone_backend.dart';
import 'reference_tone_native.dart'
    if (dart.library.js_interop) 'reference_tone_web.dart';
import 'reference_tone_sample.dart';
export 'reference_tone_sample.dart' show referenceToneMidi;

typedef ReferenceToneRenderer =
    Future<ReferenceToneSample?> Function(
      ByteData font,
      int midi,
      bool Function() cancelled,
    );

class ReferenceTonePlayer {
  /// The piano bank is generated at build time, not synthesized on a tap.
  factory ReferenceTonePlayer.bundled({required String asset}) {
    Future<ByteData>? bank;
    return ReferenceTonePlayer(
      renderer: (_, midi, cancelled) async {
        final data = await (bank ??= rootBundle.load(asset));
        if (cancelled()) return null;
        return referenceToneFromBank(data, midi);
      },
    );
  }
  ReferenceTonePlayer({
    ReferenceToneBackend? backend,
    ReferenceToneRenderer renderer = renderReferenceTone,
  }) : _backend = backend ?? createReferenceToneBackend(),
       _renderer = renderer;
  final ReferenceToneBackend _backend;
  final ReferenceToneRenderer _renderer;
  final _samples = <int, ReferenceToneSample>{};
  final _preparations = <int, Future<void>>{};
  ByteData? _font;
  Future<void> _tail = Future<void>.value();
  int _generation = 0;
  bool _disposed = false;

  void _selectFont(ByteData font) {
    if (!identical(_font, font)) {
      _font = font;
      _samples.clear();
      _preparations.clear();
    }
  }

  Future<void> prepare(ByteData font, String note) {
    if (_disposed) return Future.value();
    _selectFont(font);
    final midi = referenceToneMidi(note);
    return _preparations[midi] ??= _prepare(font, midi);
  }

  Future<void> _prepare(ByteData font, int midi) async {
    bool cancelled() => _disposed || !identical(font, _font);
    try {
      final sample = _samples[midi] ?? await _renderer(font, midi, cancelled);
      if (sample == null || cancelled()) return;
      _samples[midi] = sample;
      await _enqueue(() async {
        if (!cancelled()) await _backend.prepare(sample);
      });
    } finally {
      if (identical(font, _font)) _preparations.remove(midi);
    }
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> start(ByteData font, String note) async {
    if (_disposed) return;
    final request = ++_generation;
    bool cancelled() => _disposed || request != _generation;
    _backend.unlock();
    _selectFont(font);
    final midi = referenceToneMidi(note);
    final preparation = _preparations[midi];
    if (preparation != null) await preparation;
    if (cancelled()) return;
    final sample = _samples[midi] ?? await _renderer(font, midi, cancelled);
    if (sample == null || cancelled()) return;
    _samples[midi] = sample;
    await _enqueue(() async {
      if (cancelled()) return;
      await _backend.stop();
      if (!cancelled()) await _backend.play(sample, cancelled);
    });
  }

  Future<void> stop() {
    _generation++; // Cancels even a still-rendering or still-loading note.
    return _enqueue(_backend.stop);
  }

  Future<void> dispose() async {
    _disposed = true;
    await stop();
    await _enqueue(_backend.dispose);
    _samples.clear();
    _font = null;
  }
}
