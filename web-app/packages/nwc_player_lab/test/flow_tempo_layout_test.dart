import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart' show parse, displayScore;
import 'package:nwc_player_lab/score_painter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [('ScoreMusic', 'Bravura.otf'), ('ScoreText', 'NotoSansKR.ttf')]) {
      final loader = FontLoader(font.$1)..addFont(rootBundle.load('packages/nwc_player_lab/assets/fonts/${font.$2}'));
      await loader.load();
    }
  });

  Future<Uint8List> markingPixels(String? flow, {bool tempoChange = false, String? cue, bool end = false}) async {
    final part = parse(Uint8List.fromList(utf8.encode([
      '!NoteWorthyComposer(2.75)', '|AddStaff|Name:"Voice"', '|Tempo|Tempo:60',
      '|Note|Dur:Whole|Pos:0', '|Bar',
      if (flow != null) '|Flow|Style:$flow|Pos:6',
      if (tempoChange) '|Tempo|Tempo:100',
      if (!end && cue != null) '|Text|Text:"$cue"|Font:StaffItalic|Pos:14',
      '|Note|Dur:Whole|Pos:0',
      if (end && cue != null) '|Text|Text:"$cue"|Font:StaffItalic|Pos:14|Justify:Right',
      '|Bar', '!NoteWorthyComposer-End',
    ].join('\n')))).single;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..translate(-FullScore.left - (end ? FullScore.barWidth - 110 : 0), 0);
    FullScore([displayScore(part)], 1, tempo: 60, barsPerSystem: 1, headerless: true)
        .paint(canvas, const ui.Size(600, 160));
    final picture = recorder.endRecording();
    final image = await picture.toImage(150, 45);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    picture.dispose();
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  }

  Set<int> addedInkColumns(Uint8List before, Uint8List after) => {
    for (var i = 0; i < after.length; i += 4)
      if (before[i] - after[i] > 60) i ~/ 4 % 150,
  };

  for (final sign in ['Segno', 'Coda']) {
    test('$sign and a simultaneous tempo change have separate visible ink', () async {
      final plain = await markingPixels(null);
      final signOnly = await markingPixels(sign);
      final both = await markingPixels(sign, tempoChange: true);
      final signX = addedInkColumns(plain, signOnly).toList()..sort();
      final tempoX = addedInkColumns(signOnly, both).toList()..sort();
      expect(signX, isNotEmpty);
      expect(tempoX, isNotEmpty);
      expect(tempoX.first, greaterThan(signX.last));
    });
  }
  for (final end in [true, false]) {
    test('a high NWC cue has visible ink at the ${end ? "end" : "start"} of its measure', () async {
      final empty = await markingPixels(null, end:end);
      final marks = await markingPixels(null, cue:'강조', end:end);
      expect(addedInkColumns(empty, marks).length, greaterThan(8));
    });
  }
}
