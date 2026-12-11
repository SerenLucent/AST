import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'silent_reference_tone.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nwc_player_lab/main.dart';
import 'package:nwc_player_lab/player_localizations.dart';
import 'package:nwc_player_lab/score_file_input.dart';
import 'package:nwc_player_lab/l10n/nwc_localizations_en.dart';
import 'package:nwc_player_lab/l10n/nwc_localizations_ko.dart';

final _scoreBytes = Uint8List.fromList(
  utf8.encode('''!NoteWorthyComposer(2.75)
|AddStaff|Name:"Test"
|Note|Dur:4th|Pos:0
!NoteWorthyComposer-End
'''),
);

Matcher _readError(ScoreReadError kind) =>
    isA<ScoreReadException>().having((error) => error.kind, 'kind', kind);

class _FakePicker extends FilePicker {
  PlatformFile? file;
  Object? error;
  bool? eagerData;
  bool? streamed;
  FileType? requestedType;
  List<String>? extensions;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    eagerData = withData;
    streamed = withReadStream;
    requestedType = type;
    extensions = allowedExtensions;
    if (error != null) throw error!;
    return file == null ? null : FilePickerResult([file!]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'picker filters NWC/NWCTXT and never requests eager file bytes',
    () async {
      final picker = _FakePicker();
      expect(await pickScoreFile(picker: picker), isNull);
      expect(picker.requestedType, FileType.custom);
      expect(picker.extensions, ['nwc', 'nwctxt']);
      expect(picker.eagerData, false);
      expect(picker.streamed, true);
    },
  );

  test(
    'EXE/PDF/ZIP, double extensions and missing extensions are not read',
    () async {
      for (final name in [
        'setup.exe',
        'score.nwc.exe',
        'file.PDF',
        'a.zip',
        'nwc',
        'score',
      ]) {
        var listened = false;
        final file = PlatformFile(
          name: name,
          size: 2 * 1024 * 1024 * 1024,
          readStream: Stream<List<int>>.multi((controller) {
            listened = true;
            controller.addError(
              StateError('Must never read unsupported files'),
            );
            controller.close();
          }),
        );
        await expectLater(
          readScoreFile(file),
          throwsA(_readError(ScoreReadError.wrongExtension)),
        );
        expect(listened, false, reason: name);
      }
    },
  );

  test('oversized metadata is rejected before reading the stream', () async {
    var listened = false;
    final file = PlatformFile(
      name: 'huge.nwc',
      size: maxScoreFileBytes + 1,
      readStream: Stream<List<int>>.multi((controller) {
        listened = true;
        controller.close();
      }),
    );
    await expectLater(
      readScoreFile(file),
      throwsA(_readError(ScoreReadError.tooLarge)),
    );
    expect(listened, false);
  });

  test('unknown/incorrect size cannot bypass the actual byte limit', () async {
    var cancelled = false;
    var chunks = 0;
    Stream<List<int>> oversized() async* {
      try {
        yield _scoreBytes;
        final chunk = Uint8List(1024 * 1024);
        while (chunks < 50) {
          chunks++;
          yield chunk;
        }
      } finally {
        cancelled = true;
      }
    }

    final file = PlatformFile(
      name: 'huge.nwc',
      size: 0,
      readStream: oversized(),
    );
    await expectLater(
      readScoreFile(file),
      throwsA(_readError(ScoreReadError.tooLarge)),
    );
    expect(cancelled, true);
    expect(chunks, lessThanOrEqualTo(20));
  });

  test('renamed EXE header stops the stream before the rest is read', () async {
    var cancelled = false;
    var readRest = false;
    Stream<List<int>> executable() async* {
      try {
        yield [77, 90, ...List.filled(510, 0)];
        readRest = true;
        yield List.filled(1024 * 1024, 0);
      } finally {
        cancelled = true;
      }
    }

    await expectLater(
      readScoreFile(
        PlatformFile(name: 'renamed.nwc', size: 0, readStream: executable()),
      ),
      throwsA(_readError(ScoreReadError.invalidFile)),
    );
    expect(readRest, false);
    expect(cancelled, true);
  });

  test(
    'mixed-case names, UTF-8 BOM and split headers still open valid scores',
    () async {
      for (final name in ['노래.NWC', 'score.NwCtXt']) {
        final bytes = [0xef, 0xbb, 0xbf, ..._scoreBytes];
        final file = PlatformFile(
          name: name,
          size: 0,
          readStream: Stream.fromIterable(bytes.map((byte) => [byte])),
        );
        final result = await readScoreFile(file);
        expect(result, bytes);
        expect(parse(result).single.notes, hasLength(1));
      }
    },
  );

  test('non-score magic is rejected even with embedded NWCTXT inside it', () {
    for (final prefix in ['MZ', 'PK\x03\x04', '%PDF-', '\x7fELF']) {
      expect(
        () => parse(
          Uint8List.fromList([...ascii.encode(prefix), ..._scoreBytes]),
        ),
        throwsA(_readError(ScoreReadError.invalidFile)),
      );
    }
  });

