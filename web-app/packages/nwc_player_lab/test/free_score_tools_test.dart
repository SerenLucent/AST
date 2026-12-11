import 'dart:convert';
import 'silent_reference_tone.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/player_localizations.dart';
import 'package:nwc_player_lab/pro_access.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'landscape_playback_test.dart' show RecordingLivePlayer;

class ScoreToolsAccess extends ProAccess {
  ScoreToolsAccess() {
    loading = false;
  }
  bool entitled = false;
  @override
  bool get unlocked => entitled;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> refreshProduct() async {}
  void setEntitled(bool value) {
    entitled = value;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ScoreToolsAccess access;
  late RecordingLivePlayer player;
  final orientations = <dynamic>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    access = ScoreToolsAccess();
    player = RecordingLivePlayer();
    orientations.clear();
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add(call.arguments);
      }
      return null;
    });
  });
  tearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<dynamic> launch(WidgetTester t, String language) async {
    expect(appFlavor, 'general');
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 850);
    t.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearLocalesTestValue);
    await t.pumpWidget(
      NwcPlayerApp(
        home: Lab(proAccessOverride: access, livePlayerOverride: player, referenceToneOverride: SilentReferenceTone()),
      ),
    );
    await t.pumpAndSettle();
    final dynamic state = t.state(find.byType(Lab));
    state.pianoFont = ByteData(1);
    await state.openScore(
      'Practice.nwctxt',
      Uint8List.fromList(
        utf8.encode(
          '!NoteWorthyComposer(2.75)\n'
          '|AddStaff|Name:"Soprano"\n|Clef|Type:Treble\n|Note|Dur:Whole|Pos:0\n|Bar\n'
          '|AddStaff|Name:"Alto"\n|Clef|Type:Treble\n|Note|Dur:Whole|Pos:2\n|Bar\n',
        ),
      ),
    );
    await t.pumpAndSettle();
    final menu = state.menuScroll as ScrollController;
    // The menu lazily lays out its now-visible paid previews.
    for (var i = 0; i < 12; i++) {
      menu.jumpTo(menu.position.maxScrollExtent);
      await t.pumpAndSettle();
      if (find
          .byKey(const ValueKey('visible-score-part-0'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    return state;
  }

  for (final language in ['ko', 'en', 'ja']) {
    testWidgets('six Pro previews remain locked and fit at 320dp $language', (
      t,
    ) async {
      final state = await launch(t, language);
      t.view.physicalSize = const Size(320, 850);
      final strings = playerStrings(t.element(find.byType(Lab)));
      final menu = state.menuScroll as ScrollController;
      menu.jumpTo(0);
      await t.pumpAndSettle();
      final seen = <String>{};
      for (var step = 0; step < 40; step++) {
        for (final section in t.widgetList<MenuSection>(
          find.byType(MenuSection),
        )) {
          if (section.locked) seen.add(section.title);
          if (section.title == strings.exportTitle) {
            // The approved locked preview advertises formats, not the popup's
            // filename/repeat-save fields. Keep playback repeat separate.
            expect(section.child, isA<ExportFormatPreview>());
            expect(find.byKey(const ValueKey('export-name')), findsNothing);
            expect(find.byKey(const ValueKey('export-repeat-toggle')), findsNothing);
            expect(find.byKey(const ValueKey('export-repeat-count')), findsNothing);
          }
        }
        expect(t.takeException(), isNull);
        if (menu.offset >= menu.position.maxScrollExtent - 1) break;
        menu.jumpTo(
          (menu.offset + 160).clamp(0, menu.position.maxScrollExtent),
        );
        await t.pumpAndSettle();
      }
      expect(seen, {
        strings.partVolumes,
        strings.pitchAdjustment,
        strings.playbackSettings,
        strings.repeatSection,
        strings.exportTitle,
        strings.visibleScoreParts,
      });
      expect(state.proUnlocked, false);
      // Basic transport must not introduce a seventh paid feature.
      await state.play(false);
      await t.pumpAndSettle();
      expect(player.startedParts, {0, 1});
      expect(find.byType(ProOfferSheet), findsNothing);
      await state.stopPlayback();
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('free zoom, landscape, following and playback work $language', (
      t,
    ) async {
      final state = await launch(t, language);
      final strings = playerStrings(t.element(find.byType(Lab)));
      expect(state.proUnlocked, false);
      expect(
        t
            .widget<Checkbox>(
              find.byKey(const ValueKey('visible-score-part-0')),
            )
            .onChanged,
        isNull,
      );
      await t.ensureVisible(find.byKey(const ValueKey('score-zoom-in')));
      await t.tap(find.byKey(const ValueKey('score-zoom-in')));
      await t.pumpAndSettle();
      expect(state.scoreZoom, 1.25);
      await t.tap(find.byKey(const ValueKey('score-zoom-out')));
      await t.pumpAndSettle();
      expect(state.scoreZoom, 1.0);
      await t.tap(find.byKey(const ValueKey('follow-score')));
      await t.pumpAndSettle();
      expect(state.followScore, true);
      expect(find.byType(ProOfferSheet), findsNothing);
      await t.ensureVisible(find.byKey(const ValueKey('open-landscape-score')));
      await t.tap(find.byKey(const ValueKey('open-landscape-score')));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(640, 360);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('landscape-zoom-in')), findsOneWidget);
      expect(find.byType(ProOfferSheet), findsNothing);
      await t.tap(find.byKey(const ValueKey('landscape-zoom-in')));
      await t.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('125%')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('landscape-zoom-out')));
      await t.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('100%')),
        findsOneWidget,
      );
      expect(
        t
            .widget<Checkbox>(
              find.byKey(const ValueKey('landscape-follow-score')),
            )
            .value,
        true,
      );
      await t.tap(find.byKey(const ValueKey('landscape-follow-score')));
      await t.pumpAndSettle();
      expect(state.followScore, false);
      await t.tap(find.byKey(const ValueKey('landscape-play-pause')));
      await t.pumpAndSettle();
      expect(player.starts, 1);
      expect(player.startedParts, {0, 1});
      expect(find.byType(ProOfferSheet), findsNothing);
      await t.tap(find.byKey(const ValueKey('landscape-stop')));
      await t.pumpAndSettle();
      await t.tap(find.text(strings.closeLandscape));
      await t.pumpAndSettle();
      expect(orientations.last, ['DeviceOrientation.portraitUp']);
      expect(state.proUnlocked, false);
      await t.pumpWidget(const SizedBox());
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('locked previews reject taps, sliders and keyboard focus', (
    t,
  ) async {
    var clicks = 0;
    var unlocks = 0;
    var value = 1.0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await t.pumpWidget(
      NwcPlayerApp(
        home: Scaffold(
          body: MenuSection(
            title: 'Paid tools',
            locked: true,
            onUnlock: () => unlocks++,
            child: Column(
              children: [
                TextField(focusNode: focus),
                Slider(value: value, onChanged: (v) => value = v),
                TextButton(
                  onPressed: () => clicks++,
                  child: const Text('Paid action'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Paid action'), warnIfMissed: false);
    await t.drag(
      find.byType(Slider),
      const Offset(-150, 0),
      warnIfMissed: false,
    );
    await t.tap(find.byType(TextField), warnIfMissed: false);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(clicks, 0);
    expect(value, 1);
    expect(focus.hasFocus, false);
    expect(focus.canRequestFocus, false);
    await t.tap(find.byType(ProLockedControl));
    expect(unlocks, 1);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('losing Pro keeps free zoom, following and landscape open', (
    t,
  ) async {
    final state = await launch(t, 'ko');
    access.setEntitled(true);
    await t.pumpAndSettle();
    state.scoreZoom = 1.5;
    state.followScore = true;
    state.visibleParts
      ..clear()
      ..add(1);
    final route = state.landscape() as Future<void>;
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(640, 360);
    await t.pumpAndSettle();
    expect(
      t
          .widget<ScoreViewport>(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.byType(ScoreViewport),
            ),
          )
          .parts,
      hasLength(1),
    );
    await t.tap(find.byKey(const ValueKey('landscape-zoom-in')));
    await t.pumpAndSettle();
    access.setEntitled(false);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('landscape-zoom-in')), findsOneWidget);
    expect(find.text('125%'), findsOneWidget);
    expect(state.scoreZoom, 1.5);
    expect(state.followScore, true);
    expect(state.visibleParts, {0, 1});
    expect(
      t
          .widget<ScoreViewport>(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.byType(ScoreViewport),
            ),
          )
          .parts,
      hasLength(2),
    );
    await t.tap(
      find.text(playerStrings(t.element(find.byType(Lab))).closeLandscape),
    );
    await t.pumpAndSettle();
    await route;
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });
}
