import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/repeat_plan.dart';
import 'package:nwc_player_lab/live_score.dart';

void main() {
  test(
    'first ending skipped on second pass and display jumps to repeat start',
    () {
      final p = Part('Test')..length = 20;
      p.barStyles.addAll({4: 'MasterRepeatOpen', 12: 'MasterRepeatClose'});
      p.endings.addAll({8: '1', 12: '2'});
      p.notes.addAll([
        Note(4, 1, 60, 0),
        Note(8, 1, 62, 0),
        Note(12, 1, 64, 0),
      ]);
      final plan = repeatPlan([p], 0);
      expect(plan.map((s) => [s.from, s.to]), [
        [0, 12],
        [4, 8],
        [12, 20],
      ]);
      final live = LiveScore(
        ByteData.sublistView(
          File('packages/nwc_player_lab/assets/soundfonts/piano.sf2').readAsBytesSync(),
        ),
        [p],
        120,
        0,
      );
      expect(live.events.where((e) => e.on).map((e) => e.key), [
        60,
        62,
        60,
        64,
      ]);
      expect(live.beatAtSeconds(6), 4);
      expect(live.beatAtSeconds(8), 12);
    },
  );
  test('repeat ending on last bar repeats exactly once', () {
    final p = Part('Test')..length = 12;
    p.barStyles.addAll({4: 'MasterRepeatOpen', 12: 'MasterRepeatClose'});
    expect(repeatPlan([p], 0).map((s) => [s.from, s.to]), [
      [0, 12],
      [4, 12],
    ]);
  });
  test('D.S. al Coda returns to Segno then jumps from To Coda to Coda', () {
    final p = Part('Test')..length = 200;
    p.flowChanges.addAll({
      4: ['Segno'],
      188: ['DSalCoda', 'ToCoda'],
      192: ['Coda'],
    });

    expect(repeatPlan([p], 0).map((s) => [s.from, s.to]), [
      [0, 188],
      [4, 188],
      [192, 200],
    ]);
  });
  test(
    'Stairs Not Elevator follows bars 1-47, 2-47, then Coda to end',
    () {
      final zip = ZipDecoder().decodeBytes(
        File('D:/My/NWC.zip').readAsBytesSync(),
      );
      final entry = zip.firstWhere(
        (e) => e.name.endsWith('/계단 말고 엘리베이터_SATRB.nwc'),
      );
      final parts = parse(Uint8List.fromList(entry.content as List<int>));
      final p = parts.first;
      final segno =
          p.flowChanges.entries
              .firstWhere((e) => e.value.contains('Segno'))
              .key;
      final ds =
          p.flowChanges.entries
              .firstWhere((e) => e.value.contains('DSalCoda'))
              .key;
      final coda =
          p.flowChanges.entries.firstWhere((e) => e.value.contains('Coda')).key;
      final plan = repeatPlan(parts, 0);

      expect(coda, ds);
      expect(plan.map((s) => [s.from, s.to]), [
        [0, ds],
        [segno, p.length],
      ]);
    },
    skip: Platform.environment['NWC_ARCHIVE_AUDIT'] != '1',
  );
  test(
    'Jeju Blue Night follows bars 1-56, 7-40, then Coda from 57',
    () {
      final zip = ZipDecoder().decodeBytes(
        File('D:/My/NWC.zip').readAsBytesSync(),
      );
      final entry = zip.firstWhere(
        (e) => e.name.endsWith('/제주도 푸른밤(ver.인공위성).nwc'),
      );
      final parts = parse(Uint8List.fromList(entry.content as List<int>));
      final p = parts.first;
      double flowBeat(String style) =>
          p.flowChanges.entries
              .firstWhere((entry) => entry.value.contains(style))
              .key;
      final segno = flowBeat('Segno');
      final toCoda = flowBeat('ToCoda');
      final dalSegno = flowBeat('DalSegno');
      final coda = flowBeat('Coda');

      expect(p.displayBeat(segno) / 4 + 1, closeTo(7, .00001));
      expect(p.displayBeat(dalSegno) / 4 + 1, closeTo(57, .00001));
      final plan = repeatPlan(parts, 0);
      expect(plan.length, 3);
      expect(plan[0].from, 0);
      expect(plan[0].to, closeTo(dalSegno, .00001));
      expect(plan[1].from, closeTo(segno, .00001));
      expect(plan[1].to, closeTo(toCoda, .00001));
      expect(plan[2].from, closeTo(coda, .00001));
      expect(plan[2].to, closeTo(p.length, .00001));
    },
    skip: Platform.environment['NWC_ARCHIVE_AUDIT'] != '1',
  );
  test(
    'Winter Story and Christmas repeat plans follow numbered endings',
    () {
      final zip = ZipDecoder().decodeBytes(
        File('D:/My/NWC.zip').readAsBytesSync(),
      );
      for (final name in [
        '겨울이야기_SATRB.nwc',
        'All_I_Want_for_Christmas_is_You(5부).nwc',
      ]) {
        final entry = zip.firstWhere((e) => e.name.endsWith('/$name'));
        final parts = parse(Uint8List.fromList(entry.content as List<int>));
        final p = parts.first, plan = repeatPlan(parts, 0);
        final repeatOpen =
            p.barStyles.entries
                .firstWhere((e) => e.value.contains('RepeatOpen'))
                .key;
        final firstEnding =
            p.endings.entries.firstWhere((e) => e.value == '1').key;
        final secondEnding =
            p.endings.entries.firstWhere((e) => e.value == '2').key;
        expect(
          plan.any((span) => span.from == repeatOpen && span.to == firstEnding),
          true,
        );
        expect(plan.any((span) => span.from == secondEnding), true);
      }
    },
    skip: Platform.environment['NWC_ARCHIVE_AUDIT'] != '1',
  );
}
