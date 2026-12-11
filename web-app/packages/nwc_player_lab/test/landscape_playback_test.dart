import 'dart:async';
import 'silent_reference_tone.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nwc_player_lab/landscape_playback_controls.dart';
import 'package:nwc_player_lab/live_player.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/player_localizations.dart';
import 'package:nwc_player_lab/score_export_panel.dart';

class RecordingLivePlayer extends LivePlayer {
  int starts = 0;
  double? startedBpm, startedBeat;
  Set<int> startedParts = {};
  Map<Part, double> startedGains = {};
  Completer<void>? startGate;

  @override
  Future<void> play(
    ByteData font,
    List<Part> parts,
    double bpm,
    double startBeat,
    Map<Part, double> gains,
    Set<int> enabled, {
    String title = 'NWC Player',
    double? endBeat,
    bool loop = false,
  }) async {
    starts++;
    startedBpm = bpm;
    startedBeat = startBeat;
    startedParts = Set.of(enabled);
    startedGains = Map.of(gains);
    final request = generation;
    if (startGate != null) await startGate!.future;
    if (request != generation) return;
    playing = true;
    paused = false;
    looping = loop;
    onProgress?.call(0, false);
  }

  @override
  void pause() {
    if (playing) paused = !paused;
  }

  void finish() {
    // Same ordering as LivePlayer._tick: progress notification precedes stop.
    onProgress?.call(4, true);
    unawaited(stop());
  }

