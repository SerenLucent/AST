import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/score_painter.dart';

void main() {
  test('a continuous slur spans the chain and hidden padding keeps playback time', () {
    final source=parse(Uint8List.fromList(utf8.encode([
      '!NoteWorthyComposer(2.75)', '|AddStaff|Name:"Voice"',
      '|Note|Dur:4th,Slur|Pos:0','|Note|Dur:4th,Slur|Pos:1',
      '|Note|Dur:4th|Pos:2','|Rest|Dur:4th|Visibility:Never','|Bar',
      '|Note|Dur:Whole|Pos:2','|Bar','!NoteWorthyComposer-End',
    ].join('\n')))).single;
    for(final p in [source,displayScore(source)]) {
      expect(p.printedSlurs.length,1);
      expect(p.printedSlurs[p.notes.first],same(p.notes[2]));
      expect(p.rests.single.visibleRest,false);
      expect(p.notes.last.beat,4);
    }
  });
  test('a sparse third verse reserves room only on its own staff', () {
    final parts = parse(Uint8List.fromList(utf8.encode([
      '!NoteWorthyComposer(2.75)', '|AddStaff|Name:"Lead"', '|Tempo|Tempo:100|Visibility:Never',
      '|Lyric1|Text:"first"', '|Lyric3|Text:"third"', '|Note|Dur:Whole|Pos:0',
      '|Bar', '|AddStaff|Name:"Bass"', '|Tempo|Tempo:100|Pos:6', '|Note|Dur:Whole|Pos:0', '|Bar',
      '!NoteWorthyComposer-End',
    ].join('\n')))).map(displayScore).toList();
    expect(parts.first.notes.single.lyricLines[3], 'third');
    expect(parts.first.printedTempoPositions,isEmpty);
    expect(parts.last.printedTempoPositions,{0.0:6});
    expect(FullScore.staffHeight(parts.first), FullScore.staffStride + 17);
    expect(FullScore.staffHeight(parts.last), FullScore.staffStride);
    expect(FullScore.systemHeight(parts), 40 + FullScore.staffStride * 2 + 17);
  });
}
