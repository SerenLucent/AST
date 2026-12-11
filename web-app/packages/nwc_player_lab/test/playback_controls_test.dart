import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';

void main() {
  testWidgets('start screen shows favorites but waits for open before playback menus', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScoreStartScreen(
            busy: false,
            status: '',
            onOpen: () => opened = true,
          ),
        ),
      ),
    );
    expect(opened, false);
    expect(find.text('즐겨찾기'), findsOneWidget);
    expect(find.text('0개'), findsOneWidget);
    expect(find.byType(PlaybackControls), findsNothing);
    await tester.tap(find.text('NWC 파일 열기'));
    expect(opened, true);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'primary all-parts button leads selected, pause and stop controls',
    (tester) async {
      var playing = false, paused = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: StatefulBuilder(
                builder:
                    (context, update) => PlaybackControls(
                      hasParts: true,
                      busy: false,
                      playing: playing,
                      paused: paused,
                      onSelected: () => update(() => playing = true),
                      onAll: () => update(() => playing = true),
                      onPause: () => update(() => paused = !paused),
                      onStop:
                          () => update(() {
                            playing = false;
                            paused = false;
                          }),
                    ),
              ),
            ),
          ),
        ),
      );
      Finder button(String name) => find.ancestor(of: find.text(name),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      bool enabled(String name) =>
          tester.widget<ButtonStyleButton>(button(name)).onPressed != null;
      expect(tester.widget<ButtonStyleButton>(button('전체 파트 재생')), isA<FilledButton>());
      expect(tester.widget<ButtonStyleButton>(button('체크된 파트 재생')), isA<OutlinedButton>());
      expect(tester.getCenter(button('전체 파트 재생')).dx, lessThan(tester.getCenter(button('체크된 파트 재생')).dx));
      expect(find.byIcon(Icons.play_arrow), findsNWidgets(2));
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(
        tester.getTopLeft(button('체크된 파트 재생')).dy,
        tester.getTopLeft(button('전체 파트 재생')).dy,
      );
      expect(
        tester.getTopLeft(button('일시정지')).dy,
        greaterThan(tester.getTopLeft(button('전체 파트 재생')).dy),
      );
      expect(
        tester.getSize(button('체크된 파트 재생')),
        tester.getSize(button('전체 파트 재생')),
      );
      expect(enabled('일시정지'), false);
      expect(enabled('정지'), false);
      await tester.tap(button('체크된 파트 재생'));
      await tester.pump();
      expect(enabled('체크된 파트 재생'), false);
      expect(enabled('전체 파트 재생'), false);
      expect(enabled('일시정지'), true);
      expect(enabled('정지'), true);
      await tester.tap(button('일시정지'));
      await tester.pump();
      expect(enabled('재개'), true);
      expect(enabled('전체 파트 재생'), false);
      await tester.tap(button('정지'));
      await tester.pump();
      expect(enabled('전체 파트 재생'), true);
      expect(enabled('체크된 파트 재생'), true);
      expect(enabled('일시정지'), false);
      expect(enabled('정지'), false);
      await tester.tap(button('전체 파트 재생'));
      await tester.pump();
      expect(enabled('전체 파트 재생'), false);
      expect(enabled('정지'), true);
      expect(tester.takeException(), isNull);
    },
  );
}
