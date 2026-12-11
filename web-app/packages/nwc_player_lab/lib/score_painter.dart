import 'dart:math';
import 'package:flutter/material.dart';
import 'main.dart' show Part, Note;
import 'tempo_map.dart';

// NWC Spacer Width values are engraving units, not logical screen pixels.
// Composer uses them to reserve room inside the current measure.
const double nwcSpacerPixelsPerUnit = .4;

// Display beats are normalized to the measure width, including pickups.
// Only the written NWC duration determines the flag count and rest glyph.
int _writtenFlags(String dur) => const {
  '8th': 1, '16th': 2, '32nd': 3, '64th': 4,
}[dur.split(',').first] ?? 0;

void _centeredMusicGlyph(Canvas canvas, String symbol, double x, double baselineY, Color color) {
  final glyph = TextPainter(
    text: TextSpan(text: symbol, style: TextStyle(fontFamily: 'ScoreMusic', fontSize: 40, color: color)),
    textDirection: TextDirection.ltr,
  )..layout();
  final baseline = glyph.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  glyph.paint(canvas, Offset(x - glyph.width / 2, baselineY - baseline));
  glyph.dispose();
}

void _drawNoteFlag(Canvas canvas, int count, bool up, double stemX, double stemEnd) {
  final code = 0xe240 + 2 * (count - 1) + (up ? 0 : 1);
  final flag = TextPainter(
    text: TextSpan(text: String.fromCharCode(code),
        style: const TextStyle(fontFamily: 'ScoreMusic', fontSize: 40, color: Colors.black)),
    textDirection: TextDirection.ltr,
  )..layout();
  final baseline = flag.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  flag.paint(canvas, Offset(stemX - .6, stemEnd - baseline));
  flag.dispose();
}

