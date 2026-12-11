import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/live_score.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/soundfont_audio.dart';

final _font = ByteData.sublistView(
  File('packages/nwc_player_lab/assets/soundfonts/player.sf2').readAsBytesSync(),
);
final _oldFont = ByteData.sublistView(
  File('packages/nwc_player_lab/assets/soundfonts/piano.sf2').readAsBytesSync(),
);

const _scoreText = '''!NoteWorthyComposer(2.75)
|AddStaff|Name:"Soprano"
|StaffProperties|Channel:1
|Clef|Type:Treble
|StaffInstrument|Patch:40|Trans:0
|Note|Dur:4th|Pos:0
|AddStaff|Name:"per"
|StaffProperties|Volume:40|StereoPan:20|Channel:10
|StaffProperties|EndingBar:Section Close
|StaffInstrument|Trans:0
|Clef|Type:Bass
|Note|Dur:4th|Pos:-8
|Note|Dur:4th|Pos:-6
|Note|Dur:4th|Pos:#-4
|Note|Dur:4th|Pos:#-1
!NoteWorthyComposer-End
''';

Part _notePart(String name, int key, {int? channel, int program = 0}) =>
    Part(name)
      ..midiChannel = channel
      ..length = 1
      ..instrumentChanges[0] = program
      ..notes.add(Note(0, .5, key, 0));

List<double> _render(Part part, {ByteData? font}) =>
    LiveScore(
      font ?? _font,
      [part],
      120,
      0,
      endBeat: 1,
      tailSeconds: .3,
    ).render(LiveScore.sampleRate).toList();

