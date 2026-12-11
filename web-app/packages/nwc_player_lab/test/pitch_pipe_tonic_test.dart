import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';

void main() {
  test('flat tonic also shows the pitch-pipe sharp equivalent', () {
    expect(pitchPipeTonic('Gb'), 'Gb (F#)');
    expect(pitchPipeTonic('Db'), 'Db (C#)');
    expect(pitchPipeTonic('Ab'), 'Ab (G#)');
    expect(pitchPipeTonic('Eb'), 'Eb (D#)');
    expect(pitchPipeTonic('Bb'), 'Bb (A#)');
    expect(pitchPipeTonic('Cb'), 'Cb (B)');
    expect(pitchPipeTonic('C'), 'C');
  });
}
