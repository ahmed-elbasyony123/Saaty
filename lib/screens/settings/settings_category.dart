import 'package:flutter/material.dart';

/// Categorized entry points of the settings hub.
///
/// Each category opens its own page holding the sections that used to be
/// stacked into one long scroll.
enum SettingsCategory {
  accountSync,
  reminders,
  features,
  privacy,
  advanced,
  integrations,
  desktop,
  data,
}

extension SettingsCategoryInfo on SettingsCategory {
  String get title => switch (this) {
    SettingsCategory.accountSync => 'الحساب والمزامنة',
    SettingsCategory.reminders => 'التذكيرات واليوميات',
    SettingsCategory.features => 'الميزات والتبويبات',
    SettingsCategory.privacy => 'الخصوصية والأمان',
    SettingsCategory.advanced => 'المظهر والمتقدم',
    SettingsCategory.integrations => 'التكاملات',
    SettingsCategory.desktop => 'سطح المكتب وشريط النظام',
    SettingsCategory.data => 'إدارة البيانات',
  };

  String get subtitle => switch (this) {
    SettingsCategory.accountSync => 'المزامنة السحابية وحساب Google',
    SettingsCategory.reminders => 'مواعيد التذكير ونافذة اليوم',
    SettingsCategory.features => 'شغّل أو أوقف أقسام التطبيق ورتّب التبويبات',
    SettingsCategory.privacy => 'قفل التطبيق والتشفير',
    SettingsCategory.advanced => 'البومودورو والأصوات والنسخ الاحتياطي',
    SettingsCategory.integrations => 'إرسال اليوم إلى Notion',
    SettingsCategory.desktop => 'النافذة والتشغيل التلقائي والاختصارات',
    SettingsCategory.data => 'مسح البيانات وإعادة ضبط الحساب',
  };

  IconData get icon => switch (this) {
    SettingsCategory.accountSync => Icons.cloud_outlined,
    SettingsCategory.reminders => Icons.alarm_rounded,
    SettingsCategory.features => Icons.dashboard_customize_rounded,
    SettingsCategory.privacy => Icons.lock_outline_rounded,
    SettingsCategory.advanced => Icons.tune_rounded,
    SettingsCategory.integrations => Icons.note_alt_outlined,
    SettingsCategory.desktop => Icons.desktop_windows_outlined,
    SettingsCategory.data => Icons.warning_amber_rounded,
  };
}
