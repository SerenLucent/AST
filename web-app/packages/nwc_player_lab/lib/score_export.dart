import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'live_score.dart';
import 'main.dart' show Part;
import 'part_synthesizer.dart';

enum ScoreExportFormat {
  mp3('MP3', '.mp3'),
  midi('MIDI', '.mid');

  const ScoreExportFormat(this.label, this.extension);
  final String label, extension;
}

class ScoreExportOptions {
  const ScoreExportOptions({
    required this.format,
    required this.baseName,
    required this.repeat,
    required this.repeatCount,
    this.startBar,
    this.endBar,
  });
  final ScoreExportFormat format;
  final String baseName;
  final bool repeat;
  final int repeatCount;
  final int? startBar, endBar;
  String get fileName => '$baseName${format.extension}';
}

class ExportCancelled implements Exception {}

class ExportTooLarge implements Exception {}

/// Immutable selection/mix snapshot. Rendering never touches live playback.
class ScoreExportJob {
  ScoreExportJob({
    required this.font,
    required List<Part> parts,
    required Map<Part, double> gains,
    required Set<int> enabled,
    required this.bpm,
    required this.options,
    required int lastBar,
  }) : parts = List.of(parts),
       gains = Map.of(gains),
       enabled = Set.of(enabled) {
    if (parts.isEmpty ||
        enabled.isEmpty ||
        !bpm.isFinite ||
        bpm <= 0 ||
        options.repeatCount < 1) {
      throw ArgumentError('Invalid export');
    }
    if (options.repeat &&
        (options.startBar == null ||
            options.endBar == null ||
            options.startBar! < 1 ||
            options.endBar! < options.startBar! ||
            options.endBar! > lastBar)) {
      throw ArgumentError('Invalid bar range');
    }
  }
  final ByteData font;
  final List<Part> parts;
  final Map<Part, double> gains;
  final Set<int> enabled;
  final double bpm;
  final ScoreExportOptions options;
  int get repetitions => options.repeat ? options.repeatCount : 1;
  double gain(int index) =>
      enabled.contains(index) ? (gains[parts[index]] ?? 1) : 0;
  LiveScore score({double tail = 0}) {
    final result = LiveScore(
      font,
      parts,
      bpm,
      options.repeat ? parts.first.beatAtBar(options.startBar! - 1) : 0,
      endBeat: options.repeat ? parts.first.beatAtBar(options.endBar!) : null,
      tailSeconds: tail,
    );
    for (var i = 0; i < parts.length; i++) {
      result.volume(parts[i], gain(i));
    }
    return result;
  }
}

abstract class Mp3Sink {
  Future<void> start();
  Future<void> chunk(Int16List pcm);
  Future<Uint8List> finish();
  void cancel();
}

Future<Uint8List> exportMp3(
  ScoreExportJob job,
  Mp3Sink sink,
  bool Function() cancelled,
  void Function(double) progress,
) async {
  void check() {
    if (cancelled()) throw ExportCancelled();
  }

  try {
    check();
    var score = job.score(tail: job.repetitions == 1 ? 2 : 0);
    final duration = score.durationSeconds * job.repetitions;
    // 128-kbit MP3 output capped at 64 MiB; PCM is always streamed in small blocks.
    if (!duration.isFinite || (duration + 2) * 16000 > 64 * 1024 * 1024) {
      throw ExportTooLarge();
    }
    final total =
        (score.durationSeconds * LiveScore.sampleRate).ceil() *
            job.repetitions +
        2 * LiveScore.sampleRate;
    var done = 0;
    await sink.start();
    for (var repeat = 0; repeat < job.repetitions; repeat++) {
      check();
      if (repeat > 0) {
        score = job.score(tail: repeat == job.repetitions - 1 ? 2 : 0);
      }
      while (!score.ended) {
        check();
        final audio = score.render(4096);
        final pcm = Int16List(audio.length);
        for (var i = 0; i < audio.length; i++) {
          pcm[i] = (audio[i] * 32767).round();
        }
        await sink.chunk(
          pcm,
        ); // Worker acknowledgement also yields to UI/cancel.
        done += pcm.length;
        progress(math.min(.99, done / math.max(1, total)));
      }
    }
    check();
    final bytes = await sink.finish();
    check();
    progress(1);
    return bytes;
  } finally {
    sink.cancel();
  }
}

