import 'dart:math' as math;
import 'dart:typed_data';
import 'live_score.dart';

/// Bound local memory: very long scores can still use the incremental player.
const maxMediaFrames = 64 * 1024 * 1024 ~/ 2;

/// Render the exact live score (including repeats, tempo, drums, transpositions
/// and mixer settings). One allocation, no unbounded list of floating samples.
Future<Uint8List?> scoreMediaWav(
  LiveScore score,
  bool Function() cancelled,
) async {
  if (score.endFrame > maxMediaFrames)
    throw RangeError('Score exceeds media buffer');
  if (cancelled()) return null;
  final frames = math.max(score.endFrame, 1);
  final bytes = Uint8List(44 + frames * 2);
  final data = ByteData.sublistView(bytes);
  void text(int at, String value) =>
      bytes.setRange(at, at + value.length, value.codeUnits);
  void u32(int at, int value) => data.setUint32(at, value, Endian.little);
  void u16(int at, int value) => data.setUint16(at, value, Endian.little);
  text(0, 'RIFF');
  u32(4, bytes.length - 8);
  text(8, 'WAVEfmt ');
  u32(16, 16);
  u16(20, 1);
  u16(22, 1);
  u32(24, LiveScore.sampleRate);
  u32(28, LiveScore.sampleRate * 2);
  u16(32, 2);
  u16(34, 16);
  text(36, 'data');
  u32(40, frames * 2);
  var offset = 44;
  final slice = Stopwatch()..start();
  while (!score.ended) {
    if (cancelled()) return null;
    final pcm = score.render(4096);
    for (final sample in pcm) {
      data.setInt16(offset, (sample * 32767).round(), Endian.little);
      offset += 2;
    }
    if (slice.elapsedMilliseconds >= 12) {
      await Future<void>.delayed(Duration.zero);
      slice.reset();
    }
  }
  return cancelled() ? null : bytes;
}
