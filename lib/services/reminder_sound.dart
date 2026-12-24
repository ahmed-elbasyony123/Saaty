/// Reminder sound keys shared by the Android channels and the Windows toasts.
///
/// Kept free of plugin imports so the scheduling and toast decisions can be
/// unit tested without a notification plugin: only the platform transports read
/// the asset path from here.
library;

/// Supported custom reminder sound keys (matching `res/raw/<key>.wav` on
/// Android and `assets/sounds/<key>.wav` on desktop).
const List<({String key, String label, String subtitle})> kNotificationSoundOptions = [
  (key: 'saaty_bell', label: 'جرس ساعو 🔔', subtitle: 'نغمة دافئة ومبهجة مثل دوولينجو'),
  (key: 'saaty_chime', label: 'رنين كريستال ✨', subtitle: 'نغمة سريعة ومشرقة تشد الانتباه'),
  (key: 'saaty_soft', label: 'قطرة هادئة 🌿', subtitle: 'نغمة كاليمبا ناعمة وغير مزعجة'),
  (key: 'default', label: 'صوت النظام 🔊', subtitle: 'نغمة الإشعارات الافتراضية للهاتف'),
];

/// The sound key actually used, falling back to `saaty_bell`.
String normalizeNotificationSoundKey(String? raw) {
  const valid = {'saaty_bell', 'saaty_chime', 'saaty_soft', 'default'};
  if (raw != null && valid.contains(raw)) return raw;
  return 'saaty_bell';
}

/// Asset path (relative to `assets/`) audioplayers plays for a custom key.
///
/// `null` for `'default'`: that key means "let the OS play its own sound", so
/// the toast must not be silenced and nothing is played from Dart.
String? reminderSoundAsset(String? soundKey) {
  final key = normalizeNotificationSoundKey(soundKey);
  if (key == 'default') return null;
  return 'sounds/$key.wav';
}
