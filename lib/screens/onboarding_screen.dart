import 'package:flutter/material.dart';
import '../models/app_models.dart';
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
  int _step = 0;
  late TextEditingController _nameCtrl;
  late ReminderMode _mode;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.initialSettings.displayName == 'أنت'
          ? ''
          : widget.initialSettings.displayName,
    );
    _mode = widget.initialSettings.reminderMode;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _finish() {
    final name = _nameCtrl.text.trim().isEmpty ? 'أنت' : _nameCtrl.text.trim();
    widget.onCompleted(
      widget.initialSettings.copyWith(
        displayName: name,
        reminderMode: _mode,
        onboardingDone: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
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
                  value: (_step + 1) / 3,
                  minHeight: 8,
                ),
              ),
              const Spacer(),
              if (_step == 0) ...[
                const Center(
                  child: SaatyLottie(
                    assetName: 'mascot_welcome.json',
                    size: 165,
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
                    labelText: 'اسمك في الدوري الأسبوعي (Leaderboard)',
                    hintText: 'مثلاً: أحمد',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ] else if (_step == 1) ...[
                const Center(
                  child: SaatyLottie(
                    assetName: 'mascot_hourly_nudge.json',
                    size: 160,
                    fallbackIcon: Icons.alarm_on_rounded,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'كيف تحب أذكّرك كل ساعة؟',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 16),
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
                const SizedBox(height: 12),
                const Text(
                  'في الحالتين يمكنك الرد مباشرة من شريط الإشعارات بدون فتح التطبيق.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
              ] else ...[
                const Center(
                  child: SaatyLottie(
                    assetName: 'mascot_fire_streak.json',
                    size: 165,
                    fallbackIcon: Icons.battery_saver_rounded,
                    fallbackColor: Color(0xFF58CC02),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'جاهز تبدأ سلسلتك الأولى؟',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                Text(
                  'نصيحة أندرويد: في أجهزة Xiaomi وSamsung وOppo، اختَر "بلا قيود / Unrestricted" في إعدادات البطارية عشان المنبّه الساعي يوصلك في ميعاده بالظبط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ],
              const Spacer(),
              Row(
                children: [
                  if (_step > 0)
                    TextButton(
                      onPressed: () => setState(() => _step--),
                      child: const Text('السابق'),
                    ),
                  const Spacer(),
                  TactileButton(
                    label: _step < 2 ? 'التالي' : 'ابدأ الآن 🚀',
                    color: _step < 2 ? cs.primary : const Color(0xFF58CC02),
                    onPressed: () {
                      if (_step < 2) {
                        setState(() => _step++);
                      } else {
                        _finish();
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
