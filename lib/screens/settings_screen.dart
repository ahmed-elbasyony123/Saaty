import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../platform/platform.dart';
import '../services/backup_service.dart';
import '../services/haptic_service.dart';
import '../services/hard_mode_service.dart';
import '../services/notification_service.dart';
import '../services/sound_service.dart';
import '../widgets/saaty_cutscene_overlay.dart';
import '../services/clerk_auth_service.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/quiet_window_service.dart';
import '../services/security_service.dart';
import '../services/update_check_service.dart';
import '../widgets/clerk_account_card.dart';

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
  static final ChangeNotifier _settingsFallback = ChangeNotifier();
  late TextEditingController _pinCtrl;
  late TextEditingController _e2eeCtrl;
  late TextEditingController _notionTokenCtrl;
  late TextEditingController _notionDbCtrl;
  late FocusNode _notionTokenFocus;
  late FocusNode _notionDbFocus;
  late String _savedPinHash;
  late bool _localLockEnabled;
  List<QuietWindow> _quietWindows = [];

  @override
  void initState() {
    super.initState();
    _loadQuietWindows();
    _pinCtrl = TextEditingController();
    _e2eeCtrl = TextEditingController(text: widget.settings.e2eePassphrase);
    _notionTokenCtrl =
        TextEditingController(text: widget.settings.notionToken);
    _notionDbCtrl =
        TextEditingController(text: widget.settings.notionDatabaseId);
    _notionTokenFocus = FocusNode()
      ..addListener(() {
        if (!_notionTokenFocus.hasFocus) _saveNotionFields();
      });
    _notionDbFocus = FocusNode()
      ..addListener(() {
        if (!_notionDbFocus.hasFocus) _saveNotionFields();
      });
    _savedPinHash = widget.settings.pinHash;
    _localLockEnabled = widget.settings.appLockEnabled;
  }

  Future<void> _loadQuietWindows() async {
    final list = await QuietWindowService.instance.load();
    if (!mounted) return;
    setState(() => _quietWindows = list);
  }

  Future<void> _saveQuietWindows(List<QuietWindow> list) async {
    setState(() => _quietWindows = list);
    await QuietWindowService.instance.save(list);
    await widget.onRescheduleReminders();
  }

  static String _fmtMinute(int totalMinutes) {
    final h = (totalMinutes ~/ 60) % 24;
    final m = totalMinutes % 60;
    final suffix = h >= 12 ? 'م' : 'ص';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $suffix';
  }

  static const _weekdayNames = {
    1: 'اثنين',
    2: 'ثلاثاء',
    3: 'أربعاء',
    4: 'خميس',
    5: 'جمعة',
    6: 'سبت',
    7: 'أحد',
  };

  String _quietDaysLabel(QuietWindow w) {
    if (w.weekdays.isEmpty) return 'كل الأيام';
    final sorted = List<int>.of(w.weekdays)..sort();
    return sorted.map((d) => _weekdayNames[d] ?? '').join('، ');
  }

  Future<void> _addQuietWindow() async {
    final nameCtrl = TextEditingController();
    var start = 8 * 60;
    var end = 14 * 60;
    final days = <int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDlg) {
          Future<void> pickTime(bool isStart) async {
            final initial = isStart ? start : end;
            final picked = await showTimePicker(
              context: dCtx,
              initialTime: TimeOfDay(
                hour: (initial ~/ 60) % 24,
                minute: initial % 60,
              ),
            );
            if (picked == null) return;
            setDlg(() {
              final mins = picked.hour * 60 + picked.minute;
              if (isStart) {
                start = mins;
              } else {
                end = mins;
              }
            });
          }

          return AlertDialog(
            title: const Text('إضافة وقت صمت'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'الاسم (مثلاً: الجامعة، الشغل)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => pickTime(true),
                          icon: const Icon(Icons.schedule, size: 18),
                          label: Text('من ${_fmtMinute(start)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => pickTime(false),
                          icon: const Icon(Icons.schedule, size: 18),
                          label: Text('إلى ${_fmtMinute(end)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'الأيام (بدون اختيار = كل الأيام)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _weekdayNames.entries.map((e) {
                      final selected = days.contains(e.key);
                      return FilterChip(
                        label: Text(e.value),
                        selected: selected,
                        onSelected: (v) => setDlg(() {
                          if (v) {
                            days.add(e.key);
                          } else {
                            days.remove(e.key);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dCtx).pop(true),
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    final name = nameCtrl.text.trim().isEmpty
        ? 'وقت الصمت'
        : nameCtrl.text.trim();
    if (start == end) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('وقت البداية لازم يختلف عن وقت النهاية')),
        );
      }
      return;
    }
    final w = QuietWindow(
      id: 'qw_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      startMinute: start,
      endMinute: end,
      weekdays: days.toList()..sort(),
    );
    await _saveQuietWindows([..._quietWindows, w]);
  }

  bool _notionFieldsChanged() {
    final token = _notionTokenCtrl.text.trim();
    final db = _notionDbCtrl.text.trim();
    return token != widget.settings.notionToken ||
        db != widget.settings.notionDatabaseId;
  }

  /// Saves the Notion fields only when they differ from the saved settings.
  Future<void> _saveNotionFields() async {
    if (!_notionFieldsChanged()) return;
    await widget.onSettingsChanged(
      widget.settings.copyWith(
        notionToken: _notionTokenCtrl.text.trim(),
        notionDatabaseId: _notionDbCtrl.text.trim(),
      ),
    );
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _e2eeCtrl.dispose();
    _notionTokenCtrl.dispose();
    _notionDbCtrl.dispose();
    _notionTokenFocus.dispose();
    _notionDbFocus.dispose();
    super.dispose();
  }

  BoxDecoration _cardDeco(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: cs.outlineVariant),
    );
  }

  Widget _sectionTitle(BuildContext context, String title, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8, right: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: cs.primary,
            ),
          ),
        ],
      ),
    );
  }

  String _formatLastSync(int ms) {
    if (ms <= 0) return 'لم تتم مزامنة بعد';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final two = (int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final caps = AppDependencies.current.capabilities;
    final gUser = GoogleCalendarSyncService.instance.currentUser;
    final s = widget.settings;
    final clerkAuth =
        ClerkAuthService.isConfigured ? ClerkAuthService.maybeOf(context) : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ================= 1) الحساب والمزامنة =================
        _sectionTitle(context, 'الحساب والمزامنة', Icons.cloud_outlined),

        // Cloud Sync card (simple, no technical details)
        ListenableBuilder(
          listenable: clerkAuth ?? _settingsFallback,
          builder: (context, _) {
            final syncEnabled = !ClerkAuthService.isConfigured ||
                (clerkAuth?.user != null);
            return Container(
              decoration: _cardDeco(context),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    syncEnabled
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_off_rounded,
                    color: syncEnabled ? const Color(0xFF16A34A) : cs.outline,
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
                      color: (syncEnabled
                              ? const Color(0xFF16A34A)
                              : cs.outline)
                          .withOpacity(0.12),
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
                'آخر مزامنة: ${_formatLastSync(s.lastCloudSyncAt)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: widget.onCloudSyncNow,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('مزامنة الآن'),
                ),
              ),
            ],
          ),
        );
      },
      ),
        const SizedBox(height: 14),

        if (ClerkAuthService.isConfigured) ...[
          const ClerkAccountCard(),
          const SizedBox(height: 14),
        ],

        // Google Calendar Two-Way Sync Card
        Container(
          decoration: _cardDeco(context),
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
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(autoPushToCalendar: v),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: widget.onGoogleSignInToggle,
                      icon: Icon(gUser != null ? Icons.logout : Icons.login),
                      label: Text(
                        gUser != null ? 'فصل الحساب' : 'ربط حساب Google',
                      ),
                    ),
                  ),
                  if (gUser != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: widget.onSyncCalendarNow,
                      icon: const Icon(Icons.sync),
                      label: const Text('مزامنة'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ================= 2) التذكيرات واليوميات =================
        _sectionTitle(context, 'التذكيرات واليوميات', Icons.notifications_active_outlined),
        Container(
          decoration: _cardDeco(context),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تفعيل التذكير الدوري'),
                value: s.hourlyEnabled,
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(hourlyEnabled: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('عدم الإزعاج الذكي أثناء الاجتماعات'),
                subtitle: const Text(
                  'إيقاف التنبيه تلقائياً وقت اجتماعات جوجل كالندر',
                ),
                value: s.smartDndEnabled,
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(smartDndEnabled: v),
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<ReminderMode>(
                segments: const [
                  ButtonSegment(
                    value: ReminderMode.alarm,
                    icon: Icon(Icons.alarm),
                    label: Text('منبّه (Alarm)'),
                  ),
                  ButtonSegment(
                    value: ReminderMode.notification,
                    icon: Icon(Icons.notifications_none),
                    label: Text('إشعار فقط'),
                  ),
                ],
                selected: {s.reminderMode},
                onSelectionChanged: (sel) => widget.onSettingsChanged(
                  s.copyWith(reminderMode: sel.first),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'تكرار التذكير واليوميات',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: kCheckinIntervalOptions.map((v) {
                  final label = switch (v) {
                    1 => 'كل ساعة',
                    2 => 'كل ساعتين',
                    3 => 'كل 3 ساعات',
                    4 => 'كل 4 ساعات',
                    _ => 'كل $v ساعات',
                  };
                  return ChoiceChip(
                    label: Text(label),
                    selected: s.checkinIntervalHours == v,
                    onSelected: (_) => widget.onSettingsChanged(
                      s.copyWith(checkinIntervalHours: v),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: s.startHour,
                      decoration: const InputDecoration(
                        labelText: 'بداية اليوم',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: List.generate(
                        24,
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text(formatHourArabic(h)),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) {
                          widget.onSettingsChanged(
                            s.copyWith(startHour: v),
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: s.endHour,
                      decoration: const InputDecoration(
                        labelText: 'نهاية اليوم',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: List.generate(
                        24,
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text(formatHourArabic(h)),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) {
                          widget.onSettingsChanged(
                            s.copyWith(endHour: v),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'نغمة الإشعار المخصصة 🎵',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: kNotificationSoundOptions.map((opt) {
                  final selected =
                      normalizeNotificationSoundKey(s.notificationSoundKey) ==
                          opt.key;
                  return ChoiceChip(
                    label: Text(opt.label),
                    selected: selected,
                    onSelected: (_) {
                      HapticService.select();
                      if (opt.key == 'saaty_bell') {
                        SoundService.bellRing();
                      } else if (opt.key == 'saaty_chime') {
                        SoundService.celebrate();
                      } else if (opt.key == 'saaty_soft') {
                        SoundService.breakStart();
                      } else {
                        SoundService.tap();
                      }
                      widget.onSettingsChanged(
                        s.copyWith(notificationSoundKey: opt.key),
                      );
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    HapticService.select();
                    widget.onTestReminder();
                  },
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('جرّب الإشعار بصوته المخصص الآن'),
                ),
              ),
              if (caps.supportsOverlayPermission) ...[
                const SizedBox(height: 14),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('نافذة تسجيل عائمة فوق التطبيقات 🪟'),
                  subtitle: const Text(
                    'بدل الإشعار العادي: تظهر بطاقة سريعة فوق التطبيق اللي فاتحه تكتب فيها إنجازك وتضغط حفظ فتختفي فوراً',
                  ),
                  value: s.overlayCheckinEnabled,
                  onChanged: (v) async {
                    HapticService.select();
                    if (v) {
                      final hasPerm = await HardModeService.canDrawOverlays();
                      if (!hasPerm) {
                        await HardModeService.requestOverlayPermission();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'فعّل إذن "الظهور فوق التطبيقات" لساعتي ثم ارجع هنا ✓',
                              ),
                            ),
                          );
                        }
                      }
                    }
                    await widget.onSettingsChanged(
                      s.copyWith(overlayCheckinEnabled: v),
                    );
                  },
                ),
                if (s.overlayCheckinEnabled) ...[
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            HapticService.select();
                            final hasPerm = await HardModeService.canDrawOverlays();
                            if (!hasPerm) {
                              await HardModeService.requestOverlayPermission();
                              return;
                            }
                            final prevHour =
                                DateTime.now().hour == 0 ? 23 : DateTime.now().hour - 1;
                            final shown = await HardModeService.showOverlayCheckin(
                              hour: prevHour,
                              prompt: 'تجربة النافذة العائمة! عملت إيه دلوقتي؟ ✨',
                            );
                            if (!shown && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تأكد من تفعيل إذن الظهور فوق التطبيقات أولاً'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.layers_outlined),
                          label: const Text('جرّب النافذة العائمة الآن ✨'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: 14),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إشعار الملخص المسائي'),
                subtitle: const Text(
                  'تنبيه هادئ مساءً يسألك عن يومك ويشجّعك على تسجيل ساعاتك',
                ),
                value: s.recapEnabled,
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(recapEnabled: v),
                ),
              ),
              if (s.recapEnabled) ...[
                DropdownButtonFormField<int>(
                  value: s.recapHour.clamp(0, 23),
                  decoration: const InputDecoration(
                    labelText: 'وقت الإشعار المسائي',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: List.generate(
                    24,
                    (h) => DropdownMenuItem(
                      value: h,
                      child: Text(formatHourArabic(h)),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) {
                      widget.onSettingsChanged(s.copyWith(recapHour: v));
                    }
                  },
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticService.select();
                      widget.onTestRecap();
                    },
                    icon: const Icon(Icons.nights_stay_outlined),
                    label: const Text('جرّب الإشعار المسائي الآن'),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Quiet windows (silent schedules)
        Container(
          decoration: _cardDeco(context),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.do_not_disturb_on_outlined, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'أوقات الصمت (بدون إشعارات)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'في الفترات دي التذكيرات مش هتوصلك. لو الفترة بتعدي منتصف الليل زي 11 م – 7 ص، هتتطبق صح.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              if (_quietWindows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'مفيش أوقات صمت مضافة.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ..._quietWindows.map((w) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${_fmtMinute(w.startMinute)} – ${_fmtMinute(w.endMinute)} • ${_quietDaysLabel(w)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: w.enabled,
                        onChanged: (v) => _saveQuietWindows(
                          _quietWindows
                              .map((x) => x.id == w.id ? x.copyWith(enabled: v) : x)
                              .toList(),
                        ),
                      ),
                      IconButton(
                        tooltip: 'حذف وقت الصمت',
                        onPressed: () => _saveQuietWindows(
                          _quietWindows.where((x) => x.id != w.id).toList(),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 20),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _addQuietWindow,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('+ إضافة وقت صمت'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ================= 3) الخصوصية =================
        _sectionTitle(context, 'الخصوصية', Icons.lock_outline_rounded),
        Container(
          decoration: _cardDeco(context),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'قفل التطبيق والتشفير',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  caps.supportsBiometrics
                      ? 'قفل التطبيق بالبصمة / PIN'
                      : 'قفل التطبيق برمز PIN',
                ),
                value: _localLockEnabled,
                onChanged: (v) {
                  final hasPin = _savedPinHash.isNotEmpty ||
                      SecurityService.isValidPin(_pinCtrl.text);
                  if (v && !hasPin) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('أدخل رمز PIN من 4 أرقام أولاً ثم فعّل القفل'),
                      ),
                    );
                    return;
                  }
                  setState(() => _localLockEnabled = v);
                  widget.onSettingsChanged(
                    s.copyWith(appLockEnabled: v),
                  );
                },
              ),
              TextField(
                controller: _pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                onChanged: (_) {
                  HapticService.medium();
                },
                decoration: InputDecoration(
                  labelText: _savedPinHash.isEmpty
                      ? 'رمز PIN (4 أرقام)'
                      : 'تغيير رمز PIN (اتركه فارغاً للإبقاء على الحالي)',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تشفير AES-256 قبل الرفع للسحابة'),
                subtitle: const Text('لا أحد غيرك يمكنه قراءة يومياتك في السحابة'),
                value: s.e2eeEnabled,
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(e2eeEnabled: v),
                ),
              ),
              TextField(
                controller: _e2eeCtrl,
                obscureText: true,
                onChanged: (_) {
                  HapticService.medium();
                },
                decoration: const InputDecoration(
                  labelText: 'كلمة مرور التشفير الخاصة بك',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    HapticService.tap();
                    final pinText = _pinCtrl.text.trim();
                    var hash = _savedPinHash;
                    if (pinText.isNotEmpty) {
                      if (!SecurityService.isValidPin(pinText)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('رمز PIN يجب أن يكون 4 أرقام'),
                          ),
                        );
                        return;
                      }
                      hash = SecurityService.hashPin(pinText);
                      _savedPinHash = hash;
                      _pinCtrl.clear();
                    }
                    final lockEnabled = _localLockEnabled && hash.isNotEmpty;
                    setState(() => _localLockEnabled = lockEnabled);
                    widget.onSettingsChanged(
                      s.copyWith(
                        appLockEnabled: lockEnabled,
                        pinHash: hash,
                        e2eePassphrase: _e2eeCtrl.text.trim(),
                      ),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم حفظ إعدادات الأمان والتشفير 🔒')),
                    );
                  },
                  child: const Text('حفظ إعدادات الأمان'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ================= 4) متقدم =================
        _sectionTitle(context, 'متقدم', Icons.tune_rounded),

        // Pro Banner
        Container(
          decoration: _cardDeco(context),
          child: ListTile(
            leading: const Icon(Icons.workspace_premium_rounded),
            title: const Text('ساعتي Pro', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('استعرض مزايا الباقة الاحترافية'),
            trailing: const Icon(Icons.chevron_left),
            onTap: widget.onOpenPro,
          ),
        ),
        const SizedBox(height: 14),

        // Obsidian export (Notion manual section hidden until v1.2 OAuth)
        Container(
          decoration: _cardDeco(context),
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
                  onPressed: widget.onExportObsidian,
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('إرسال إلى Obsidian'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Pomodoro, backup & dark mode
        Container(
          decoration: _cardDeco(context),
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
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(focusMinutes: v.round()),
                ),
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
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(shortBreakMinutes: v.round()),
                ),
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
                  widget.onSettingsChanged(
                    s.copyWith(pomodoroRounds: v.round()),
                  );
                },
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    HapticService.tap();
                    SaatyCutsceneOverlay.showShowcaseSheet(
                      context,
                      accessoryKey: s.mascotAccessory,
                    );
                  },
                  icon: const Icon(Icons.movie_filter_rounded, size: 18),
                  label: const Text('🎬 معاينة مشاهد وأصوات ساعو التفاعلية'),
                ),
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
                        final ctrl = TextEditingController();
                        showDialog(
                          context: context,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('استرجاع نسخة احتياطية'),
                            content: TextField(
                              controller: ctrl,
                              maxLines: 5,
                              decoration: const InputDecoration(
                                hintText: 'الصق كود JSON هنا...',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(dCtx).pop(),
                                child: const Text('إلغاء'),
                              ),
                              FilledButton(
                                onPressed: () async {
                                  final res = await BackupService.restoreFromJson(ctrl.text);
                                  if (res.settings != null) {
                                    await widget.onSettingsChanged(res.settings!);
                                  }
                                  if (res.ok) {
                                    await widget.onBackupRestored?.call();
                                  }
                                  if (dCtx.mounted) Navigator.of(dCtx).pop();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(res.message)),
                                    );
                                  }
                                },
                                child: const Text('استرجاع'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text('استرجاع JSON'),
                    ),
                  ),
                ],
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الوضع الليلي (Dark Mode)'),
                value: s.darkMode,
                onChanged: (v) => widget.onSettingsChanged(
                  s.copyWith(darkMode: v),
                ),
              ),
              if (caps.supportsHaptics) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الاهتزاز التفاعلي (Haptic Feedback)'),
                  subtitle: const Text('اهتزازات خفيفة عند الضغط والإنجاز'),
                  value: s.hapticsEnabled,
                  onChanged: (v) async {
                    await HapticService.instance.setEnabled(v);
                    await widget.onSettingsChanged(
                      s.copyWith(hapticsEnabled: v),
                    );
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
                subtitle: const Text('نغمات خفيفة عند البدء والانتهاء والإنجاز'),
                value: s.soundsEnabled,
                onChanged: (v) async {
                  await SoundService.instance.setEnabled(v);
                  await widget.onSettingsChanged(
                    s.copyWith(soundsEnabled: v),
                  );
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
                    await widget.onSettingsChanged(
                      s.copyWith(flipToFocusEnabled: v),
                    );
                  },
                ),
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
                    await widget.onSettingsChanged(
                      s.copyWith(hardModeDefault: v),
                    );
                  },
                ),
              if (caps.supportsForegroundTimerService)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تشغيل المؤقت كخدمة أمامية (Foreground Service)'),
                  subtitle: const Text(
                    'يحافظ على استمرار مؤقت البومودورو في الخلفية حتى عند إغلاق التطبيق أو توفير البطارية',
                  ),
                  value: s.foregroundTimerServiceEnabled,
                  onChanged: (v) async {
                    HapticService.select();
                    await widget.onSettingsChanged(
                      s.copyWith(foregroundTimerServiceEnabled: v),
                    );
                  },
                ),
              if (widget.onReplayTour != null) ...[
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.explore_outlined),
                  title: const Text('إعادة الجولة التعريفية للتطبيق'),
                  subtitle: const Text('تعرّف على جميع الشاشات والميزات خطوة بخطوة'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () {
                    HapticService.tap();
                    widget.onReplayTour!();
                  },
                ),
              ],
              if (widget.onCheckForUpdate != null) ...[
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.system_update_rounded),
                  title: const Text('التحقق من التحديثات'),
                  subtitle: const Text('الإصدار الحالي v$kCurrentAppVersion'),
                  trailing: const Icon(Icons.refresh_rounded),
                  onTap: () async {
                    HapticService.tap();
                    await widget.onCheckForUpdate!();
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ================= تكامل Notion =================
        _sectionTitle(context, 'إرسال اليوم إلى Notion', Icons.note_alt_outlined),
        Container(
          decoration: _cardDeco(context),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'أنشئ Integration في Notion وشارك معه قاعدة البيانات، ثم الصق البيانات هنا.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notionTokenCtrl,
                focusNode: _notionTokenFocus,
                obscureText: true,
                onChanged: (v) {
                  if (v.isNotEmpty) HapticService.tap();
                },
                onSubmitted: (_) => _saveNotionFields(),
                onEditingComplete: _saveNotionFields,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Notion Integration Token',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notionDbCtrl,
                focusNode: _notionDbFocus,
                onSubmitted: (_) => _saveNotionFields(),
                onEditingComplete: _saveNotionFields,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'معرّف قاعدة البيانات (Database ID)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                  HapticService.medium();
                  // Persist the typed values first so the send uses them.
                  await _saveNotionFields();
                  await widget.onSendToNotion();
                },
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('إرسال يوميات اليوم إلى Notion'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ================= إدارة البيانات (آخر قسم) =================
        // Data management (danger zone)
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
                  Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 20),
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
                                onChanged: (v) => setDlg(
                                  () => reopenOnboarding = v ?? true,
                                ),
                                title: const Text('إعادة فتح شاشة البداية'),
                                subtitle: const Text('لو مش مختار هيبدأ من الشاشة الرئيسية'),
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
                    await widget.onClearLocalData(
                      onboardingDone: !reopenOnboarding,
                    );
                    await _loadQuietWindows();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم مسح بيانات هذا الجهاز ✓')),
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
                      await widget.onResetCloudAccount();
                      await _loadQuietWindows();
                    },
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('إعادة ضبط الحساب بالكامل (الجهاز + السحابة)'),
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
