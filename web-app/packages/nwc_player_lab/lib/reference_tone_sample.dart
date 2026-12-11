import 'dart:math' as math;
import 'package:dart_melty_soundfont/dart_melty_soundfont.dart';

/// One octave, C4–B4. This is the major-key reference, not a key-mode detector.
int referenceToneMidi(String name) {
  const notes = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
  final match = RegExp(r'^([A-G])([#b]?)$').firstMatch(name);
  if (match == null) throw ArgumentError.value(name, 'name');
  final offset =
      match[2] == '#'
          ? 1
          : match[2] == 'b'
          ? -1
          : 0;
  return 60 + (notes[match[1]]! + offset) % 12;
}

class ReferenceToneSample {
  const ReferenceToneSample(this.pcm, this.sampleRate, this.loopStartFrame);
  final Float32List pcm;
  final int sampleRate, loopStartFrame;
  double get loopStart => loopStartFrame / sampleRate;

  Uint8List toWav() {
    final bytes = Uint8List(44 + pcm.length * 2);
    final data = ByteData.sublistView(bytes);
    bytes.setRange(0, 4, 'RIFF'.codeUnits);
    bytes.setRange(8, 16, 'WAVEfmt '.codeUnits);
    bytes.setRange(36, 40, 'data'.codeUnits);
    data.setUint32(4, bytes.length - 8, Endian.little);
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    data.setUint32(40, pcm.length * 2, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      data.setInt16(
        44 + i * 2,
        (pcm[i].clamp(-1, 1) * 32767).round(),
        Endian.little,
      );
    }
    return bytes;
  }
}

/// Exact float samples from the bundled piano; no SoundFont parser on the UI
/// thread. Header: magic, version, sample rate, frames/note, sustain loop frame.
ReferenceToneSample referenceToneFromBank(ByteData data, int midi) {
  if (midi < 60 ||
      midi > 71 ||
      data.lengthInBytes < 20 ||
      data.getUint32(0, Endian.little) != 0x5443574e ||
      data.getUint32(4, Endian.little) != 1) {
    throw const FormatException('Invalid reference piano bank');
  }
  final rate = data.getUint32(8, Endian.little);
  final frames = data.getUint32(12, Endian.little);
  final loop = data.getUint32(16, Endian.little);
  if (rate != 22050 ||
      frames != 44100 ||
      loop >= frames ||
      data.lengthInBytes != 20 + 12 * frames * 4) {
    throw const FormatException('Invalid reference piano bank size');
  }
  final pcm = Float32List(frames);
  final offset = 20 + (midi - 60) * frames * 4;
  for (var i = 0; i < frames; i++) {
    pcm[i] = data.getFloat32(offset + i * 4, Endian.little);
  }
  return ReferenceToneSample(pcm, rate, loop);
}

/// Render the bundled acoustic piano, then crossfade a sustain loop. No repeated
/// piano attacks and no changes to the score's synthesizer, gains or transport.
Future<ReferenceToneSample?> renderReferenceTone(
  ByteData font,
  int midi,
  bool Function() cancelled,
) async {
  const rate = 22050;
  final synth = Synthesizer.loadByteData(
    font,
    SynthesizerSettings(
      sampleRate: rate,
      maximumPolyphony: 8,
      enableReverbAndChorus: false,
    ),
  );
  // Reference note only: +5.2 dB over the previous .55 setting.
  // Keep the note velocity/timbre and the score player's volume unchanged.
  synth.masterVolume = 1.0;
  synth.processMidiMessage(channel: 0, command: 0xC0, data1: 0, data2: 0);
  synth.noteOn(channel: 0, key: midi, velocity: 90);
  final pcm = Float32List(rate * 2);
  for (var offset = 0; offset < pcm.length;) {
    if (cancelled()) return null;
    final count = math.min(2048, pcm.length - offset);
    final left = Float32List(count), right = Float32List(count);
    synth.render(left, right);
    for (var i = 0; i < count; i++) {
      pcm[offset + i] = ((left[i] + right[i]) * .5).clamp(-.9, .9);
    }
    offset += count;
    await Future<void>.delayed(Duration.zero);
  }
  const loopStart = rate;
  const crossfade = rate ~/ 20;
  for (var i = 0; i < crossfade; i++) {
    final fraction = i / (crossfade - 1);
    final end = pcm.length - crossfade + i;
    pcm[end] = pcm[end] * (1 - fraction) + pcm[loopStart + i] * fraction;
  }
  return ReferenceToneSample(pcm, rate, loopStart + crossfade);
}
