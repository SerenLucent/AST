import 'package:flutter/material.dart';

import 'player_localizations.dart';
import 'score_export.dart';
export 'score_export.dart' show ScoreExportOptions, ScoreExportFormat;

String scoreExportBaseName(String name) {
  var result = name.trim();
  final suffix = RegExp(r'\.(nwc|nwctxt|mp3|midi|mid)$', caseSensitive: false);
  while (suffix.hasMatch(result)) {
    result = result.replaceFirst(suffix, '').trim();
  }
  return result;
}

/// A reusable preview panel. Production release entry points keep this hidden
/// until the export engines and storage workflow are implemented and verified.
class ScoreExportPanel extends StatefulWidget {
  const ScoreExportPanel({
    super.key,
    required this.suggestedName,
    required this.startController,
    required this.endController,
    required this.lastBar,
    this.hasSelectedParts = true,
    this.busy = false,
    this.showNotice = true,
    this.onPreview,
    this.onExport,
  });
  final String suggestedName;
  final TextEditingController startController, endController;
  final int lastBar;
  final bool hasSelectedParts, busy;
  final bool showNotice;
  final ValueChanged<ScoreExportOptions>? onPreview;
  final ValueChanged<ScoreExportOptions>? onExport;

  @override
  State<ScoreExportPanel> createState() => _ScoreExportPanelState();
}

