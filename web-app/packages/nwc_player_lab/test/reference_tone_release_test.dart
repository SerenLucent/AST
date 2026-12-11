import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/reference_tone_release.dart';

void main() {
  test(
    'release schedules fade and stop immediately, without a minimum hold',
    () async {
      final events = <String>[];
      var valid = true;
      await releaseReferenceVoice(
        isValid: () => valid,
        isPaused: () => false,
        fadeOut: (d) => events.add('fade:${d.inMilliseconds}'),
        scheduleStop: (d) => events.add('schedule:${d.inMilliseconds}'),
        wait: (_) async {
          events.add('mix');
          valid = false;
        },
        stopVoice: () async {
          events.add('cleanup:$valid');
        },
      );
      expect(events, ['fade:25', 'schedule:30', 'mix', 'cleanup:false']);
    },
  );

  for (final mixerDoneMs in [12, 24, 47, 93, 140, 250]) {
    test(
      'never hard-stops a fading voice at 30ms; mixer ends at $mixerDoneMs',
      () async {
        var elapsed = 0, stops = 0;
        final events = <String>[];
        await releaseReferenceVoice(
          isValid: () => elapsed < mixerDoneMs,
          isPaused: () => false,
          fadeOut: (_) => events.add('fade'),
          scheduleStop: (_) => events.add('schedule'),
          wait: (d) async {
            elapsed += d.inMilliseconds;
          },
          stopVoice: () async {
            expect(elapsed, greaterThanOrEqualTo(mixerDoneMs));
            stops++;
          },
        );
        expect(events, ['fade', 'schedule']);
        expect(stops, 1);
        expect(elapsed, lessThan(mixerDoneMs + 10));
      },
    );
  }

  test(
    'paused voice is silent and cleaned without waiting for its frozen clock',
    () async {
      var stopped = false;
      await releaseReferenceVoice(
        isValid: () => true,
        isPaused: () => true,
        fadeOut: (_) => fail('No fade on paused voice'),
        scheduleStop: (_) => fail('No scheduler on frozen voice'),
        wait: (_) async => fail('No waiting'),
        stopVoice: () async {
          stopped = true;
        },
      );
      expect(stopped, true);
    },
  );

  test(
    'focus loss while releasing cannot leave an unending paused voice',
    () async {
      var paused = false, stopped = false, waits = 0;
      await releaseReferenceVoice(
        isValid: () => true,
        isPaused: () => paused,
        fadeOut: (_) {},
        scheduleStop: (_) {},
        wait: (_) async {
          waits++;
          paused = true;
        },
        stopVoice: () async {
          stopped = true;
        },
      );
      expect(stopped, true);
      expect(waits, 1);
    },
  );

  test(
    'stalled device has bounded per-voice cleanup, not shared-engine teardown',
    () async {
      var elapsed = 0, stops = 0;
      await releaseReferenceVoice(
        isValid: () => true,
        isPaused: () => false,
        fadeOut: (_) {},
        scheduleStop: (_) {},
        wait: (d) async {
          elapsed += d.inMilliseconds;
        },
        stopVoice: () async {
          stops++;
        },
      );
      expect(elapsed, 500);
      expect(stops, 1);
    },
  );

  test(
    'scheduler failure still cleans only the captured reference voice',
    () async {
      var stopped = false;
      await expectLater(
        releaseReferenceVoice(
          isValid: () => true,
          isPaused: () => false,
          fadeOut: (_) {},
          scheduleStop: (_) => throw StateError('native failure'),
          stopVoice: () async {
            stopped = true;
          },
        ),
        throwsStateError,
      );
      expect(stopped, true);
    },
  );

  test('already ended handle needs no new fade or stop schedule', () async {
    var stopped = false;
    await releaseReferenceVoice(
      isValid: () => false,
      isPaused: () => fail('No pause lookup'),
      fadeOut: (_) => fail('No fade'),
      scheduleStop: (_) => fail('No schedule'),
      stopVoice: () async {
        stopped = true;
      },
    );
    expect(stopped, true);
  });
}
