import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart' show Note, Part, displayScore;
import 'package:nwc_player_lab/score_painter.dart' show FullScore, scoreX;

// Isolate the flag or the rest. Moving other notes and bar lines should not
// change its shape when the renderer stretches a pickup to its display width.
Future<Uint8List> symbol(String written, double beats, double barBeats,
    {bool rest = false, bool up = true, bool dotZone = false}) async {
  final staff = Part('Voice')..length = barBeats;
  staff.barStarts.add(barBeats);
  final event = Note(0, beats, 71, 0)
    ..dur = written
    ..opts = up ? 'Stem=Up' : 'Stem=Down';
  (rest ? staff.rests : staff.notes).add(event);
  final display = displayScore(staff);
  final x = scoreX(display, 0, 0, headerless: true);
  final left = rest ? x - 7 : x + (up ? 5 : -5) + 2;
  final top = dotZone ? 60.0 : rest ? 40.0 : up ? 10.0 : 72.0;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(2)..translate(-left, -top);
  FullScore([display], 0, barsPerSystem: 1, headerless: true)
      .paint(canvas, const ui.Size(650, 180));
  final picture = recorder.endRecording();
  final image = await picture.toImage(rest || dotZone ? 44 : 25, dotZone ? 8 : rest ? 96 : 94);
  try {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [('ScoreMusic', 'Bravura.otf'), ('ScoreText','NotoSansKR.ttf')]) {
      final loader = FontLoader(font.$1)
        ..addFont(rootBundle.load('packages/nwc_player_lab/assets/fonts/${font.$2}'));
      await loader.load();
    }
  });
  const durations = {'4th': 1.0, '8th': .5, '16th': .25, '32nd': .125, '64th': .0625};
  for (final rest in [false, true]) {
    test('${rest ? 'rest glyphs' : 'note flags'} preserve written duration at every display scale', () async {
      for (final up in rest ? [true] : [true, false]) {
        final shapes = <Uint8List>[];
        for (final entry in durations.entries) {
          final normal = await symbol(entry.key, entry.value, 4, rest: rest, up: up);
          for (final length in [1.0, 6.0]) {
            expect(await symbol(entry.key, entry.value, length, rest: rest, up: up),
                orderedEquals(normal), reason: '${entry.key}, bar length $length, stem up $up');
          }
          for (final other in shapes) {
            expect(normal, isNot(orderedEquals(other)), reason: 'Distinct shape for ${entry.key}');
          }
          shapes.add(normal);
        }
      }
    });
  }
  test('dotted eighth and triplet quarter keep their own flags', () async {
    expect(await symbol('8th,Dotted', .75, 1), orderedEquals(await symbol('8th', .5, 4)));
    expect(await symbol('4th,Triplet', 2/3, 4), orderedEquals(await symbol('4th', 1, 4)));
  });
  test('the pickup augmentation dot has clear space to the right of the flag', () async {
    final bare = await symbol('8th', .5, 1, dotZone: true);
    final dotted = await symbol('8th,Dotted', .75, 1, dotZone: true);
    final flagColumns = <int>[], dotColumns = <int>[];
    for (var i = 0; i < bare.length; i += 4) {
      if (bare[i] < 128) flagColumns.add(i ~/ 4 % 44);
      if (bare[i] - dotted[i] > 80) dotColumns.add(i ~/ 4 % 44);
    }
    expect(flagColumns, isNotEmpty);
    expect(dotColumns, isNotEmpty);
    flagColumns.sort();
    dotColumns.sort();
    expect(dotColumns.first - flagColumns.last, greaterThanOrEqualTo(4));
  });
}
