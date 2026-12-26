import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import 'saaty_lottie.dart';
import 'tactile_button.dart';

class _TourStep {
  final int tabIndex;
  final String title;
  final String body;
  final List<String> highlights;
  final String mascotAsset;
  final Color accent;

  const _TourStep({
    required this.tabIndex,
    required this.title,
    required this.body,
    required this.highlights,
    required this.mascotAsset,
    required this.accent,
  });
}

/// Interactive 9-step tour overlay that switches the live app tabs so the user
/// sees every core screen while "ساعو" explains features and the XP economy.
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
      title: 'الرئيسية، البومودورو وساعة الـ Flip Clock ⏱️',
      body:
          'ابدأ جلسات التركيز بالحلقة الكلاسيكية أو بساعة الـ Flip Clock الميكانيكية ثلاثية الأبعاد بملء الشاشة، واربط كل جلسة بهدف وخطوة فرعية.',
      highlights: [
        '7 ألوان لساعة Flip Clock + وضع AMOLED آمن للشاشة',
        'الوضع الصارم 🔒 وميزة الوقت الإضافي (Overtime) والعدّادات التنازلية',
        'مزامنة واستكمال الجلسة بين ويندوز وأندرويد (Hand-off)',
      ],
      mascotAsset: 'mascot_welcome.json',
      accent: Color(0xFF14B8A6),
    ),
    _TourStep(
      tabIndex: 1,
      title: 'الجورنال الساعي والخط الزمني 📖',
      body:
          'سجّل كل ساعة (أو كل 2–4 ساعات) في ثواني بالكتابة أو بالإملاء الصوتي بالعامية المصرية، وراجع يومك وأيامك السابقة كخط زمني واضح.',
      highlights: [
        'تصنيفات ومزاج اختياري لكل فترة مع بحث فوري في كل يومياتك',
        'مزامنة اختيارية مع تقويم Google لظهور فترات انشغالك',
      ],
      mascotAsset: 'mascot_hourly_nudge.json',
      accent: Color(0xFF0284C7),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'إزاي تكسب XP وتعلى مستواك؟ ⚡',
      body:
          'كل خطوة تركيز أو تنظيم حقيقية بتتحسب لك نقاط خبرة (XP) ترفع مستواك وتصعدك في الدوري الأسبوعي:',
      highlights: [
        'جلسات البومودورو الحقيقية: 2 XP/دقيقة + بونص (+5 لـ 25د، +20 لـ 45د، +40 لـ 60د+) × مضاعف السلسلة (حتى 1.5×) + 25% للوضع الصارم 🔒',
        'ساعة في الجورنال: +15 XP • إتمام خطوة فرعية في هدف: +50 XP • عادة يومية: +5 XP',
        'المهام اليومية + صناديق الإنجازات + غرف التركيز الجماعية (+30 XP)',
        'الجلسات اليدوية تسجّل وقتك في الأهداف والإحصائيات بدون XP عشان المنافسة تفضل عادلة',
      ],
      mascotAsset: 'mascot_chest_open.json',
      accent: Color(0xFFF59E0B),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'السلسلة، العادات والإنجازات 🔥',
      body:
          'حافظ على سلسلتك اليومية بجلسة بومودورو حقيقية يومياً، وتابع عاداتك الأسبوعية وإنجازاتك المتدرجة حتى 300 ساعة تركيز.',
      highlights: [
        'إصلاح مجاني للسلسلة مرة شهرياً + تجميد السلسلة ❄️ لحماية أيامك',
        '3 مهام يومية متجددة مناسبة لجدولك لتجميع XP إضافي كل يوم',
      ],
      mascotAsset: 'mascot_fire_streak.json',
      accent: Color(0xFFFF9600),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'الدوري الأسبوعي وغرف التركيز 🏆',
      body:
          'نافس كل أسبوع عبر 12 دوري متدرج من الدوري البرونزي حتى دوري ساعو الأعظم، أو ذاكر واشتغل مع أصحابك لايف.',
      highlights: [
        'أعلى 3 متسابقين أسبوعياً يصعدون للدوري التالي تلقائياً',
        'غرف تركيز جماعية بكود مشاركة، تشجيع لحظي، و+30 XP لكل جلسة',
      ],
      mascotAsset: 'mascot_crown.json',
      accent: Color(0xFF0EA5E9),
    ),
    _TourStep(
      tabIndex: 2,
      title: 'متجر الـ XP وساعو 🛍️',
      body:
          'استبدل نقاطك بتخصيص تجربة ساعتي بالكامل — الصرف من رصيد المتجر فقط ومبيقللش أبداً من مستواك أو ترتيبك في الدوري.',
      highlights: [
        '10 ثيمات ألوان (متوافقة مع الوضع الفاتح والداكن)',
        'إكسسوارات لشخصية ساعو + تجميد السلسلة ❄️',
      ],
      mascotAsset: 'mascot_happy.json',
      accent: Color(0xFFEC4899),
    ),
    _TourStep(
      tabIndex: 4,
      title: 'الأهداف، المشاريع ومصفوفة أيزنهاور 🎯',
      body:
          'نظّم أهدافك تحت مشاريع ووسوم متعددة (Tags) مع خطوات فرعية (Subtasks) يحسب ساعتي وقتها تلقائياً.',
      highlights: [
        'إضافة سريعة بالعربي تفهم التاريخ والوقت والتكرار والأولوية (مثلاً: «مراجعة بكرة 5 العصر P1» + زر «+ أخرى»)',
        'مصفوفة أيزنهاور (عاجل / مهم) تجيبك «أعمل إيه النهاردة؟» — مغلقة افتراضياً وتقدر تفعّلها من الإعدادات ← التبويبات السفلية',
        'مشاريع/قوائم لتجميع أهدافك ووسوم حرة متعددة لتصنيف مرن',
      ],
      mascotAsset: 'mascot_pomo_done.json',
      accent: Color(0xFF16A34A),
    ),
    _TourStep(
      tabIndex: 3,
      title: 'الإحصائيات والمدرب المحلي 📊',
      body:
          'افهم نمط تركيزك الحقيقي بناءً على بياناتك الفعلية فقط — لو البيانات قليلة بنقولك بصراحة بدل أرقام تقديرية.',
      highlights: [
        'ذروة التركيز، خريطة الطاقة، وتفصيل وقت كل هدف وخطوة فرعية',
        'رادار التشتت والإرهاق + مدرب النوم والصحة المحلي (يعمل أوفلاين)',
      ],
      mascotAsset: 'mascot_halo.json',
      accent: Color(0xFF7C3AED),
    ),
    _TourStep(
      tabIndex: 0,
      title: 'المزامنة، الخصوصية، Notion ووضع سطح المكتب 🔒',
      body:
          'شغلك متأمن ومحفوظ عبر أجهزتك: تحكم كامل في تشفير يومياتك، قفل التطبيق، واستخدام سريع على ويندوز.',
      highlights: [
        'مزامنة سحابية + مزامنة Notion في الاتجاهين للأهداف والمهام (بالإضافة لإرسال اليوميات)',
        'تشفير AES-256 اختياري قبل الرفع للسحابة + قفل برمز PIN وبصمة',
        'وضع Mini Mode على سطح المكتب (Ctrl+M) وتقدر تعيد الجولة من الإعدادات',
      ],
      mascotAsset: 'mascot_visor.json',
      accent: Color(0xFF0F766E),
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
        color: Colors.black.withValues(alpha: 0.62),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 520,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.78,
                ),
                child: Container(
                  key: ValueKey(_index),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: step.accent.withValues(alpha: 0.78),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.32),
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SaatyLottie(
                            assetName: step.mascotAsset,
                            size: 58,
                          ),
                          const SizedBox(width: 10),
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
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: _finish,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text('تخطّي'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                step.body,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.48,
                                  color: cs.onSurface.withValues(alpha: 0.9),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: step.accent.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: step.accent.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    for (var i = 0;
                                        i < step.highlights.length;
                                        i++) ...[
                                      if (i > 0) const SizedBox(height: 6),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: step.accent,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              step.highlights[i],
                                              style: TextStyle(
                                                fontSize: 12.2,
                                                height: 1.4,
                                                color: cs.onSurface
                                                    .withValues(alpha: 0.88),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          _steps.length,
                          (i) => AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin:
                                const EdgeInsets.symmetric(horizontal: 2.5),
                            width: i == _index ? 20 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: i == _index
                                  ? step.accent
                                  : cs.outlineVariant,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: _index > 0
                            ? WrapAlignment.spaceBetween
                            : WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (_index > 0)
                            OutlinedButton(
                              onPressed: () => _goTo(_index - 1),
                              child: const Text('السابق'),
                            ),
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
            ),
          ),
        ),
      ),
    );
  }
}
