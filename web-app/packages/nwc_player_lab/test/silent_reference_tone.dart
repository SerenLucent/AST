import 'dart:typed_data';
import 'package:nwc_player_lab/reference_tone.dart';

/// UI-only tests inject this just as they inject RecordingLivePlayer.
/// Actual native preparation/timing is covered by integration_test on Android.
class SilentReferenceTone extends ReferenceTonePlayer {
  @override
  Future<void> prepare(ByteData font, String note) async {}
  @override
  Future<void> start(ByteData font, String note) async {}
}
