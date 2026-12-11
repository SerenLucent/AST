import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';

void main() {
  for (final shift in [-4, 0, 4]) {
    test('rest copies preserve slur identity at shift $shift', () {
      final source = Part('Rest regression')..length = 8;
      final first = Note(0, 1, 60, 0)..dur = '4th,Slur';
      final rest = Note(1, 1, 0, 0)
        ..dur = '4th,Slur'..opts = 'HideRest'..visibleRest = false;
      final last = Note(2, 1, 62, 1)..dur = '4th';
      first.slurTo = rest;
      rest.slurTo = last;
      source.notes.addAll([first,last]);
      source.rests.add(rest);
      final copied = transposePart(source, {0:shift});
      expect(copied.rests, hasLength(1));
      expect(copied.rests.single, isNot(same(rest)));
      expect(copied.rests.single.visibleRest, false);
      expect(copied.rests.single.opts, rest.opts);
      expect(copied.notes.first.slurTo, same(copied.rests.single));
      expect(copied.rests.single.slurTo, same(copied.notes.last));
      expect(first.slurTo, same(rest));
      expect(rest.slurTo, same(last));
      expect(displayScore(copied).rests, hasLength(1));
    });
  }
  test('rest-only staff can be prepared for display', () {
    final source = Part('Silent voice')..length=4;
    source.rests.add(Note(0,4,0,0)..dur='Whole');
    final copied=transposePart(source,{0:0});
    expect(copied.notes,isEmpty);
    expect(displayScore(copied).rests.single.duration,4);
  });
  test(
    'transposition changes copied notes and signatures, never the source',
    () {
      final source =
          Part('Soprano')
            ..keyChanges[0] = ''
            ..keyChanges[4] = 'F#'
            ..length = 8;
      source.notes
        ..add(Note(0, 1, 60, -6))
        ..add(Note(4, 1, 67, -2));

      final shifted = transposePart(source, {0: 1, 4: -1});

      expect(shifted.notes[0].pitch, 61);
      expect(shifted.notes[1].pitch, 66);
      expect(shifted.keyAt(0), 'Bb,Eb,Ab,Db,Gb');
      expect(shifted.keyAt(4), 'F#,C#,G#,D#,A#,E#');
      expect(source.notes[0].pitch, 60);
      expect(source.notes[1].pitch, 67);
      expect(source.keyAt(0), '');
      expect(source.keyAt(4), 'F#');
    },
  );

  test('pitch range supports four semitones up and down', () {
    final source =
        Part('Tenor')
          ..keyChanges[0] = 'Bb,Eb'
          ..length = 4;
    source.notes.add(Note(0, 1, 60, 0));

    expect(transposePart(source, {0: 4}).notes.single.pitch, 64);
    expect(transposePart(source, {0: -4}).notes.single.pitch, 56);
  });

  test('an accidental is drawn once per pitch and measure', () {
    final source =
        Part('Baritone')
          ..keyChanges[0] = ''
          ..length = 8
          ..barStarts.add(4);
    source.notes
      ..add(Note(0, 1, 61, -6)..accidental = '#')
      ..add(Note(1, 1, 61, -6))
      ..add(Note(4, 1, 61, -6)..accidental = '#');

    final shifted = transposePart(source, {0: 1});

    expect(shifted.notes.first.accidental, isNotEmpty);
    expect(shifted.notes[1].accidental, isEmpty);
    expect(shifted.notes[2].accidental, shifted.notes.first.accidental);
  });

  test('zero transposition preserves authored accidental visibility', () {
    final source = Part('Baritone')..keyChanges[0] = '';
    source.notes
      ..add(Note(0, 1, 61, -6)..accidental = '#')
      ..add(Note(1, 1, 61, -6));

    final unchanged = transposePart(source, {0: 0});

    expect(unchanged.notes.map((note) => note.accidental), ['#', '']);
  });

  test('key signatures expose their English tonic name', () {
    expect(signatureTonic(''), 'C');
    expect(signatureTonic('F#'), 'G');
    expect(signatureTonic('Bb,Eb'), 'Bb');
    expect(signatureTonic('F#,C#,G#,D#'), 'E');
  });
}
