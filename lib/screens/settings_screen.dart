import 'package:flutter/material.dart';

import '../models/app_models.dart';
import 'settings/account_sync_section.dart';
import 'settings/advanced_preferences_section.dart';
import 'settings/data_management_section.dart';
import 'settings/notion_integration_section.dart';
import 'settings/privacy_security_section.dart';
import 'settings/reminders_section.dart';

/// Settings entry screen: a thin assembler over the screen-private sections
/// in `lib/screens/settings/`.
class SettingsScreen extends StatefulWidget {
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

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Lets the data-management section refresh the quiet windows after a wipe.
  final GlobalKey<RemindersSectionState> _remindersKey =
      GlobalKey<RemindersSectionState>();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AccountSyncSection(
          settings: widget.settings,
          onSettingsChanged: widget.onSettingsChanged,
          onCloudSyncNow: widget.onCloudSyncNow,
          onGoogleSignInToggle: widget.onGoogleSignInToggle,
          onSyncCalendarNow: widget.onSyncCalendarNow,
        ),
        const SizedBox(height: 20),
        RemindersSection(
          key: _remindersKey,
          settings: widget.settings,
          onSettingsChanged: widget.onSettingsChanged,
          onTestReminder: widget.onTestReminder,
          onTestRecap: widget.onTestRecap,
          onRescheduleReminders: widget.onRescheduleReminders,
        ),
        const SizedBox(height: 20),
        PrivacySecuritySection(
          settings: widget.settings,
          onSettingsChanged: widget.onSettingsChanged,
        ),
        const SizedBox(height: 20),
        AdvancedPreferencesSection(
          settings: widget.settings,
          onSettingsChanged: widget.onSettingsChanged,
          onExportObsidian: widget.onExportObsidian,
          onOpenPro: widget.onOpenPro,
          onReplayTour: widget.onReplayTour,
          onCheckForUpdate: widget.onCheckForUpdate,
          onBackupRestored: widget.onBackupRestored,
        ),
        const SizedBox(height: 20),
        NotionIntegrationSection(
          settings: widget.settings,
          onSettingsChanged: widget.onSettingsChanged,
          onSendToNotion: widget.onSendToNotion,
        ),
        const SizedBox(height: 20),
        DataManagementSection(
          onClearLocalData: widget.onClearLocalData,
          onResetCloudAccount: widget.onResetCloudAccount,
          onQuietWindowsReload: () async {
            await _remindersKey.currentState?.reloadQuietWindows();
          },
        ),
      ],
    );
  }
}
