import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../widgets/settings_section_card.dart';
import '../../platform/platform.dart';
import '../../services/haptic_service.dart';
import '../../services/backup_service.dart';
import '../../services/sound_service.dart';
import '../../services/update_check_service.dart';
import 'backup_file_actions.dart';

class AdvancedPreferencesSection extends StatelessWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final Future<void> Function() onExportObsidian;
  final VoidCallback onOpenPro;
  final VoidCallback? onReplayTour;
  final Future<void> Function()? onCheckForUpdate;
  final Future<void> Function()? onBackupRestored;

  const AdvancedPreferencesSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.onExportObsidian,
    required this.onOpenPro,
    required this.onReplayTour,
    required this.onCheckForUpdate,
    required this.onBackupRestored,
  });

  @override
  Widget build(BuildContext context) {
    final caps = AppDependencies.current.capabilities;
    final s = settings;
    return SettingsSectionCard(
      title: 'متقدم',
      icon: Icons.tune_rounded,
      children: [
        Padding(
          padding: EdgeInsets.zero,

          child: ListTile(
            leading: const Icon(Icons.workspace_premium_rounded),
            title: const Text(
              'ساعتي Pro',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text('استعرض مزايا الباقة الاحترافية'),
            trailing: const Icon(Icons.chevron_left),
            onTap: onOpenPro,
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'التصدير إلى Obsidian',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                'أرسل يوميات اليوم بضغطة واحدة إلى Obsidian.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onExportObsidian,
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('إرسال إلى Obsidian'),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'البومودورو والمظهر والنسخ الاحتياطي',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 10),
              Text(
                'مدة جلسة البومودورو: ${s.focusMinutes} دقيقة',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Slider(
                value: s.focusMinutes.toDouble().clamp(10, 60),
                min: 10,
                max: 60,
                divisions: 10,
                label: '${s.focusMinutes} د',
                onChanged: (v) =>
                    onSettingsChanged(s.copyWith(focusMinutes: v.round())),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('وضع الأوفرتايم ⏱'),
                subtitle: const Text(
                  'لما الوقت يخلص الجلسة ما تتوقفش: العدّاد يكمّل لبره (+MM:SS) والجلسة تتسجل لما توقفها إنت، بالدقايق اللي اتعملت فعلاً',
                ),
                value: s.overtimeEnabled,
                onChanged: (v) async {
                  HapticService.select();
                  await onSettingsChanged(s.copyWith(overtimeEnabled: v));
                },
              ),
              Text(
                'مدة الراحة القصيرة: ${s.shortBreakMinutes} دقيقة',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Slider(
                value: s.shortBreakMinutes.toDouble().clamp(3, 15),
                min: 3,
                max: 15,
                divisions: 12,
                label: '${s.shortBreakMinutes} د',
                onChanged: (v) =>
                    onSettingsChanged(s.copyWith(shortBreakMinutes: v.round())),
              ),
              const SizedBox(height: 6),
              Text(
                'عدد جلسات البومودورو في الدورة: ${s.pomodoroRounds} جلسات (${s.pomodoroRounds > 1 ? 'بينهم ${s.pomodoroRounds - 1} راحة' : 'بدون راحة'})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Slider(
                value: s.pomodoroRounds.toDouble().clamp(1, 8),
                min: 1,
                max: 8,
                divisions: 7,
                label: '${s.pomodoroRounds} جلسات',
                onChanged: (v) {
                  HapticService.select();
                  onSettingsChanged(s.copyWith(pomodoroRounds: v.round()));
                },
              ),
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await BackupService.shareBackup(s);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'تم نسخ ومشاركة النسخة الاحتياطية (JSON) ✓\nالنسخة لا تحتوي على رمز القفل أو كلمة التشفير أو مفاتيح الحساب.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('نسخة احتياطية'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        showDialog<void>(
                          context: context,
                          builder: (_) => _RestoreJsonDialog(
                            parentContext: context,
                            onSettingsChanged: onSettingsChanged,
                            onBackupRestored: onBackupRestored,
                          ),
                        );
                      },
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text('استرجاع JSON'),
                    ),
                  ),
                ],
              ),
              if (caps.supportsNativeFileDialogs) ...[
                const SizedBox(height: 8),
                BackupFileActions(
                  settings: s,
                  onSettingsChanged: onSettingsChanged,
                  onBackupRestored: onBackupRestored,
                ),
              ],
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الوضع الليلي (Dark Mode)'),
                value: s.darkMode,
                onChanged: (v) => onSettingsChanged(s.copyWith(darkMode: v)),
              ),
              if (caps.supportsHaptics) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الاهتزاز التفاعلي (Haptic Feedback)'),
                  subtitle: const Text('اهتزازات خفيفة عند الضغط والإنجاز'),
                  value: s.hapticsEnabled,
                  onChanged: (v) async {
                    await HapticService.instance.setEnabled(v);
                    await onSettingsChanged(s.copyWith(hapticsEnabled: v));
                    if (v) HapticService.medium();
                  },
                ),
                if (s.hapticsEnabled)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await HapticService.success();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('تم إرسال نبضة اختبار الاهتزاز ✓'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      icon: const Icon(Icons.vibration_rounded, size: 18),
                      label: const Text('اختبار الاهتزاز'),
                    ),
                  ),
                const Divider(),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('المؤثرات الصوتية (Sound Effects)'),
                subtitle: const Text(
                  'نغمات خفيفة عند البدء والانتهاء والإنجاز',
                ),
                value: s.soundsEnabled,
                onChanged: (v) async {
                  await SoundService.instance.setEnabled(v);
                  await onSettingsChanged(s.copyWith(soundsEnabled: v));
                  if (v) SoundService.select();
                },
              ),
              if (s.soundsEnabled)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      SoundService.celebrate();
                    },
                    icon: const Icon(Icons.volume_up_rounded, size: 18),
                    label: const Text('اختبار الصوت'),
                  ),
                ),
              if (caps.supportsFlipToFocus ||
                  caps.supportsHardMode ||
                  caps.supportsForegroundTimerService)
                const Divider(),
              if (caps.supportsFlipToFocus)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('قلب الهاتف للتركيز (Flip to Focus)'),
                  subtitle: const Text(
                    'اقلب هاتفك على وجهه لبدء جلسة البومودورو تلقائياً',
                  ),
                  value: s.flipToFocusEnabled,
                  onChanged: (v) async {
                    HapticService.select();
                    await onSettingsChanged(s.copyWith(flipToFocusEnabled: v));
                  },
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الدخول لوضع AMOLED بنقرتين'),
                subtitle: const Text(
                  'انقر نقرتين على شاشة التركيز لدخول الشاشة السوداء الموفرة (النقرتين للخروج تعمل دائماً)',
                ),
                value: s.doubleTapToAmoled,
                onChanged: (v) async {
                  HapticService.select();
                  await onSettingsChanged(s.copyWith(doubleTapToAmoled: v));
                },
              ),
              // The two desktop rows (close-to-tray, launch at startup) moved to
              // the Desktop & Tray section, where the rest of the Windows
              // behaviour lives (#32).
              if (caps.supportsHardMode)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الوضع الصارم افتراضياً (Hard Mode 🔒)'),
                  subtitle: const Text(
                    'تثبيت الشاشة ومنع الخروج أثناء البومودورو (+25% XP)',
                  ),
                  value: s.hardModeDefault,
                  onChanged: (v) async {
                    HapticService.select();
                    await onSettingsChanged(s.copyWith(hardModeDefault: v));
                  },
                ),
              if (caps.supportsForegroundTimerService)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'تشغيل المؤقت كخدمة أمامية (Foreground Service)',
                  ),
                  subtitle: const Text(
                    'يحافظ على استمرار مؤقت البومودورو في الخلفية حتى عند إغلاق التطبيق أو توفير البطارية',
                  ),
                  value: s.foregroundTimerServiceEnabled,
                  onChanged: (v) async {
                    HapticService.select();
                    await onSettingsChanged(
                      s.copyWith(foregroundTimerServiceEnabled: v),
                    );
                  },
                ),
              if (onReplayTour != null) ...[
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.explore_outlined),
                  title: const Text('إعادة الجولة التعريفية للتطبيق'),
                  subtitle: const Text(
                    'تعرّف على جميع الشاشات والميزات خطوة بخطوة',
                  ),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () {
                    HapticService.tap();
                    onReplayTour!();
                  },
                ),
              ],
              if (onCheckForUpdate != null) ...[
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.system_update_rounded),
                  title: const Text('التحقق من التحديثات'),
                  subtitle: const Text('الإصدار الحالي v$kCurrentAppVersion'),
                  trailing: const Icon(Icons.refresh_rounded),
                  onTap: () async {
                    HapticService.tap();
                    await onCheckForUpdate!();
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RestoreJsonDialog extends StatefulWidget {
  const _RestoreJsonDialog({
    required this.parentContext,
    required this.onSettingsChanged,
    this.onBackupRestored,
  });

  final BuildContext parentContext;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final Future<void> Function()? onBackupRestored;

  @override
  State<_RestoreJsonDialog> createState() => _RestoreJsonDialogState();
}

class _RestoreJsonDialogState extends State<_RestoreJsonDialog> {
  final TextEditingController _ctrl = TextEditingController();
  bool _restoring = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('استرجاع نسخة احتياطية'),
      content: TextField(
        controller: _ctrl,
        maxLines: 5,
        decoration: const InputDecoration(
          hintText: 'الصق كود JSON هنا...',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _restoring
              ? null
              : () async {
                  setState(() => _restoring = true);
                  try {
                    final res = await BackupService.restoreFromJson(_ctrl.text);
                    await applyBackupRestoreOutcome(
                      res,
                      parentContext: widget.parentContext,
                      onSettingsChanged: widget.onSettingsChanged,
                      onBackupRestored: widget.onBackupRestored,
                      closeDialog: () {
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    );
                  } finally {
                    if (mounted) setState(() => _restoring = false);
                  }
                },
          child: const Text('استرجاع'),
        ),
      ],
    );
  }
}
