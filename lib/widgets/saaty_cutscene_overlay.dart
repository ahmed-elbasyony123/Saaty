import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../platform/app_dependencies.dart';
import '../platform/platform_capabilities.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import 'adaptive_modal.dart';
import 'saaty_lottie.dart';
import 'tactile_button.dart';

/// Result returned when the user dismisses the Pomodoro victory cutscene.
class PomodoroCompleteResult {
  final String action; // 'start_break' | 'journal' | 'done'
  final bool markMilestoneDone;

  const PomodoroCompleteResult({
    required this.action,
    this.markMilestoneDone = false,
  });
}

enum SaatyCutsceneType {
  streakFlame,
  pomodoroVictory,
  streakRepair,
  treasureChest,
}

/// Full-screen Duolingo-style 60fps rigged vector Cutscenes featuring Saaty.
class SaatyCutsceneOverlay extends StatefulWidget {
  final SaatyCutsceneType type;
  final int streakDays;
  final int xpEarned;
  final int durationMinutes;
  final String nextPhaseLabel;
  final bool cycleCompleted;
  final int roundIndex;
  final int totalRounds;
  final String? goalTitle;
  final int? goalTotalMinutes;
  final String? milestoneText;
  final bool milestoneCanComplete;
  final bool hardMode;
  final String accessoryKey;

  const SaatyCutsceneOverlay({
    super.key,
    required this.type,
    this.streakDays = 1,
    this.xpEarned = 25,
    this.durationMinutes = 50,
    this.nextPhaseLabel = 'راحة قصيرة',
    this.cycleCompleted = false,
    this.roundIndex = 1,
    this.totalRounds = 4,
    this.goalTitle,
    this.goalTotalMinutes,
    this.milestoneText,
    this.milestoneCanComplete = false,
    this.hardMode = false,
    this.accessoryKey = '',
  });

  static Future<void> showStreakFlame(
    BuildContext context, {
    required int streakDays,
    int xpEarned = 15,
    String accessoryKey = '',
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'streak_flame',
      barrierColor: Colors.black.withOpacity(0.84),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => SaatyCutsceneOverlay(
        type: SaatyCutsceneType.streakFlame,
        streakDays: streakDays,
        xpEarned: xpEarned,
        accessoryKey: accessoryKey,
      ),
    );
  }

