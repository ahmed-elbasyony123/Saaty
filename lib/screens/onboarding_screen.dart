import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../services/clerk_auth_service.dart';
import '../services/security_service.dart';
import '../widgets/clerk_account_card.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';

class OnboardingScreen extends StatefulWidget {
  final AppSettings initialSettings;
  final ValueChanged<AppSettings> onCompleted;

  const OnboardingScreen({
    super.key,
    required this.initialSettings,
    required this.onCompleted,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _totalSteps = 4;
  static const _draftPrefsKey = 'saaty_onboarding_draft_v1';

  int _step = 0;
  late TextEditingController _nameCtrl;
  late TextEditingController _pinCtrl;
  late ReminderMode _mode;
  late int _interval;
  late int _startHour;
  late int _endHour;
  bool _lockEnabled = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.initialSettings.displayName == 'أنت'
          ? ''
          : widget.initialSettings.displayName,
    );
    _nameCtrl.addListener(_persistDraft);
    _pinCtrl = TextEditingController();
    _mode = widget.initialSettings.reminderMode;
    _interval = normalizeCheckinInterval(
      widget.initialSettings.checkinIntervalHours,
    );
    _startHour = widget.initialSettings.startHour;
    _endHour = widget.initialSettings.endHour;
    _lockEnabled = widget.initialSettings.appLockEnabled &&
        widget.initialSettings.pinHash.isNotEmpty;
    unawaited(_restoreDraft());
  }

