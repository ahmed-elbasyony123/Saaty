import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/haptic_service.dart';
import 'settings/account_sync_section.dart';
import 'settings/advanced_preferences_section.dart';
import 'settings/data_management_section.dart';
import 'settings/features_section.dart';
import 'settings/notion_integration_section.dart';
import 'settings/privacy_security_section.dart';
import 'settings/reminders_section.dart';
import 'settings/settings_category.dart';
import 'settings/settings_category_page.dart';
import 'settings/tabs_section.dart';

/// Settings hub: one categorized entry per group of settings.
///
/// The hub itself only lists the categories; every section lives on its own
/// page under `lib/screens/settings/`, so the screen never grows back into one
/// long scroll.
class SettingsScreen extends StatelessWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final VoidCallback onTestReminder;
  final Future<void> Function() onGoogleSignInToggle;
  final Future<void> Function() onSyncCalendarNow;
  final Future<void> Function() onCloudSyncNow;
  final Future<void> Function() onExportObsidian;
  final Future<void> Function() onSendToNotion;
  final VoidCallback onTestRecap;
  final VoidCallback onOpenPro;
  final Future<void> Function() onRescheduleReminders;
  final Future<void> Function({required bool onboardingDone}) onClearLocalData;
  final Future<void> Function() onResetCloudAccount;
  final VoidCallback? onReplayTour;
  final Future<void> Function()? onBackupRestored;
  final Future<void> Function()? onCheckForUpdate;

  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.onTestReminder,
    required this.onGoogleSignInToggle,
    required this.onSyncCalendarNow,
    required this.onCloudSyncNow,
    required this.onExportObsidian,
    required this.onSendToNotion,
    required this.onTestRecap,
    required this.onOpenPro,
    required this.onRescheduleReminders,
    required this.onClearLocalData,
    required this.onResetCloudAccount,
    this.onReplayTour,
    this.onBackupRestored,
    this.onCheckForUpdate,
  });

  void _openCategory(BuildContext context, SettingsCategory category) {
    HapticService.tap();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsCategoryPage(
          category: category,
          settings: settings,
          onSettingsChanged: onSettingsChanged,
          builder: (context, s, onChanged) => _bodyFor(category, s, onChanged),
        ),
      ),
    );
  }

  Widget _bodyFor(
    SettingsCategory category,
    AppSettings s,
    Future<void> Function(AppSettings) onChanged,
  ) {
    switch (category) {
      case SettingsCategory.accountSync:
        return AccountSyncSection(
          settings: s,
          onSettingsChanged: onChanged,
          onCloudSyncNow: onCloudSyncNow,
          onGoogleSignInToggle: onGoogleSignInToggle,
          onSyncCalendarNow: onSyncCalendarNow,
        );
      case SettingsCategory.reminders:
        return RemindersSection(
          settings: s,
          onSettingsChanged: onChanged,
          onTestReminder: onTestReminder,
          onTestRecap: onTestRecap,
          onRescheduleReminders: onRescheduleReminders,
        );
      case SettingsCategory.features:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FeaturesSection(settings: s, onSettingsChanged: onChanged),
            const SizedBox(height: 20),
            TabsSection(settings: s, onSettingsChanged: onChanged),
          ],
        );
      case SettingsCategory.privacy:
        return PrivacySecuritySection(
          settings: s,
          onSettingsChanged: onChanged,
        );
      case SettingsCategory.advanced:
        return AdvancedPreferencesSection(
          settings: s,
          onSettingsChanged: onChanged,
          onExportObsidian: onExportObsidian,
          onOpenPro: onOpenPro,
          onReplayTour: onReplayTour,
          onCheckForUpdate: onCheckForUpdate,
          onBackupRestored: onBackupRestored,
        );
      case SettingsCategory.integrations:
        return NotionIntegrationSection(
          settings: s,
          onSettingsChanged: onChanged,
          onSendToNotion: onSendToNotion,
        );
      case SettingsCategory.data:
        return DataManagementSection(
          onClearLocalData: onClearLocalData,
          onResetCloudAccount: onResetCloudAccount,
          // The reminders section lives on its own page now, so it reloads its
          // quiet windows from storage the next time it is opened.
          onQuietWindowsReload: () async {},
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final category in SettingsCategory.values) ...[
          _SettingsCategoryTile(
            category: category,
            onTap: () => _openCategory(context, category),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _SettingsCategoryTile extends StatelessWidget {
  final SettingsCategory category;
  final VoidCallback onTap;

  const _SettingsCategoryTile({required this.category, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: ListTile(
        leading: Icon(category.icon, color: cs.primary),
        title: Text(
          category.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(category.subtitle),
        trailing: const Icon(Icons.chevron_left_rounded),
        onTap: onTap,
      ),
    );
  }
}