  static Future<PomodoroCompleteResult?> showPomodoroVictory(
    BuildContext context, {
    required int durationMinutes,
    required int xpEarned,
    required String nextPhaseLabel,
    required bool cycleCompleted,
    required int roundIndex,
    required int totalRounds,
    String? goalTitle,
    int? goalTotalMinutes,
    String? milestoneText,
    bool milestoneCanComplete = false,
    bool hardMode = false,
    String accessoryKey = '',
  }) {
    return showGeneralDialog<PomodoroCompleteResult>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'pomodoro_victory',
      barrierColor: Colors.black.withOpacity(0.88),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => SaatyCutsceneOverlay(
        type: SaatyCutsceneType.pomodoroVictory,
        durationMinutes: durationMinutes,
        xpEarned: xpEarned,
        nextPhaseLabel: nextPhaseLabel,
        cycleCompleted: cycleCompleted,
        roundIndex: roundIndex,
        totalRounds: totalRounds,
        goalTitle: goalTitle,
        goalTotalMinutes: goalTotalMinutes,
        milestoneText: milestoneText,
        milestoneCanComplete: milestoneCanComplete,
        hardMode: hardMode,
        accessoryKey: accessoryKey,
      ),
    );
  }

  static Future<void> showStreakRepair(
    BuildContext context, {
    required int restoredStreakDays,
    String accessoryKey = '',
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'streak_repair',
      barrierColor: Colors.black.withOpacity(0.86),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => SaatyCutsceneOverlay(
        type: SaatyCutsceneType.streakRepair,
        streakDays: restoredStreakDays,
        xpEarned: 0,
        accessoryKey: accessoryKey,
      ),
    );
  }

  static Future<void> showTreasureChest(
    BuildContext context, {
    required int xpEarned,
    String accessoryKey = '',
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'treasure_chest',
      barrierColor: Colors.black.withOpacity(0.86),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => SaatyCutsceneOverlay(
        type: SaatyCutsceneType.treasureChest,
        xpEarned: xpEarned,
        accessoryKey: accessoryKey,
      ),
    );
  }

  /// Opens a clean interactive bottom sheet letting the user preview all 4
  /// cutscenes & audio soundscapes anytime.
  static Future<void> showShowcaseSheet(
    BuildContext context, {
    int currentStreak = 14,
    String accessoryKey = '',
    PlatformCapabilities? capabilities,
  }) {
    final caps =
        capabilities ??
        AppDependencies.currentOrNull?.capabilities ??
        PlatformCapabilities.current();
    return showAdaptiveModal<void>(
      context: context,
      capabilities: caps,
      desktopMaxWidth: SaatyDialogWidth.showcase,
      builder: (sheetCtx) {
        final cs = Theme.of(sheetCtx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            // A desktop dialog caps its height at 85% of the window, so the
            // scenes scroll inside it instead of overflowing (#32). On mobile
            // the sheet simply sizes to the same column.
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                const Text(
                  '🎬 معاينة مشاهد ساعو التفاعلية',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  'جرّب كل مشهد بقصته وحركته ومؤثراته الصوتية الخاصة:',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 14),
                _ShowcaseTile(
                  emoji: '🔥',
                  title: '1. إشعال السلسلة اليومية',
                  subtitle: 'شعلة متصاعدة + رنين الجرسين + فانفار دافئ',
                  color: const Color(0xFFFF9600),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    showStreakFlame(
                      context,
                      streakDays: currentStreak < 1 ? 14 : currentStreak,
                      xpEarned: 15,
                      accessoryKey: accessoryKey,
                    );
                  },
                ),
                _ShowcaseTile(
                  emoji: '🍅',
                  title: '2. إنهاء جلسة بومودورو',
                  subtitle: 'تكتكة النهاية + رفع الفيزور + كورد Maj9 وتقدّم الهدف',
                  color: const Color(0xFF14B8A6),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    showPomodoroVictory(
                      context,
                      durationMinutes: 50,
                      xpEarned: 145,
                      nextPhaseLabel: 'راحة قصيرة',
                      cycleCompleted: false,
                      roundIndex: 2,
                      totalRounds: 4,
                      goalTitle: 'تطوير تطبيق ساعتي',
                      goalTotalMinutes: 185,
                      hardMode: true,
                      accessoryKey: accessoryKey,
                    );
                  },
                ),
                _ShowcaseTile(
                  emoji: '🛠️',
                  title: '3. إصلاح السلسلة (إرجاع الزمن)',
                  subtitle: 'نبضات قلب + عقارب بترجع لورا + موجة زمن ذهبية وهارب',
                  color: const Color(0xFFF59E0B),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    showStreakRepair(
                      context,
                      restoredStreakDays: currentStreak < 1 ? 14 : currentStreak,
                      accessoryKey: accessoryKey,
                    );
                  },
                ),
                _ShowcaseTile(
                  emoji: '🎁',
                  title: '4. فتح صندوق الكنز والتاج',
                  subtitle: 'اهتزاز الصندوق + انفجار عملات ذهبية + نزول التاج الملكي',
                  color: const Color(0xFF8B5CF6),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    showTreasureChest(
                      context,
                      xpEarned: 100,
                      accessoryKey: accessoryKey,
                    );
                  },
                ),
                const SizedBox(height: 6),
                _ShowcaseTile(
                  emoji: '🎭',
                  title: 'معرض حركات ساعو (14 حركة متحركة)',
                  subtitle: 'شاهد وجرّب كل تعبيرات وحركات ساعو التفاعلية',
                  color: const Color(0xFF0EA5E9),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    showMoodGallerySheet(
                      context,
                      accessoryKey: accessoryKey,
                      capabilities: caps,
                    );
                  },
                ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }


  /// Opens the live 60fps gallery of all 14 Saaty moods.
  ///
  /// Two columns in the mobile sheet, three in the 680 px desktop dialog
  /// (#32): the gallery is a grid, and a 680 px column holds three tiles
  /// without the tiles shrinking below the mascot's size.
  static Future<void> showMoodGallerySheet(
    BuildContext context, {
    String accessoryKey = '',
    PlatformCapabilities? capabilities,
  }) {
    final caps =
        capabilities ??
        AppDependencies.currentOrNull?.capabilities ??
        PlatformCapabilities.current();
    if (caps.isMobile) {
      return showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetCtx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          minChildSize: 0.5,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: _MoodGalleryBody(
              accessoryKey: accessoryKey,
              columns: 2,
              scrollController: scrollCtrl,
            ),
          ),
        ),
      );
    }
    return showAdaptiveModal<void>(
      context: context,
      capabilities: caps,
      desktopMaxWidth: SaatyDialogWidth.moodGallery,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: _MoodGalleryBody(
          accessoryKey: accessoryKey,
          columns: 3,
        ),
      ),
    );
  }

  @override
  State<SaatyCutsceneOverlay> createState() => _SaatyCutsceneOverlayState();
}

