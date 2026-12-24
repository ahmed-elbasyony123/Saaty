import 'package:flutter/material.dart';
import '../../widgets/settings_section_card.dart';
import '../../services/clerk_auth_service.dart';

class DataManagementSection extends StatelessWidget {
  final Future<void> Function({required bool onboardingDone}) onClearLocalData;
  final Future<void> Function() onResetCloudAccount;
  final Future<void> Function() onQuietWindowsReload;

  const DataManagementSection({
    super.key,
    required this.onClearLocalData,
    required this.onResetCloudAccount,
    required this.onQuietWindowsReload,
  });

  @override
  Widget build(BuildContext context) {
    final clerkAuth = ClerkAuthService.isConfigured
        ? ClerkAuthService.maybeOf(context)
        : null;
    return SettingsSectionCard(
      title: 'إدارة البيانات',
      icon: Icons.warning_amber_rounded,
      wrapCards: false,
      children: [
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFDC2626).withOpacity(0.06),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFDC2626).withOpacity(0.5)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFDC2626),
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'إدارة البيانات',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'المسح بيرجع التطبيق زي الجديد. الإجراء ده مش بيتراجع عنه.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    var reopenOnboarding = true;
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => StatefulBuilder(
                        builder: (dCtx, setDlg) => AlertDialog(
                          title: const Text('مسح بيانات هذا الجهاز؟'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'هيتم مسح كل السجلات والأهداف وسجلات النوم والـ XP والسلسلة من الموبايل فقط. حساب السحابة وتسجيل الدخول مش هيتأثروا.',
                              ),
                              const SizedBox(height: 8),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: reopenOnboarding,
                                onChanged: (v) =>
                                    setDlg(() => reopenOnboarding = v ?? true),
                                title: const Text('إعادة فتح شاشة البداية'),
                                subtitle: const Text(
                                  'لو مش مختار هيبدأ من الشاشة الرئيسية',
                                ),
                              ),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dCtx).pop(false),
                              child: const Text('إلغاء'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                              onPressed: () => Navigator.of(dCtx).pop(true),
                              child: const Text('مسح البيانات'),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (ok != true) return;
                    await onClearLocalData(onboardingDone: !reopenOnboarding);
                    await onQuietWindowsReload();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم مسح بيانات هذا الجهاز ✓'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('مسح بيانات هذا الجهاز'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    side: const BorderSide(color: Color(0xFFDC2626)),
                  ),
                ),
              ),
              if (clerkAuth?.user != null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('إعادة ضبط الحساب بالكامل؟'),
                          content: const Text(
                            'تحذير: هيتم حذف كل سجلاتك من السحابة ومن الدوري، ومسح كل البيانات من الجهاز، وتصفير الـ XP والسلسلة فوراً.\n\nالحذف نهائي ولا يمكن التراجع عنه.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dCtx).pop(false),
                              child: const Text('إلغاء'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                              onPressed: () => Navigator.of(dCtx).pop(true),
                              child: const Text('حذف نهائي'),
                            ),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      await onResetCloudAccount();
                      await onQuietWindowsReload();
                    },
                    icon: const Icon(Icons.delete_forever),
                    label: const Text(
                      'إعادة ضبط الحساب بالكامل (الجهاز + السحابة)',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