List<int> _vlq(int value) {
  if (value < 0 || value > 0x0fffffff) throw ExportTooLarge();
  final result = [value & 127];
  while ((value >>= 7) > 0) {
    result.insert(0, (value & 127) | 128);
  }
  return result;
}

List<int> _be(int value, int size) => [
  for (var shift = (size - 1) * 8; shift >= 0; shift -= 8)
    (value >> shift) & 255,
];
List<int> _meta(int type, List<int> value) => [
  255,
  type,
  ..._vlq(value.length),
  ...value,
];
void _track(BytesBuilder output, BytesBuilder data) {
  final bytes = data.takeBytes();
  output.add([...ascii.encode('MTrk'), ..._be(bytes.length, 4)]);
  output.add(bytes);
}

/// SMF format 1. Real playback timings (tempo changes/fermatas included) are
/// baked into ticks against the selected base tempo, not reinterpreted by DAWs.
Future<Uint8List> exportMidi(
  ScoreExportJob job,
  bool Function() cancelled,
  void Function(double) progress,
) async {
  void check() {
    if (cancelled()) throw ExportCancelled();
  }

  check();
  final score = job.score();
  final selected = [
    for (var i = 0; i < job.parts.length; i++)
      if (job.enabled.contains(i)) i,
  ];
  if (score.events.length * job.repetitions > 1000000) throw ExportTooLarge();
  const ppq = 960;
  final tempo = (60000000 / job.bpm).round().clamp(1, 0xffffff);
  int ticks(double seconds) => (seconds * ppq * 1000000 / tempo).round();
  final totalTicks = ticks(score.durationSeconds * job.repetitions);
  _vlq(totalTicks); // Validate duration before allocating tracks.
  final output = BytesBuilder(copy: false)..add([
    ...ascii.encode('MThd'),
    0,
    0,
    0,
    6,
    0,
    1,
    ..._be(selected.length + 1, 2),
    ..._be(ppq, 2),
  ]);
  _track(
    output,
    BytesBuilder()..add([
      0,
      ..._meta(0x51, _be(tempo, 3)),
      ..._vlq(totalTicks),
      255,
      47,
      0,
    ]),
  );
  var melodic = 0, drums = 0;
  for (var n = 0; n < selected.length; n++) {
    check();
    final index = selected[n], part = job.parts[index];
    final ordinal = part.isPercussion ? drums++ : melodic++;
    final port = part.isPercussion ? ordinal : ordinal ~/ 15;
    final slot = ordinal % 15;
    final channel = part.isPercussion ? 9 : (slot >= 9 ? slot + 1 : slot);
    final track = BytesBuilder(copy: false)..add([
      0,
      ..._meta(3, utf8.encode(part.name)),
      0,
      ..._meta(0x21, [port]),
      0,
      0xb0 | channel,
      7,
      partMidiVolume(part, job.gain(index)),
      0,
      0xb0 | channel,
      10,
      part.isPercussion ? part.midiPan : 64,
    ]);
    final events =
        score.events.where((event) => event.channel == index).toList();
    var last = 0, count = 0;
    for (var repeat = 0; repeat < job.repetitions; repeat++) {
      for (final event in events) {
        final seconds = math.min(
          score.durationSeconds,
          event.frame / LiveScore.sampleRate,
        );
        final tick = ticks(repeat * score.durationSeconds + seconds);
        track.add(_vlq(tick - last));
        last = tick;
        track.add(
          event.program != null
              ? [0xc0 | channel, event.program!.clamp(0, 127)]
              : [
                ((event.on ? 0x90 : 0x80) | channel),
                event.key.clamp(0, 127),
                event.on ? event.velocity.clamp(0, 127) : 0,
              ],
        );
        if (++count % 10000 == 0) {
          await Future<void>.delayed(Duration.zero);
          check();
        }
      }
    }
    track.add([
      ..._vlq(totalTicks - last),
      0xb0 | channel,
      123,
      0,
      0,
      255,
      47,
      0,
    ]);
    _track(output, track);
    progress((n + 1) / selected.length);
    await Future<void>.delayed(Duration.zero);
  }
  check();
  return output.takeBytes();
}