  /// Restores an in-progress onboarding draft after Android recreates the
  /// activity (for example when returning from the browser during OAuth).
  Future<void> _restoreDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftPrefsKey);
      if (raw == null || !mounted) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final savedStep = (map['step'] as num?)?.toInt();
      final savedName = map['name'] as String?;
      final savedInterval = (map['interval'] as num?)?.toInt();
      final savedStart = (map['startHour'] as num?)?.toInt();
      final savedEnd = (map['endHour'] as num?)?.toInt();
      final savedModeIdx = (map['mode'] as num?)?.toInt();
      setState(() {
        if (savedStep != null) _step = savedStep.clamp(0, _totalSteps - 1);
        if (savedName != null && _nameCtrl.text.isEmpty) {
          _nameCtrl.text = savedName;
        }
        if (savedInterval != null) {
          _interval = normalizeCheckinInterval(savedInterval);
        }
        if (savedStart != null) _startHour = savedStart.clamp(0, 23);
        if (savedEnd != null) _endHour = savedEnd.clamp(0, 23);
        if (savedModeIdx != null &&
            savedModeIdx >= 0 &&
            savedModeIdx < ReminderMode.values.length) {
          _mode = ReminderMode.values[savedModeIdx];
        }
      });
    } catch (_) {}
  }

  void _persistDraft() {
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _draftPrefsKey,
          jsonEncode({
            'step': _step,
            'name': _nameCtrl.text,
            'interval': _interval,
            'startHour': _startHour,
            'endHour': _endHour,
            'mode': _mode.index,
          }),
        );
      } catch (_) {}
    }());
  }

  Future<void> _clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftPrefsKey);
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_persistDraft);
    _nameCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _finish() {
    var pinHash = widget.initialSettings.pinHash;
    var lockEnabled = false;
    if (_lockEnabled) {
      final pinText = _pinCtrl.text.trim();
      if (pinText.isNotEmpty) {
        if (!SecurityService.isValidPin(pinText)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('رمز PIN يجب أن يكون 4 أرقام')),
          );
          return;
        }
        pinHash = SecurityService.hashPin(pinText);
      }
      if (pinHash.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أدخل رمز PIN من 4 أرقام أولاً')),
        );
        return;
      }
      lockEnabled = true;
    } else {
      pinHash = '';
    }
    final name = _nameCtrl.text.trim().isEmpty ? 'أنت' : _nameCtrl.text.trim();
    unawaited(_clearDraft());
    widget.onCompleted(
      widget.initialSettings.copyWith(
        displayName: name,
        reminderMode: _mode,
        checkinIntervalHours: _interval,
        startHour: _startHour,
        endHour: _endHour,
        appLockEnabled: lockEnabled,
        pinHash: pinHash,
        onboardingDone: true,
      ),
    );
  }

  void _next() {
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
      _persistDraft();
    } else {
      _finish();
    }
  }

  String _intervalLabel(int v) => switch (v) {
        1 => 'كل ساعة',
        2 => 'كل ساعتين',
        3 => 'كل 3 ساعات',
        4 => 'كل 4 ساعات',
        _ => 'كل $v ساعات',
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final showClerk = ClerkAuthService.isConfigured;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: (_step + 1) / _totalSteps,
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'خطوة ${_step + 1} من $_totalSteps',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
              const Spacer(),
              Expanded(
                flex: 12,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_step == 0) ..._welcomeStep(cs),
                      if (_step == 1) ..._intervalStep(cs),
                      if (_step == 2) ..._loginStep(cs, showClerk),
                      if (_step == 3) ..._lockStep(cs),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  if (_step > 0)
                    TextButton(
                      onPressed: () {
                        setState(() => _step--);
                        _persistDraft();
                      },
                      child: const Text('السابق'),
                    ),
                  if (_step == 2 || _step == 3)
                    TextButton(
                      onPressed: () {
                        if (_step == 3) _lockEnabled = false;
                        _next();
                      },
                      child: Text(_step == 2 ? 'تخطّي الآن' : 'تخطّي'),
                    ),
                  const Spacer(),
                  TactileButton(
                    label: _step < _totalSteps - 1 ? 'التالي' : 'ابدأ الآن 🚀',
                    color: _step < _totalSteps - 1
                        ? cs.primary
                        : const Color(0xFF58CC02),
                    onPressed: _next,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _welcomeStep(ColorScheme cs) => [
        const Center(
          child: SaatyLottie(
            assetName: 'mascot_welcome.json',
            size: 150,
            fallbackIcon: Icons.local_fire_department_rounded,
            fallbackColor: Color(0xFFFF9600),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'أهلاً بك في ساعتي!',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        const Text(
          'أنا "ساعو"! هساعدك تسجّل كل ساعة من يومك في ثواني، تحافظ على سلسلتك، وتنجز أهدافك بذكاء.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 22),
        TextField(
          controller: _nameCtrl,
          decoration: InputDecoration(
            labelText: 'اسمك في الدوري الأسبوعي (اختياري)',
            hintText: 'مثلاً: أحمد',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ];

  List<Widget> _intervalStep(ColorScheme cs) => [
        const Center(
          child: SaatyLottie(
            assetName: 'mascot_hourly_nudge.json',
            size: 120,
            fallbackIcon: Icons.alarm_on_rounded,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'إمتى تحب أذكّرك؟',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 14),
        const Text(
          'فترة التذكير واليوميات',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: kCheckinIntervalOptions.map((v) {
            return ChoiceChip(
              label: Text(_intervalLabel(v)),
              selected: _interval == v,
              onSelected: (_) => setState(() => _interval = v),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _startHour,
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
                    setState(() {
                      _startHour = v;
                      if (_endHour < v) _endHour = v;
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _endHour,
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
                  if (v != null) setState(() => _endHour = v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SegmentedButton<ReminderMode>(
          segments: const [
            ButtonSegment(
              value: ReminderMode.alarm,
              icon: Icon(Icons.alarm),
              label: Text('منبّه واضح'),
            ),
            ButtonSegment(
              value: ReminderMode.notification,
              icon: Icon(Icons.notifications_none),
              label: Text('إشعار هادئ'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
        ),
        const SizedBox(height: 10),
        Text(
          'في الحالتين يمكنك الرد مباشرة من شريط الإشعارات بدون فتح التطبيق.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
        ),
      ];

  List<Widget> _loginStep(ColorScheme cs, bool showClerk) => [
        const Center(
          child: SaatyLottie(
            assetName: 'mascot_thinking.json',
            size: 110,
            fallbackIcon: Icons.cloud_sync_rounded,
            fallbackColor: Color(0xFF1B9CE5),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'احفظ بياناتك وانضم للدوري',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        Text(
          'سجّل الدخول عشان مزامنة يومياتك على كل أجهزتك وتظهر في الدوري الأسبوعي. تقدر تتخطى وتعمل ده بعدين من الإعدادات.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        if (showClerk)
          ClerkAccountCard(onSignedIn: _next)
        else
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outlineVariant),
            ),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'تسجيل الدخول مش متاح في النسخة الحالية. تقدر تكمل عادي وتستخدم التطبيق محلياً.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ];

  List<Widget> _lockStep(ColorScheme cs) => [
        const Center(
          child: SaatyLottie(
            assetName: 'mascot_visor.json',
            size: 110,
            fallbackIcon: Icons.lock_rounded,
            fallbackColor: Color(0xFF0F766E),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'حماية يومياتك (اختياري)',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        Text(
          'فعّل قفل التطبيق برمز PIN من 4 أرقام، وتقدر تفتح بالبصمة كمان. تقدر تفعّله أو تغيّره بعدين من الإعدادات.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تفعيل قفل التطبيق'),
          value: _lockEnabled,
          onChanged: (v) => setState(() => _lockEnabled = v),
        ),
        if (_lockEnabled) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _pinCtrl,
            keyboardType: TextInputType.number,
            maxLength: 4,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'رمز PIN (4 أرقام)',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'نصيحة أندرويد: في أجهزة Xiaomi وSamsung وOppo، اختَر "بلا قيود / Unrestricted" في إعدادات البطارية عشان التذكير يوصلك في ميعاده.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ];
}
