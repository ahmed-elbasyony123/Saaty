import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/file_transfer_adapter.dart';
import 'package:saaty_journal/services/backup_transfer_service.dart';

class _RecordingFiles extends FileTransferAdapter {
  _RecordingFiles({this.savePath, this.picked});

  String? savePath;
  String? picked;

  int saveCalls = 0;
  int pickCalls = 0;
  String? suggestedName;
  String? content;
  String? mimeType;
  List<String> allowedExtensions = const [];

  @override
  Future<String?> saveTextFile({
    required String suggestedName,
    required String content,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    saveCalls++;
    this.suggestedName = suggestedName;
    this.content = content;
    this.mimeType = mimeType;
    this.allowedExtensions = allowedExtensions;
    return savePath;
  }

  @override
  Future<String?> pickTextFile({
    List<String> allowedExtensions = const [],
  }) async {
    pickCalls++;
    this.allowedExtensions = allowedExtensions;
    return picked;
  }

  @override
  Future<bool> shareText(String text, {String? subject}) async => true;
}

void main() {
  test('suggested name is a dated .json that sorts by day', () {
    expect(
      BackupTransferService.suggestedFileName(DateTime(2026, 3, 7)),
      'saaty-backup-2026-03-07.json',
    );
    expect(
      BackupTransferService.suggestedFileName(DateTime(2026, 12, 24, 23, 59)),
      'saaty-backup-2026-12-24.json',
    );
  });

  test('saveJson hands the JSON to the adapter as a .json save', () async {
    final files = _RecordingFiles(savePath: 'C:\\Users\\ahmed\\backup.json');
    final service = BackupTransferService(files);

    final res = await service.saveJson(
      '{"app":"saaty"}',
      now: DateTime(2026, 12, 24),
    );

    expect(res.ok, isTrue);
    expect(res.cancelled, isFalse);
    expect(res.path, 'C:\\Users\\ahmed\\backup.json');
    expect(res.message, contains('C:\\Users\\ahmed\\backup.json'));
    expect(files.suggestedName, 'saaty-backup-2026-12-24.json');
    expect(files.content, '{"app":"saaty"}');
    expect(files.mimeType, 'application/json');
    expect(files.allowedExtensions, const ['json']);
  });

  test('a cancelled Save dialog is reported as cancelled, not as a failure',
      () async {
    final files = _RecordingFiles(savePath: null);
    final service = BackupTransferService(files);

    final res = await service.saveJson('{}', now: DateTime(2026, 12, 24));

    expect(res.ok, isFalse);
    expect(res.cancelled, isTrue);
    expect(res.path, isNull);
    expect(res.message, contains('اتلغى'));
  });

  test('pickJson returns the picked text and asks only for .json', () async {
    final files = _RecordingFiles(picked: '{"app":"saaty"}');
    final service = BackupTransferService(files);

    expect(await service.pickJson(), '{"app":"saaty"}');
    expect(files.pickCalls, 1);
    expect(files.allowedExtensions, const ['json']);
  });

  test('pickJson returns null when nothing was picked', () async {
    final service = BackupTransferService(_RecordingFiles(picked: null));
    expect(await service.pickJson(), isNull);
  });
}
