import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/reference_tone_button.dart';

void main() {
  var starts = 0, stops = 0;
  Widget build({bool enabled = true, String note = 'C'}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: ReferenceToneButton(
          enabled: enabled,
          note: note,
          label: '기준음 듣기',
          hint: '누르는 동안 듣기',
          onStart: () => starts++,
          onStop: () => stops++,
        ),
      ),
    ),
  );
  setUp(() {
    starts = 0;
    stops = 0;
  });
  testWidgets('physical down starts immediately, even a 20ms tap', (t) async {
    await t.pumpWidget(build());
    final center = t.getCenter(find.byType(ReferenceToneButton));
    for (var i = 0; i < 20; i++) {
      final touch = await t.startGesture(center);
      expect(starts, i + 1, reason: 'No tap-recognizer timeout');
      await t.pump(const Duration(milliseconds: 20));
      await touch.up();
      expect(stops, i + 1);
      await t.pump();
    }
  });
  testWidgets(
    'drag and pointer cancellation stop; secondary mouse is ignored',
    (t) async {
      await t.pumpWidget(build());
      final center = t.getCenter(find.byType(ReferenceToneButton));
      final touch = await t.startGesture(center);
      expect(starts, 1);
      await touch.moveBy(const Offset(0, 35));
      expect(stops, 1);
      await touch.up();
      final next = await t.startGesture(center);
      await next.cancel();
      expect(starts, 2);
      expect(stops, 2);
      final right = await t.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await right.up();
      expect(starts, 2);
    },
  );
  testWidgets('pointer hold, release and cancel have balanced starts/stops', (
    t,
  ) async {
    await t.pumpWidget(build());
    final target = find.byType(ReferenceToneButton);
    final gesture = await t.startGesture(t.getCenter(target));
    await t.pump(const Duration(milliseconds: 150));
    expect(starts, 1);
    expect(stops, 0);
    await t.pump(const Duration(seconds: 3));
    expect(starts, 1);
    expect(stops, 0);
    await gesture.up();
    await t.pump();
    expect(stops, 1);
    final next = await t.startGesture(t.getCenter(target));
    await t.pump(const Duration(milliseconds: 150));
    await next.cancel();
    await t.pump();
    expect(starts, 2);
    expect(stops, 2);
  });
  testWidgets(
    'disabled, note changes, app hiding and disposal stop held sound',
    (t) async {
      for (final cause in ['disable', 'note', 'hide', 'dispose']) {
        await t.pumpWidget(build());
        final before = stops;
        final gesture = await t.startGesture(
          t.getCenter(find.byType(ReferenceToneButton)),
        );
        await t.pump(const Duration(milliseconds: 150));
        if (cause == 'disable') await t.pumpWidget(build(enabled: false));
        if (cause == 'note') await t.pumpWidget(build(note: 'D'));
        if (cause == 'hide') {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          await t.pump();
        }
        if (cause == 'dispose') await t.pumpWidget(const SizedBox());
        expect(stops, before + 1, reason: cause);
        await gesture.up();
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpWidget(const SizedBox());
        await t.pump();
      }
      await t.pumpWidget(build(enabled: false));
      await t.tap(find.byType(ReferenceToneButton));
      await t.pump();
      expect(starts, 4);
    },
  );
  testWidgets('Space and Enter are held, repeat ignored and focus loss stops', (
    t,
  ) async {
    await t.pumpWidget(build());
    final focus =
        find
            .descendant(
              of: find.byType(ReferenceToneButton),
              matching: find.byType(Focus),
            )
            .first;
    Focus.of(
      t.element(
        find.descendant(of: focus, matching: find.byType(Tooltip)).first,
      ),
    ).requestFocus();
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(starts, 1);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    expect(starts, 1);
    await t.sendKeyUpEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(stops, 1);
    await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(starts, 2);
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    expect(stops, 2);
    await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(t.takeException(), isNull);
  });
  testWidgets('button fits narrow screens with large text', (t) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
        child: build(),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
