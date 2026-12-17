import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/backup_service.dart';
import '../services/clerk_auth_service.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/security_service.dart';
import '../widgets/clerk_account_card.dart';

class SettingsScreen extends StatefulWidget {
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final VoidCallback onTestReminder;
  final Future<void> Function() onGoogleSignInToggle;
  final Future<void> Function() onSyncCalendarNow;
  final Future<void> Function() onCloudSyncNow;
  final Future<void> Function() onExportObsidian;
  final Future<void> Function() onPublishNotion;
  final VoidCallback onOpenPro;

  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.onTestReminder,
    required this.onGoogleSignInToggle,
    required this.onSyncCalendarNow,
    required this.onCloudSyncNow,
    required this.onExportObsidian,
    required this.onPublishNotion,
    required this.onOpenPro,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _supaUrlCtrl;
  late TextEditingController _supaKeyCtrl;
  late TextEditingController _syncUserCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _notionTokenCtrl;
  late TextEditingController _notionDbCtrl;
  late TextEditingController _pinCtrl;
  late TextEditingController _e2eeCtrl;
  late String _savedPinHash;
  late bool _localLockEnabled;

  @override
  void initState() {
    super.initState();
    _supaUrlCtrl = TextEditingController(text: widget.settings.supabaseUrl);
    _supaKeyCtrl = TextEditingController(text: widget.settings.supabaseAnonKey);
    _syncUserCtrl = TextEditingController(text: widget.settings.syncUserId);
    _nameCtrl = TextEditingController(text: widget.settings.displayName);
    _notionTokenCtrl = TextEditingController(text: widget.settings.notionToken);
    _notionDbCtrl = TextEditingController(text: widget.settings.notionDatabaseId);
    _pinCtrl = TextEditingController();
    _e2eeCtrl = TextEditingController(text: widget.settings.e2eePassphrase);
    _savedPinHash = widget.settings.pinHash;
    _localLockEnabled = widget.settings.appLockEnabled;
  }

