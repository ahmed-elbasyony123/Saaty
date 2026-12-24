import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import '../../services/clerk_auth_service.dart';
import '../../services/google_calendar_sync_service.dart';
import '../../widgets/clerk_account_card.dart';
import '../../widgets/settings_section_card.dart';

/// Account and sync cards: cloud sync status, Clerk account, Google Calendar.
class AccountSyncSection extends StatelessWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final Future<void> Function() onCloudSyncNow;
  final Future<void> Function() onGoogleSignInToggle;
  final Future<void> Function() onSyncCalendarNow;

  const AccountSyncSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.onCloudSyncNow,
    required this.onGoogleSignInToggle,
    required this.onSyncCalendarNow,
  });

  static final ChangeNotifier _settingsFallback = ChangeNotifier();

  static String formatLastSync(int ms) {
    if (ms <= 0) return 'لم تتم مزامنة بعد';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final two = (int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final gUser = GoogleCalendarSyncService.instance.currentUser;
    final s = settings;
    final clerkAuth = ClerkAuthService.isConfigured
        ? ClerkAuthService.maybeOf(context)
        : null;

    return SettingsSectionCard(
      title: 'الحساب والمزامنة',
      icon: Icons.cloud_outlined,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: ListenableBuilder(
            listenable: clerkAuth ?? _settingsFallback,
            builder: (context, _) {
              final syncEnabled =
                  !ClerkAuthService.isConfigured || (clerkAuth?.user != null);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        syncEnabled
                            ? Icons.cloud_done_rounded
                            : Icons.cloud_off_rounded,
                        color: syncEnabled
                            ? const Color(0xFF16A34A)
                            : cs.outline,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'المزامنة السحابية',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              syncEnabled
                                  ? 'مفعّلة'
                                  : 'سجّل الدخول لتفعيل المزامنة',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: syncEnabled
                                    ? const Color(0xFF16A34A)
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (syncEnabled
                                      ? const Color(0xFF16A34A)
                                      : cs.outline)
                                  .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          syncEnabled ? 'مفعّلة' : 'غير مفعّلة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: syncEnabled
                                ? const Color(0xFF16A34A)
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'آخر مزامنة: ${formatLastSync(s.lastCloudSyncAt)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onCloudSyncNow,
                      icon: const Icon(Icons.sync_rounded),
                      label: const Text('مزامنة الآن'),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (ClerkAuthService.isConfigured) const ClerkAccountCard(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مزامنة Google Calendar الثنائية',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                gUser != null
                    ? 'متصل بحساب: ${gUser.email}'
                    : 'سجّل الدخول بحساب جوجل لسحب اجتماعاتك ورفع ساعاتك تلقائياً.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('رفع كل ساعة مسجّلة تلقائياً للتقويم'),
                value: s.autoPushToCalendar,
                onChanged: (v) =>
                    onSettingsChanged(s.copyWith(autoPushToCalendar: v)),
              ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onGoogleSignInToggle,
                      icon: Icon(gUser != null ? Icons.logout : Icons.login),
                      label: Text(
                        gUser != null ? 'فصل الحساب' : 'ربط حساب Google',
                      ),
                    ),
                  ),
                  if (gUser != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: onSyncCalendarNow,
                      icon: const Icon(Icons.sync),
                      label: const Text('مزامنة'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
