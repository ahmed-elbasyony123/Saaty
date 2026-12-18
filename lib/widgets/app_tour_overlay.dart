import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import 'saaty_lottie.dart';
import 'tactile_button.dart';

class _TourStep {
  final int tabIndex;
  final String title;
  final String body;
  final IconData icon;
  final String mascotAsset;
  final Color accent;

  const _TourStep({
    required this.tabIndex,
    required this.title,
    required this.body,
    required this.icon,
    required this.mascotAsset,
    required this.accent,
  });
}

/// Interactive step-by-step tour overlay that switches the live app tabs so
/// the user sees every screen while "ساعو" introduces its key features.
class AppTourOverlay extends StatefulWidget {
  final ValueChanged<int> onSwitchTab;
  final VoidCallback onFinished;

  const AppTourOverlay({
    super.key,
    required this.onSwitchTab,
    required this.onFinished,
  });

  @override
  State<AppTourOverlay> createState() => _AppTourOverlayState();
}

class _AppTourOverlayState extends State<AppTourOverlay> {
  static const List<_TourStep> _steps = [
    _TourStep(
      tabIndex: 0,
      title: 'الرئيسية ومؤقت البومودورو ⏱️',
      body:
          'من هنا تسجّل ساعتك الحالية، وتبدأ جلسات البومودورو مع اختيار الهدف والخطوة الفرعية، أو تضيف جلسة يدوياً وتفعّل الوضع الصارم 🔒 أو وضع OLED الدائم 🌙.',
      icon: Icons.home_rounded,
      mascotAsset: 'mascot_welcome.json',
      accent: Color(0xFF14B8A6),
    ),
    _TourStep(
      tabIndex: 1,
      title: 'الجورنال والخط الزمني 📖',
      body:
          'راجع كل ما أنجزته ساعة بساعة خلال يومك وأيامك السابقة، وعدّل أي فترة أو ابحث في ملاحظاتك بسهولة.',
      icon: Icons.menu_book_rounded,
      mascotAsset: 'mascot_hourly_nudge.json',
      accent: Color(0xFF0284C7),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'السلسلة والمهام اليومية 🔥',
      body:
          'حافظ على سلسلتك اليومية وأنجز 3 مهام يومية متجددة ومناسبة لجدولك لتحصد نقاط XP وترفع مستواك باستمرار.',
      icon: Icons.local_fire_department_rounded,
      mascotAsset: 'mascot_fire_streak.json',
      accent: Color(0xFFFF9600),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'الدوري الأسبوعي (Leaderboard) 🏆',
      body:
          'اضغط على تبويب "الدوري" أعلى شاشة السلسلة للمنافسة أسبوعياً عبر 8 دوريات من البرونزي حتى الأسطوري — أعلى 3 متسابقين يصعدون للدوري التالي!',
      icon: Icons.emoji_events_rounded,
      mascotAsset: 'mascot_crown.json',
      accent: Color(0xFFF59E0B),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'غرف التركيز الجماعية 👥',
      body:
          'من زر "غرف التركيز" أعلى شاشة السلسلة أو الرئيسية يمكنك الانضمام لغرفة مذاكرة أو عمل حية مع أصدقائك بكود مشاركة وتحفيز بعضكم أثناء الجلسة.',
      icon: Icons.groups_rounded,
      mascotAsset: 'mascot_focus_zen.json',
      accent: Color(0xFF0EA5E9),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'متجر الـ XP وساعو 🛍️',
      body:
          'من زر "متجر الـ XP" استبدل نقاطك بتجميد السلسلة ❄️ وألوان ثيم للتطبيق وإكسسوارات لشخصية ساعو — بدون أن ينقص مستواك أو دوريك!',
      icon: Icons.storefront_rounded,
      mascotAsset: 'mascot_chest_open.json',
      accent: Color(0xFFEC4899),
    ),
    _TourStep(
      tabIndex: 3,
      title: 'الإحصائيات وسجل البومودورو 📊',
      body:
          'تعرّف على أكثر ساعات يومك إنتاجية، خريطة الطاقة، تحليل وقت كل هدف وخطواته الفرعية، وسجل جلسات البومودورو الكامل.',
      icon: Icons.bar_chart_rounded,
      mascotAsset: 'mascot_halo.json',
      accent: Color(0xFF7C3AED),
    ),
    _TourStep(
      tabIndex: 4,
      title: 'الأهداف والخطوات الفرعية 🎯',
      body:
          'أنشئ أهدافك بموعد نهائي اختياري وأضف خطوات فرعية (Subtasks) — وسيحسب التطبيق تلقائياً الوقت المستغرق في كل خطوة وكل هدف!',
      icon: Icons.flag_rounded,
      mascotAsset: 'mascot_pomo_done.json',
      accent: Color(0xFF16A34A),
    ),
  ];

  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onSwitchTab(_steps[0].tabIndex);
    });
  }

  void _goTo(int next) {
    HapticService.select();
    SoundService.select();
    setState(() => _index = next);
    widget.onSwitchTab(_steps[next].tabIndex);
  }

  void _finish() {
    HapticService.success();
    SoundService.celebrate();
    widget.onSwitchTab(0);
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_index];
    final cs = Theme.of(context).colorScheme;
    final isLast = _index == _steps.length - 1;

    return Positioned.fill(
      child: Material(
        color: Colors.black.withOpacity(0.58),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 86),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: Container(
                    key: ValueKey(_index),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: step.accent.withOpacity(0.75),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            SaatyLottie(
                              assetName: step.mascotAsset,
                              size: 64,
                              fallbackIcon: step.icon,
                              fallbackColor: step.accent,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'جولة ساعتي (${_index + 1} من ${_steps.length})',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: step.accent,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    step.title,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: _finish,
                              child: const Text('تخطّي'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          step.body,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.5,
                            color: cs.onSurface.withOpacity(0.88),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            _steps.length,
                            (i) => AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: i == _index ? 22 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: i == _index
                                    ? step.accent
                                    : cs.outlineVariant,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            if (_index > 0)
                              OutlinedButton(
                                onPressed: () => _goTo(_index - 1),
                                child: const Text('السابق'),
                              ),
                            const Spacer(),
                            TactileButton(
                              label: isLast ? 'ابدأ الاستخدام 🚀' : 'التالي',
                              color: step.accent,
                              onPressed: isLast
                                  ? _finish
                                  : () => _goTo(_index + 1),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