void drawScoreRest(
  Canvas c,
  Note rest,
  double top,
  double dx,
  double barStart, {
  Color color = Colors.black,
  double measureWidth = FullScore.barWidth,
}) {
  if (!rest.visibleRest) return;
  // NWC rest offsets are signed staff steps. A positive step moves the rest up.
  final offset = RegExp(r'(?:^|,)VertOffset=([+-]?\d+)(?:,|$)').firstMatch(rest.opts);
  if (offset != null) top -= (int.tryParse(offset[1]!) ?? 0) * 5.0;
  final pen = Paint()..color = color;
  if (rest.dur.startsWith('Whole') || rest.dur.startsWith('Half')) {
    c.drawRect(
      Rect.fromLTWH(
        rest.dur.startsWith('Whole')
            ? barStart + measureWidth / 2
            : dx - 5,
        top + (rest.dur.startsWith('Whole') ? 10 : 16),
        12,
        4,
      ),
      pen,
    );
  } else {
    final code = String.fromCharCode(0xe4e5 + _writtenFlags(rest.dur));
    final glyph = TextPainter(
      text: TextSpan(
        text: code,
        style: TextStyle(fontFamily: 'ScoreMusic', fontSize: 40, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(
      c,
      Offset(
        dx - 5,
        top +
            20 -
            glyph.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
  }
  if (rest.dur.contains('Dotted')) {
    c.drawCircle(Offset(dx + 13, top + 17), 1.8, pen);
  }
}

// The same printed key width positions both the opening and inline meters.
int _printedKeyCount(String? signature) => (signature ?? '').split(',')
    .where((t) => t.length == 2 && '#b'.contains(t[1])).length;

double _openingMeterX(String key, String meter) {
  final endOfKey = 105.0 + 12 * _printedKeyCount(key) + 4;
  final beforeBar = min(185.0, FullScore.left - _meterWidth(meter) - 4);
  return endOfKey <= beforeBar ? beforeBar : FullScore.left + 4;
}

double _inlineMeterX(double barX, String? key) {
  final count = _printedKeyCount(key);
  return count == 0 ? barX + 4 : barX + 8 + count * 12 + 4;
}

double _meterWidth(String signature) {
  final values = signature.split('/');
  return values.length == 2 ? 20.0 * max(values.first.length, values.last.length) : 20.0;
}

void _drawMeter(Canvas canvas, String signature, double x, double top) {
  TextPainter glyphs(String value) => TextPainter(
    text: TextSpan(text: value, style: const TextStyle(
      fontFamily: 'ScoreMusic', fontSize: 40, color: Colors.black,
    )),
    textDirection: TextDirection.ltr,
  )..layout();
  void paintRow(TextPainter row, double left, double baseline) {
    row.paint(canvas, Offset(left, baseline - row.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
  }
  if (signature == 'Common' || signature == 'AllaBreve') {
    paintRow(glyphs(String.fromCharCode(signature == 'Common' ? 0xe08a : 0xe08b)), x, top + 20);
    return;
  }
  final values = signature.split('/');
  if (values.length != 2) return;
  TextPainter digits(String text) => glyphs(String.fromCharCodes(
    text.codeUnits.map((digit) => 0xe080 + digit - 0x30),
  ));
  final upper = digits(values.first), lower = digits(values.last);
  final width = max(upper.width, lower.width);
  paintRow(upper, x + (width - upper.width) / 2, top + 10);
  paintRow(lower, x + (width - lower.width) / 2, top + 30);
}

double scoreX(Part part, int firstBar, double beat, {bool headerless = false, double measureWidth = FullScore.barWidth}) {
  final bar = (beat / 4).floor();
  final signature = part.keyChanges[bar * 4.0];
  final meter = part.timeChanges[bar * 4.0];
  final openingSpace = bar == 0 && !headerless
      ? max(0.0, _openingMeterX(part.keyAt(0), part.timeSignature) + _meterWidth(part.timeSignature) + 10 - (FullScore.left + 20))
      : bar == 0 && headerless ? _meterWidth(part.timeSignature) + 4 : 0.0;
  final reserve = openingSpace +
      (meter != null && bar > 0 ? _meterWidth(meter) + 4 : 0.0) +
      (signature != null && (bar > firstBar || headerless)
          ? signature.split(',').where((s) => s.isNotEmpty).length * 12.0 + 14
          : 0.0);
  final barSpacers = part.spacers.where(
    (spacer) => (spacer.$1 / 4).floor() == bar,
  );
  final totalSpacerWidth = barSpacers.fold(
    0.0,
    (total, spacer) => total + spacer.$2 * nwcSpacerPixelsPerUnit,
  );
  final spacerOffset = barSpacers
      .where((spacer) => spacer.$1 <= beat + .000001)
      .fold(0.0, (total, spacer) => total + spacer.$2 * nwcSpacerPixelsPerUnit);
  final rhythmicWidth = max(
    40.0,
    measureWidth -
        reserve -
        40.0 - // Reserve both bar margins before distributing the beats.
        totalSpacerWidth -
        (totalSpacerWidth > 0 ? 16.0 : 0.0),
  );
  final barLeft = FullScore.left + (bar - firstBar) * measureWidth;
  final position =
      barLeft +
      20 +
      reserve +
      (beat - bar * 4) / 4 * rhythmicWidth +
      spacerOffset;
  // Every measure is a hard engraving cell. Malformed or unusually large
  // authored spacing must never push an event into its neighbouring measure.
  return position
      .clamp(barLeft + 8.0, barLeft + measureWidth - 16.0)
      .toDouble();
}

List<int> keyPositions(String signature, String clef) {
  const flats = {'B': 0, 'E': 3, 'A': -1, 'D': 2, 'G': -2, 'C': 1, 'F': -3};
  const sharps = {'F': 4, 'C': 1, 'G': 5, 'D': 2, 'A': -1, 'E': 3, 'B': 0};
  final positions = [
    for (final token in signature.split(','))
      if (token.length == 2 && '#b'.contains(token[1]))
        ((token[1] == 'b' ? flats : sharps)[token[0]] ?? 0) -
            (clef == 'Bass' || clef == 'Percussion'
                ? 2
                : clef == 'Alto'
                ? 1
                : clef == 'Tenor'
                ? -1
                : 0),
  ];
  return [
    for (final pos in positions) clef == 'Tenor' && pos > 4 ? pos - 7 : pos,
  ];
}

void drawClef(
  Canvas canvas,
  String clef,
  double x,
  double top, {
  double size = 40,
}) {
  final glyph = switch (clef) {
    'Bass' => '\uE062',
    'Alto' || 'Tenor' => '\uE05C',
    'Percussion' => '\uE069',
    _ => '\uE050',
  };
  final anchor = switch (clef) {
    'Bass' || 'Tenor' => 10.0,
    'Alto' || 'Percussion' => 20.0,
    _ => 30.0,
  };
  final painter = TextPainter(
    text: TextSpan(
      text: glyph,
      style: TextStyle(
        fontFamily: 'ScoreMusic',
        fontSize: size,
        color: Colors.black,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(
    canvas,
    Offset(
      x,
      top +
          anchor -
          painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    ),
  );
}

class FullScore extends CustomPainter {
  FullScore(
    this.parts,
    this.firstBar, {
    this.tempo = 157,
    this.barsPerSystem = 4,
    this.measureWidth = barWidth,
    this.activeBeat,
    this.headerless = false,
  });
  final int barsPerSystem;
  final double measureWidth;
  final bool headerless;
  final double? activeBeat;
  final double tempo;
  final List<Part> parts;
  final int firstBar;
  // NWC Composer expands content-heavy measures substantially. Keep a
  // generous fixed minimum so sixteenth-note beams and Korean lyrics do not
  // collide even before authored Spacer values are applied.
  static const left = 210.0, barWidth = 380.0, staffStride = 110.0;
  // Notes and their syllables share one horizontal coordinate. A short note
  // can carry a wide syllable; measure the actual text before choosing a width.
  static final _lyricWidths = Expando<Map<int, double>>();
  // Leave a small inset inside the per-measure clip. A long opening
  // syllable can be wider than twice the distance to the first head.
  static double lyricLeft(double head, double width, double barLeft, double span) {
    final lo = barLeft + 3;
    return (head - width / 2).clamp(lo, max(lo, barLeft + span - width - 3)).toDouble();
  }
  static double widthForParts(List<Part> parts, {int? bar}) {
    var width = barWidth;
    for (final part in parts) {
      final widths = _lyricWidths[part] ??= _measureLyricWidths(part);
      width = max(width, widths[bar ?? -1] ?? barWidth);
    }
    return width;
  }

  static Map<int, double> _measureLyricWidths(Part part) {
    final result = <int, double>{}, textWidths = <String, double>{};
    final anchors = <double, double>{};
    final single = part.verses.keys.every((v) => v == 1) &&
        part.lowerBoundary != null && part.bottomLyricOffset != null;
    final style = TextStyle(fontFamily: 'ScoreText',
        fontSize: single ? part.lyricTextSize ?? 13 : 13,
        fontWeight: part.lyricBold ? FontWeight.bold : (single ? FontWeight.normal : FontWeight.w600),
        fontStyle: part.lyricItalic ? FontStyle.italic : FontStyle.normal);
    for (final note in part.notes) {
      if (note.grace) continue;
      for (final word in note.lyricLines.values.where((s) => s.isNotEmpty)) {
        final width = textWidths.putIfAbsent(word, () {
          final p = TextPainter(text: TextSpan(text: word, style: style),
              textDirection: TextDirection.ltr)..layout();
          final value = p.width;
          p.dispose();
          return value;
        });
        anchors[note.beat] = max(anchors[note.beat] ?? 0, width);
      }
    }
    double? last;
    for (final beat in anchors.keys.toList()..sort()) {
      final bar = (beat / 4).floor();
      if (single && anchors[beat]! + 6 > barWidth) {
        final minimum = (anchors[beat]! + 6).ceilToDouble();
        result[bar] = max(result[bar] ?? barWidth, minimum);
        result[-1] = max(result[-1] ?? barWidth, minimum);
      }
      if (last != null && (last / 4).floor() == bar) {
        final x1 = scoreX(part, bar, last, headerless: true);
        final x2 = scoreX(part, bar, beat, headerless: true);
        final w1 = anchors[last]!, w2 = anchors[beat]!;
        final shortage = single
            ? lyricLeft(x1, w1, left, barWidth) + w1 + 4 - lyricLeft(x2, w2, left, barWidth)
            : (w1 + w2) / 2 + 4 - (x2 - x1);
        if (shortage > 0) {
          final width = (barWidth + shortage * 4 / (beat - last)).ceilToDouble();
          result[bar] = max(result[bar] ?? barWidth, width);
          result[-1] = max(result[-1] ?? barWidth, width);
        }
      }
      last = beat;
    }
    return result;
  }

  static double aboveStaffExtra(Part part) {
    var extra = 0.0;
    for (final mark in part.texts) {
      final music = mark.value.runes.any((r) => r > 0x1D000 || (r >= 0x2669 && r <= 0x266F));
      extra = max(extra, (mark.pos * 5.0 + (music ? 14 : 0) - 40).clamp(0.0, 320.0));
    }
    return extra;
  }
  static double staffHeight(Part part) {
    final lastVerse = part.verses.keys.fold<int>(0, max).clamp(0, 8);
    final authored = lastVerse == 1 && part.lowerBoundary != null && part.bottomLyricOffset != null
        ? 20.0 + (part.lowerBoundary! - part.bottomLyricOffset!) * 5 + 4 : 0.0;
    return aboveStaffExtra(part) + max(staffStride + 17.0 * max(0, lastVerse - 2), authored);
  }

  static double systemHeight(List<Part> parts) =>
      parts.fold<double>(40, (height, part) => height + staffHeight(part));

  Part? paintingPart;
  double x(double beat) =>
      scoreX(paintingPart!, firstBar, beat, headerless: headerless, measureWidth: measureWidth);
  Rect text(
    Canvas c,
    String value,
    double dx,
    double dy, {
    double size = 13,
    bool italic = false,
    FontWeight? weight,
    List<Rect?> avoid = const [],
    double? barEnd,
  }) {
    final music = value.runes.any(
      (r) => r > 0x1D000 || (r >= 0x2669 && r <= 0x266F),
    );
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: Colors.black,
          fontSize: size,
          fontWeight: weight ?? (music ? FontWeight.w400 : FontWeight.w600),
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          fontFamily:
              value.runes.any(
                    (r) => r > 0x1D000 || (r >= 0x2669 && r <= 0x266F),
                  )
                  ? 'ScoreMusic'
                  : 'ScoreText',
          fontFamilyFallback: const ['ScoreText', 'ScoreMusic'],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var position = Offset(dx, dy - (music ? size : 0));
    if (avoid.isNotEmpty && barEnd != null) {
      // Keep marks on their authored beat and staff height. Only displace an
      // overlapping label, staying inside its measure whenever space permits.
      final box = position & painter.size;
      final obstacles = avoid.whereType<Rect>().map((r) => r.inflate(4)).where(
        (r) => r.top < box.bottom && r.bottom > box.top,
      ).toList()..sort((a, b) => a.left.compareTo(b.left));
      var right = box.left;
      for (final r in obstacles) {
        if (right < r.right && right + box.width > r.left) right = r.right;
      }
      if (right != box.left) {
        var left = box.left;
        if (right + box.width > barEnd) {
          for (final r in obstacles.reversed) {
            if (left < r.right && left + box.width > r.left) left = r.left - box.width;
          }
        }
        position = Offset(left != box.left && left >= barEnd - measureWidth ? left : right, box.top);
      }
    }
    painter.paint(c, position);
    return position & painter.size;
  }

  void accidental(Canvas c, Note note, double dx, double dy) {
    final glyph =
        const {'#': '♯', 'b': '♭', 'n': '♮', 'x': '𝄪', 'v': '𝄫'}[note
            .accidental];
    if (glyph == null) return;
    final painter = TextPainter(
      text: TextSpan(
        text: glyph,
        style: const TextStyle(
          color: Colors.black,
          fontSize: 22,
          fontWeight: FontWeight.w400,
          fontFamily: 'ScoreMusic',
          fontFamilyFallback: ['ScoreText'],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // An accidental belongs to the note on its right. Keep its right edge close
    // to that notehead so it cannot read as a mark attached to the prior note.
    painter.paint(c, Offset(dx - painter.width - 5, dy - painter.height / 2));
  }

  @override
  void paint(Canvas c, Size size) {
    c.drawColor(Colors.white, BlendMode.src);
    final pen =
        Paint()
          ..color = Colors.black
          ..strokeWidth = 1.2;
    final outline =
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3;
    final headerMarks = <int, Rect>{};
    final barNumbers = <int, Rect>{};
    if (firstBar == 0 && parts.isNotEmpty && !parts.first.hasAuthoredTempo) {
      text(
        c,
        '${parts.first.tempoSymbolAt(0)} = ${(tempo / parts.first.tempoUnitAt(0)).round()}',
        70,
        10,
      );
    }
    var nextTop = 45.0;
    for (var row = 0; row < parts.length; row++) {
      final part = parts[row], extra = aboveStaffExtra(part);
      final top = nextTop + extra, middle = top + 20;
      final stride = staffHeight(part) - extra;
      nextTop += extra + stride;
      paintingPart = part;
      if (!headerless) {
        text(c, part.label, 4, top + 5, size: 15);
        text(c, part.name, 4, top + 27, size: 12);
      }
      for (var line = 0; line < 5; line++) {
        c.drawLine(
          Offset(headerless ? left : 60, top + line * 10),
          Offset(left + barsPerSystem * measureWidth, top + line * 10),
          pen,
        );
      }
      if (!headerless) {
        drawClef(c, part.clefAt(firstBar * 4.0), 65, top);
        final octave = part.octaveAt(firstBar * 4.0);
        if (octave.isNotEmpty) {
          text(
            c,
            '8',
            80,
            octave.contains('Up') ? top - 20 : top + 41,
            size: 12,
          );
        }
      }
      void drawKey(String signature, String clef, double startX) {
        final tokens =
            signature
                .split(',')
                .where((t) => t.length == 2 && '#b'.contains(t[1]))
                .toList();
        final positions = keyPositions(signature, clef);
        for (var i = 0; i < tokens.length; i++) {
          final glyph = TextPainter(
            text: TextSpan(
              text: tokens[i][1] == 'b' ? '\uE260' : '\uE262',
              style: const TextStyle(
                fontFamily: 'ScoreMusic',
                fontSize: 40,
                color: Colors.black,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final baseline = glyph.computeDistanceToActualBaseline(
            TextBaseline.alphabetic,
          );
          glyph.paint(
            c,
            Offset(startX + i * 12, middle - positions[i] * 5 - baseline),
          );
        }
      }

      if (!headerless) {
        drawKey(part.keyAt(firstBar * 4.0), part.clefAt(firstBar * 4.0), 105);
      }
      for (final change in part.clefChanges.entries) {
        if (change.key > 0 &&
            change.key >= firstBar * 4 &&
            change.key < (firstBar + barsPerSystem) * 4) {
          drawClef(c, change.value, x(change.key) - 26, top, size: 32);
          final octave = part.octaveAt(change.key);
          if (octave.isNotEmpty) {
            text(
              c,
              '8',
              x(change.key) - 16,
              octave.contains('Up') ? top - 20 : top + 41,
              size: 12,
            );
          }
        }
      }
      for (final change in part.keyChanges.entries) {
        if ((change.key > firstBar * 4 ||
                (headerless && change.key == firstBar * 4)) &&
            change.key < (firstBar + barsPerSystem) * 4) {
          drawKey(
            change.value,
            part.clefAt(change.key),
            left + (change.key / 4 - firstBar) * measureWidth + 8,
          );
        }
      }
      if (firstBar == 0) {
        final key = part.keyAt(0);
        _drawMeter(c, part.timeSignature,
            headerless ? _inlineMeterX(left, key) : _openingMeterX(key, part.timeSignature), top);
      }
      for (final change in part.timeChanges.entries) {
        if (change.key <= 0 ||
            change.key < firstBar * 4 ||
            change.key >= (firstBar + barsPerSystem) * 4) {
          continue;
        }
        final barX = left + (change.key / 4 - firstBar) * measureWidth;
        // A key in the system header is already to the left of the barline.
        final inlineKey = headerless || change.key > firstBar * 4
            ? part.keyChanges[change.key] : null;
        _drawMeter(c, change.value, _inlineMeterX(barX, inlineKey), top);
      }
      for (var b = 0; b <= barsPerSystem; b++) {
        final style = part.barStyles[(firstBar + b) * 4.0];
        c.drawLine(
          Offset(left + b * measureWidth, top),
          Offset(left + b * measureWidth, top + 40),
          pen,
        );
        if (style == 'Double') {
          c.drawLine(
            Offset(left + b * measureWidth - 4, top),
            Offset(left + b * measureWidth - 4, top + 40),
            pen,
          );
        }
        if (style != null &&
            (style.contains('Repeat') || style == 'SectionClose')) {
          final bx = left + b * measureWidth;
          final close = style.contains('Close');
          c.drawLine(
            Offset(bx + (close ? -5 : 5), top),
            Offset(bx + (close ? -5 : 5), top + 40),
            Paint()
              ..color = Colors.black
              ..strokeWidth = 3,
          );
          if (style.contains('Repeat')) {
            for (final yy in [middle - 5, middle + 5]) {
              c.drawCircle(Offset(bx + (close ? -12 : 12), yy), 2, pen);
            }
          }
        }
      }
      for (final ending in part.endings.entries) {
        var end = part.length;
        for (final next in part.endings.keys) {
          if (next > ending.key && next < end) end = next;
        }
        for (final boundary in part.barStyles.entries) {
          if (boundary.key > ending.key &&
              boundary.key < end &&
              boundary.value.contains('Close')) {
            end = boundary.key;
          }
        }
        final start = max(ending.key, firstBar * 4.0);
        final finish = min(end, (firstBar + barsPerSystem) * 4.0);
        if (start >= finish) continue;
        final sx = left + (start / 4 - firstBar) * measureWidth;
        final ex = left + (finish / 4 - firstBar) * measureWidth;
        c.drawLine(Offset(sx, top - 25), Offset(ex, top - 25), pen);
        if (start == ending.key) {
          c.drawLine(Offset(sx, top - 25), Offset(sx, top - 8), pen);
          text(c, '${ending.value}.', sx + 4, top - 24, size: 14);
        }
      }
      final flowBounds = <double, Rect>{};
      for (final annotation in part.texts.where(
        (t) =>
            (t.beat - (t.rightAligned ? .000001 : 0)) >= firstBar * 4 &&
            (t.beat - (t.rightAligned ? .000001 : 0)) <
                (firstBar + barsPerSystem) * 4,
      )) {
        final anchor = annotation.beat - (annotation.rightAligned ? .000001 : 0);
        final annotationBar = (max(0.0, anchor) / 4).floor();
        final edgeFermata = annotation.rightAligned &&
            (annotation.value == '𝄐' || annotation.value == '𝄑') &&
            (annotation.beat % 4).abs() < .000001;
        c.save();
        c.clipRect(
          Rect.fromLTWH(
            left + (annotationBar - firstBar) * measureWidth + 1,
            top - 40 - extra,
            measureWidth - 2 + (edgeFermata ? 14 : 0),
            stride + 40 + extra,
          ),
        );
        if (annotation.value == '\uE4CE') {
          // Right-aligned breaths belong before the barline, even at a system break.
          final atBarEnd = annotation.rightAligned && (annotation.beat % 4).abs() < .000001;
          final dx = atBarEnd
              ? left + (annotationBar + 1 - firstBar) * measureWidth - 8
              : x(annotation.beat) - (annotation.rightAligned ? 10 : 0);
          _centeredMusicGlyph(c, annotation.value, dx, middle - annotation.pos * 5, Colors.black);
          c.restore();
          continue;
        }
        if (annotation.value == '𝄐' || annotation.value == '𝄑') {
          _centeredMusicGlyph(c, annotation.value == '𝄐' ? '\uE4C0' : '\uE4C1',
              edgeFermata ? left + (annotationBar + 1 - firstBar) * measureWidth
                  : x(annotation.beat), middle - annotation.pos * 5, Colors.black);
          c.restore();
          continue;
        }
        if (annotation.value == 'To Coda 𝄌') {
          final dx =
              annotation.rightAligned
                  ? left + (annotation.beat / 4 - firstBar) * measureWidth - 85
                  : x(annotation.beat) - 15;
          final dy = middle - annotation.pos * 5 - 15;
          text(c, 'To Coda', dx, dy, size: 14, italic: true);
          text(c, '𝄌', dx + 60, dy + 18, size: 26);
          c.restore();
          continue;
        }
        final bounds = text(
          c,
          annotation.value,
          annotation.rightAligned
              ? left + (annotation.beat / 4 - firstBar) * measureWidth - 85
              : x(annotation.beat) - 15,
          middle - annotation.pos * 5 - 15,
          size: 14,
          italic: annotation.font.contains('Italic'),
        );
        if (row == 0 && bounds.top < 32 && bounds.bottom > 5) {
          final bx = left + (annotationBar-firstBar)*measureWidth;
          if (bounds.left < bx+50 && bounds.right > bx) {
            headerMarks.update(annotationBar,(r)=>r.expandToInclude(bounds),ifAbsent:()=>bounds);
          }
        }
        if (!annotation.rightAligned && (annotation.value == '𝄋' || annotation.value == '𝄌')) {
          flowBounds.update(annotation.beat, (previous) => previous.expandToInclude(bounds),
              ifAbsent: () => bounds);
        }
        c.restore();
      }
      if (row == 0) {
        for (var b = 0; b < barsPerSystem; b++) {
          final bar = firstBar + b;
          barNumbers[bar] = text(c, '${bar + 1}', left + b * measureWidth, 8,
              avoid: [headerMarks[bar]], barEnd: left + (b + 1) * measureWidth);
        }
      }
      if (part.printedTempoPositions.isNotEmpty || (row == 0 && !part.hasAuthoredTempo)) {
        for (final change in TempoMap(parts, tempo).rates.entries) {
          final pos = part.printedTempoPositions[change.key];
          if ((pos != null || (!part.hasAuthoredTempo && change.key > 0)) &&
              change.key >= firstBar * 4 &&
              change.key < (firstBar + barsPerSystem) * 4) {
            text(
              c,
              '${part.tempoSymbolAt(change.key)} = ${(change.value / part.tempoUnitAt(change.key)).round()}',
              left + (change.key / 4 - firstBar) * measureWidth + 4,
              middle - (pos ?? 8) * 5 - 8,
              avoid: [flowBounds[change.key], barNumbers[(change.key / 4).floor()]],
              barEnd: left + ((change.key / 4).floor() - firstBar + 1) * measureWidth,
            );
          }
        }
      }
      final notes =
          part.notes
              .where(
                (n) =>
                    n.beat >= firstBar * 4 &&
                    n.beat < (firstBar + barsPerSystem) * 4,
              )
              .toList();
      final chords = <double, List<Note>>{};
      for (final note in part.notes) {
        if (note.grace) continue;
        (chords[note.beat] ??= []).add(note);
      }
      List<Note> chord(Note n) =>
          (chords[n.beat] ?? [n])
              .where((head) => head.stemGroup == n.stemGroup)
              .toList();
      bool stemUp(Note n) {
        if (n.opts.contains('Stem=Down')) return false;
        if (n.opts.contains('Stem=Up')) return true;
        final group = chord(n);
        return group.map((other) => other.pos).reduce((a, b) => a + b) /
                group.length <=
            0;
      }

      final beamTips = <Note, double>{};
      final paintTremolos = <void Function()>[];
      final beamGroup = <Note>[];
      void beam() {
        if (beamGroup.length >= 2) {
          final up = stemUp(beamGroup.first);
          final ys = beamGroup.expand(chord).map((n) => middle - n.pos * 5);
          final beamY = up ? ys.reduce(min) - 30 : ys.reduce(max) + 30;
          final thick =
              Paint()
                ..color = Colors.black
                ..strokeWidth = 4;
          for (final n in beamGroup) {
            beamTips[n] = beamY;
            final dx = x(n.beat) + (up ? 5 : -5);
            final headYs = chord(n).map((head) => middle - head.pos * 5);
            c.drawLine(
              Offset(dx, up ? headYs.reduce(max) : headYs.reduce(min)),
              Offset(dx, beamY),
              pen,
            );
          }
          c.drawLine(
            Offset(x(beamGroup.first.beat) + (up ? 5 : -5), beamY),
            Offset(x(beamGroup.last.beat) + (up ? 5 : -5), beamY),
            thick,
          );
          for (var j = 0; j < beamGroup.length; j++) {
            final current = beamGroup[j];
            final dx = x(current.beat) + (up ? 5 : -5);
            for (var level = 2; level <= _writtenFlags(current.dur); level++) {
              final next = j+1 < beamGroup.length ? beamGroup[j+1] : null;
              final previous = j > 0 ? beamGroup[j-1] : null;
              final y = beamY + (up ? 7 : -7) * (level-1);
              if (next != null && _writtenFlags(next.dur) >= level) {
                c.drawLine(Offset(dx,y), Offset(x(next.beat)+(up ? 5 : -5),y), thick);
              } else if (previous == null || _writtenFlags(previous.dur) < level) {
                // An isolated higher beam is a short hook toward its neighbour.
                final neighbour = previous ?? next!;
                final distance = x(neighbour.beat)-x(current.beat);
                c.drawLine(Offset(dx,y), Offset(dx+distance.sign*min(10.0,distance.abs()/2),y), thick);
              }
            }
          }
        }
        beamGroup.clear();
      }

      for (var index = 0; index < notes.length; index++) {
        final n = notes[index], dx = x(n.beat), dy = middle - n.pos * 5;
        final noteBar = (n.beat / 4).floor();
        c.save();
        c.clipRect(
          Rect.fromLTWH(
            left + (noteBar - firstBar) * measureWidth + 1,
            top - 40,
            measureWidth - 2,
            stride + 40,
          ),
        );
        if (n.grace) {
          final group =
              part.notes
                  .where((other) => other.grace && other.beat == n.beat)
                  .toList();
          final gx = dx - 15 * (group.length - group.indexOf(n));
          c.drawOval(
            Rect.fromCenter(center: Offset(gx, dy), width: 7, height: 4.5),
            pen,
          );
          c.drawLine(Offset(gx + 3, dy), Offset(gx + 3, dy - 22), pen);
          if (group.length > 1) {
            c.drawLine(
              Offset(
                dx - 15 * group.length + 3,
                middle - group.first.pos * 5 - 22,
              ),
              Offset(dx - 12, middle - group.first.pos * 5 - 22),
              pen,
            );
          }
          c.restore();
          continue;
        }
        if (n.dur.contains('Triplet=First')) {
          final end =
              notes
                  .skip(index + 1)
                  .where(
                    (other) =>
                        !other.grace && other.dur.contains('Triplet=End'),
                  )
                  .firstOrNull;
          if (end != null) {
            final above = stemUp(n);
            final ex = x(end.beat), y = above ? top - 10 : top + 53;
            c.drawLine(Offset(dx, y + (above ? 5 : -5)), Offset(dx, y), pen);
            c.drawLine(Offset(dx, y), Offset(ex, y), pen);
            c.drawLine(Offset(ex, y), Offset(ex, y + (above ? 5 : -5)), pen);
            text(
              c,
              '3',
              (dx + ex) / 2 - 4,
              above ? y - 17 : y + 1,
              size: 13,
              italic: true,
            );
          }
        }
        final whole = n.dur.startsWith('Whole'),
            hollow = whole || n.dur.startsWith('Half');
        final percussion = n.head == 'x';
        final active =
            activeBeat != null &&
            activeBeat! >= n.beat &&
            activeBeat! < n.beat + n.duration;
        final headPen =
            Paint()
              ..color = active ? Colors.red : Colors.black
              ..strokeWidth = 1.2;
        final headOutline =
            Paint()
              ..color = active ? Colors.red : Colors.black
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.3;
        if (percussion) {
          c.drawLine(Offset(dx - 4, dy - 4), Offset(dx + 4, dy + 4), headPen);
          c.drawLine(Offset(dx - 4, dy + 4), Offset(dx + 4, dy - 4), headPen);
        } else if (whole) {
          _centeredMusicGlyph(c, '\uE0A2', dx, dy, headPen.color);
        } else {
          c.save();
          c.translate(dx, dy);
          c.rotate(-0.25);
          c.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: 11,
              height: 7,
            ),
            hollow ? headOutline : headPen,
          );
          c.restore();
        }
        for (var l = top - 10; l >= dy; l -= 10) {
          c.drawLine(Offset(dx - 9, l), Offset(dx + 9, l), pen);
        }
        for (var l = top + 50; l <= dy; l += 10) {
          c.drawLine(Offset(dx - 9, l), Offset(dx + 9, l), pen);
        }
        if (n.accidental.isNotEmpty) {
          accidental(c, n, dx, dy);
        }
        final flagCount = _writtenFlags(n.dur);
        final hasFlag = flagCount > 0 && !n.opts.contains('Beam');
        if (n.dur.contains('Dotted')) {
          // An up-stem flag curves into the space beside the notehead.
          final dotX = dx + (hasFlag && stemUp(n) ? 21 : 11);
          c.drawCircle(Offset(dotX, dy - 3), 1.8, pen);
        }
        final group = chord(n);
        final leader = identical(group.first, n);
        final up = stemUp(n);
        final headYs = group.map((head) => middle - head.pos * 5);
        final stemStart = up ? headYs.reduce(max) : headYs.reduce(min);
        // One articulation per rhythmic stem, including split-voice chords.
        // Augmentation dots above are still drawn separately for every head.
        if (leader) {
          bool marked(String name) => group.any((head) => head.dur.contains(name));
          final staccato = marked('Staccato'), tenuto = marked('Tenuto');
          if (staccato) {
            c.drawCircle(Offset(dx, stemStart + (up ? 12 : -12)), 1.8, pen);
          }
          if (marked('Accent')) {
            final distance = staccato || tenuto ? 22.0 : 15.0;
            final onStem = n.opts.split(',').contains('ArticulationsOnStem');
            final below = onStem ? !up : up;
            final outer = below ? headYs.reduce(max) : headYs.reduce(min);
            final ay = outer + (below ? distance : -distance);
            c.drawLine(Offset(dx - 5, ay - 3), Offset(dx + 5, ay), pen);
            c.drawLine(Offset(dx + 5, ay), Offset(dx - 5, ay + 3), pen);
          }
          if (tenuto) {
            final ay = stemStart + (up ? 15 : -15);
            c.drawLine(Offset(dx - 5, ay), Offset(dx + 5, ay), pen);
          }
        }
        final stemLength = hasFlag ? 35.0 : 30.0;
        final stemEnd = up ? headYs.reduce(min) - stemLength : headYs.reduce(max) + stemLength;
        final tremolo = n.tremolo;
        if (leader && tremolo != null && tremolo.visible) {
          paintTremolos.add(() {
          final sign = up ? 1.0 : -1.0;
          final center = whole ? dx : dx + (up ? 5 : -5);
          final tip = whole ? (up ? headYs.reduce(min) : headYs.reduce(max)) : (beamTips[n] ?? stemEnd);
          final distance = whole ? -10.0 : 5.0 + (flagCount == 0 ? 0.0 :
              (beamTips.containsKey(n) ? flagCount * 10.0 : flagCount * 7.5 + 19.0));
          final ink = Paint()..color = headPen.color;
          for (var i = 0; i < tremolo.strokes; i++) {
            final y = tip + sign * (distance + tremolo.offset * 5 + (whole ? -1 : 1) * i * 8);
            c.drawPath(Path()..moveTo(center - 6.8, y)..lineTo(center + 6.8, y - 3)
                ..lineTo(center + 6.8, y)..lineTo(center - 6.8, y + 3)..close(), ink);
          }
          });
        }
        if (!whole && !n.opts.contains('Beam') && leader) {
          final stemX = dx + (up ? 5 : -5);
          c.drawLine(Offset(stemX, stemStart), Offset(stemX, stemEnd), pen);
          if (flagCount > 0) _drawNoteFlag(c, flagCount, up, stemX, stemEnd);
        }
        final otherStemHasBeam = n.stemGroup != 0 && chords[n.beat]!.any(
            (head) => head.stemGroup != n.stemGroup && head.opts.contains('Beam'));
        if (leader && !otherStemHasBeam) {
          if (n.opts.contains('Beam=First')) beam();
          if (n.opts.contains('Beam')) {
            if (beamGroup.isNotEmpty &&
                (beamGroup.first.beat / 4).floor() != (n.beat / 4).floor()) {
              beam();
            }
            beamGroup.add(n);
          } else {
            beam();
          }
          if (n.opts.contains('Beam=End')) beam();
        }
        if (n.lyricLines.isEmpty && n.lyric.isNotEmpty) {
          text(c, n.lyric, dx - 6, top + 68, size: 13,
              weight: part.lyricBold ? FontWeight.bold : null, italic: part.lyricItalic);
        }
        for (final verse in n.lyricLines.entries) {
          if (verse.value.isNotEmpty) {
            if (verse.key == 1 && part.verses.keys.every((v) => v == 1) &&
                part.lowerBoundary != null && part.bottomLyricOffset != null) {
              final lyric = TextPainter(text:TextSpan(text:verse.value,style:TextStyle(
                fontFamily:'ScoreText',fontWeight:part.lyricBold ? FontWeight.bold : FontWeight.normal,
                fontStyle:part.lyricItalic ? FontStyle.italic : FontStyle.normal,color:Colors.black,
                fontSize:part.lyricTextSize ?? 13)),textDirection:TextDirection.ltr)..layout();
              final bottom = max(middle + (part.lowerBoundary! - part.bottomLyricOffset!) * 5,
                  top + 45 + lyric.height);
              final barLeft = left + (noteBar - firstBar) * measureWidth;
              lyric.paint(c,Offset(lyricLeft(dx, lyric.width, barLeft, measureWidth),bottom - lyric.height));
              lyric.dispose();
              continue;
            }
            text(
              c,
              verse.value,
              dx - 6,
              top + 68 + (verse.key - 1) * 17,
              size: 13, weight: part.lyricBold ? FontWeight.bold : null,
              italic: part.lyricItalic,
            );
          }
        }
        c.restore();
      }
      // Complete the final beam so its actual tip is available to stem-side slurs.
      beam();
      double? slurStemTip(Note note, bool above) {
        if (part.rests.contains(note) || note.dur.startsWith('Whole') || stemUp(note) != above) {
          return null;
        }
        final heads = chord(note);
        final beamY = beamTips[heads.first];
        if (beamY != null) return beamY;
        final ys = heads.map((head) => middle - head.pos * 5);
        final flagged = _writtenFlags(note.dur) > 0 && !note.opts.contains('Beam');
        final length = flagged ? 35.0 : 30.0;
        return above ? ys.reduce(min) - length : ys.reduce(max) + length;
      }
      // Connections are resolved over the entire staff, not the visible system.
      // This preserves ties crossing both bar lines and four-bar line breaks.
      final slurs = part.printedSlurs;
      final restHeads = part.rests.where((rest) => slurs.containsKey(rest));
      double anchorX(Note event) {
        if (event.dur.startsWith('Whole') && part.rests.contains(event)) {
          return left + ((event.beat / 4).floor() - firstBar + .5) * measureWidth;
        }
        return x(event.beat);
      }
      // A bar or system break crops the original curve; it must not introduce a new apex.
      c.save();
      c.clipRect(Rect.fromLTRB(left, 0, left + barsPerSystem * measureWidth, size.height));
      for (final source in [...part.notes, ...restHeads]) {
        // A Slur.ms user object is graphical only. It must not change the
        // note's duration, lyric eligibility or playback articulation.
        final dashedTarget = source.dashedSlur ? part.notes.where((n) =>
            !n.grace && (n.beat - source.beat - source.duration).abs() < .00001).firstOrNull : null;
        final boundary = source.beat + source.duration;
        final atRepeat = part.barStyles[boundary] == 'MasterRepeatClose';
        final tail = atRepeat ? Note(boundary, 0, source.pitch, source.pos) : null;
        for (final (kind, target) in [
          ('Tie',source.tieTo ?? (source.tie ? tail : null)),
          ('Slur',slurs[source] ?? (source.dur.contains('Slur') &&
              !slurs.containsValue(source) ? tail : null)),
          if (dashedTarget != null) ('Dashed',dashedTarget),
        ]) {
          if (target == null) continue;
          final from = firstBar * 4.0, until = (firstBar + barsPerSystem) * 4.0;
          if (target.beat < from || source.beat >= until) continue;
          final above =
              source.opts.contains('$kind=Upward') ||
              (!source.opts.contains('$kind=Downward') && !stemUp(source));
          final directed = kind == 'Slur' && (source.opts.contains('Slur=Upward') ||
              source.opts.contains('Slur=Downward'));
          final firstTip = directed ? slurStemTip(source, above) : null;
          final lastTip = directed ? slurStemTip(target, above) : null;
          final stemOffset = above ? 5.0 : -5.0;
          final startX = anchorX(source) + (firstTip == null ? 6 : stemOffset);
          final targetEnd = target.beat + target.duration;
          final repeatTip = identical(target, tail) ||
              (kind == 'Slur' && target.dur.contains('Slur') &&
              part.barStyles[targetEnd] == 'MasterRepeatClose');
          final endX = repeatTip ? left + (targetEnd / 4 - firstBar) * measureWidth - 17
              : anchorX(target) + (lastTip == null ? -6 : stemOffset);
          final startY = firstTip ?? middle - source.pos * 5;
          final endY = lastTip ?? middle - target.pos * 5;
          final side = above ? -1.0 : 1.0;
          final base = above ? min(startY, endY) : max(startY, endY);
          final sharesTie = kind == 'Slur' && source.tieTo != null;
          final arch = sharesTie ? 22 + min(26.0, (endX - startX).abs() * .045) : 22.0;
          final endClearance = kind == 'Slur' && part.rests.contains(target) ? 15.0 : 8.0;
          final curve =
              Path()
                ..moveTo(startX, startY + side * (sharesTie ? 12 : 8))
                ..quadraticBezierTo(
                  (startX + endX) / 2,
                  base + side * arch,
                  endX,
                  endY + side * endClearance,
                );
          if (kind == 'Dashed') {
            for (final metric in curve.computeMetrics()) {
              for (var start = 0.0; start < metric.length; start += 10) {
                c.drawPath(metric.extractPath(start, min(start + 5, metric.length)), outline);
              }
            }
          } else {
            c.drawPath(curve, outline);
          }
        }
      }
      c.restore();
      for (final paint in paintTremolos) { paint(); }
      for (final pair in part.pairedTremolos) {
        if (!pair.mark.visible || pair.start < firstBar*4 || pair.middle >= (firstBar+barsPerSystem)*4) continue;
        final a = chords[pair.start], b = chords[pair.middle];
        if (a == null || b == null || stemUp(a.first) != stemUp(b.first)) continue;
        final up = stemUp(a.first);
        final whole = a.first.dur.startsWith('Whole') && b.first.dur.startsWith('Whole');
        double anchor(List<Note> heads) {
          final positions = heads.map((h) => h.pos);
          if (whole) return middle - (positions.reduce(min) + pair.mark.offset)*5;
          return middle - (up ? positions.reduce(max) : positions.reduce(min))*5 + (up ? -30 : 30);
        }
        final leftX=x(pair.start)+(whole ? 10 : up ? 5 : -5);
        final rightX=x(pair.middle)+(whole ? -8 : up ? 5 : -5);
        if (rightX <= leftX) continue;
        final y1=anchor(a), y2=anchor(b), sign=up ? 1.0 : -1.0;
        for (var i=0; i<pair.mark.strokes; i++) {
          final d=sign*i*9, h=sign*4;
          c.drawPath(Path()..moveTo(leftX,y1+d)..lineTo(rightX,y2+d)
              ..lineTo(rightX,y2+d+h)..lineTo(leftX,y1+d+h)..close(), Paint()..color=Colors.black);
        }
      }
      for (final r in part.rests.where(
        (n) =>
            n.beat >= firstBar * 4 && n.beat < (firstBar + barsPerSystem) * 4,
      )) {
        final dx = x(r.beat);
        final restBar = (r.beat / 4).floor();
        c.save();
        c.clipRect(
          Rect.fromLTWH(
            left + (restBar - firstBar) * measureWidth + 1,
            top - 10,
            measureWidth - 2,
            stride,
          ),
        );
        drawScoreRest(
          c,
          r,
          top,
          dx,
          left + (r.beat / 4 - firstBar).floor() * measureWidth,
          measureWidth: measureWidth,
        );
        c.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant FullScore old) =>
      old.headerless != headerless || old.measureWidth != measureWidth ||
      old.parts != parts ||
      old.firstBar != firstBar ||
      old.tempo != tempo ||
      old.barsPerSystem != barsPerSystem ||
      old.activeBeat != activeBeat;
}