  test(
    'empty, unavailable, bytes-only, and failed stream cases are safe',
    () async {
      await expectLater(
        readScoreFile(
          PlatformFile(
            name: 'a.nwc',
            size: 0,
            readStream: const Stream.empty(),
          ),
        ),
        throwsA(_readError(ScoreReadError.emptyOrLarge)),
      );
      await expectLater(
        readScoreFile(PlatformFile(name: 'a.nwc', size: 0)),
        throwsA(_readError(ScoreReadError.unreadable)),
      );
      expect(
        await readScoreFile(
          PlatformFile(
            name: 'a.nwc',
            size: _scoreBytes.length,
            bytes: _scoreBytes,
          ),
        ),
        _scoreBytes,
      );
      await expectLater(
        readScoreFile(
          PlatformFile(
            name: 'a.nwc',
            size: 0,
            readStream: Stream.error(StateError('read failed')),
          ),
        ),
        throwsStateError,
      );
    },
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final language in ['ko', 'en']) {
    testWidgets(
      'unsupported selection shows $language dialog then allows a valid score',
      (tester) async {
        tester.platformDispatcher.localesTestValue = [Locale(language)];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        final strings =
            language == 'ko' ? NwcLocalizationsKo() : NwcLocalizationsEn();
        final picker =
            _FakePicker()
              ..file = PlatformFile(name: 'setup.exe', size: 1000000000);
        FilePicker.platform = picker;
        await tester.pumpWidget(NwcPlayerApp(home: Lab(embedded: true, referenceToneOverride: SilentReferenceTone())));
        await tester.pumpAndSettle();
        final dynamic state = tester.state(find.byType(Lab));
        final failed = state.load() as Future<void>;
        // The underlying page stays busy until the modal is dismissed.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text(strings.readFailed(strings.chooseScoreFile)),
          findsWidgets,
        );
        expect(state.pianoFont, isNull);
        expect(state.currentFileBytes, isNull);
        expect(tester.takeException(), isNull);
        await tester.tap(find.widgetWithText(TextButton, strings.close));
        await tester.pumpAndSettle();
        await failed;
        expect(state.busy, false);

        state.pianoFont = ByteData(1);
        picker.file = PlatformFile(
          name: 'valid.nwctxt',
          size: _scoreBytes.length,
          readStream: Stream.value(_scoreBytes),
        );
        final opened = state.load() as Future<void>;
        await tester.pumpAndSettle();
        await opened;
        expect(state.fileName, 'valid.nwctxt');
        expect(state.parts, hasLength(1));

        // Rejecting a new file must not erase the existing score or favorite data.
        picker.file = PlatformFile(
          name: 'renamed.nwc',
          size: 2,
          readStream: Stream.value([77, 90]),
        );
        final rejected = state.load() as Future<void>;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text(strings.readFailed(strings.invalidScore)),
          findsWidgets,
        );
        expect(state.fileName, 'valid.nwctxt');
        expect(state.currentFileBytes, _scoreBytes);
        await tester.tap(find.widgetWithText(TextButton, strings.close));
        await tester.pumpAndSettle();
        await rejected;
        expect(state.busy, false);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('cancel and platform failure do not crash or leave picker busy', (
    tester,
  ) async {
    final picker = _FakePicker();
    FilePicker.platform = picker;
    await tester.pumpWidget(MaterialApp(home: Lab(embedded: true, referenceToneOverride: SilentReferenceTone())));
    await tester.pumpAndSettle();
    final dynamic state = tester.state(find.byType(Lab));
    final cancelled = state.load() as Future<void>;
    await tester.pumpAndSettle();
    await cancelled;
    expect(state.busy, false);
    expect(find.byType(AlertDialog), findsNothing);
    picker.error = PlatformException(code: 'unreadable');
    final failed = state.load() as Future<void>;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '닫기'));
    await tester.pumpAndSettle();
    await failed;
    expect(state.busy, false);
    expect(tester.takeException(), isNull);
  });
  testWidgets('over 16 parts is rejected clearly without erasing a loaded score', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final picker=_FakePicker();
    FilePicker.platform=picker;
    await tester.pumpWidget(NwcPlayerApp(home:Lab(embedded:true, referenceToneOverride: SilentReferenceTone())));
    await tester.pumpAndSettle();
    final dynamic state=tester.state(find.byType(Lab));
    state.pianoFont=ByteData(1);
    await state.openScore('valid.nwctxt',_scoreBytes);
    await tester.pumpAndSettle();
    final oversized=Uint8List.fromList(utf8.encode('!NoteWorthyComposer(2.75)\n${List.generate(17,(i)=>'|AddStaff|Name:"$i"\n|Rest|Dur:Whole\n').join()}!NoteWorthyComposer-End\n'));
    picker.file=PlatformFile(name:'17-parts.nwctxt',size:oversized.length,bytes:oversized);
    final pending=state.load() as Future<void>;
    await tester.pumpAndSettle();
    final strings=NwcLocalizationsKo();
    expect(find.text(strings.readFailed(strings.unsupportedParts)),findsWidgets);
    expect(state.fileName,'valid.nwctxt');
    expect(state.currentFileBytes,_scoreBytes);
    await tester.tap(find.widgetWithText(TextButton,strings.close));
    await tester.pumpAndSettle();
    await pending;
    expect(state.busy,false);
    expect(tester.takeException(),isNull);
  });
}
