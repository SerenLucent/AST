import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/audio_voice_transition.dart';

void main() {
  for (final mixMs in [12, 24, 47, 93, 140, 250]) {
    test('pause waits for completed fade at mixer time $mixMs', () async {
      var elapsed = 0, pauses = 0;
      final events = <String>[];
      await pauseAudioVoice(
        isValid: () => true,
        isPaused: () => false,
        isSilent: () => elapsed >= mixMs,
        fadeOut: (d) => events.add('fade:${d.inMilliseconds}'),
        wait: (d) async => elapsed += d.inMilliseconds,
        pauseVoice: () {
          expect(elapsed, greaterThanOrEqualTo(mixMs));
          pauses++;
        },
      );
      expect(events, ['fade:25']);
      expect(pauses, 1);
      expect(elapsed, lessThan(mixMs + 10));
    });
  }

  test('already paused voice needs neither clock nor fade', () async {
    var pauses = 0;
    await pauseAudioVoice(
      isValid: () => true,
      isPaused: () => true,
      isSilent: () => fail('No volume lookup'),
      fadeOut: (_) => fail('No new fade'),
      wait: (_) async => fail('No waiting'),
      pauseVoice: () => pauses++,
    );
    expect(pauses, 1);
  });

  test('ended stream is not paused or restarted', () async {
    var valid = true;
    await pauseAudioVoice(
      isValid: () => valid,
      isPaused: () => false,
      isSilent: () => false,
      fadeOut: (_) {},
      wait: (_) async => valid = false,
      pauseVoice: () => fail('Never touch ended voice'),
    );
  });

  test(
    'focus interruption leaves voice paused without waiting on frozen time',
    () async {
      var paused = false, waits = 0;
      await pauseAudioVoice(
        isValid: () => true,
        isPaused: () => paused,
        isSilent: () => false,
        fadeOut: (_) {},
        wait: (_) async {
          waits++;
          paused = true;
        },
        pauseVoice: () => paused = true,
      );
      expect(waits, 1);
      expect(paused, true);
    },
  );

  test(
    'stalled output has a bounded pause fallback without destroying stream',
    () async {
      var elapsed = 0, pauses = 0;
      await pauseAudioVoice(
        isValid: () => true,
        isPaused: () => false,
        isSilent: () => false,
        fadeOut: (_) {},
        wait: (d) async => elapsed += d.inMilliseconds,
        pauseVoice: () => pauses++,
      );
      expect(elapsed, 500);
      expect(pauses, 1);
    },
  );

  test('native fade failure still pauses and propagates the error', () async {
    var paused = false;
    await expectLater(
      pauseAudioVoice(
        isValid: () => true,
        isPaused: () => false,
        isSilent: () => false,
        fadeOut: (_) => throw StateError('fade failed'),
        pauseVoice: () => paused = true,
      ),
      throwsStateError,
    );
    expect(paused, true);
  });
}
