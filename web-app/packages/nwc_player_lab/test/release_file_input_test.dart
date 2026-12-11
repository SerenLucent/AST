import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';

void main() {
  final text = '''!NoteWorthyComposer(2.75)
|AddStaff|Name:"Test"
|Clef|Type:Treble
|Note|Dur:4th|Pos:#0
|Note|Dur:4th|Pos:0
|Bar
|Note|Dur:4th|Pos:0
!NoteWorthyComposer-End
''';
  test('picker accepts both formats, case insensitive', () {
    for (final name in ['score.nwc', 'score.NWCTXT']) {
      expect(isSupportedScoreName(name), true);
    }
    expect(isSupportedScoreName('score.nwc.exe'), false);
  });
  test('C clefs play the pitch at their actual staff position', () {
    for (final entry
        in {'Treble': 71, 'Bass': 50, 'Alto': 60, 'Tenor': 57}.entries) {
      final p =
          parse(
            Uint8List.fromList(
              utf8.encode(
                '!NoteWorthyComposer(2.75)\n|AddStaff|Name:"Clef"\n|Clef|Type:${entry.key}\n|Note|Dur:4th|Pos:0\n',
              ),
            ),
          ).single;
      expect(p.notes.single.pitch, entry.value, reason: entry.key);
      expect(transposePart(p, {0: 1}).notes.single.pitch, entry.value + 1);
    }
  });
  test('split note voice preserves Muted instead of dropping the option', () {
    final p =
        parse(
          Uint8List.fromList(
            utf8.encode(
              '!NoteWorthyComposer(2.75)\n|AddStaff|Name:"Split"\n|RestChord|Dur:8th|Opts:Stem=Down,Muted|Dur2:4th|Pos2:0\n',
            ),
          ),
        ).single;
    expect(p.notes.single.muted, true);
  });
  test(
    'plain NWCTXT and compressed NWC have identical pitches and durations',
    () {
      final raw = utf8.encode(text);
      final compressed = Uint8List.fromList([
        ...ascii.encode('[NWZ]'),
        0,
        ...ZLibEncoder().encodeBytes(raw),
      ]);
      for (final bytes in [raw, compressed]) {
        final p = parse(Uint8List.fromList(bytes)).single;
        expect(p.notes.map((n) => n.pitch), [72, 72, 71]);
        expect(p.notes.map((n) => n.accidental), ['#', '', '']);
        expect(p.length, 3);
      }
    },
  );
  test(
    'non-score, empty and broken compression are not mislabelled legacy',
    () {
      for (final bytes in [
        <int>[],
        utf8.encode('hello'),
        [...ascii.encode('[NWZ]'), 0, 1, 2, 3],
      ]) {
        expect(
          () => parse(Uint8List.fromList(bytes)),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              isNot(contains('구형')),
            ),
          ),
        );
      }
    },
  );
  test(
    'compressed expansion is bounded before allocating unbounded output',
    () {
      final compressed = ZLibEncoder().encodeBytes(Uint8List(21 * 1024 * 1024));
      expect(
        () => decodeNwc(
          Uint8List.fromList([...ascii.encode('[NWZ]'), 0, ...compressed]),
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'real 1.75 file explains how to convert, without crashing',
    () {
      final file = File(r'C:\Users\GRAVITY\Downloads\take_the_a_train.nwc');
      expect(
        () => parse(file.readAsBytesSync()),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('1.75/2.5'), contains('NWCTXT')),
          ),
        ),
      );
    },
    skip:
        !File(r'C:\Users\GRAVITY\Downloads\take_the_a_train.nwc').existsSync(),
  );
  test(
    'real 2.5 sample explains conversion',
    () {
      final file = File(
        r'C:\Program Files (x86)\Noteworthy Software\NoteWorthy Composer 2\SAMPLES\Carmen.nwc',
      );
      expect(
        () => parse(file.readAsBytesSync()),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('1.75/2.5'),
          ),
        ),
      );
    },
    skip:
        !File(
          r'C:\Program Files (x86)\Noteworthy Software\NoteWorthy Composer 2\SAMPLES\Carmen.nwc',
        ).existsSync(),
  );
}
