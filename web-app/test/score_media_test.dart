import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/live_score.dart';
import 'package:nwc_player_lab/part_synthesizer.dart';
import 'package:nwc_player_lab/score_media_wav.dart';

final bank = ByteData.sublistView(File('packages/nwc_player_lab/assets/soundfonts/player.sf2').readAsBytesSync());
Part note(int key, int channel, int volume) => Part('test')
  ..midiChannel = channel ..midiVolume = volume ..length = 4
  ..notes.add(Note(0, 2, key, 0));

void main() {
  test('native-media WAV matches sample-accurate live audio, repeats have no release tail', () async {
    final p = note(36, 10, 40);
    LiveScore score() => LiveScore(bank, [p], 120, 0, endBeat: 2, tailSeconds: 0);
    final score1 = score(), bytes = (await scoreMediaWav(score1, () => false))!;
    expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
    expect(bytes.length, 44 + 2 * LiveScore.sampleRate);
    final pcm = score().render(LiveScore.sampleRate);
    final d = ByteData.sublistView(bytes);
    expect(d.getUint32(40, Endian.little), pcm.length * 2);
    expect([for (var i = 0; i < pcm.length; i++) d.getInt16(44 + i * 2, Endian.little)],
        orderedEquals(pcm.map((s) => (s * 32767).round())));
    expect(await scoreMediaWav(score(), () => true), isNull);
    expect(pcm.any((x) => x.abs() > .001), isTrue);
    final mute = score()..volume(p, 0);
    expect(mute.render(8192).every((x) => x == 0), isTrue);
  });
  test('quiet drum compensation respects mute, full-scale and identical melodic samples', () {
    final d = note(40, 10, 40);
    expect(partMidiVolume(d, 1), 57);
    expect(partMidiVolume(d, .5), 28);
    expect(partMidiVolume(d, 0), 0);
    expect(partMidiVolume(note(36, 10, 127), 1), 127);
    final piano = note(60, 1, 40);
    expect(partMidiVolume(piano, 1), 127);
    final legacy = ByteData.sublistView(File('packages/nwc_player_lab/assets/soundfonts/piano.sf2').readAsBytesSync());
    expect(LiveScore(bank, [piano], 120, 0).render(16384),
      orderedEquals(LiveScore(legacy, [piano], 120, 0).render(16384)));
  });
  final scorePath = Platform.environment['NWC_LOCAL_SCORE_FIXTURE'];
  final wavPath = Platform.environment['NWC_LOCAL_REFERENCE_WAV'];
  test('local-only drum reference: measure first 16 beats against previous release', () async {
    final parts = parse(File(scorePath!).readAsBytesSync());
    final drums = parts.singleWhere((p) => p.isPercussion);
    final live = LiveScore(bank, parts, parts.first.tempoChanges[0] ?? 120, 0, endBeat: 16);
    for (final p in parts) { live.volume(p, identical(p, drums) ? 1 : 0); }
    final revised = (await scoreMediaWav(live, () => false))!;
    final original = File(wavPath!).readAsBytesSync();
    expect(original.length, revised.length);
    double energy(Uint8List bytes) {
      final data = ByteData.sublistView(bytes);
      var sum = 0.0;
      var peak = 0;
      for (var i = 44; i < bytes.length; i += 2) {
        final n = data.getInt16(i, Endian.little);
        sum += n * n; peak = math.max(peak, n.abs());
      }
      expect(peak, inInclusiveRange(1, 31128));
      return sum;
    }
    final db = 10 * math.log(energy(revised) / energy(original)) / math.ln10;
    print('Drum solo RMS change over 16 beats: ${db.toStringAsFixed(2)} dB');
    expect(db, inInclusiveRange(5.5, 9.6));
  }, skip: scorePath == null || wavPath == null);
}
