import 'dart:math' as math;
import 'package:dart_melty_soundfont/channel.dart';
import 'package:dart_melty_soundfont/dart_melty_soundfont.dart';
import 'main.dart' show Part;

/// A synth channel belongs to a staff, not to its original MIDI channel number.
/// Keep this isolation for per-part gain/mute and duplicate source channels,
/// but carry the source channel's drum role into the SoundFont bank selection.
void configurePartChannels(Synthesizer synth, List<Part> parts) {
  if (parts.length > Synthesizer.channelCount) {
    throw ArgumentError(
      'At most ${Synthesizer.channelCount} parts are supported',
    );
  }
  if (parts.any((part) => part.isPercussion) &&
      !synth.soundFont.presets.any(
        (preset) => preset.bankNumber == 128 && preset.patchNumber == 0,
      )) {
    // Never silently substitute piano when a drum bank was not packaged.
    throw StateError('The player SoundFont is missing its standard drum kit');
  }
  for (var index = 0; index < parts.length; index++) {
    synth.channels[index] = Channel.create(synth, parts[index].isPercussion);
    if (parts[index].isPercussion) {
      synth.channels[index].setVolumeCoarse(partMidiVolume(parts[index], 1));
      synth.channels[index].setPanCoarse(parts[index].midiPan);
    }
  }
}

/// Drum CC7 is squared by the synth. Lift quiet authored drum levels by up
/// to 6 dB, tapering to zero boost at full scale. User mute/fades apply last.
int partMidiVolume(Part part, double gain) {
  final v = part.midiVolume.clamp(0, 127);
  final level = part.isPercussion ? math.min(v * 1.41254, math.sqrt(v * 127)) : 127;
  return (gain * level).round().clamp(0, 127);
}
