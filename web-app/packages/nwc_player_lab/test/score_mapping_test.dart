import 'dart:ui' as ui;
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/score_painter.dart';
import 'package:nwc_player_lab/tempo_map.dart';
import 'package:nwc_player_lab/live_score.dart';

void main() {
  if (!File('packages/nwc_player_lab/test/fixtures/sample.nwc').existsSync() ||
      !File('packages/nwc_player_lab/test/fixtures/disney.nwc').existsSync()) {
    test('local score corpus', () {}, skip: 'Private regression scores are not published.');
    return;
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'landscape tiles contain exactly eight measures without repeated headers',
    (tester) async {
      final p =
          Part('name')
            ..length = 128
            ..keyChanges[32] = 'Bb,Eb,Ab';
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 720,
            height: 320,
            child: ScoreViewport(
              parts: [p],
              tempo: 157,
              scale: .334,
              continuous: true,
            ),
          ),
        ),
      );
      final tile = find.byType(ScoreTile).first;
      expect(tester.widget<ScoreTile>(tile).headerless, isTrue);
      expect(
        tester.getSize(tile).width,
        closeTo(8 * FullScore.barWidth * .334, 1e-6),
      );
      expect(
        scoreX(p, 8, 32, headerless: true) - FullScore.left,
        greaterThan(20),
      );
      expect(
        scoreX(p, 8, 63.75, headerless: true),
        lessThan(FullScore.left + 8 * FullScore.barWidth),
      );
      await tester.drag(find.byType(ScoreViewport), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  test('render landscape seam without clefs or name gaps', () async {
    final loader = FontLoader('ScoreMusic')
      ..addFont(rootBundle.load('packages/nwc_player_lab/assets/fonts/Bravura.otf'));
    await loader.load();
    final texts = FontLoader('ScoreText')
      ..addFont(rootBundle.load('packages/nwc_player_lab/assets/fonts/NotoSansKR.ttf'));
    await texts.load();
    final bytes = ByteData.sublistView(
      await File('packages/nwc_player_lab/test/fixtures/sample.nwc').readAsBytes(),
    );
    final p = parse(bytes.buffer.asUint8List()).first;
    final output = ui.PictureRecorder();
    final canvas = Canvas(output);
    for (final first in [0, 8]) {
      final recorder = ui.PictureRecorder();
      FullScore(
        [p],
        first,
        barsPerSystem: 8,
        headerless: true,
      ).paint(Canvas(recorder), const Size(2210, 185));
      final picture = recorder.endRecording();
      CachedScorePainter(
        picture,
        1,
        headerless: true,
      ).paint(canvas, const Size(1960, 185));
      canvas.translate(1960, 0);
      picture.dispose();
    }
    final picture = output.endRecording();
    final image = await picture.toImage(3920, 185);
    File('verification/landscape-seam-check.png').writeAsBytesSync(
      (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List(),
    );
    image.dispose();
    picture.dispose();
  });
  test(
    'Gale starts with bar one whole rest before bar two vocal entry',
    () async {
      final bytes = ByteData.sublistView(
        await File('packages/nwc_player_lab/test/fixtures/sample.nwc').readAsBytes(),
      );
      final p = parse(bytes.buffer.asUint8List()).first;
      expect(p.rests.first.beat, 0);
      expect(p.rests.first.duration, 4);
      expect(p.notes.first.beat, 4);
      expect(p.notes.first.lyric, '빠');
      final font = await rootBundle.load('packages/nwc_player_lab/assets/soundfonts/piano.sf2');
      final live = LiveScore(font, [p], 157, 0);
      final firstFrame = live.events.firstWhere((e) => e.on).frame;
      expect(firstFrame, (4 * 60 / 157 * LiveScore.sampleRate).round());
      expect(live.render(firstFrame).every((v) => v.abs() < 1e-7), isTrue);
      expect(live.render(2048).any((v) => v.abs() > .001), isTrue);
    },
  );
  test('playback paints a red rest during bar one', () async {
    final p =
        Part('test')
          ..length = 8
          ..rests.add(Note(0, 4, 0, 0)..dur = 'Whole');
    final beat = ValueNotifier<double?>(0);
    final recorder = ui.PictureRecorder();
    PlaybackOverlay(
      [[]],
      [p],
      0,
      1,
      beat,
    ).paint(Canvas(recorder), const Size(800, 185));
    final picture = recorder.endRecording();
    final image = await picture.toImage(800, 185);
    final pixels =
        (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List();
    var red = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i] > 180 &&
          pixels[i + 1] < 100 &&
          pixels[i + 2] < 100 &&
          pixels[i + 3] > 0) {
        red++;
      }
    }
    expect(red, greaterThan(10));
    image.dispose();
    picture.dispose();
    beat.dispose();
  });
  test(
    'Disney tempo changes at bars 42 and 84 convert beat/time both ways',
    () {
      final parts = parse(File('packages/nwc_player_lab/test/fixtures/disney.nwc').readAsBytesSync());
      final map = TempoMap(parts, 90);
      expect(map.rates, {0.0: 90.0, 164.0: 103.0, 332.0: 89.0});
      final at42 = 164 * 60 / 90;
      final at84 = at42 + 168 * 60 / 103;
      expect(map.secondsAt(164), closeTo(at42, 1e-8));
      expect(map.secondsAt(332), closeTo(at84, 1e-8));
      expect(map.beatAt(at84 + 60 / 89), closeTo(333, 1e-8));
      final middle = map.secondsAt(320);
      expect(
        map.beatAt(middle + map.secondsAt(336) - middle),
        closeTo(336, 1e-8),
      );
      expect(
        TempoMap(parts, 180).secondsAt(336),
        closeTo(map.secondsAt(336) / 2, 1e-8),
      );
    },
  );
  test(
    'sustained note spans tempo change with sample-accurate note off',
    () async {
      final p =
          Part('test')
            ..length = 166
            ..tempoChanges.addAll({0: 90, 164: 103})
            ..notes.add(Note(163, 2, 60, 0));
      final font = await rootBundle.load('packages/nwc_player_lab/assets/soundfonts/piano.sf2');
      final live = LiveScore(font, [p], 90, 163);
      final on = live.events.singleWhere((e) => e.program == null && e.on);
      final off = live.events.singleWhere((e) => e.program == null && !e.on);
      expect(on.frame, 0);
      expect(off.frame, ((60 / 90 + 60 / 103) * LiveScore.sampleRate).round());
      final after = LiveScore(font, [p], 90, 164);
      expect(
        after.events.singleWhere((e) => e.program == null && !e.on).frame,
        ((60 / 103) * LiveScore.sampleRate).round(),
      );
    },
  );

  test('fermata pause holds the boundary before the next tempo section', () {
    final p =
        Part('test')
          ..length = 12
          ..tempoChanges.addAll({0: 120, 8: 72})
          ..fermataPauses[8] = 2;
    final map = TempoMap([p], 120);

    expect(map.secondsAt(8), 6);
    expect(map.secondsAt(9), closeTo(6 + 60 / 72, .00001));
    expect(map.beatAt(4.5), closeTo(8, .00001));
    expect(map.beatAt(6), closeTo(8, .00001));
  });
  test('render key signature visual check', () async {
    final loader = FontLoader('ScoreMusic')
      ..addFont(rootBundle.load('packages/nwc_player_lab/assets/fonts/Bravura.otf'));
    await loader.load();
    final textLoader = FontLoader('ScoreText')
      ..addFont(rootBundle.load('packages/nwc_player_lab/assets/fonts/NotoSansKR.ttf'));
    await textLoader.load();
    final p = parse(File('packages/nwc_player_lab/test/fixtures/disney.nwc').readAsBytesSync()).first;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final first in [0, 8, 88]) {
      canvas.save();
      canvas.clipRect(const Rect.fromLTWH(0, 0, 2210, 185));
      FullScore(
        [p],
        first,
        barsPerSystem: 8,
      ).paint(canvas, const Size(2210, 185));
      canvas.restore();
      canvas.translate(0, 185);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(2210, 555);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(
      'verification/key-signature-check.png',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
    picture.dispose();
  });
  test('Disney key timeline and conventional staff positions', () {
    final p = parse(File('packages/nwc_player_lab/test/fixtures/disney.nwc').readAsBytesSync()).first;
    expect(p.timeSignature, '4/4');
    expect(p.keyAt(0), '');
    expect(p.keyAt(55), '');
    expect(p.keyAt(56), 'Bb,Eb,Ab');
    expect(p.keyAt(375), 'Bb,Eb,Ab');
    expect(p.keyAt(376), 'Bb,Eb,Ab,Db,Gb,Cb');
    expect(keyPositions('Bb,Eb,Ab,Db,Gb,Cb,Fb', 'Treble'), [
      0,
      3,
      -1,
      2,
      -2,
      1,
      -3,
    ]);
    expect(keyPositions('F#,C#,G#,D#,A#,E#,B#', 'Treble'), [
      4,
      1,
      5,
      2,
      -1,
      3,
      0,
    ]);
    expect(keyPositions('Bb,Eb,Ab', 'Bass'), [-2, 1, -3]);
    expect(
      scoreX(p, 8, 56),
      greaterThan(FullScore.left + 6 * FullScore.barWidth + 20),
    );
  });
  test(
    'Disney baritone 96 split stem keeps upper half note over moving quarters',
    () {
      final parts = parse(File('packages/nwc_player_lab/test/fixtures/disney.nwc').readAsBytesSync());
      final baritone = parts[6];
      final heads = baritone.notes.where((n) => n.beat == 382).toList();
      expect(heads.length, 2);
      final lower = heads.singleWhere((n) => n.pos == -3);
      final upper = heads.singleWhere((n) => n.pos == 2);
      expect(lower.duration, 1);
      expect(upper.duration, 2);
      expect(lower.opts, contains('Stem=Down'));
      expect(upper.opts, contains('Stem=Up'));
      expect(lower.pitch, 53);
      expect(upper.pitch, 61);
      expect(
        baritone.notes
            .where((n) => n.beat == 380)
            .where((n) => n.lyric == 'A')
            .length,
        1,
      );
      expect(upper.lyric, isEmpty);
      expect(baritone.notes.any((n) => n.beat == 383), isTrue);
    },
  );
  test(
    'NWC escapes and English syllables preserve apostrophes and skipping',
    () {
      expect(
        nwcString(r'''"I\'ve been\nNow I\'m here"'''),
        "I've been\nNow I'm here",
      );
      expect(nwcString(r'"quote\" pipe| slash\\"'), 'quote" pipe| slash\\');
      expect(lyricSyllables("watch-ing win-dows I've _ two_words -"), [
        'watch-',
        'ing',
        'win-',
        'dows',
        "I've",
        '_',
        'two_words',
        '-',
      ]);
    },
  );
  test(
    'Disney fixture reads all eight lyric parts and matches screenshot bars 7-9',
    () {
      final parts = parse(File('packages/nwc_player_lab/test/fixtures/disney.nwc').readAsBytesSync());
      expect(parts.length, 9);
      expect(
        parts
            .take(8)
            .every(
              (p) =>
                  p.lyrics.isNotEmpty && p.notes.any((n) => n.lyric.isNotEmpty),
            ),
        isTrue,
      );
      expect(
        parts.first.notes
            .where((n) => n.beat >= 24 && n.beat < 36)
            .map((n) => n.lyric)
            .toList(),
        [
          'All',
          'those',
          'days',
          'watch-',
          'ing',
          'from',
          'the',
          'win-',
          'dows',
          'All',
          'those',
          'years',
        ],
      );
      expect(parts.first.notes.any((n) => n.lyric == "I've"), isTrue);
      expect(
        parts[1].notes
            .where((n) => n.lyric.isNotEmpty)
            .take(3)
            .map((n) => n.lyric)
            .toList(),
        ['Now', "she's", 'here'],
      );
    },
  );
  testWidgets('playback keeps cached score picture and lazy tile count', (
    tester,
  ) async {
    final beat = ValueNotifier<double?>(null);
    final part =
        Part('테스트')
          ..length = 512
          ..notes.add(Note(0, 1, 71, 0)..dur = '4th');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 360,
          height: 400,
          child: ScoreViewport(
            parts: [part],
            tempo: 157,
            scale: .334,
            beatListenable: beat,
          ),
        ),
      ),
    );
    final finder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is CachedScorePainter,
    );
    final before =
        (tester.widget<CustomPaint>(finder.first).painter!
                as CachedScorePainter)
            .picture;
    expect(find.byType(ScoreTile).evaluate().length, lessThan(16));
    for (var i = 0; i < 30; i++) {
      beat.value = i / 30;
      await tester.pump(const Duration(milliseconds: 33));
    }
    final after =
        (tester.widget<CustomPaint>(finder.first).painter!
                as CachedScorePainter)
            .picture;
    expect(identical(before, after), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    beat.dispose();
  });
  testWidgets('split score viewport scrolls with fractional canvas scaling', (
    tester,
  ) async {
    final part = Part('테스트')..length = 512;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 360,
            height: 400,
            child: ScoreViewport(parts: [part], tempo: 157, scale: .334),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ScoreViewport), const Offset(-180, -100));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 720,
            height: 320,
            child: ScoreViewport(
              parts: [part],
              tempo: 157,
              scale: .334,
              continuous: true,
            ),
          ),
        ),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is CachedScorePainter,
      ),
      findsWidgets,
    );
    await tester.drag(find.byType(ScoreViewport), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  test(
    'eight-bar score paints active note red and repaints progress',
    () async {
      final part = Part('테스트')..notes.add(Note(0, 1, 71, 0)..dur = '4th');
      final normal = FullScore([part], 0, barsPerSystem: 8);
      final active = FullScore(
        normal.parts,
        0,
        barsPerSystem: 8,
        activeBeat: .5,
      );
      expect(active.shouldRepaint(normal), isTrue);
      final recorder = ui.PictureRecorder();
      active.paint(ui.Canvas(recorder), const ui.Size(2210, 185));
      final picture = recorder.endRecording();
      final image = await picture.toImage(2210, 185);
      final pixels =
          (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
      var reds = 0;
      for (var i = 0; i < pixels.length; i += 4) {
        if (pixels[i] > 180 && pixels[i + 1] < 100 && pixels[i + 2] < 100) {
          reds++;
        }
      }
      expect(reds, greaterThan(10));
      image.dispose();
      picture.dispose();
    },
  );
  test('imported plain NWC text uses its key and bass clef pitches', () {
    final score = Uint8List.fromList(
      utf8.encode(
        '!NoteWorthyComposer(2.75)\n|AddStaff|Name:"C"\n|Clef|Type:Treble\n|Key|Signature:|Tonic:C\n|TimeSig|Signature:Common\n|Note|Dur:4th|Pos:0\n|AddStaff|Name:"Bass"\n|Clef|Type:Bass\n|Note|Dur:4th|Pos:0\n',
      ),
    );
    final imported = parse(score);
    expect(imported.first.notes.first.pitch, 71);
    expect(imported[1].notes.first.pitch, 50);
    expect(() => parse(Uint8List.fromList([1, 2, 3])), throwsFormatException);
  });
  test('K-813/814/815 properties and all-system painting', () async {
    final bytes = ByteData.sublistView(
      await File('packages/nwc_player_lab/test/fixtures/sample.nwc').readAsBytes(),
    );
    final parts = parse(bytes.buffer.asUint8List());
    expect(parts.first.barStyles[224], 'Double');
    expect(parts.first.texts.single.value.replaceAll(' ', ''), '퍼커션구간');
    expect(parts.first.texts.single.beat, 360);
    expect(parts.last.notes.every((n) => n.head == 'x'), isTrue);
    final bass = parts[5];
    final ties =
        bass.notes
            .where((n) => n.beat >= 248 && n.beat < 256 && n.tie)
            .toList();
    expect(ties.length, 4);
    for (final n in ties) {
      expect(n.tieTo, isNotNull);
      expect(n.tieTo!.pos, n.pos);
      expect(n.tieTo!.pitch, n.pitch);
    }
    expect(
      bass.notes
          .where((n) => n.beat >= 288 && n.beat < 292 && n.accidental == 'b')
          .length,
      2,
    );
    for (var system = 0; system < 33; system++) {
      final recorder = ui.PictureRecorder();
      FullScore(
        parts,
        system * 4,
      ).paint(ui.Canvas(recorder), const ui.Size(1250, 1055));
      recorder.endRecording().dispose();
    }
  });
}
