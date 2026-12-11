import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'score_export.dart';

const scoreExportChannel = MethodChannel('nwc/score_export');

/// Streaming adapter to the bundled, offline LAME encoder. Native playback
/// remains SoLoud; the isolated JS runtime is used only for MP3 compression.
class NativeMp3Sink implements Mp3Sink {
  final _bytes = BytesBuilder(copy: false);
  bool _cancelled = false;
  void _check() {
    if (_cancelled) throw ExportCancelled();
  }

  void _add(Uint8List? data) {
    _check();
    if (data == null) throw StateError('No encoder response');
    if (_bytes.length + data.length > 64 * 1024 * 1024) throw ExportTooLarge();
    _bytes.add(data);
  }

  @override
  Future<void> start() async {
    _check();
    await scoreExportChannel.invokeMethod<Uint8List>('startEncoder');
    _check();
  }

  @override
  Future<void> chunk(Int16List pcm) async {
    _check();
    // Explicit little-endian wire format, independent of host endianness.
    final data = ByteData(pcm.length * 2);
    for (var i = 0; i < pcm.length; i++) {
      data.setInt16(i * 2, pcm[i], Endian.little);
    }
    _add(
      await scoreExportChannel.invokeMethod<Uint8List>(
        'encodeChunk',
        data.buffer.asUint8List(),
      ),
    );
  }

  @override
  Future<Uint8List> finish() async {
    _check();
    _add(await scoreExportChannel.invokeMethod<Uint8List>('finishEncoder'));
    return _bytes.takeBytes();
  }

  @override
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _bytes.clear();
    unawaited(
      scoreExportChannel
          .invokeMethod<void>('cancelEncoder')
          .catchError((Object _) {}),
    );
  }
}

Future<String?> saveScoreExport(
  Uint8List bytes,
  ScoreExportOptions options,
) async {
  final result = await scoreExportChannel.invokeMapMethod<String, dynamic>(
    'saveFile',
    {
      'bytes': bytes,
      'name': options.fileName,
      'mime':
          options.format == ScoreExportFormat.mp3 ? 'audio/mpeg' : 'audio/midi',
    },
  );
  // Null means the user canceled, not that a file was written.
  return result?['name'] as String?;
}
