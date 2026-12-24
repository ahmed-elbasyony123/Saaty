/// The prefs/wallet stamps and fingerprints this device last synced.
///
/// The fingerprint is the payload itself, hashed, so the next sync can tell
/// whether the user edited anything since. The stamp is only bumped for a
/// payload that actually changed, which is what lets two devices compare their
/// stamps and agree on who wins.
class SyncStamps {
  const SyncStamps({
    this.prefsUpdatedAt,
    this.prefsDigest,
    this.walletUpdatedAt,
    this.walletDigest,
  });

  static const SyncStamps empty = SyncStamps();

  final int? prefsUpdatedAt;
  final String? prefsDigest;
  final int? walletUpdatedAt;
  final String? walletDigest;

  Map<String, dynamic> toJson() => {
        'prefsUpdatedAt': prefsUpdatedAt,
        'prefsDigest': prefsDigest,
        'walletUpdatedAt': walletUpdatedAt,
        'walletDigest': walletDigest,
      };

  factory SyncStamps.fromJson(Map<String, dynamic> json) => SyncStamps(
        prefsUpdatedAt: (json['prefsUpdatedAt'] as num?)?.toInt(),
        prefsDigest: json['prefsDigest'] as String?,
        walletUpdatedAt: (json['walletUpdatedAt'] as num?)?.toInt(),
        walletDigest: json['walletDigest'] as String?,
      );
}

/// Persistence seam for [SyncStamps].
abstract class SyncStampStore {
  Future<SyncStamps> load();
  Future<void> save(SyncStamps stamps);
  Future<void> clear();
}

/// Pure-Dart [SyncStampStore] for tests.
class InMemorySyncStampStore implements SyncStampStore {
  InMemorySyncStampStore([this._stamps = SyncStamps.empty]);

  SyncStamps _stamps;

  SyncStamps get stamps => _stamps;

  @override
  Future<SyncStamps> load() async => _stamps;

  @override
  Future<void> save(SyncStamps stamps) async {
    _stamps = stamps;
  }

  @override
  Future<void> clear() async {
    _stamps = SyncStamps.empty;
  }
}
