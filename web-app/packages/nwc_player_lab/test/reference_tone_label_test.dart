import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/main.dart' show pitchPipeTonic;
import 'package:nwc_player_lab/player_localizations.dart';
import 'package:nwc_player_lab/reference_tone_button.dart';
import 'package:nwc_player_lab/reference_tone_label.dart';

void main() {
  for (final language in ['ko', 'en', 'ja']) {
    for (final width in [320.0, 390.0, 1000.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('stable reference position $language $width scale $scale', (
          t,
        ) async {
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = Size(width, 1000);
          addTearDown(t.view.reset);
          final semantics = t.ensureSemantics();
          Widget screen(String note) => MaterialApp(
            locale: Locale(language),
            localizationsDelegates: NwcLocalizations.localizationsDelegates,
            supportedLocales: NwcLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                final strings = playerStrings(context);
                return MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: Scaffold(
                    body: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ReferenceToneLabel(
                            text: strings.tonic(pitchPipeTonic(note)),
                            widthLabels: [
                              for (final name in const [
                                'Cb',
                                'Gb',
                                'Db',
                                'Ab',
                                'Eb',
                                'Bb',
                              ])
                                strings.tonic(pitchPipeTonic(name)),
                            ],
                          ),
                          ReferenceToneButton(
                            enabled: true,
                            label: strings.listenReferenceTone,
                            hint: strings.referenceToneHint,
                            note: note,
                            onStart: () {},
                            onStop: () {},
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
          Rect? baseline;
          try {
            for (final note in [
              'G',
              'Gb',
              'F#',
              'Db',
              'Ab',
              'Eb',
              'Bb',
              'Cb',
              'C#',
              'G',
            ]) {
              await t.pumpWidget(screen(note));
              await t.pumpAndSettle();
              final rect = t.getRect(find.byType(ReferenceToneButton));
              baseline ??= rect;
              expect(
                rect,
                baseline,
                reason: 'Changing to $note must not move or resize the button',
              );
              expect(rect.right, lessThanOrEqualTo(width - 24 + .01));
              expect(t.takeException(), isNull);
              final label = find.byKey(
                const ValueKey('visible-reference-tone-label'),
              );
              expect(
                (t.widget<Text>(label)).data,
                contains(pitchPipeTonic(note)),
              );
              // The measurement spellings must not become duplicate announcements.
              expect(
                find.bySemanticsLabel(RegExp('Gb \\(F#\\)')).evaluate().length,
                note == 'Gb' ? 1 : 0,
              );
            }
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }
}
