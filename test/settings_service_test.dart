import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/services/security_service.dart';
import 'package:saaty_journal/services/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('formatDateKey pads month and day', () {
    expect(formatDateKey(DateTime(2026, 1, 5)), '2026-01-05');
  });

  test('formatHourArabic handles noon and midnight', () {
    expect(formatHourArabic(0), '12:00 ص');
    expect(formatHourArabic(12), '12:00 م');
    expect(formatHourArabic(15), '3:00 م');
  });

  test('JournalEntry.copyWith keeps deletedAt', () {
    final e = JournalEntry(
      id: 'e1',
      date: '2026-01-01',
      hour: 9,
      text: 'x',
      category: 'عمل',
      mood: '😊',
      deletedAt: 123,
    );
    expect(e.copyWith(text: 'y').deletedAt, 123);
    expect(e.copyWith(text: 'y').isDeleted, isTrue);
  });

  test('legacy plain-text PIN is migrated to a hash and removed', () async {
    SharedPreferences.setMockInitialValues({
      'saaty_settings_v2': jsonEncode({'appPin': '2468'}),
    });
    final loaded = await SettingsService().loadSettings();
    expect(loaded.pinHash, isNotEmpty);
    expect(SecurityService.verifyPin('2468', loaded.pinHash), isTrue);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('saaty_settings_v2')!;
    expect(raw.contains('appPin'), isFalse);
    expect(raw.contains('2468'), isFalse);
  });

  test('new settings have no default PIN', () {
    final s = AppSettings();
    expect(s.pinHash, isEmpty);
    expect(s.appLockEnabled, isFalse);
  });

  test('kDefaultSupabaseUrl points to the real Saaty project', () {
    expect(
      kDefaultSupabaseUrl,
      'https://pwmbpzgxhddyupknfzue.supabase.co',
    );
  });

  test('saved v1.7.0 typoed Supabase URL is migrated on load', () async {
    SharedPreferences.setMockInitialValues({
      'saaty_settings_v2': jsonEncode({
        'supabaseUrl': '$kLegacyTypoSupabaseUrl/',
        'syncUserId': 'u_keep_me',
      }),
    });

    final loaded = await SettingsService().loadSettings();
    expect(loaded.supabaseUrl, kDefaultSupabaseUrl);
    expect(loaded.syncUserId, 'u_keep_me');

    final prefs = await SharedPreferences.getInstance();
    final saved =
        jsonDecode(prefs.getString('saaty_settings_v2')!) as Map<String, dynamic>;
    expect(saved['supabaseUrl'], kDefaultSupabaseUrl);
  });

  test('custom Supabase URL is left untouched on load', () async {
    const customUrl = 'https://my-custom-project.supabase.co';
    SharedPreferences.setMockInitialValues({
      'saaty_settings_v2': jsonEncode({
        'supabaseUrl': customUrl,
        'supabaseAnonKey': 'anon_custom',
        'syncUserId': 'u_keep_me',
      }),
    });

    final loaded = await SettingsService().loadSettings();
    expect(loaded.supabaseUrl, customUrl);
  });
}