void main() {
  test('text and NWZ imports preserve drum channel even with Bass clef', () {
    final text = utf8.encode(_scoreText);
    for (final bytes in [
      Uint8List.fromList(text),
      Uint8List.fromList([...ascii.encode('[NWZ]'), 0, ...zlib.encode(text)]),
    ]) {
      final parts = parse(bytes);
      expect(parts.first.midiChannel, 1);
      expect(parts.first.isPercussion, isFalse);
      expect(parts.last.midiChannel, 10);
      expect(parts.last.midiVolume, 40);
      expect(parts.last.midiPan, 20);
      expect(parts.last.isPercussion, isTrue);
      expect(parts.last.clef, 'Bass');
      expect(parts.last.notes.map((n) => n.pitch), [36, 40, 44, 49]);
    }
  });

  test('names, clefs and invalid/missing channels never guess a drum role', () {
    for (final channel in ['1', '9', '16', '0', '17', 'bad', '']) {
      final part =
          parse(
            Uint8List.fromList(
              utf8.encode(
                _scoreText
                    .replaceAll('Channel:10', 'Channel:$channel')
                    .replaceAll('Type:Bass', 'Type:Percussion'),
              ),
            ),
          ).last;
      expect(part.isPercussion, isFalse, reason: channel);
    }
  });

  test(
    'transposition keeps drum keys and metadata, changes melodic notes only',
    () {
      final parts = parse(Uint8List.fromList(utf8.encode(_scoreText)));
      final shiftedDrums = transposePart(parts.last, {0: 4, 2: -4});
      expect(shiftedDrums.isPercussion, isTrue);
      expect(shiftedDrums.midiVolume, 40);
      expect(shiftedDrums.midiPan, 20);
      expect(shiftedDrums.notes.map((n) => n.pitch), [36, 40, 44, 49]);
      expect(
        shiftedDrums.notes.map((n) => n.pos),
        parts.last.notes.map((n) => n.pos),
      );
      expect(
        shiftedDrums.notes.map((n) => n.accidental),
        parts.last.notes.map((n) => n.accidental),
      );
      expect(
        transposePart(parts.first, {0: 4}).notes.single.pitch,
        parts.first.notes.single.pitch + 4,
      );
      expect(parts.last.notes.map((n) => n.pitch), [36, 40, 44, 49]);
    },
  );

  test(
    'staff order does not determine drums and all 16 staffs stay isolated',
    () {
      final parts = List.generate(
        16,
        (i) => _notePart('part$i', 60, channel: 1),
      );
      parts[6] = _notePart('per', 36, channel: 10);
      parts[15] = _notePart('per2', 44, channel: 10);
      final live = LiveScore(_font, parts, 120, 0);
      for (var i = 0; i < parts.length; i++) {
        expect(live.synth.channels[i].isPercussionChannel, i == 6 || i == 15);
        expect(live.synth.channels[i].bankNumber, i == 6 || i == 15 ? 128 : 0);
      }
      live.volume(parts[6], 0);
      live.volume(parts[9], .3);
      expect(live.synth.channels[6].volume, 0);
      expect(live.synth.channels[15].volume, greaterThan(0));
      expect(
        live.synth.channels[9].volume,
        lessThan(live.synth.channels[0].volume),
      );
      expect(
        live.events.where((e) => e.on).map((e) => e.channel).toSet().length,
        16,
      );
    },
  );

  test(
    'original melodic samples/presets and all melodic PCM are unchanged',
    () {
      final probe = [_notePart('probe', 60)];
      final before = LiveScore(_oldFont, probe, 120, 0).synth.soundFont;
      final after = LiveScore(_font, probe, 120, 0).synth.soundFont;
      expect(
        after.waveData.bytes.buffer.asUint8List(
          after.waveData.bytes.offsetInBytes,
          before.waveData.bytes.lengthInBytes,
        ),
        orderedEquals(Uint8List.sublistView(before.waveData.bytes)),
      );
      expect(
        after.presets
            .where((p) => p.bankNumber < 128)
            .map((p) => '${p.bankNumber}:${p.patchNumber}:${p.name}'),
        before.presets.map((p) => '${p.bankNumber}:${p.patchNumber}:${p.name}'),
      );
      expect(after.presets.where((p) => p.bankNumber == 128).length, 13);
      for (final program in {
        0,
        4,
        ...before.presets.map((p) => p.patchNumber),
      }) {
        final part = _notePart('melody', 60, program: program);
        expect(
          _render(part),
          orderedEquals(_render(part, font: _oldFont)),
          reason: 'patch $program',
        );
      }
    },
  );

  test('every GM drum key is audible, finite, and not the piano fallback', () {
    for (var key = 35; key <= 81; key++) {
      final pcm = _render(_notePart('drums', key, channel: 10));
      expect(pcm.every((s) => s.isFinite), isTrue, reason: 'key $key');
      expect(pcm.any((s) => s.abs() > .0001), isTrue, reason: 'key $key');
    }
    for (final key in [36, 40, 44, 49]) {
      expect(
        _render(_notePart('drums', key, channel: 10)),
        isNot(orderedEquals(_render(_notePart('piano', key)))),
        reason: 'key $key',
      );
    }
  });

  test('missing kits fall back to standard drums, never melodic piano', () {
    expect(
      _render(_notePart('drums', 36, channel: 10, program: 127)),
      orderedEquals(_render(_notePart('drums', 36, channel: 10))),
    );
    expect(
      () => LiveScore(_oldFont, [_notePart('drums', 36, channel: 10)], 120, 0),
      throwsStateError,
    );
  });

  test('seek/range restores drum program and mute remains silent', () {
    final part =
        Part('drums')
          ..midiChannel = 10
          ..length = 8;
    part.instrumentChanges.addAll({0: 0, 4: 8});
    part.notes.addAll([Note(4, .5, 36, 0), Note(5, .5, 40, 0)]);
    final live = LiveScore(_font, [part], 120, 4, endBeat: 6, tailSeconds: 0);
    expect(live.events.first.program, 8);
    expect(live.events.where((e) => e.on).map((e) => e.key), [36, 40]);
    live.volume(part, 0);
    expect(live.render(LiveScore.sampleRate).every((s) => s == 0), isTrue);
    // A loop restarts a fresh score with exactly the same bank/kit at this beat.
    final loop = LiveScore(_font, [part], 120, 4, endBeat: 6, tailSeconds: 0);
    loop.render(1000);
    expect(
      loop.synth.channels.singleWhere((c) => c.patchNumber == 8).bankNumber,
      128,
    );
  });

  test(
    'source drum balance is scaled by the user gain without changing melody',
    () {
      final parts = parse(Uint8List.fromList(utf8.encode(_scoreText)));
      final live = LiveScore(_font, parts, 120, 0);
      live.volume(parts.first, 1);
      live.volume(parts.last, 1);
      final fullDrum = live.synth.channels[1].volume;
      // Match the current player: authored quiet drums receive a bounded lift.
      expect(fullDrum, closeTo((57 << 7) / 16383, 1e-8));
      expect(live.synth.channels[0].volume, closeTo((127 << 7) / 16383, 1e-8));
      expect(
        live.synth.channels[1].pan,
        closeTo(100 * (20 << 7) / 16383 - 50, .01),
      );
      live.volume(parts.last, .5);
      expect(live.synth.channels[1].volume, closeTo((28 << 7) / 16383, 1e-8));
    },
  );

  test('legacy WAV renderer uses drum bank and respects mute too', () async {
    final drum = _notePart('drums', 36, channel: 10);
    final wav = await pianoWav(_font, [drum], 120, 0, {}, seconds: .4);
    final piano = await pianoWav(
      _font,
      [_notePart('piano', 36)],
      120,
      0,
      {},
      seconds: .4,
    );
    expect(wav, isNot(orderedEquals(piano)));
    final muted = await pianoWav(_font, [drum], 120, 0, {drum: 0}, seconds: .4);
    expect(muted.skip(44).every((b) => b == 0), isTrue);
  });
}