  void fail() {
    unawaited(stop());
    onError?.call(StateError('Test audio error'));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late RecordingLivePlayer player;
  final orientationRequests = <dynamic>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    player = RecordingLivePlayer();
    orientationRequests.clear();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientationRequests.add(call.arguments);
      }
      return null;
    });
  });
  tearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<dynamic> launch(
    WidgetTester tester, {
    String language = 'ko',
    bool exportPreview = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    // The Android app starts in portrait; only the full-screen score rotates.
    tester.view.physicalSize = const Size(390, 850);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      NwcPlayerApp(
        home: Lab(
          referenceToneOverride: SilentReferenceTone(),
          embedded: true,
          livePlayerOverride: player,
          exportPreview: exportPreview,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final dynamic state = tester.state(find.byType(Lab));
    state.pianoFont = ByteData(1);
    await state.openScore(
      'Landscape.nwctxt',
      Uint8List.fromList(
        utf8.encode(
          '!NoteWorthyComposer(2.75)\n'
          '|AddStaff|Name:"Soprano"\n|Clef|Type:Treble\n'
          '|Note|Dur:Whole|Pos:0\n|Bar\n|Note|Dur:Whole|Pos:1\n|Bar\n'
          '|AddStaff|Name:"Alto"\n|Clef|Type:Treble\n'
          '|Note|Dur:Whole|Pos:2\n|Bar\n|Note|Dur:Whole|Pos:3\n|Bar\n',
        ),
      ),
    );
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> rotate(
    WidgetTester tester, {
    Size size = const Size(640, 360),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
  }

  final transport = find.byType(LandscapePlaybackControls);
  final playPause = find.byKey(const ValueKey('landscape-play-pause'));
  final stop = find.byKey(const ValueKey('landscape-stop'));
  bool enabled(WidgetTester tester, Finder button) =>
      tester.widget<ButtonStyleButton>(button).onPressed != null;
  Finder label(String text) =>
      find.descendant(of: transport, matching: find.text(text));

  testWidgets(
    'export preview reads the real playback loop rather than playback position',
    (tester) async {
      final dynamic state = await launch(tester, exportPreview: true);
      state.loopStartController.text = '1';
      state.loopEndController.text = '2';
      state.playbackStartController.text = '2';
      await tester.pump();
      final ScrollController menu = state.menuScroll as ScrollController;
      for (
        var i = 1;
        i <= 20 && find.byType(ScoreExportPanel).evaluate().isEmpty;
        i++
      ) {
        menu.jumpTo(menu.position.maxScrollExtent * i / 20);
        await tester.pump();
      }
      final panel = tester.widget<ScoreExportPanel>(
        find.byType(ScoreExportPanel),
      );
      expect(panel.startController, same(state.loopStartController));
      expect(panel.endController, same(state.loopEndController));
      expect(panel.startController.text, '1');
      expect(panel.endController.text, '2');
      state.loopStartController.text = '2';
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('export-start-bar')))
            .controller!
            .text,
        '2',
      );
      expect(const Lab().exportPreview, false);
    },
  );

  for (final language in ['ko', 'en', 'ja']) {
    testWidgets(
      '$language landscape play/pause/resume/stop preserves selected settings',
      (tester) async {
        final dynamic state = await launch(tester, language: language);
        final s = playerStrings(tester.element(find.byType(Lab)));
        state.enabled
          ..clear()
          ..add(1);
        state.volumes[state.parts[1]] = 0.4;
        state.bpm = 96.0;
        state.playbackStartController.text = '2';
        final landscape = state.landscape() as Future<void>;
        await tester.pumpAndSettle();
        await rotate(tester);
        expect(transport, findsOneWidget);
        expect(label(s.playAction), findsOneWidget);
        expect(enabled(tester, playPause), true);
        expect(enabled(tester, stop), false);
        await tester.tap(playPause);
        await tester.pumpAndSettle();
        expect(player.starts, 1);
        expect(player.startedParts, {1});
        expect(player.startedGains[state.parts[1]], 0.4);
        expect(player.startedBpm, 96);
        expect(player.startedBeat, 4);
        expect(label(s.pause), findsOneWidget);
        expect(enabled(tester, stop), true);
        await tester.tap(playPause);
        await tester.pumpAndSettle();
        expect(player.paused, true);
        expect(label(s.resume), findsOneWidget);
        await tester.tap(playPause);
        await tester.pumpAndSettle();
        expect(player.paused, false);
        expect(player.starts, 1); // Resume must not restart from the beginning.
        await tester.tap(stop);
        await tester.pumpAndSettle();
        expect(player.playing, false);
        expect(state.playbackBeat.value, isNull);
        expect(enabled(tester, stop), false);
        expect(label(s.playAction), findsOneWidget);
        expect(state.enabled, {1});
        await tester.tap(playPause);
        await tester.pumpAndSettle();
        await tester.tap(find.text(s.closeLandscape));
        await tester.pumpAndSettle();
        await landscape;
        expect(
          player.playing,
          true,
        ); // Closing landscape only changes the view.
        expect(orientationRequests.last, ['DeviceOrientation.portraitUp']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('natural completion and audio errors reset landscape transport', (
    tester,
  ) async {
    final dynamic state = await launch(tester);
    unawaited(state.landscape() as Future<void>);
    await tester.pumpAndSettle();
    await rotate(tester);
    await tester.tap(playPause);
    await tester.pumpAndSettle();
    player.finish();
    await tester.pumpAndSettle();
    expect(label('재생'), findsOneWidget);
    expect(enabled(tester, stop), false);
    await tester.tap(playPause);
    await tester.pumpAndSettle();
    player.fail();
    await tester.pumpAndSettle();
    expect(label('재생'), findsOneWidget);
    expect(enabled(tester, stop), false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('stop while preparing cancels late start and allows retry', (
    tester,
  ) async {
    final dynamic state = await launch(tester);
    unawaited(state.landscape() as Future<void>);
    await tester.pumpAndSettle();
    await rotate(tester);
    final gate = player.startGate = Completer<void>();
    await tester.tap(playPause);
    await tester.pumpAndSettle();
    expect(state.busy, true);
    expect(enabled(tester, playPause), false);
    expect(enabled(tester, stop), true);
    expect(player.starts, 1);
    await tester.tap(stop);
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(player.playing, false);
    expect(state.busy, false);
    expect(enabled(tester, playPause), true);
    expect(enabled(tester, stop), false);
    player.startGate = null;
    await tester.tap(playPause);
    await tester.pumpAndSettle();
    expect(player.playing, true);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final language in ['ko', 'en', 'ja']) {
    for (final width in [568.0, 800.0]) {
      testWidgets(
        '$language landscape fits ${width.toInt()}dp at 1.5x text scale',
        (tester) async {
          final dynamic state = await launch(tester, language: language);
          unawaited(state.landscape() as Future<void>);
          await tester.pumpAndSettle();
          await rotate(tester, size: Size(width, 320), textScale: 1.5);
          expect(transport, findsOneWidget);
          expect(playPause.hitTestable(), findsOneWidget);
          expect(stop.hitTestable(), findsOneWidget);
          final viewport = find.byType(ScoreViewport).last;
          expect(tester.getSize(viewport).height, greaterThan(100));
          expect(
            tester.getBottomRight(transport).dy,
            lessThanOrEqualTo(tester.getTopLeft(viewport).dy),
          );
          expect(tester.takeException(), isNull);
          await tester.tap(playPause);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
}
