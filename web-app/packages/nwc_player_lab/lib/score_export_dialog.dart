import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'score_export.dart';
import 'score_export_native.dart';
import 'score_export_panel.dart';
import 'player_localizations.dart';

Future<ScoreExportOptions?> showScoreExportSettings(
  BuildContext context, {
  required String suggestedName,
  required TextEditingController startController,
  required TextEditingController endController,
  required int lastBar,
  required bool hasSelectedParts,
}) => showDialog<ScoreExportOptions>(
  context: context,
  builder: (ctx) {
    final s = playerStrings(ctx);
    return Dialog(
      key: const ValueKey('export-settings-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.exportTitle,
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('export-settings-close'),
                    tooltip: s.close,
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: ScoreExportPanel(
                  suggestedName: suggestedName,
                  startController: startController,
                  endController: endController,
                  lastBar: lastBar,
                  hasSelectedParts: hasSelectedParts,
                  onExport: (options) => Navigator.pop(ctx, options),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  },
);

Future<void> showScoreExport(BuildContext context, ScoreExportJob job) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ExportDialog(job: job),
    );

/// Both the widget guard and native channel guard block rapid repeated taps.
/// Success is reported only after the Android output stream closes successfully.
class ExportReadyDialog extends StatefulWidget {
  const ExportReadyDialog({
    super.key,
    required this.fileName,
    required this.bytes,
    required this.onSave,
  });
  final String fileName;
  final int bytes;
  final Future<String?> Function() onSave;
  @override
  State<ExportReadyDialog> createState() => _ExportReadyDialogState();
}

class _ExportReadyDialogState extends State<ExportReadyDialog> {
  bool saving = false, failed = false;
  String? savedName;
  Future<void> save() async {
    if (saving || savedName != null) return;
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      final name = await widget.onSave();
      if (mounted) {
        setState(() {
          savedName = name;
          saving = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = playerStrings(context);
    final saved = savedName != null;
    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        title: Text(saved ? s.exportNativeSaved : s.exportReady),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                savedName ?? widget.fileName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text('${(widget.bytes / 1024).toStringAsFixed(1)} KB'),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(saved ? s.exportNativeDone : s.exportNativeHelp),
              ),
              if (saving)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: LinearProgressIndicator(),
                ),
              if (failed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    s.exportNativeFailed,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (!saved)
            TextButton(
              key: const ValueKey('export-ready-close'),
              onPressed: saving ? null : () => Navigator.pop(context),
              child: Text(s.close),
            ),
          FilledButton.icon(
            key: const ValueKey('export-download'),
            onPressed: saving || saved ? null : save,
            icon: Icon(saved ? Icons.check : Icons.save_alt),
            label: Text(
              saving
                  ? s.exportNativeSaving
                  : saved
                  ? s.exportNativeSaved
                  : s.exportNativeSave,
            ),
          ),
          if (saved)
            FilledButton(
              key: const ValueKey('export-ready-close'),
              onPressed: () => Navigator.pop(context),
              child: Text(s.close),
            ),
        ],
      ),
    );
  }
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.job});
  final ScoreExportJob job;
  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final sink = NativeMp3Sink();
  bool cancelled = false;
  double progress = 0;
  Uint8List? data;
  Object? error;
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration.zero, generate);
  }

  Future<void> generate() async {
    try {
      void update(double value) {
        if (mounted && (value - progress >= .01 || value == 1)) {
          setState(() => progress = value);
        }
      }

      final result =
          widget.job.options.format == ScoreExportFormat.mp3
              ? await exportMp3(widget.job, sink, () => cancelled, update)
              : await exportMidi(widget.job, () => cancelled, update);
      if (mounted && !cancelled) setState(() => data = result);
    } catch (e) {
      if (mounted && !cancelled) setState(() => error = e);
    }
  }

  @override
  void dispose() {
    cancelled = true;
    sink.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = playerStrings(context);
    if (data != null) {
      return ExportReadyDialog(
        fileName: widget.job.options.fileName,
        bytes: data!.length,
        onSave: () => saveScoreExport(data!, widget.job.options),
      );
    }
    return AlertDialog(
      title: Text(s.exportTitle),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.job.options.fileName),
            const SizedBox(height: 20),
            if (error != null)
              Text(error is ExportTooLarge ? s.exportTooLarge : s.exportFailed)
            else ...[
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 12),
              Text('${s.exportGenerating} ${(progress * 100).round()}%'),
              const SizedBox(height: 8),
              Text(s.exportKeepOpen),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            error != null
                ? s.close
                : MaterialLocalizations.of(context).cancelButtonLabel,
          ),
        ),
      ],
    );
  }
}
