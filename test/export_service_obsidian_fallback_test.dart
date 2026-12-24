import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/app_dependencies.dart';
import 'package:saaty_journal/platform/file_transfer_adapter.dart';
import 'package:saaty_journal/platform/platform_capabilities.dart';
import 'package:saaty_journal/services/export_service.dart';

class _RecordingFiles extends FileTransferAdapter {
  _RecordingFiles({this.savePath});

  String? savePath;

  int saveCalls = 0;
  int shareCalls = 0;
  String? suggestedName;
  String? savedContent;
  String? mimeType;
  List<String> allowedExtensions = const [];
  String? sharedText;

  @override
  Future<String?> saveTextFile({
    required String suggestedName,
    required String content,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    saveCalls++;
    this.suggestedName = suggestedName;
    savedContent = content;
    this.mimeType = mimeType;
    this.allowedExtensions = allowedExtensions;
    return savePath;
  }

  @override
  Future<String?> pickTextFile({
    List<String> allowedExtensions = const [],
  }) async =>
      null;

  @override
  Future<bool> shareText(String text, {String? subject}) async {
    shareCalls++;
    sharedText = text;
    return true;
  }
}

void main() {
  tearDown(AppDependencies.resetForTest);

  void useFiles(_RecordingFiles files, {bool desktop = true}) {
    AppDependencies.current = AppDependencies.fake(
      capabilities: desktop
          ? const PlatformCapabilities.windows()
          : const PlatformCapabilities.android(),
      files: files,
    );
  }

  Future<ObsidianExportOutcome> export(_RecordingFiles files,
          {Future<bool> Function(Uri uri)? openUri}) =>
      ExportService.sendToObsidian(
        dateKey: '2026-12-24',
        entries: const <JournalEntry>[],
        goals: const <Goal>[],
        streakDays: 4,
        openUri: openUri,
      );

  test('an accepted obsidian:// hand-off writes no file', () async {
    final files = _RecordingFiles(savePath: 'C:\\notes\\saaty.md');
    useFiles(files);
    Uri? handedOff;

    final outcome = await export(files, openUri: (uri) async {
      handedOff = uri;
      return true;
    });

    expect(outcome, ObsidianExportOutcome.opened);
    expect(handedOff!.scheme, 'obsidian');
    expect(handedOff!.host, 'new');
    expect(files.saveCalls, 0);
  });

  test('a refused hand-off falls back to the native Save dialog (.md)',
      () async {
    final files = _RecordingFiles(savePath: 'C:\\notes\\saaty-2026-12-24.md');
    useFiles(files);

    final outcome = await export(files, openUri: (_) async => false);

    expect(outcome, ObsidianExportOutcome.savedToFile);
    expect(files.saveCalls, 1);
    expect(files.suggestedName, 'saaty-2026-12-24.md');
    expect(files.mimeType, 'text/markdown');
    expect(files.allowedExtensions, const ['md']);
    expect(files.savedContent, contains('# جورنال ساعتي — 2026-12-24'));
    expect(files.savedContent, contains('streak_days: 4'));
    expect(files.shareCalls, 0);
  });

  test('a hand-off that throws falls back to the Save dialog', () async {
    final files = _RecordingFiles(savePath: 'C:\\notes\\saaty-2026-12-24.md');
    useFiles(files);

    final outcome = await export(
      files,
      openUri: (_) async => throw StateError('no handler registered'),
    );

    expect(outcome, ObsidianExportOutcome.savedToFile);
    expect(files.saveCalls, 1);
  });

  test('a cancelled Save dialog on desktop reports cancelled and copies nothing',
      () async {
    final files = _RecordingFiles(savePath: null);
    useFiles(files);

    final outcome = await export(files, openUri: (_) async => false);

    expect(outcome, ObsidianExportOutcome.cancelled);
    expect(files.shareCalls, 0);
  });

  test('mobile keeps the share-sheet fallback when no file was saved',
      () async {
    final files = _RecordingFiles(savePath: null);
    useFiles(files, desktop: false);

    final outcome = await export(files, openUri: (_) async => false);

    expect(outcome, ObsidianExportOutcome.cancelled);
    expect(files.shareCalls, 1);
    expect(files.sharedText, contains('# جورنال ساعتي — 2026-12-24'));
  });
}
