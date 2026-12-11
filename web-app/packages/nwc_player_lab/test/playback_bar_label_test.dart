import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart';

void main() {
  testWidgets(
    'bar label follows silence, tempo-converted beats, pause and stop',
    (tester) async {
      final beat = ValueNotifier<double?>(null);
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: PlaybackBarLabel(beat: beat))),
      );
      expect(find.text('재생중인 마디 : —'), findsOneWidget);
      beat.value = 0;
      await tester.pump();
      expect(find.text('재생중인 마디 : 1'), findsOneWidget);
      beat.value = 3.9;
      await tester.pump();
      expect(find.text('재생중인 마디 : 1'), findsOneWidget);
      beat.value = 196;
      await tester.pump();
      expect(find.text('재생중인 마디 : 50'), findsOneWidget);
      beat.value = 197;
      await tester.pump();
      expect(find.text('재생중인 마디 : 50'), findsOneWidget);
      beat.value = null;
      await tester.pump();
      expect(find.text('재생중인 마디 : —'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      beat.dispose();
    },
  );
}
