import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_file_dialogs.dart';
import 'package:saaty_journal/platform/desktop/desktop_file_transfer_adapter.dart';

class _FakeDialogs implements DesktopFileDialogs {
  _FakeDialogs({
    this.savePath,
    this.openPath,
    this.throwOnSave = false,
    this.throwOnOpen = false,
  });

  String? savePath;
  String? openPath;
  bool throwOnSave;
  bool throwOnOpen;

  int saveCalls = 0;
  int openCalls = 0;
  String? lastSuggestedName;
  String? lastMimeType;
  List<String> lastExtensions = const [];

  @override
  Future<String?> chooseSavePath({
    required String suggestedName,
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    saveCalls++;
    lastSuggestedName = suggestedName;
    lastMimeType = mimeType;
    lastExtensions = allowedExtensions;
    if (throwOnSave) {
      throw MissingPluginException('no save dialog on this platform');
    }
    return savePath;
  }

  @override
  Future<String?> chooseOpenPath({
    String mimeType = 'text/plain',
    List<String> allowedExtensions = const [],
  }) async {
    openCalls++;
    lastExtensions = allowedExtensions;
    if (throwOnOpen) {
      throw MissingPluginException('no open dialog on this platform');
    }
    return openPath;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('saaty37_');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  DesktopFileTransferAdapter adapterFor(
    _FakeDialogs dialogs, {
    ClipboardWriter? clipboard,
  }) =>
      DesktopFileTransferAdapter(
        dialogs: dialogs,
        clipboardWriter: clipboard ?? (_) async {},
      );

  group('saveTextFile', () {
    test('writes the content to the chosen path and returns it', () async {
      final target = '${dir.path}/saaty-backup-2026-12-24.json';
      final dialogs = _FakeDialogs(savePath: target);
      final adapter = adapterFor(dialogs);

      final path = await adapter.saveTextFile(
        suggestedName: 'saaty-backup-2026-12-24.json',
        content: '{"app":"saaty"}',
        mimeType: 'application/json',
        allowedExtensions: const ['json'],
      );

      expect(path, target);
      expect(File(target).readAsStringSync(), '{"app":"saaty"}');
      expect(dialogs.saveCalls, 1);
      expect(dialogs.lastSuggestedName, 'saaty-backup-2026-12-24.json');
      expect(dialogs.lastMimeType, 'application/json');
      expect(dialogs.lastExtensions, const ['json']);
    });

    test('returns null and writes nothing when the dialog is cancelled',
        () async {
      final dialogs = _FakeDialogs(savePath: null);
      final adapter = adapterFor(dialogs);

      final path = await adapter.saveTextFile(
        suggestedName: 'saaty.md',
        content: '# hi',
      );

      expect(path, isNull);
      expect(dir.listSync(), isEmpty);
    });

    test('appends the expected extension when the chosen name has none',
        () async {
      final dialogs = _FakeDialogs(savePath: '${dir.path}/saaty-2026-12-24');
      final adapter = adapterFor(dialogs);

      final path = await adapter.saveTextFile(
        suggestedName: 'saaty-2026-12-24',
        content: '# hi',
        mimeType: 'text/markdown',
        allowedExtensions: const ['md'],
      );

      expect(path, '${dir.path}/saaty-2026-12-24.md');
      expect(File('${dir.path}/saaty-2026-12-24.md').readAsStringSync(), '# hi');
    });

    test('keeps an extension the user typed in the dialog', () async {
      final dialogs = _FakeDialogs(savePath: '${dir.path}/notes.txt');
      final adapter = adapterFor(dialogs);

      final path = await adapter.saveTextFile(
        suggestedName: 'saaty.md',
        content: 'x',
        mimeType: 'text/markdown',
        allowedExtensions: const ['md'],
      );

      expect(path, '${dir.path}/notes.txt');
      expect(File('${dir.path}/notes.txt').existsSync(), isTrue);
    });

    test('sanitizes the suggested name before the dialog sees it', () async {
      final dialogs = _FakeDialogs(savePath: '${dir.path}/out.json');
      final adapter = adapterFor(dialogs);

      await adapter.saveTextFile(
        suggestedName: 'a/b:c*d?"e<f>g|h.json',
        content: 'x',
        mimeType: 'application/json',
        allowedExtensions: const ['json'],
      );

      expect(dialogs.lastSuggestedName, 'a_b_c_d__e_f_g_h.json');
      expect(dialogs.lastSuggestedName, isNot(contains('/')));
      expect(dialogs.lastSuggestedName, isNot(contains(':')));
    });

    test('returns null when the native dialog is unavailable', () async {
      final dialogs = _FakeDialogs(throwOnSave: true);
      final adapter = adapterFor(dialogs);

      expect(
        await adapter.saveTextFile(suggestedName: 'x.json', content: 'x'),
        isNull,
      );
    });

    test('returns null when the target folder rejects the write', () async {
      final dialogs = _FakeDialogs(
        savePath: '${dir.path}/missing-folder/backup.json',
      );
      final adapter = adapterFor(dialogs);

      expect(
        await adapter.saveTextFile(
          suggestedName: 'backup.json',
          content: '{}',
          mimeType: 'application/json',
          allowedExtensions: const ['json'],
        ),
        isNull,
      );
    });
  });

  group('pickTextFile', () {
    test('returns the picked file text', () async {
      final file = File('${dir.path}/backup.json')
        ..writeAsStringSync('{"app":"saaty"}');
      final adapter = adapterFor(_FakeDialogs(openPath: file.path));

      expect(
        await adapter.pickTextFile(allowedExtensions: const ['json']),
        '{"app":"saaty"}',
      );
    });

    test('returns null when the dialog is cancelled', () async {
      final adapter = adapterFor(_FakeDialogs(openPath: null));
      expect(await adapter.pickTextFile(), isNull);
    });

    test('returns null when the native dialog is unavailable', () async {
      final adapter = adapterFor(_FakeDialogs(throwOnOpen: true));
      expect(await adapter.pickTextFile(), isNull);
    });

    test('returns null when the picked file cannot be read', () async {
      final adapter = adapterFor(
        _FakeDialogs(openPath: '${dir.path}/does-not-exist.json'),
      );
      expect(await adapter.pickTextFile(), isNull);
    });

    test('refuses a file over the read cap', () async {
      final big = File('${dir.path}/huge.json');
      final handle = big.openSync(mode: FileMode.write);
      handle.truncateSync(DesktopFileTransferAdapter.maxReadBytes + 1);
      handle.closeSync();
      final adapter = adapterFor(_FakeDialogs(openPath: big.path));

      expect(await adapter.pickTextFile(), isNull);
    });
  });

  group('shareText', () {
    test('copies to the clipboard and reports success', () async {
      String? copied;
      final adapter = adapterFor(
        _FakeDialogs(),
        clipboard: (text) async => copied = text,
      );

      expect(await adapter.shareText('hello', subject: 'subject'), isTrue);
      expect(copied, 'hello');
    });

    test('reports failure when the clipboard is unavailable', () async {
      final adapter = adapterFor(
        _FakeDialogs(),
        clipboard: (_) async => throw MissingPluginException('no clipboard'),
      );

      expect(await adapter.shareText('hello'), isFalse);
    });

    test('the default writer goes through the Flutter clipboard channel',
        () async {
      String? copied;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final adapter = DesktopFileTransferAdapter(dialogs: _FakeDialogs());

      expect(await adapter.shareText('نسخة احتياطية'), isTrue);
      expect(copied, 'نسخة احتياطية');
    });
  });

  group('file name helpers', () {
    test('sanitizeFileName strips Windows-illegal characters', () {
      expect(sanitizeFileName('a\\b/c:d*e?f"g<h>i|j.json'),
          'a_b_c_d_e_f_g_h_i_j.json');
      expect(sanitizeFileName('  spaced.  '), 'spaced');
      expect(sanitizeFileName(''), 'saaty-export');
    });

    test('ensureExtension only fills a missing extension', () {
      expect(ensureExtension('C:\\Users\\ahmed\\note', const ['md']),
          'C:\\Users\\ahmed\\note.md');
      expect(ensureExtension('C:\\Users\\ahmed\\note.md', const ['md']),
          'C:\\Users\\ahmed\\note.md');
      expect(ensureExtension('note.txt', const ['md']), 'note.txt');
      expect(ensureExtension('note', const []), 'note');
    });

    test('buildTypeGroups uses the allowed extensions', () {
      final groups = buildTypeGroups(
        mimeType: 'text/markdown',
        allowedExtensions: const ['.MD'],
      );
      expect(groups.single.extensions, const ['md']);
      expect(groups.single.label, '.md');
    });

    test('buildTypeGroups falls back to the mime type', () {
      expect(
        buildTypeGroups(mimeType: 'application/json', allowedExtensions: const [])
            .single
            .extensions,
        const ['json'],
      );
      expect(
        buildTypeGroups(mimeType: 'text/markdown', allowedExtensions: const [])
            .single
            .extensions,
        const ['md'],
      );
    });

    test('buildTypeGroups omits the filter when nothing is known', () {
      expect(
        buildTypeGroups(
          mimeType: 'application/octet-stream',
          allowedExtensions: const [],
        ),
        isEmpty,
      );
    });
  });
}
