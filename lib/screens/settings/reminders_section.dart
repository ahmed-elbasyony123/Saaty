import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../models/review_schedule.dart';
import '../../widgets/settings_section_card.dart';
import '../../platform/platform.dart';
import '../../services/haptic_service.dart';
import '../../services/hard_mode_service.dart';
import '../../services/quiet_window_service.dart';
import '../../services/sound_service.dart';
import '../../services/notification_service.dart';

class RemindersSection extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final VoidCallback onTestReminder;
  final VoidCallback onTestRecap;
  final Future<void> Function() onRescheduleReminders;

  const RemindersSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.onTestReminder,
    required this.onTestRecap,
    required this.onRescheduleReminders,
  });

  @override
  State<RemindersSection> createState() => RemindersSectionState();
}

class RemindersSectionState extends State<RemindersSection> {
  AppSettings get settings => widget.settings;
  Future<void> Function(AppSettings) get onSettingsChanged =>
      widget.onSettingsChanged;
  VoidCallback get onTestReminder => widget.onTestReminder;
  VoidCallback get onTestRecap => widget.onTestRecap;
  Future<void> Function() get onRescheduleReminders =>
      widget.onRescheduleReminders;

  List<QuietWindow> _quietWindows = const [];

  @override
  void initState() {
    super.initState();
    _loadQuietWindows();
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

  static String _fmtMinute(int totalMinutes) =>
      formatMinutesOfDayArabic(totalMinutes);

  static String _weekdayLabel(int wd) =>
      kArabicWeekdayNamesBare[(wd - 1).clamp(0, 6)];

  String _quietDaysLabel(QuietWindow w) {
    if (w.weekdays.isEmpty) return 'كل الأيام';
    final sorted = List<int>.of(w.weekdays)..sort();
    return sorted.map(_weekdayLabel).join('، ');
  }

  Future<void> _addQuietWindow() async {
    final result = await showDialog<({String name, int start, int end, List<int> days})>(
      context: context,
      builder: (_) => const _AddQuietWindowDialog(),
    );
    if (result == null || !mounted) return;
    if (result.start == result.end) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('وقت البداية لازم يختلف عن وقت النهاية'),
        ),
      );
      return;
    }
    final w = QuietWindow(
      id: 'qw_${DateTime.now().millisecondsSinceEpoch}',
      name: result.name,
      startMinute: result.start,
      endMinute: result.end,
      weekdays: result.days,
    );
    await _saveQuietWindows([..._quietWindows, w]);
  }

  @override
  Widget build(BuildContext context) {
    final caps = AppDependencies.current.capabilities;
    final cs = Theme.of(context).colorScheme;
    final s = settings;
    return SettingsSectionCard(
      title: 'التذكيرات واليوميات',
      icon: Icons.notifications_active_outlined,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تفعيل التذكير الدوري'),
                value: s.hourlyEnabled,
                onChanged: (v) =>
                    onSettingsChanged(s.copyWith(hourlyEnabled: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('عدم الإزعاج الذكي أثناء الاجتماعات'),
                subtitle: const Text(
                  'إيقاف التنبيه تلقائياً وقت اجتماعات جوجل كالندر',
                ),
                value: s.smartDndEnabled,
                onChanged: (v) =>
                    onSettingsChanged(s.copyWith(smartDndEnabled: v)),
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
                onSelectionChanged: (sel) =>
                    onSettingsChanged(s.copyWith(reminderMode: sel.first)),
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
                    _ => 'كل $v ساعات',
                  };
                  return ChoiceChip(
                    label: Text(label),
                    selected: s.checkinIntervalHours == v,
                    onSelected: (_) =>
                        onSettingsChanged(s.copyWith(checkinIntervalHours: v)),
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
                          onSettingsChanged(s.copyWith(startHour: v));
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
                          onSettingsChanged(s.copyWith(endHour: v));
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
                      onSettingsChanged(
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
                    onTestReminder();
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
                    await onSettingsChanged(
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
                            final hasPerm =
                                await HardModeService.canDrawOverlays();
                            if (!hasPerm) {
                              await HardModeService.requestOverlayPermission();
                              return;
                            }
                            final prevHour = DateTime.now().hour == 0
                                ? 23
                                : DateTime.now().hour - 1;
                            final shown =
                                await HardModeService.showOverlayCheckin(
                                  hour: prevHour,
                                  prompt:
                                      'تجربة النافذة العائمة! عملت إيه دلوقتي؟ ✨',
                                );
                            if (!shown && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'تأكد من تفعيل إذن الظهور فوق التطبيقات أولاً',
                                  ),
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
                onChanged: (v) =>
                    onSettingsChanged(s.copyWith(recapEnabled: v)),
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
                      onSettingsChanged(s.copyWith(recapHour: v));
                    }
                  },
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticService.select();
                      onTestRecap();
                    },
                    icon: const Icon(Icons.nights_stay_outlined),
                    label: const Text('جرّب الإشعار المسائي الآن'),
                  ),
                ),
              ],
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('فترات مراجعة الأهداف'),
                subtitle: Text(
                  'الهدف الجديد بيرجع للمراجعة بعد الفترات دي بالأيام: '
                  '${s.goalReviewIntervals.join(' / ')}',
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () async {
                  final edited = await showReviewIntervalsDialog(
                    context,
                    current: s.goalReviewIntervals,
                  );
                  if (edited == null) return;
                  onSettingsChanged(
                    s.copyWith(goalReviewIntervals: edited),
                  );
                },
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تذكير الموعد النهائي للأهداف'),
                subtitle: const Text(
                  'تنبيه يوم تسليم الهدف باسمه ونسبة إنجازه والساعات الباقية',
                ),
                value: s.goalDeadlineReminderEnabled,
                onChanged: (v) => onSettingsChanged(
                  s.copyWith(goalDeadlineReminderEnabled: v),
                ),
              ),
              if (s.goalDeadlineReminderEnabled) ...[
                DropdownButtonFormField<int>(
                  value: s.goalDeadlineHour.clamp(0, 23),
                  decoration: const InputDecoration(
                    labelText: 'وقت تذكير الموعد النهائي',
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
                      onSettingsChanged(s.copyWith(goalDeadlineHour: v));
                    }
                  },
                ),
                const SizedBox(height: 10),
                const Text(
                  'تذكير مسبق قبل الموعد',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [0, 1, 3, 7].map((d) {
                    final label = d == 0 ? 'يوم التسليم فقط' : 'قبلها بـ $d أيام';
                    return ChoiceChip(
                      label: Text(label),
                      selected: s.goalDeadlineLeadDays == d,
                      onSelected: (_) => onSettingsChanged(
                        s.copyWith(goalDeadlineLeadDays: d),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),

        Padding(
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
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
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
                              .map(
                                (x) =>
                                    x.id == w.id ? x.copyWith(enabled: v) : x,
                              )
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
      ],
    );
  }
}

class _AddQuietWindowDialog extends StatefulWidget {
  const _AddQuietWindowDialog();

  @override
  State<_AddQuietWindowDialog> createState() => _AddQuietWindowDialogState();
}

class _AddQuietWindowDialogState extends State<_AddQuietWindowDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  int _start = 8 * 60;
  int _end = 14 * 60;
  final Set<int> _days = <int>{};

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool isStart) async {
    final initial = isStart ? _start : _end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (initial ~/ 60) % 24,
        minute: initial % 60,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final mins = picked.hour * 60 + picked.minute;
      if (isStart) {
        _start = mins;
      } else {
        _end = mins;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إضافة وقت صمت'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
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
                    onPressed: () => _pickTime(true),
                    icon: const Icon(Icons.schedule, size: 18),
                    label: Text(
                      'من ${RemindersSectionState._fmtMinute(_start)}',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(false),
                    icon: const Icon(Icons.schedule, size: 18),
                    label: Text(
                      'إلى ${RemindersSectionState._fmtMinute(_end)}',
                    ),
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
              children: List.generate(7, (i) {
                final wd = i + 1;
                final label = kArabicWeekdayNamesBare[i];
                final selected = _days.contains(wd);
                return FilterChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: (v) => setState(() {
                    if (v) {
                      _days.add(wd);
                    } else {
                      _days.remove(wd);
                    }
                  }),
                );
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim().isEmpty
                ? 'وقت الصمت'
                : _nameCtrl.text.trim();
            Navigator.of(context).pop((
              name: name,
              start: _start,
              end: _end,
              days: _days.toList()..sort(),
            ));
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

/// Edits the gaps a new goal starts its review schedule with (#175).
///
/// Typed as a list — `3 / 7 / 21` or `3, 5, 12, 20` — because that is how he
/// described it. [normalizeReviewIntervals] cleans whatever comes back, so a
/// half-typed entry still schedules something sensible instead of being
/// rejected.
Future<List<int>?> showReviewIntervalsDialog(
  BuildContext context, {
  required List<int> current,
}) {
  final controller = TextEditingController(text: current.join(' / '));
  return showDialog<List<int>>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('فترات المراجعة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'اكتب الأيام بين كل مراجعة واللي بعدها، مفصولة بـ / أو فاصلة. '
            'مثال: ٣ / ٧ / ٢١',
            style: TextStyle(fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.text,
            decoration: const InputDecoration(
              labelText: 'الفترات بالأيام',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            final parts = controller.text
                .split(RegExp(r'[^0-9]+'))
                .where((p) => p.isNotEmpty)
                .map(int.tryParse)
                .whereType<int>();
            Navigator.of(dialogContext).pop(
              normalizeReviewIntervals(parts),
            );
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}