class _ScoreExportPanelState extends State<ScoreExportPanel> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: scoreExportBaseName(widget.suggestedName),
  );
  final count = TextEditingController(text: '5');
  var format = ScoreExportFormat.mp3;
  var repeat = false;
  String? optionError;

  @override
  void didUpdateWidget(covariant ScoreExportPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suggestedName != widget.suggestedName) {
      name.text = scoreExportBaseName(widget.suggestedName);
      repeat = false;
      optionError = null;
    }
  }

  @override
  void dispose() {
    name.dispose();
    count.dispose();
    super.dispose();
  }

  String? validateName(String? value) {
    final s = playerStrings(context);
    final base = scoreExportBaseName(value ?? '');
    if (base.isEmpty || base == '.' || base == '..') {
      return s.exportNameRequired;
    }
    if (RegExp(r'[/\\:*?"<>|\x00-\x1f\x7f]').hasMatch(base) ||
        base.length > 180 ||
        base.endsWith('.')) {
      return s.exportNameInvalid;
    }
    return null;
  }

  Future<void> preview() async {
    FocusScope.of(context).unfocus();
    final s = playerStrings(context);
    setState(() => optionError = null);
    if (!(form.currentState?.validate() ?? false)) return;
    final times = repeat ? int.tryParse(count.text.trim()) : 1;
    if (times == null || times < 1) {
      setState(() => optionError = s.exportCountInvalid);
      return;
    }
    final from = int.tryParse(widget.startController.text.trim());
    final to = int.tryParse(widget.endController.text.trim());
    if (repeat &&
        (from == null ||
            to == null ||
            from < 1 ||
            to < from ||
            to > widget.lastBar)) {
      setState(() => optionError = s.exportRangeInvalid);
      return;
    }
    final options = ScoreExportOptions(
      format: format,
      baseName: scoreExportBaseName(name.text),
      repeat: repeat,
      repeatCount: times,
      startBar: repeat ? from : null,
      endBar: repeat ? to : null,
    );
    final submit = widget.onExport ?? widget.onPreview;
    if (submit != null) {
      submit(options);
      return;
    }
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(s.exportPreviewTitle),
            scrollable: true,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  options.fileName,
                  key: const ValueKey('export-preview-file'),
                ),
                const SizedBox(height: 12),
                Text(
                  repeat
                      ? '${s.barRange(from!, to!)} × $times ${s.exportTimes}'
                      : s.exportWholeScore,
                ),
                const SizedBox(height: 12),
                Text(s.exportPreviewNoFile),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.close),
              ),
            ],
          ),
    );
  }

  void clearOptionError() {
    if (optionError != null) setState(() => optionError = null);
  }

  @override
  Widget build(BuildContext context) {
    final s = playerStrings(context);
    final repeatEnabled = repeat && !widget.busy;
    Widget numberField(
      String key,
      String label,
      TextEditingController controller,
    ) {
      return TextField(
        key: ValueKey(key),
        controller: controller,
        enabled: repeatEnabled,
        keyboardType: const TextInputType.numberWithOptions(),
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 16,
          ),
        ),
        onChanged: (_) => clearOptionError(),
      );
    }

    return Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<ScoreExportFormat>(
            key: const ValueKey('export-format'),
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            segments: const [
              ButtonSegment(
                value: ScoreExportFormat.mp3,
                icon: Icon(Icons.audio_file_outlined),
                label: Text('MP3'),
              ),
              ButtonSegment(
                value: ScoreExportFormat.midi,
                icon: Icon(Icons.music_note_outlined),
                label: Text('MIDI'),
              ),
            ],
            selected: {format},
            onSelectionChanged:
                widget.busy
                    ? null
                    : (values) => setState(() => format = values.single),
          ),
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  key: const ValueKey('export-name'),
                  controller: name,
                  enabled: !widget.busy,
                  validator: validateName,
                  decoration: InputDecoration(
                    labelText: s.exportFileName,
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    errorMaxLines: 4,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  format.extension,
                  key: const ValueKey('export-extension'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Checkbox(
                key: const ValueKey('export-repeat-toggle'),
                semanticLabel: s.exportRepeat,
                value: repeat,
                onChanged:
                    widget.busy
                        ? null
                        : (value) => setState(() {
                          repeat = value ?? false;
                          optionError = null;
                        }),
              ),
              Expanded(
                child: GestureDetector(
                  onTap:
                      widget.busy
                          ? null
                          : () => setState(() {
                            repeat = !repeat;
                            optionError = null;
                          }),
                  child: Text(
                    s.exportRepeat,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final wrap =
                  constraints.maxWidth <
                  290 * MediaQuery.textScalerOf(context).scale(1);
              final startEnd = Row(
                children: [
                  Expanded(
                    child: numberField(
                      'export-start-bar',
                      s.startBar,
                      widget.startController,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text('–'),
                  ),
                  Expanded(
                    child: numberField(
                      'export-end-bar',
                      s.exportEndBar,
                      widget.endController,
                    ),
                  ),
                ],
              );
              final repetitions = Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '×',
                      style: TextStyle(
                        fontSize: 20,
                        color:
                            repeatEnabled
                                ? null
                                : Theme.of(context).disabledColor,
                      ),
                    ),
                  ),
                  Expanded(
                    child: numberField(
                      'export-repeat-count',
                      s.exportRepeatCount,
                      count,
                    ),
                  ),
                ],
              );
              if (wrap) {
                return Column(
                  children: [startEnd, const SizedBox(height: 16), repetitions],
                );
              }
              return Row(
                children: [
                  Expanded(flex: 7, child: startEnd),
                  Expanded(flex: 4, child: repetitions),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            repeat ? s.exportRepeatHint : s.exportWholeScore,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (optionError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                optionError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const ValueKey('export-save'),
            onPressed: widget.busy || !widget.hasSelectedParts ? null : preview,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.save_alt),
            label: Text(
              format == ScoreExportFormat.mp3
                  ? s.exportSaveMp3
                  : s.exportSaveMidi,
            ),
          ),
          if (!widget.hasSelectedParts)
            Text(
              s.exportSelectParts,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (widget.showNotice) ...[
            const SizedBox(height: 12),
            Text(
              widget.onExport == null
                  ? s.exportPreviewNotice
                  : format == ScoreExportFormat.mp3
                  ? s.exportAudioNotice
                  : s.exportMidiNotice,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
