import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../platform/platform.dart';
import '../services/e2ee_passphrase_policy.dart';
import '../services/haptic_service.dart';
import '../services/sign_out_policy.dart';
import '../services/sync_status.dart';
import 'settings/account_sync_section.dart';
import 'settings/advanced_preferences_section.dart';
import 'settings/data_management_section.dart';
import 'settings/desktop_section.dart';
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
  final Future<void> Function()? onSyncNotionTwoWay;
  final VoidCallback onTestRecap;
  final VoidCallback onOpenPro;
  final Future<void> Function() onRescheduleReminders;
  final Future<void> Function({required bool onboardingDone}) onClearLocalData;
  final Future<void> Function() onResetCloudAccount;
  final VoidCallback? onReplayTour;
  final Future<void> Function()? onBackupRestored;
  final Future<void> Function()? onCheckForUpdate;

  /// Puts the desktop window back in the middle of the display (#32).
  final Future<void> Function()? onRecenterWindow;

  /// Desktop: the category showing in the pane. When null the screen is the
  /// hub that pushes a page per category, which is what the phone uses.
  final SettingsCategory? embeddedCategory;

  /// Desktop: picks the category showing in the pane.
  final ValueChanged<SettingsCategory>? onSelectCategory;

  /// Desktop: leaves the pane and goes back to the app.
  final VoidCallback? onClose;

  /// The live sync state (#35), shown on the account card.
  final SyncStatus syncStatus;
  final String lastSyncMessage;

  /// What a sign-out would discard, asked before the session ends.
  final Future<SignOutPlan> Function()? onSignOutPlan;

  /// The guarded E2EE passphrase flows. The privacy card only collects the
  /// candidate; the coordinator verifies it and decides.
  final Future<E2eePassphraseOutcome> Function(String passphrase)?
      onSetupE2eePassphrase;
  final Future<E2eePassphraseOutcome> Function({
    required String currentPassphrase,
    required String newPassphrase,
  })? onChangeE2eePassphrase;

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
    this.onSyncNotionTwoWay,
    required this.onTestRecap,
    required this.onOpenPro,
    required this.onRescheduleReminders,
    required this.onClearLocalData,
    required this.onResetCloudAccount,
    this.onReplayTour,
    this.onBackupRestored,
    this.onCheckForUpdate,
    this.onRecenterWindow,
    this.embeddedCategory,
    this.onSelectCategory,
    this.onClose,
    this.syncStatus = SyncStatus.idle,
    this.lastSyncMessage = '',
    this.onSignOutPlan,
    this.onSetupE2eePassphrase,
    this.onChangeE2eePassphrase,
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
          syncStatus: syncStatus,
          lastSyncMessage: lastSyncMessage,
          onSignOutPlan: onSignOutPlan,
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
          onSetupE2eePassphrase: onSetupE2eePassphrase,
          onChangeE2eePassphrase: onChangeE2eePassphrase,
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
          onSyncNotionTwoWay: onSyncNotionTwoWay,
        );
      case SettingsCategory.desktop:
        return DesktopSection(
          settings: s,
          onSettingsChanged: onChanged,
          onRecenterWindow: onRecenterWindow,
        );
      case SettingsCategory.data:
        return DataManagementSection(
          onClearLocalData: onClearLocalData,
          onResetCloudAccount: onResetCloudAccount,
        );
    }
  }

  /// The width of the category rail in the desktop pane (#32).
  static const double categoryRailWidth = 262;

  List<SettingsCategory> get _visibleCategories {
    final isDesktop =
        AppDependencies.currentOrNull?.capabilities.isDesktop ??
        PlatformCapabilities.current().isDesktop;
    return [
      for (final category in SettingsCategory.values)
        if (isDesktop || category != SettingsCategory.desktop) category,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final embedded = embeddedCategory;
    if (embedded != null) return _buildPane(context, embedded);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        for (final category in _visibleCategories) ...[
          _SettingsCategoryTile(
            category: category,
            onTap: () => _openCategory(context, category),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
  /// Desktop layout: a 262 px category rail beside the detail pane, with the
  /// status row pinned to the bottom of the pane.
  ///
  /// The row is a status row, not a Save button: every switch writes through
  /// [onSettingsChanged] the moment it moves, so a Save button would be a lie.
  Widget _buildPane(BuildContext context, SettingsCategory category) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: categoryRailWidth, child: _rail(context, category)),
        VerticalDivider(width: 1, thickness: 1, color: cs.outlineVariant),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _paneBody(context, category)),
              _saveRow(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rail(BuildContext context, SettingsCategory active) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        8,
        10,
        8,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
          child: Text(
            'الإعدادات',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: cs.onSurface,
            ),
          ),
        ),
        for (final category in _visibleCategories)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Material(
              color: category == active
                  ? cs.primary.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('settings-rail-${category.name}'),
                onTap: () {
                  HapticService.tap();
                  onSelectCategory?.call(category);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        category.icon,
                        size: 18,
                        color: category == active
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          category.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: category == active
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: category == active
                                ? cs.primary
                                : cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _paneBody(BuildContext context, SettingsCategory category) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        40 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Text(
          category.title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 2),
        Text(
          category.subtitle,
          style: TextStyle(
            fontSize: 12.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        _bodyFor(category, settings, onSettingsChanged),
      ],
    );
  }

  Widget _saveRow(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: cs.outlineVariant, width: 1)),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'كل تغيير بيتحفظ فوراً على الجهاز ده',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ),
          if (onClose != null)
            TextButton.icon(
              onPressed: () {
                HapticService.tap();
                onClose!();
              },
              icon: const Icon(Icons.keyboard_return_rounded, size: 18),
              label: const Text('رجوع إلى التطبيق'),
            ),
        ],
      ),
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
