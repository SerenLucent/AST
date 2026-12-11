import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/reference_tone.dart';
import 'package:nwc_player_lab/reference_tone_backend.dart';
import 'package:nwc_player_lab/reference_tone_sample.dart';

class FakeToneBackend implements ReferenceToneBackend {
  int preparations = 0;
  @override
  Future<void> prepare(ReferenceToneSample sample) async {
    preparations++;
  }

  int starts = 0, unlocks = 0, disposals = 0;
  bool sounding = false;
  Completer<void>? loading;
  @override
  void unlock() {
    unlocks++;
  }

  @override
  Future<void> play(
    ReferenceToneSample sample,
    bool Function() cancelled,
  ) async {
    if (loading != null) await loading!.future;
    if (!cancelled()) {
      starts++;
      sounding = true;
    }
  }

  @override
  Future<void> stop() async {
    sounding = false;
  }

  @override
  Future<void> dispose() async {
    disposals++;
    sounding = false;
  }
}

void main() {
  final sample = ReferenceToneSample(
    Float32List.fromList([0, .2, -.2, 0]),
    22050,
    1,
  );
  final font = ByteData(1);
  test(
    'silent preparation caches the note, without playing or unlocking audio',
    () async {
      final backend = FakeToneBackend();
      var renders = 0;
      final player = ReferenceTonePlayer(
        backend: backend,
        renderer: (_, __, ___) async {
          renders++;
          return sample;
        },
      );
      await Future.wait([player.prepare(font, 'C'), player.prepare(font, 'C')]);
      expect(renders, 1);
      expect(backend.preparations, 1);
      expect(backend.starts, 0);
      expect(backend.unlocks, 0);
      expect(backend.sounding, false);
      await player.start(font, 'C');
      expect(renders, 1);
      expect(backend.sounding, true);
      await player.stop();
      expect(backend.sounding, false);
      await player.prepare(font, 'D');
      expect(renders, 2);
      expect(backend.starts, 1);
      await player.start(font, 'D');
      expect(renders, 2);
      await player.dispose();
    },
  );
  test('release during preparation cannot start a delayed note', () async {
    final backend = FakeToneBackend();
    final pending = Completer<ReferenceToneSample?>();
    final player = ReferenceTonePlayer(
      backend: backend,
      renderer: (_, __, ___) => pending.future,
    );
    final prepared = player.prepare(font, 'C');
    final start = player.start(font, 'C');
    final stop = player.stop();
    pending.complete(sample);
    await Future.wait([prepared, start, stop]);
    expect(backend.starts, 0);
    expect(backend.sounding, false);
    await player.dispose();
  });
  test(
    'prebuilt bank preserves all twelve piano pitches and original PCM',
    () async {
      final data = ByteData.sublistView(
        await File('packages/nwc_player_lab/assets/reference_tones/piano.bin').readAsBytes(),
      );
      for (var midi = 60; midi <= 71; midi++) {
        final note = referenceToneFromBank(data, midi);
        expect(note.pcm.length, 44100);
        expect(note.sampleRate, 22050);
        expect(note.pcm.every((v) => v.isFinite && v.abs() <= .901), true);
        final peak = note.pcm.fold(0.0, (value, sample) => max(value, sample.abs()));
        expect(peak, inInclusiveRange(.14, .18),
            reason: 'All 12 reference notes must use the louder, unclipped bank');
        expect(
          note.pcm.take(1102).any((v) => v.abs() > .01),
          true,
          reason: 'Audible attack in first 50ms for MIDI $midi',
        );
      }
      final source = ByteData.sublistView(
        await File('packages/nwc_player_lab/assets/soundfonts/player.sf2').readAsBytes(),
      );
      final original = (await renderReferenceTone(source, 69, () => false))!;
      final bundled = referenceToneFromBank(data, 69);
      expect(bundled.pcm, orderedEquals(original.pcm));
      expect(bundled.loopStartFrame, original.loopStartFrame);
      expect(
        () => referenceToneFromBank(ByteData(2), 60),
        throwsFormatException,
      );
    },
  );
  test('all spelled reference notes use the intended C4–B4 pitch class', () {
    const expected = {
      'C': 60,
      'D': 62,
      'E': 64,
      'F': 65,
      'G': 67,
      'A': 69,
      'B': 71,
      'Cb': 71,
      'C#': 61,
      'Db': 61,
      'Eb': 63,
      'F#': 66,
      'Gb': 66,
      'Ab': 68,
      'Bb': 70,
    };
    for (final item in expected.entries) {
      expect(referenceToneMidi(item.key), item.value);
    }
    expect(() => referenceToneMidi('Am'), throwsArgumentError);
  });
  test('release while rendering never starts a late sound', () async {
    final backend = FakeToneBackend();
    final rendered = Completer<ReferenceToneSample?>();
    final player = ReferenceTonePlayer(
      backend: backend,
      renderer: (_, __, ___) => rendered.future,
    );
    final start = player.start(font, 'C');
    expect(backend.unlocks, 1);
    await player.stop();
    rendered.complete(sample);
    await start;
    expect(backend.starts, 0);
    await player.dispose();
  });
  test(
    'release during backend initialization cancels before sound starts',
    () async {
      final backend = FakeToneBackend()..loading = Completer<void>();
      final player = ReferenceTonePlayer(
        backend: backend,
        renderer: (_, __, ___) async => sample,
      );
      final start = player.start(font, 'C');
      await Future<void>.delayed(Duration.zero);
      final stopped = player.stop();
      backend.loading!.complete();
      await Future.wait([start, stopped]);
      expect(backend.starts, 0);
      expect(backend.sounding, false);
      await player.dispose();
    },
  );
  test(
    'held note stays active; release stops only this player; cache is bounded by pitch',
    () async {
      final backend = FakeToneBackend();
      var renders = 0;
      final player = ReferenceTonePlayer(
        backend: backend,
        renderer: (_, __, ___) async {
          renders++;
          return sample;
        },
      );
      await player.start(font, 'C');
      expect(backend.sounding, true);
      await player.stop();
      expect(backend.sounding, false);
      await player.start(font, 'C');
      expect(renders, 1);
      await player.stop();
      await player.start(font, 'D');
      expect(renders, 2);
      await player.dispose();
      await player.start(font, 'E');
      expect(backend.starts, 3);
      expect(backend.disposals, 1);
    },
  );
  test(
    'bundled piano renders audible, unclipped, tuned and smoothly looped PCM',
    () async {
      final data = await File('packages/nwc_player_lab/assets/soundfonts/player.sf2').readAsBytes();
      final rendered =
          (await renderReferenceTone(
            ByteData.sublistView(data),
            69,
            () => false,
          ))!;
      expect(rendered.pcm.length, 44100);
      expect(rendered.pcm.every((v) => v.isFinite && v.abs() <= .901), true);
      final energy = rendered.pcm
          .skip(22050)
          .fold(0.0, (sum, v) => sum + v * v);
      expect(energy, greaterThan(.01));
      expect(
        (rendered.pcm.last - rendered.pcm[rendered.loopStartFrame]).abs(),
        lessThan(.03),
      );
      double spectral(double hz) {
        var re = 0.0, im = 0.0;
        for (var i = 4096; i < 20480; i++) {
          final phase = 2 * pi * hz * i / rendered.sampleRate;
          re += rendered.pcm[i] * cos(phase);
          im += rendered.pcm[i] * sin(phase);
        }
        return re * re + im * im;
      }

      expect(spectral(440), greaterThan(spectral(415.3) * 5));
      expect(spectral(440), greaterThan(spectral(466.2) * 5));
      final wav = rendered.toWav();
      expect(String.fromCharCodes(wav.take(4)), 'RIFF');
      expect(wav.length, 44 + rendered.pcm.length * 2);
      expect(
        await renderReferenceTone(ByteData.sublistView(data), 60, () => true),
        isNull,
      );
    },
  );
}
