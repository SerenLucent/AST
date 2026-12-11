import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/live_score.dart';

void main() {
  test('range playback clips notes at the requested end beat', () {
    final part = Part('S')..length = 16;
    for (var beat = 0.0; beat < 16; beat++) {
      part.notes.add(Note(beat, 1, 60, 0));
    }
    final font = ByteData.sublistView(
      File('packages/nwc_player_lab/assets/soundfonts/piano.sf2').readAsBytesSync(),
    );
    final score = LiveScore(font, [part], 60, 4, endBeat: 8, tailSeconds: 0);
    expect(score.timeline.single.$1.from, 4);
    expect(score.timeline.single.$1.to, 8);
    expect(score.durationSeconds, closeTo(4, .001));
    expect(score.events.where((event) => event.on).length, 4);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test('sample-clock playback passes 30s with bounded PCM blocks', () async {
    final font = await rootBundle.load('packages/nwc_player_lab/assets/soundfonts/piano.sf2');
    final part = Part('piano')..length = 42;
    // Notes after 30 seconds must still be dispatched.
    part.notes.add(Note(31, 1, 60, 0)..dur = '4th');
    final live = LiveScore(font, [part], 60, 0);
    expect(live.endFrame, 44 * LiveScore.sampleRate);
    var heardLate = false;
    while (!live.ended) {
      final pcm = live.render(2048);
      expect(pcm.length, lessThanOrEqualTo(2048));
      if (live.frame > 31 * LiveScore.sampleRate &&
          pcm.any((s) => s.abs() > 0.001)) {
        heardLate = true;
      }
    }
    expect(heardLate, isTrue);
    expect(live.eventIndex, live.events.length);
    expect(live.render(2048), isEmpty);
  });
  test(
    'live channel mute affects later blocks without restarting score',
    () async {
      final font = await rootBundle.load('packages/nwc_player_lab/assets/soundfonts/piano.sf2');
      final part = Part('piano')..length = 4;
      part.notes.add(Note(2, 1, 60, 0)..dur = '4th');
      final live = LiveScore(font, [part], 60, 0);
      live.render(LiveScore.sampleRate);
      final before = live.frame;
      live.volume(part, 0);
      expect(live.frame, before);
      final silent = live.render(LiveScore.sampleRate * 3);
      expect(silent.every((s) => s == 0), isTrue);
    },
  );
}