class _SaatyCutsceneOverlayState extends State<SaatyCutsceneOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _markMilestoneDone = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..forward();

    // Trigger scene-specific multi-layered audio & haptics
    switch (widget.type) {
      case SaatyCutsceneType.streakFlame:
        HapticService.success();
        SoundService.cutsceneStreakFlame();
        break;
      case SaatyCutsceneType.pomodoroVictory:
        HapticService.success();
        if (widget.cycleCompleted) {
          SoundService.cycleComplete();
        } else {
          SoundService.cutscenePomodoroVictory();
        }
        break;
      case SaatyCutsceneType.streakRepair:
        HapticService.medium();
        SoundService.cutsceneTimeRewind();
        Future.delayed(const Duration(milliseconds: 1150), () {
          if (mounted) HapticService.success();
        });
        break;
      case SaatyCutsceneType.treasureChest:
        HapticService.medium();
        SoundService.cutsceneTreasureChest();
        Future.delayed(const Duration(milliseconds: 850), () {
          if (mounted) HapticService.success();
        });
        break;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  SaatyRigPose _poseFor(double t) {
    switch (widget.type) {
      case SaatyCutsceneType.streakFlame:
        final ignited = t >= 0.25;
        return SaatyRigPose(
          mood: ignited ? SaatyMood.celebrating : SaatyMood.focused,
          bellShake: ignited ? (1.0 - ((t - 0.25) / 0.75).clamp(0.0, 0.7)) : 0.15,
          handSpeed: ignited ? 3.5 : 1.0,
          jumpY: ignited ? -math.sin((t - 0.25) * math.pi * 4).abs() * 0.08 : 0,
          squash: ignited ? math.sin(t * math.pi * 8) * 0.04 : 0,
        );
      case SaatyCutsceneType.pomodoroVictory:
        final visor = t < 0.28
            ? 1.0
            : (1.0 - ((t - 0.28) / 0.22)).clamp(0.0, 1.0);
        final cheering = t >= 0.32;
        return SaatyRigPose(
          mood: cheering ? SaatyMood.celebrating : SaatyMood.focused,
          visorDrop: visor,
          bellShake: cheering ? 0.6 : 0.0,
          handSpeed: cheering ? 2.5 : 6.0,
          crownDrop: widget.cycleCompleted && t > 0.45
              ? ((t - 0.45) / 0.35).clamp(0.0, 1.0)
              : 0.0,
          jumpY: cheering ? -math.sin(t * math.pi * 5).abs() * 0.06 : 0,
        );
      case SaatyCutsceneType.streakRepair:
        final rewinding = t < 0.52;
        return SaatyRigPose(
          mood: rewinding ? SaatyMood.panicked : SaatyMood.celebrating,
          handSpeed: rewinding ? -18.0 : 2.0,
          sweatDrop: rewinding ? 1.0 : 0.0,
          bellShake: rewinding ? 0.95 : 0.55,
          tilt: rewinding ? math.sin(t * 48) * 0.09 : 0,
          jumpY: rewinding ? 0 : -math.sin((t - 0.52) * math.pi * 4).abs() * 0.08,
        );
      case SaatyCutsceneType.treasureChest:
        final opened = t >= 0.42;
        final crown = t >= 0.62 ? ((t - 0.62) / 0.28).clamp(0.0, 1.0) : 0.0;
        return SaatyRigPose(
          mood: opened ? SaatyMood.celebrating : SaatyMood.confident,
          crownDrop: crown,
          bellShake: opened ? 0.8 : 0.0,
          jumpY: opened
              ? -math.sin(((t - 0.42) / 0.58).clamp(0.0, 1.0) * math.pi * 3).abs() *
                  0.09
              : 0.0,
        );
    }
  }

  void _closePomodoro(String action) {
    HapticService.tap();
    Navigator.of(context).pop(
      PomodoroCompleteResult(
        action: action,
        markMilestoneDone: _markMilestoneDone,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = switch (widget.type) {
      SaatyCutsceneType.streakFlame => const Color(0xFFFF9600),
      SaatyCutsceneType.pomodoroVictory => const Color(0xFF14B8A6),
      SaatyCutsceneType.streakRepair => const Color(0xFFF59E0B),
      SaatyCutsceneType.treasureChest => const Color(0xFFFFC800),
    };

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (_, __) {
                  final t = _ctrl.value;
                  final pose = _poseFor(t);
                  final showSaaty = widget.type != SaatyCutsceneType.treasureChest ||
                      t >= 0.38;

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Animated Vector Stage (Effects + Rigged Saaty)
                      SizedBox(
                        height: 235,
                        width: double.infinity,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CutsceneStagePainter(
                                  type: widget.type,
                                  t: t,
                                  accent: accent,
                                ),
                              ),
                            ),
                            if (showSaaty)
                              Transform.scale(
                                scale: widget.type == SaatyCutsceneType.treasureChest
                                    ? Curves.easeOutBack.transform(
                                        ((t - 0.38) / 0.22).clamp(0.0, 1.0),
                                      )
                                    : 1.0,
                                child: SaatyLottie(
                                  assetName: 'mascot_welcome.json',
                                  size: 158,
                                  accessoryKey: widget.accessoryKey,
                                  rigOverride: pose,
                                  interactive: true,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Story Card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: accent.withOpacity(0.55),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withOpacity(0.24),
                              blurRadius: 28,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: _buildStoryBody(t, accent),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStoryBody(double t, Color accent) {
    switch (widget.type) {
      case SaatyCutsceneType.streakFlame:
        final prevDays = (widget.streakDays - 1).clamp(0, 9999);
        final shownDays = t < 0.42 ? prevDays : widget.streakDays;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'سلسلتك مشتعلة! 🔥',
              style: TextStyle(
                color: accent,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$shownDays يوم متتالي',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            _XpPill(xp: widget.xpEarned, color: accent),
            const SizedBox(height: 18),
            TactileButton(
              label: 'ممتاز! واصل الانطلاق 🚀',
              color: accent,
              fullWidth: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );

      case SaatyCutsceneType.streakRepair:
        final restored = t >= 0.55;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              restored ? 'تم إنقاذ السلسلة بنجاح! ✨' : 'جاري إرجاع الزمن... ⏳',
              style: TextStyle(
                color: accent,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              restored
                  ? 'ساعو رجّع العقارب لورا وأشعل سلسلتك (${widget.streakDays} يوم) من جديد!'
                  : 'ساعو بيلف العقارب عكس الزمن عشان ينقذ يومك...',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            TactileButton(
              label: 'رائع، لن نكسرها مجدداً 💪',
              color: accent,
              fullWidth: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );

      case SaatyCutsceneType.treasureChest:
        final opened = t >= 0.45;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              opened ? 'صندوق الكنز اتفتح! 👑' : 'جاري فتح الصندوق...',
              style: TextStyle(
                color: accent,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            if (opened) ...[
              _XpPill(xp: widget.xpEarned, color: accent),
              const SizedBox(height: 8),
              const Text(
                'مكافأة مستحقة على التزامك الرائع!',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            const SizedBox(height: 18),
            TactileButton(
              label: 'استلام المكافأة 🎉',
              color: const Color(0xFFF59E0B),
              fullWidth: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );

      case SaatyCutsceneType.pomodoroVictory:
        final barFill = Curves.easeOutCubic.transform(
          ((t - 0.35) / 0.45).clamp(0.0, 1.0),
        );
        final roundProgress = widget.cycleCompleted
            ? 1.0
            : (widget.roundIndex / widget.totalRounds.clamp(1, 12))
                .clamp(0.0, 1.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.cycleCompleted
                  ? 'أكملت دورة البومودورو بالكامل! 👑'
                  : 'أحسنت يا بطل! 🍅',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: accent,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'أنهيت ${widget.durationMinutes} دقيقة تركيز • جولة ${widget.roundIndex} من ${widget.totalRounds}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                _XpPill(xp: widget.xpEarned, color: const Color(0xFFFFC800)),
                if (widget.hardMode)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withOpacity(0.22),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withOpacity(0.6),
                      ),
                    ),
                    child: const Text(
                      '🔒 بونص الوضع الصارم +25%',
                      style: TextStyle(
                        color: Color(0xFFFCA5A5),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Animated cycle/goal progress bar
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        widget.goalTitle ?? 'تقدّم الدورة الحالية',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${(roundProgress * 100).round()}%',
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (roundProgress * barFill).clamp(0.0, 1.0),
                    minHeight: 9,
                    backgroundColor: Colors.white12,
                    color: accent,
                  ),
                ),
              ],
            ),
            if (widget.milestoneCanComplete && widget.milestoneText != null) ...[
              const SizedBox(height: 10),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: accent,
                value: _markMilestoneDone,
                onChanged: (v) {
                  HapticService.select();
                  setState(() => _markMilestoneDone = v ?? false);
                },
                title: Text(
                  'تحديد الخطوة "${widget.milestoneText}" كمكتملة ✓',
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
            ],
            const SizedBox(height: 14),
            TactileButton(
              label: widget.cycleCompleted
                  ? 'ابدأ دورة جديدة 🔄'
                  : 'ابدأ ${widget.nextPhaseLabel} ☕',
              color: accent,
              fullWidth: true,
              onPressed: () => _closePomodoro('start_break'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                    ),
                    onPressed: () => _closePomodoro('journal'),
                    child: const Text('سجّل في يومياتي'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white70),
                    onPressed: () => _closePomodoro('done'),
                    child: const Text('تم'),
                  ),
                ),
              ],
            ),
          ],
        );
    }
  }
}

class _XpPill extends StatelessWidget {
  final int xp;
  final Color color;
  const _XpPill({required this.xp, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.18),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withOpacity(0.6)),
      ),
      child: Text(
        '+$xp XP ⚡',
        style: TextStyle(
          color: color,
          fontSize: 14,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ShowcaseTile extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ShowcaseTile({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withOpacity(0.35)),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.16),
          child: Text(emoji, style: const TextStyle(fontSize: 20)),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: Icon(Icons.play_circle_fill_rounded, color: color, size: 28),
        onTap: onTap,
      ),
    );
  }
}

/// Custom vector stage painter for each of the 4 distinct cutscenes:
/// - Streak Flame: roaring multi-layered vector flame & rising embers
/// - Pomodoro Victory: glowing teal progress halo & geometric confetti
/// - Streak Repair: golden time-rewind shockwave rings & clock sparks
/// - Treasure Chest: shaking wooden chest, lid blast, golden god-rays & coins
class _CutsceneStagePainter extends CustomPainter {
  final SaatyCutsceneType type;
  final double t;
  final Color accent;

  _CutsceneStagePainter({
    required this.type,
    required this.t,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    switch (type) {
      case SaatyCutsceneType.streakFlame:
        _paintFlameStage(canvas, cx, cy);
        break;
      case SaatyCutsceneType.pomodoroVictory:
        _paintPomodoroStage(canvas, cx, cy);
        break;
      case SaatyCutsceneType.streakRepair:
        _paintRewindStage(canvas, cx, cy);
        break;
      case SaatyCutsceneType.treasureChest:
        _paintChestStage(canvas, cx, cy);
        break;
    }
  }

  void _paintFlameStage(Canvas canvas, double cx, double cy) {
    final grow = Curves.easeOutBack.transform((t / 0.45).clamp(0.0, 1.0));
    final flicker = math.sin(t * 28.0) * 6.0;
    // Soft radial aura
    canvas.drawCircle(
      Offset(cx, cy),
      105 * grow,
      Paint()..color = const Color(0xFFFF9600).withOpacity(0.18),
    );
    // Outer orange geometric flame behind Saaty
    final fH = 175 * grow;
    final fW = 135 * grow;
    final outer = Path()
      ..moveTo(cx, cy - fH * 0.62 + flicker)
      ..quadraticBezierTo(cx + fW * 0.68, cy - fH * 0.05, cx + fW * 0.44, cy + fH * 0.42)
      ..quadraticBezierTo(cx, cy + fH * 0.56, cx - fW * 0.44, cy + fH * 0.42)
      ..quadraticBezierTo(cx - fW * 0.68, cy - fH * 0.05, cx, cy - fH * 0.62 + flicker);
    canvas.drawPath(outer, Paint()..color = const Color(0xFFFF6B00).withOpacity(0.65));
    // Inner yellow flame
    final inner = Path()
      ..moveTo(cx, cy - fH * 0.45 - flicker * 0.6)
      ..quadraticBezierTo(cx + fW * 0.42, cy, cx + fW * 0.28, cy + fH * 0.36)
      ..quadraticBezierTo(cx, cy + fH * 0.45, cx - fW * 0.28, cy + fH * 0.36)
      ..quadraticBezierTo(cx - fW * 0.42, cy, cx, cy - fH * 0.45 - flicker * 0.6);
    canvas.drawPath(inner, Paint()..color = const Color(0xFFFFC800).withOpacity(0.55));
    // Rising embers
    for (int i = 0; i < 10; i++) {
      final p = ((t * 1.4 + i * 0.13) % 1.0);
      final ex = cx + math.sin(i * 2.1 + t * 5) * 85;
      final ey = cy + 75 - p * 180;
      canvas.drawCircle(
        Offset(ex, ey),
        3.5 * (1.0 - p),
        Paint()..color = const Color(0xFFFFDE59).withOpacity((1.0 - p).clamp(0.0, 1.0)),
      );
    }
  }

  void _paintPomodoroStage(Canvas canvas, double cx, double cy) {
    final ringR = 96.0;
    // Glowing completed ring
    canvas.drawCircle(
      Offset(cx, cy),
      ringR,
      Paint()
        ..color = accent.withOpacity(0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10,
    );
    final sweep = Curves.easeOutCubic.transform((t / 0.55).clamp(0.0, 1.0)) * math.pi * 2;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: ringR),
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
    // Geometric celebration confetti burst after t > 0.32
    if (t > 0.32) {
      final p = ((t - 0.32) / 0.68).clamp(0.0, 1.0);
      const colors = [
        Color(0xFF14B8A6),
        Color(0xFFFFC800),
        Color(0xFF22D3EE),
        Color(0xFFFF4B4B),
      ];
      for (int i = 0; i < 16; i++) {
        final angle = (i / 16) * math.pi * 2 + p * 0.5;
        final dist = 60 + p * 95;
        final px = cx + math.cos(angle) * dist;
        final py = cy + math.sin(angle) * dist + p * p * 28;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(px, py), width: 8, height: 5),
            const Radius.circular(2),
          ),
          Paint()..color = colors[i % colors.length].withOpacity((1.0 - p * 0.7).clamp(0.0, 1.0)),
        );
      }
    }
  }

  void _paintRewindStage(Canvas canvas, double cx, double cy) {
    if (t < 0.55) {
      // Tense red/amber pulsing aura while rewinding
      final pulse = (math.sin(t * 24) * 0.5 + 0.5);
      canvas.drawCircle(
        Offset(cx, cy),
        85 + pulse * 18,
        Paint()..color = const Color(0xFFEF4444).withOpacity(0.14 + pulse * 0.10),
      );
      // Reverse swirling arc arrows
      for (int i = 0; i < 3; i++) {
        final start = -t * 14.0 + i * (math.pi * 2 / 3);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx, cy), radius: 92 + i * 8),
          start,
          1.1,
          false,
          Paint()
            ..color = const Color(0xFFFFC800).withOpacity(0.75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round,
        );
      }
    } else {
      // Golden time-rewind shockwave expanding!
      final p = ((t - 0.55) / 0.45).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(cx, cy),
        60 + p * 120,
        Paint()
          ..color = const Color(0xFFFFC800).withOpacity((1.0 - p) * 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8 * (1.0 - p * 0.6),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        95,
        Paint()..color = const Color(0xFFFF9600).withOpacity(0.20),
      );
    }
  }

  void _paintChestStage(Canvas canvas, double cx, double cy) {
    if (t < 0.42) {
      // Shaking treasure chest before blast
      final shake = math.sin(t * 75) * (4 + t * 14);
      final drop = Curves.bounceOut.transform((t / 0.20).clamp(0.0, 1.0));
      final y = cy - 40 + drop * 50;
      canvas.save();
      canvas.translate(cx + shake, y);
      // Chest base
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(0, 14), width: 116, height: 64),
          const Radius.circular(14),
        ),
        Paint()..color = const Color(0xFF92400E),
      );
      // Chest lid
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(0, -18), width: 122, height: 34),
          const Radius.circular(12),
        ),
        Paint()..color = const Color(0xFFB45309),
      );
      // Golden bands & clasp
      canvas.drawRect(
        const Rect.fromLTWH(-42, -34, 14, 78),
        Paint()..color = const Color(0xFFFFC800),
      );
      canvas.drawRect(
        const Rect.fromLTWH(28, -34, 14, 78),
        Paint()..color = const Color(0xFFFFC800),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(0, -2), width: 22, height: 24),
          const Radius.circular(6),
        ),
        Paint()..color = const Color(0xFFFFDE59),
      );
      canvas.restore();
    } else {
      // Golden god-rays & coin fountain!
      final p = ((t - 0.42) / 0.58).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(t * 0.6);
      for (int i = 0; i < 8; i++) {
        canvas.rotate(math.pi / 4);
        final ray = Path()
          ..moveTo(0, 0)
          ..lineTo(-16, -115)
          ..lineTo(16, -115)
          ..close();
        canvas.drawPath(
          ray,
          Paint()..color = const Color(0xFFFFC800).withOpacity(0.16),
        );
      }
      canvas.restore();

      // Golden coin fountain
      for (int i = 0; i < 12; i++) {
        final spread = (i - 5.5) * 16.0;
        final px = cx + spread * p * 1.4;
        final py = cy + 30 - (math.sin(p * math.pi) * (85 + (i % 3) * 28));
        canvas.drawCircle(
          Offset(px, py),
          8.0 * (1.0 - p * 0.35),
          Paint()..color = const Color(0xFFFFC800),
        );
        canvas.drawCircle(
          Offset(px, py),
          4.5 * (1.0 - p * 0.35),
          Paint()..color = const Color(0xFFFFE57F),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CutsceneStagePainter oldDelegate) => true;
}


/// The gallery's header and grid, shared by the mobile sheet and the desktop
/// dialog so the two never drift apart.
class _MoodGalleryBody extends StatelessWidget {
  const _MoodGalleryBody({
    required this.accessoryKey,
    required this.columns,
    this.scrollController,
  });

  final String accessoryKey;
  final int columns;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '🎭 معرض حركات ساعو (14 حركة)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 4),
        Text(
          'اضغط على أي شخصية عشان ساعو يقفز ويرنّ الجرسين!',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            controller: scrollController,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.95,
            ),
            itemCount: SaatyMood.values.length,
            itemBuilder: (_, idx) {
              final mood = SaatyMood.values[idx];
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withOpacity(0.45),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SaatyLottie(
                      assetName: 'mascot_welcome.json',
                      size: 96,
                      moodOverride: mood,
                      accessoryKey: accessoryKey,
                      interactive: true,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      mood.arabicLabel,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
