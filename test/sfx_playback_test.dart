import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:saaty_journal/platform/app_support_directory.dart';
import 'package:saaty_journal/platform/platform_capabilities.dart';
import 'package:saaty_journal/services/sfx_cache.dart';
import 'package:saaty_journal/services/sfx_player_pool.dart';
import 'package:saaty_journal/services/sound_service.dart';

/// Stand-in for an audio-player slot: the pool only ever creates, reuses and
/// releases whatever it is handed, so no platform plugin is involved.
class _FakePlayer {
  _FakePlayer(this.id);

  final int id;
  int releases = 0;
  bool failRelease = false;
}

void main() {
  group('SfxPlayerPool sizing and reuse', () {
    test('grows to capacity, then reuses the longest-idle player', () {
      var created = 0;
      final pool = SfxPlayerPool<_FakePlayer>(
        create: () => _FakePlayer(created++),
        release: (player) async => player.releases++,
        capacity: 2,
      );

      expect(pool.length, 0);
      final first = pool.checkout();
      expect(created, 1);
      final second = pool.checkout();
      expect(created, 2);
      expect(pool.length, 2);
      expect(first.id, isNot(second.id));

      // Later sounds reuse the player that has been idle longest, and the pool
      // never grows past its capacity.
      expect(pool.checkout().id, first.id);
      expect(pool.checkout().id, second.id);
      expect(pool.checkout().id, first.id);
      expect(created, 2);
      expect(pool.capacity, 2);
      expect(pool.length, 2);
    });

    test('a burst of rapid taps stays inside one fixed set of players', () {
      var created = 0;
      final pool = SfxPlayerPool<_FakePlayer>(
        create: () => _FakePlayer(created++),
        release: (player) async {},
      );

      final used = <int>{};
      for (var i = 0; i < 25; i++) {
        used.add(pool.checkout().id);
      }

      expect(SfxPlayerPool.defaultCapacity, 3);
      expect(created, SfxPlayerPool.defaultCapacity);
      expect(used.length, SfxPlayerPool.defaultCapacity);
      expect(pool.players.length, SfxPlayerPool.defaultCapacity);
    });

    test('a failing create is reported and leaves the pool untouched', () {
      var attempts = 0;
      final pool = SfxPlayerPool<_FakePlayer>(
        create: () {
          attempts++;
          throw StateError('no audio backend');
        },
        release: (player) async {},
        capacity: 2,
      );

      expect(pool.checkout, throwsStateError);
      expect(attempts, 1);
      expect(pool.length, 0);
    });

    test('players are never handed out after dispose', () async {
      final pool = SfxPlayerPool<_FakePlayer>(
        create: () => _FakePlayer(0),
        release: (player) async {},
      );
      pool.checkout();
      await pool.dispose();

      expect(pool.isDisposed, isTrue);
      expect(pool.length, 0);
      expect(pool.checkout, throwsStateError);
    });
  });

  group('SfxPlayerPool disposal', () {
    test('releases every player exactly once and is idempotent', () async {
      final players = <_FakePlayer>[];
      final pool = SfxPlayerPool<_FakePlayer>(
        create: () {
          final player = _FakePlayer(players.length);
          players.add(player);
          return player;
        },
        release: (player) async => player.releases++,
        capacity: 3,
      );
      pool.checkout();
      pool.checkout();

      await pool.dispose();
      expect(players.map((player) => player.releases), [1, 1]);

      await pool.dispose();
      expect(players.map((player) => player.releases), [1, 1]);
    });

    test('a failing release never blocks the other releases', () async {
      final players = <_FakePlayer>[];
      final pool = SfxPlayerPool<_FakePlayer>(
        create: () {
          final player = _FakePlayer(players.length)
            ..failRelease = players.isEmpty;
          players.add(player);
          return player;
        },
        release: (player) async {
          player.releases++;
          if (player.failRelease) {
            throw StateError('device already gone');
          }
        },
        capacity: 2,
      );
      pool.checkout();
      pool.checkout();

      await pool.dispose();
      expect(players.map((player) => player.releases), [1, 1]);
      expect(pool.isDisposed, isTrue);
    });
  });

  group('SfxCache', () {
    late Directory temp;
    late SfxCache cache;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('saaty_sfx_');
      cache = SfxCache(resolveDirectory: () async => temp);
    });

    tearDown(() async {
      if (temp.existsSync()) {
        await temp.delete(recursive: true);
      }
    });

    test('writes each versioned key once under sfx_cache and reuses it', () async {
      var builds = 0;
      final expected = SoundService.debugEncodeWav(0.02);

      final first = await cache.ensureFile('tap_v2', () {
        builds++;
        return expected;
      });
      final second = await cache.ensureFile('tap_v2', () {
        builds++;
        return expected;
      });

      expect(builds, 1, reason: 'the second play must reuse the cached WAV');
      expect(second, first);
      expect(first, p.join(temp.path, 'sfx_cache', 'tap_v2.wav'));
      expect(File(first).readAsBytesSync(), expected);
    });

    test('keeps one file per versioned key', () async {
      final tap = await cache.ensureFile(
        'tap_v2',
        () => SoundService.debugEncodeWav(0.01),
      );
      final select = await cache.ensureFile(
        'select_v2',
        () => SoundService.debugEncodeWav(0.01),
      );

      expect(tap, isNot(select));
      expect(p.dirname(tap), p.dirname(select));
      expect(Directory(p.dirname(tap)).listSync(), hasLength(2));
    });

    test('concurrent plays of one key share a single synthesis and write', () async {
      var builds = 0;
      final paths = await Future.wait([
        for (var i = 0; i < 4; i++)
          cache.ensureFile('pomo_tick_v2', () {
            builds++;
            return SoundService.debugEncodeWav(0.01);
          }),
      ]);

      expect(builds, 1);
      expect(paths.toSet(), hasLength(1));
      expect(
        Directory(p.dirname(paths.first)).listSync(),
        hasLength(1),
        reason: 'no temporary file is left behind',
      );
    });

    test('rebuilds a truncated cache file', () async {
      final path = await cache.ensureFile(
        'bell_ring_v2',
        () => SoundService.debugEncodeWav(0.01),
      );
      File(path).writeAsBytesSync(<int>[]);

      var builds = 0;
      final rebuilt = await cache.ensureFile('bell_ring_v2', () {
        builds++;
        return SoundService.debugEncodeWav(0.02);
      });

      expect(builds, 1);
      expect(rebuilt, path);
      expect(File(path).lengthSync(), greaterThan(0));
    });

    test('a key can never escape the cache folder', () async {
      final path = await cache.ensureFile(
        '../../evil key',
        () => SoundService.debugEncodeWav(0.01),
      );

      expect(p.dirname(path), p.join(temp.path, 'sfx_cache'));
      expect(p.basename(path), '.._.._evil_key.wav');
    });
  });

  group('SFX source selection', () {
    test('windows plays the cached WAV file, mobile keeps in-memory bytes', () {
      expect(
        SoundService.sourceKindFor(const PlatformCapabilities.windows()),
        SfxSourceKind.cachedFile,
      );
      expect(
        SoundService.sourceKindFor(const PlatformCapabilities.android()),
        SfxSourceKind.bytes,
      );
      expect(
        SoundService.sourceKindFor(
          const PlatformCapabilities.forTarget(targetPlatform: TargetPlatform.iOS),
        ),
        SfxSourceKind.bytes,
      );
      expect(
        SoundService.sourceKindFor(const PlatformCapabilities.macOS()),
        SfxSourceKind.bytes,
      );
      expect(
        SoundService.sourceKindFor(
          const PlatformCapabilities.forTarget(
            targetPlatform: TargetPlatform.windows,
            isWeb: true,
          ),
        ),
        SfxSourceKind.bytes,
      );
    });

    test('setAudioContext is gated to Android only', () {
      expect(const PlatformCapabilities.android().supportsAudioContext, isTrue);
      for (final caps in const [
        PlatformCapabilities.windows(),
        PlatformCapabilities.macOS(),
        PlatformCapabilities.linux(),
        PlatformCapabilities.forTarget(targetPlatform: TargetPlatform.iOS),
      ]) {
        expect(caps.supportsAudioContext, isFalse);
      }
    });
  });

  group('AppSupportDirectory', () {
    test('puts the SFX cache inside roaming AppData, never Documents', () {
      final directory = AppSupportDirectory.resolve(
        environment: {'APPDATA': r'C:\Users\ahmed\AppData\Roaming'},
      );
      final cachePath = p.join(directory.path, SfxCache.defaultFolderName);

      expect(directory.path, endsWith(p.join('Roaming', 'Saaty', 'Saaty')));
      expect(cachePath.toLowerCase(), isNot(contains('documents')));
      expect(p.basename(cachePath), 'sfx_cache');
    });
  });

  group('procedural WAV encoding', () {
    test('emits a 16-bit mono 22.05 kHz RIFF/WAVE payload', () {
      final bytes = SoundService.debugEncodeWav(0.055);
      final data = ByteData.sublistView(bytes);

      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(bytes.sublist(12, 16)), 'fmt ');
      expect(String.fromCharCodes(bytes.sublist(36, 40)), 'data');
      expect(data.getUint32(4, Endian.little), bytes.length - 8);
      expect(data.getUint16(20, Endian.little), 1, reason: 'PCM');
      expect(data.getUint16(22, Endian.little), 1, reason: 'mono');
      expect(data.getUint32(24, Endian.little), 22050);
      expect(data.getUint16(34, Endian.little), 16);
      expect(bytes.length, 44 + (0.055 * 22050).round() * 2);
    });
  });
}