  @override
  void dispose() {
    _supaUrlCtrl.dispose();
    _supaKeyCtrl.dispose();
    _syncUserCtrl.dispose();
    _nameCtrl.dispose();
    _notionTokenCtrl.dispose();
    _notionDbCtrl.dispose();
    _pinCtrl.dispose();
    _e2eeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final gUser = GoogleCalendarSyncService.instance.currentUser;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Hourly Reminder & Smart DND
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تنبيه الجورنال كل ساعة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تفعيل التذكير الساعي'),
                  value: widget.settings.hourlyEnabled,
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(hourlyEnabled: v),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('عدم الإزعاج الذكي أثناء الاجتماعات'),
                  subtitle: const Text(
                    'إيقاف التنبيه الساعي تلقائياً وقت اجتماعات جوجل كالندر',
                  ),
                  value: widget.settings.smartDndEnabled,
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(smartDndEnabled: v),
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
                  selected: {widget.settings.reminderMode},
                  onSelectionChanged: (sel) => widget.onSettingsChanged(
                    widget.settings.copyWith(reminderMode: sel.first),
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
                      selected:
                          widget.settings.checkinIntervalHours == v,
                      onSelected: (_) => widget.onSettingsChanged(
                        widget.settings.copyWith(checkinIntervalHours: v),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: widget.settings.startHour,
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
                              widget.settings.copyWith(startHour: v),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: widget.settings.endHour,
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
                              widget.settings.copyWith(endHour: v),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: widget.onTestReminder,
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('جرّب إشعار الرد السريع الآن'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Google Calendar Two-Way Sync Card
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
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
                  value: widget.settings.autoPushToCalendar,
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(autoPushToCalendar: v),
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
        ),
        const SizedBox(height: 14),

        // Clerk login (only when CLERK_PUBLISHABLE_KEY is set at build time)
        if (ClerkAuthService.isConfigured) ...[
          const ClerkAccountCard(),
          const SizedBox(height: 14),
        ],

        // Cloud Sync (Supabase)
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'النسخ السحابي (Supabase)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _supaUrlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Project URL',
                    hintText: 'https://xxxx.supabase.co',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _supaKeyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Anon Key',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _syncUserCtrl,
                  decoration: const InputDecoration(
                    labelText: 'معرّف المزامنة الخاص بك',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          final clerkId = ClerkAuthService.instance.userId;
                          final typedId = _syncUserCtrl.text.trim();
                          widget.onSettingsChanged(
                            widget.settings.copyWith(
                              supabaseUrl: _supaUrlCtrl.text.trim(),
                              supabaseAnonKey: _supaKeyCtrl.text.trim(),
                              syncUserId:
                                  (clerkId != null && clerkId.isNotEmpty)
                                      ? clerkId
                                      : (typedId.isEmpty
                                          ? 'default_user'
                                          : typedId),
                            ),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم حفظ بيانات السحابة')),
                          );
                        },
                        child: const Text('حفظ الإعدادات'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: widget.onCloudSyncNow,
                        icon: const Icon(Icons.cloud_sync_outlined),
                        label: const Text('مزامنة الآن'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Obsidian & Notion Integrations (Phase 4)
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تكاملات الإنتاجية (Obsidian & Notion)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: widget.onExportObsidian,
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('تصدير يوميات اليوم (Markdown)'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notionTokenCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Notion Integration Token',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notionDbCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notion Database ID',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          widget.onSettingsChanged(
                            widget.settings.copyWith(
                              displayName: _nameCtrl.text.trim().isEmpty
                                  ? 'أنت'
                                  : _nameCtrl.text.trim(),
                              notionToken: _notionTokenCtrl.text.trim(),
                              notionDatabaseId: _notionDbCtrl.text.trim(),
                            ),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم حفظ بيانات Notion')),
                          );
                        },
                        child: const Text('حفظ Notion'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: widget.onPublishNotion,
                        icon: const Icon(Icons.send_outlined, size: 18),
                        label: const Text('إرسال اليوم'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // v7.5 Privacy & Security (Biometric Lock + AES-256 E2EE)
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الأمان والخصوصية (البصمة + التشفير E2EE)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('قفل التطبيق بالبصمة / PIN'),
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
                      widget.settings.copyWith(appLockEnabled: v),
                    );
                  },
                ),
                TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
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
                  subtitle: const Text('لا أحد غيرك يمكنه قراءة يومياتك في Supabase'),
                  value: widget.settings.e2eeEnabled,
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(e2eeEnabled: v),
                  ),
                ),
                TextField(
                  controller: _e2eeCtrl,
                  obscureText: true,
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
                        widget.settings.copyWith(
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
        ),
        const SizedBox(height: 14),

        // Pro Banner
        Card(
          elevation: 0,
          color: cs.primaryContainer.withOpacity(0.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ListTile(
            leading: const Icon(Icons.workspace_premium_rounded),
            title: const Text('ساعتي Pro', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('استعرض مزايا الباقة الاحترافية الجاهزة للمتاجر'),
            trailing: const Icon(Icons.chevron_left),
            onTap: widget.onOpenPro,
          ),
        ),
        const SizedBox(height: 14),

        // Pomodoro & Dark Mode
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'البومودورو والمظهر',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 10),
                Text('مدة جلسة البومودورو: ${widget.settings.focusMinutes} دقيقة', style: const TextStyle(fontWeight: FontWeight.w600)),
                Slider(
                  value: widget.settings.focusMinutes.toDouble().clamp(10, 60),
                  min: 10,
                  max: 60,
                  divisions: 10,
                  label: '${widget.settings.focusMinutes} د',
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(focusMinutes: v.round()),
                  ),
                ),
                Text('مدة الراحة القصيرة: ${widget.settings.shortBreakMinutes} دقيقة', style: const TextStyle(fontWeight: FontWeight.w600)),
                Slider(
                  value: widget.settings.shortBreakMinutes.toDouble().clamp(3, 15),
                  min: 3,
                  max: 15,
                  divisions: 12,
                  label: '${widget.settings.shortBreakMinutes} د',
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(shortBreakMinutes: v.round()),
                  ),
                ),
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await BackupService.shareBackup(widget.settings);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم نسخ ومشاركة النسخة الاحتياطية (JSON) ✓')),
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
                                      widget.onSettingsChanged(res.settings!);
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
                  value: widget.settings.darkMode,
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(darkMode: v),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
