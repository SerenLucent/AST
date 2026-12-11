import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/player_localizations.dart';
import 'package:nwc_player_lab/reference_tone.dart';
import 'package:nwc_player_lab/reference_tone_button.dart';
import 'package:nwc_player_lab/reference_tone_sample.dart';
import 'free_score_tools_test.dart' show ScoreToolsAccess;
import 'landscape_playback_test.dart' show RecordingLivePlayer;
import 'reference_tone_test.dart' show FakeToneBackend;

void main() {
  for (final language in ['ko', 'en', 'ja']) {
    testWidgets(
      'free reference tone, paid pitch and playback exclusion $language',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        t.view.physicalSize = const Size(320, 850);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.localesTestValue = [Locale(language)];
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearLocalesTestValue);
        final access = ScoreToolsAccess();
        final live = RecordingLivePlayer();
        final backend = FakeToneBackend();
        final notes = <int>[];
        final tone = ReferenceTonePlayer(
          backend: backend,
          renderer: (font, midi, cancelled) async {
            notes.add(midi);
            return ReferenceToneSample(Float32List(100), 100, 50);
          },
        );
        await t.pumpWidget(
          NwcPlayerApp(
            home: Lab(
              proAccessOverride: access,
              livePlayerOverride: live,
              referenceToneOverride: tone,
            ),
          ),
        );
        await t.pumpAndSettle();
        final dynamic state = t.state(find.byType(Lab));
        state.pianoFont = ByteData(1);
        await state.openScore(
          'Reference.nwctxt',
          Uint8List.fromList(
            utf8.encode(
              '!NoteWorthyComposer(2.75)\n|AddStaff|Name:"Voice"\n|Clef|Type:Treble\n'
              '|Key|Signature:F#\n|Note|Dur:Whole|Pos:0\n|Bar\n',
            ),
          ),
        );
        await t.pumpAndSettle();
        final button = find.byKey(const ValueKey('reference-tone-button'));
        expect(backend.sounding, false);
        expect(
          backend.unlocks,
          0,
          reason: 'Loading a score must not claim audio',
        );
        final menu = state.menuScroll as ScrollController;
        for (var n = 0; n < 20 && button.evaluate().isEmpty; n++) {
          menu.jumpTo(
            (menu.offset + 120).clamp(0, menu.position.maxScrollExtent),
          );
          await t.pumpAndSettle();
        }
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        final strings = playerStrings(t.element(button));
        final pitch = t
            .widgetList<MenuSection>(find.byType(MenuSection))
            .singleWhere((section) => section.title == strings.pitchAdjustment);
        expect(pitch.locked, true);
        expect(t.widget<ReferenceToneButton>(button).enabled, true);
        expect(find.text(strings.tonic('G')), findsOneWidget);
        final held = await t.startGesture(t.getCenter(button));
        await t.pump(const Duration(milliseconds: 20));
        await t.pump();
        expect(
          backend.sounding,
          true,
          reason: 'Listening must work inside the locked pitch section',
        );
        expect(notes, [67]);
        await state.play(false);
        await t.pumpAndSettle();
        expect(backend.sounding, false);
        expect(live.playing, true);
        expect(t.widget<ReferenceToneButton>(button).enabled, false);
        await held.up();
        await state.stopPlayback();
        await t.pumpAndSettle();
        expect(t.widget<ReferenceToneButton>(button).enabled, true);
        access.setEntitled(true);
        state.pitchShifts[0.0] = 2;
        state.rebuildTransposition();
        await t.pumpAndSettle();
        expect(t.widget<ReferenceToneButton>(button).note, 'A');
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        final transposed = await t.startGesture(t.getCenter(button));
        await t.pump(const Duration(milliseconds: 20));
        await t.pump();
        expect(notes.last, 69);
        await transposed.up();
        await t.pump();
        expect(backend.sounding, false);
        final fixedPosition = t.getRect(button);
        for (final shift in [0, -1, 1, 0, -1, 2]) {
          state.pitchShifts[0.0] = shift;
          state.rebuildTransposition();
          await t.pumpAndSettle();
          expect(
            t.getRect(button),
            fixedPosition,
            reason: 'Real menu must not move after pitch change $shift',
          );
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.pump();
      },
    );
  }
}
