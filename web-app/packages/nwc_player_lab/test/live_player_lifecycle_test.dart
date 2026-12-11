import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nwc_player_lab/live_audio_backend.dart';
import 'package:nwc_player_lab/live_player.dart';
import 'package:nwc_player_lab/main.dart' show Part, Note;
import 'package:nwc_player_lab/playback_session.dart';

class FakeAudio extends LiveAudioBackend {
  Completer<void>? initGate, outputGate, stopGate, pauseGate;
  final initialized = Completer<void>();
  int starts = 0,
      outputs = 0,
      stops = 0,
      disposals = 0,
      bytes = 0,
      consumed = 0;
  bool voiceValid = true,
      nativePaused = false,
      failOutput = false,
      failDispose = false;
  final events = <String>[];
  @override
  Future<void> initialize() async {
    if (!initialized.isCompleted) initialized.complete();
    if (initGate != null) await initGate!.future;
  }

  @override
  AudioSource createStream() {
    bytes = 0;
    // Test-only token, never passed to the real FFI backend.
    // ignore: invalid_use_of_internal_member
    return AudioSource(SoundHash(starts + 1));
  }

  @override
  SoundHandle play(AudioSource source) {
    events.add('play');
    starts++;
    voiceValid = true;
    nativePaused = false;
    return SoundHandle(starts);
  }

  @override
  void add(AudioSource source, Uint8List pcm) {
    bytes += pcm.length;
  }

  @override
  int queuedBytes(AudioSource source) => bytes;
  @override
  int consumedMillis(AudioSource source) => consumed += 25;
  @override
  void endData(AudioSource source) {}
  @override
  bool valid(SoundHandle handle) => voiceValid;
  @override
  void pause(SoundHandle handle, bool paused) {
    nativePaused = paused;
    events.add('pause:$paused');
  }

  @override
  Future<void> transitionPause(SoundHandle handle, bool paused) async {
    if (paused && pauseGate != null) {
      events.add('fade-pause');
      await pauseGate!.future;
    }
    pause(handle, paused);
  }

  @override
  Future<void> startOutput() async {
    outputs++;
    if (outputGate != null) await outputGate!.future;
    if (failOutput) throw StateError('device failure');
  }

  @override
  Future<void> stop(SoundHandle handle) async {
    stops++;
    events.add('stop');
    if (stopGate != null) await stopGate!.future;
    voiceValid = false;
  }

  @override
  Future<void> dispose(AudioSource source) async {
    disposals++;
    events.add('dispose');
    if (failDispose) throw StateError('already disposed');
  }
}

class FakeSession extends PlaybackSession {
  Completer<void>? beginGate;
  bool allowed = true, active = false;
  int begins = 0, ends = 0;
  final states = <bool>[];
  @override
  Future<bool> begin(String title, {bool background = true}) async {
    if (beginGate != null) await beginGate!.future;
    begins++;
    active = allowed;
    return allowed;
  }

  @override
  Future<void> update(String title, bool paused) async {
    states.add(paused);
  }

  @override
  Future<void> end() async {
    ends++;
    active = false;
  }

  void focus(PlaybackFocus event) => onFocus?.call(event);
}

Future<void> drain() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final font = ByteData.sublistView(
    File('packages/nwc_player_lab/assets/soundfonts/piano.sf2').readAsBytesSync(),
  );
  final part =
      Part('voice')
        ..length = 40
        ..notes.add(Note(0, 4, 60, 0));
  late FakeAudio audio;
  late FakeSession session;
  late LivePlayer player;
  Future<void> play() => player.play(font, [part], 120, 4, {}, {0});
  setUp(() {
    audio = FakeAudio();
    session = FakeSession();
    player = LivePlayer(backend: audio, session: session);
  });
  tearDown(() async {
    await player.stop();
  });

  test(
    'stop while initializing cancels start and never creates a voice',
    () async {
      audio.initGate = Completer<void>();
      final starting = play();
      await audio.initialized.future;
      final stopped = player.stop();
      audio.initGate!.complete();
      await Future.wait([starting, stopped]);
      expect(audio.starts, 0);
      expect(session.begins, 0);
      expect(player.playing, false);
    },
  );

  test('only latest of overlapping play requests starts', () async {
    audio.initGate = Completer<void>();
    final first = play();
    await audio.initialized.future;
    final second = play();
    audio.initGate!.complete();
    await Future.wait([first, second]);
    expect(audio.starts, 1);
    expect(player.playing, true);
  });

  test(
    'stop during output startup releases exactly once with no late play',
    () async {
      audio.outputGate = Completer<void>();
      final starting = play();
      await drain();
      expect(audio.starts, 1);
      final stopped = player.stop();
      audio.outputGate!.complete();
      await Future.wait([starting, stopped]);
      expect(player.playing, false);
      expect(audio.stops, 1);
      expect(audio.disposals, 1);
      expect(session.active, false);
    },
  );

  test(
    'repeated stop/back and next play wait for native resource release',
    () async {
      await play();
      audio.stopGate = Completer<void>();
      final first = player.stop(), second = player.stop(), next = play();
      await drain();
      expect(audio.starts, 1);
      expect(audio.stops, 1);
      audio.stopGate!.complete();
      await Future.wait([first, second, next]);
      expect(audio.events.take(4), ['play', 'stop', 'dispose', 'play']);
      expect(audio.disposals, 1);
      expect(player.playing, true);
    },
  );

  test('cleanup error does not poison the next playback', () async {
    await play();
    audio.failDispose = true;
    await player.stop();
    audio.failDispose = false;
    await play();
    expect(audio.starts, 2);
    expect(player.playing, true);
  });

  test(
    'resume during pause fade waits, preserves cursor and has no late pause',
    () async {
      await play();
      final originalSource = player.source, originalScore = player.score;
      audio.pauseGate = Completer<void>();
      player.pause();
      await drain();
      player.pause();
      expect(player.paused, false);
      expect(audio.starts, 1);
      audio.pauseGate!.complete();
      await drain();
      expect(
        audio.events,
        containsAllInOrder(['fade-pause', 'pause:true', 'pause:false']),
      );
      expect(audio.nativePaused, false);
      expect(session.states.last, false);
      expect(player.source, same(originalSource));
      expect(player.score, same(originalScore));
      expect(audio.stops, 0);
      expect(audio.disposals, 0);
    },
  );

  test(
    'stop then play during pause fade cannot pause or dispose the new voice',
    () async {
      await play();
      audio.pauseGate = Completer<void>();
      player.pause();
      await drain();
      final stopping = player.stop(), starting = play();
      await drain();
      expect(audio.starts, 1);
      audio.pauseGate!.complete();
      await Future.wait([stopping, starting]);
      expect(
        audio.events,
        containsAllInOrder([
          'fade-pause',
          'pause:true',
          'stop',
          'dispose',
          'play',
        ]),
      );
      expect(audio.starts, 2);
      expect(audio.stops, 1);
      expect(audio.disposals, 1);
      expect(player.playing, true);
      expect(player.paused, false);
      expect(audio.nativePaused, false);
    },
  );

  test(
    'rapid pause resume pause during fade settles on the final requested state',
    () async {
      await play();
      audio.pauseGate = Completer<void>();
      player.pause();
      await drain();
      player.pause();
      player.pause();
      audio.pauseGate!.complete();
      await drain();
      expect(player.paused, true);
      expect(audio.nativePaused, true);
      expect(audio.events.where((event) => event == 'pause:false'), isEmpty);
      expect(audio.starts, 1);
      expect(session.states.last, true);
    },
  );

  test(
    'focus gain during a user pause fade never resumes user-paused music',
    () async {
      await play();
      audio.pauseGate = Completer<void>();
      player.pause();
      await drain();
      session.focus(PlaybackFocus.transientLoss);
      session.focus(PlaybackFocus.gained);
      audio.pauseGate!.complete();
      await drain();
      expect(player.paused, true);
      expect(audio.nativePaused, true);
      expect(audio.starts, 1);
      expect(audio.outputs, 1);
    },
  );

  test('focus denial never starts sound and releases session', () async {
    session.allowed = false;
    await expectLater(play(), throwsA(isA<PlaybackFocusUnavailable>()));
    expect(audio.starts, 0);
    expect(player.playing, false);
    expect(session.active, false);
  });

  test('start failure leaves no busy player, stream or session', () async {
    audio.failOutput = true;
    await expectLater(play(), throwsStateError);
    expect(audio.stops, 1);
    expect(audio.disposals, 1);
    expect(player.playing, false);
    expect(session.active, false);
    audio.failOutput = false;
    await play();
    expect(player.playing, true);
  });

  test(
    'app return repairs device without new voice or score position',
    () async {
      await play();
      final score = player.score, source = player.source;
      final frame = score!.frame;
      await Future.wait([player.recoverOutput(), player.recoverOutput()]);
      expect(audio.outputs, 2);
      expect(audio.starts, 1);
      expect(identical(player.score, score), true);
      expect(identical(player.source, source), true);
      expect(player.score!.frame, frame);
      expect(player.beatAt(0), 4);
      expect(player.paused, false);
    },
  );

  test('user pause stays paused on app return and focus regain', () async {
    await play();
    player.pause();
    await drain();
    session.focus(PlaybackFocus.transientLoss);
    session.focus(PlaybackFocus.gained);
    await drain();
    await player.recoverOutput();
    expect(player.paused, true);
    expect(audio.nativePaused, true);
    expect(audio.outputs, 1);
  });

  test('transient loss pauses and gain resumes same voice', () async {
    await play();
    session.focus(PlaybackFocus.transientLoss);
    await drain();
    expect(player.paused, true);
    expect(audio.nativePaused, true);
    session.focus(PlaybackFocus.gained);
    await drain();
    expect(player.paused, false);
    expect(audio.nativePaused, false);
    expect(audio.starts, 1);
    expect(audio.outputs, 2);
    expect(session.states.last, false);
  });

  test(
    'permanent focus loss does not auto resume, user can resume explicitly',
    () async {
      await play();
      session.focus(PlaybackFocus.permanentLoss);
      await drain();
      session.focus(PlaybackFocus.gained);
      await drain();
      expect(player.paused, true);
      player.pause();
      await drain();
      expect(session.begins, 2);
      expect(player.paused, false);
      expect(audio.nativePaused, false);
    },
  );

  test('focus loss during startup also pauses the native voice', () async {
    audio.outputGate = Completer<void>();
    final starting = play();
    await drain();
    session.focus(PlaybackFocus.transientLoss);
    expect(audio.nativePaused, true);
    audio.outputGate!.complete();
    await starting;
    expect(player.paused, true);
    expect(session.states.last, true);
    session.focus(PlaybackFocus.gained);
    await drain();
    expect(audio.nativePaused, false);
  });

  test('denied Resume preserves the paused score for a later retry', () async {
    final errors = <Object>[];
    player.onError = errors.add;
    await play();
    player.pause();
    await drain();
    final score = player.score;
    session.allowed = false;
    player.pause();
    await drain();
    expect(player.playing, true);
    expect(player.paused, true);
    expect(identical(player.score, score), true);
    expect(audio.stops, 0);
    expect(errors.single, isA<PlaybackFocusUnavailable>());
    session.allowed = true;
    player.pause();
    await drain();
    expect(player.paused, false);
    expect(audio.nativePaused, false);
    expect(audio.starts, 1);
  });

  test(
    'focus loss followed immediately by denied Resume pauses native audio',
    () async {
      await play();
      session.allowed = false;
      session.focus(PlaybackFocus.transientLoss);
      player.pause();
      await drain();
      expect(player.playing, true);
      expect(player.paused, true);
      expect(audio.nativePaused, true);
    },
  );

  test(
    'stop during focus request cannot restore paused/playing state later',
    () async {
      await play();
      player.pause();
      await drain();
      session.beginGate = Completer<void>();
      session.allowed = false;
      player.pause();
      await drain();
      final stopped = player.stop();
      session.beginGate!.complete();
      await stopped;
      expect(player.playing, false);
      expect(player.paused, false);
      expect(session.active, false);
    },
  );

  test(
    'rapid loss/gain/loss finishes paused with no stale gain restart',
    () async {
      await play();
      session.focus(PlaybackFocus.transientLoss);
      session.focus(PlaybackFocus.gained);
      session.focus(PlaybackFocus.permanentLoss);
      await drain();
      expect(player.paused, true);
      expect(audio.nativePaused, true);
      expect(session.states.last, true);
    },
  );

  test(
    'stop cancels queued recovery, focus gain and pause operations',
    () async {
      await play();
      session.focus(PlaybackFocus.transientLoss);
      session.focus(PlaybackFocus.gained);
      final recovery = player.recoverOutput();
      final stopped = player.stop();
      await Future.wait([recovery, stopped]);
      expect(audio.outputs, 1);
      expect(audio.stops, 1);
      expect(player.playing, false);
      expect(session.active, false);
    },
  );

  test(
    'invalid voice or repeated stalled recovery fails visibly, not forever',
    () async {
      final errors = <Object>[];
      player.onError = errors.add;
      await play();
      audio.voiceValid = false;
      await player.recoverOutput();
      await drain();
      expect(errors, hasLength(1));
      expect(player.playing, false);
      expect(session.active, false);
      await play();
      await player.recoverOutput(stalled: true);
      await player.recoverOutput(stalled: true);
      await player.recoverOutput(stalled: true);
      await drain();
      expect(errors, hasLength(2));
      expect(player.playing, false);
    },
  );

  test('notification/system stop clears playback state immediately', () async {
    var changes = 0;
    player.onStateChanged = () => changes++;
    await play();
    session.focus(PlaybackFocus.stop);
    await drain();
    expect(player.playing, false);
    expect(changes, greaterThan(0));
    expect(audio.stops, 1);
    expect(session.active, false);
  });
}
