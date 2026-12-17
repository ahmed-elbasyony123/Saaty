import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;
import 'package:flutter/services.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';

class HomeScreen extends StatefulWidget {
  final AppSettings settings;
  final List<JournalEntry> entries;
  final List<Goal> goals;
  final List<CalendarEventItem> todayCalendarEvents;
  final String currentTask;
  final String? currentGoalId;
  final int focusMinutesToday;
  final int pomodorosToday;
  final bool cinemaMode;
  final ValueChanged<String> onTaskChanged;
  final ValueChanged<String?> onGoalChanged;
  final void Function(int addMinutes, bool completedPomodoro) onStatsUpdated;
  final void Function({int? hour, String? prefillText, String? prefillGoalId})
      onOpenCheckin;
  final VoidCallback onTestReminder;
  final VoidCallback? onOpenFocusRooms;
  final VoidCallback? onOpenHealthCoach;
  final VoidCallback? onOpenWatchMode;
  final VoidCallback? onOpenSummary;
  final VoidCallback? onOpenShop;
  final VoidCallback? onOpenZen;
  final ValueChanged<bool>? onCinemaModeChanged;

  const HomeScreen({
    super.key,
    required this.settings,
    required this.entries,
    required this.goals,
    required this.todayCalendarEvents,
    required this.currentTask,
    required this.currentGoalId,
    required this.focusMinutesToday,
    required this.pomodorosToday,
    this.cinemaMode = false,
    required this.onTaskChanged,
    required this.onGoalChanged,
    required this.onStatsUpdated,
    required this.onOpenCheckin,
    required this.onTestReminder,
    this.onOpenFocusRooms,
    this.onOpenHealthCoach,
    this.onOpenWatchMode,
    this.onOpenSummary,
    this.onOpenShop,
    this.onOpenZen,
    this.onCinemaModeChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isPomodoro = true;
  int _phaseIndex = 0;
  int _remainingSec = 25 * 60;
  int _elapsedSec = 0;
  bool _running = false;
  Timer? _ticker;
  Timer? _clockTicker;
  String _nextHourCountdown = '--:--';
  late TextEditingController _taskCtrl;
  bool _mascotBouncing = false;
  int _quipIndex = -1;
  static const _mascotQuips = [
    'يا بطل! ساعة كمان وتكسر رقمك 🔥',
    'أنا صاحي معاك.. ركّز وورّيني الإنجاز! 👀',
    'اشرب مية وخد نفس عميق 💧',
    'سلسلتك مولّعة النهاردة! ⚡',
    'اضغط عليّ تاني لما تخلص المهمة 🎉',
  ];

  void _pokeMascot() {
    HapticFeedback.lightImpact();
    setState(() {
      _mascotBouncing = true;
      _quipIndex = (_quipIndex + 1) % _mascotQuips.length;
    });
    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _mascotBouncing = false);
    });
  }

  @override
  void initState() {
    super.initState();
    _remainingSec = widget.settings.focusMinutes * 60;
    _taskCtrl = TextEditingController(text: widget.currentTask);
    _updateCountdown();
    _clockTicker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateCountdown(),
    );
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentTask != widget.currentTask &&
        _taskCtrl.text != widget.currentTask) {
      _taskCtrl.text = widget.currentTask;
    }
    if (!_running &&
        _isPomodoro &&
        oldWidget.settings.focusMinutes != widget.settings.focusMinutes &&
        _phaseIndex == 0) {
      _remainingSec = widget.settings.focusMinutes * 60;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _clockTicker?.cancel();
    _taskCtrl.dispose();
    super.dispose();
  }

  void _updateCountdown() {
    final now = DateTime.now();
    final nextHour = DateTime(now.year, now.month, now.day, now.hour + 1);
    final diff = nextHour.difference(now);
    final m = diff.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = diff.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (mounted) {
      setState(() => _nextHourCountdown = '$m:$s');
    }
  }

  int _phaseTotalSec() {
    if (_phaseIndex == 1) return widget.settings.shortBreakMinutes * 60;
    if (_phaseIndex == 2) return widget.settings.longBreakMinutes * 60;
    return widget.settings.focusMinutes * 60;
  }

  void _toggleStartPause() {
    if (_running) {
      _ticker?.cancel();
      setState(() => _running = false);
      widget.onCinemaModeChanged?.call(false);
      return;
    }
    setState(() => _running = true);
    widget.onCinemaModeChanged?.call(true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_isPomodoro) {
        if (_remainingSec > 0) {
          setState(() => _remainingSec--);
          if (_phaseIndex == 0 && _remainingSec % 60 == 0) {
            widget.onStatsUpdated(1, false);
          }
        } else {
          _ticker?.cancel();
          setState(() => _running = false);
          widget.onCinemaModeChanged?.call(false);
          if (_phaseIndex == 0) {
            widget.onStatsUpdated(0, true);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('أحسنت! انتهت جلسة البومودورو 🎉')),
            );
          }
        }
      } else {
        setState(() => _elapsedSec++);
        if (_elapsedSec % 60 == 0) {
          widget.onStatsUpdated(1, false);
        }
      }
    });
  }

  void _resetTimer() {
    _ticker?.cancel();
    widget.onCinemaModeChanged?.call(false);
    setState(() {
      _running = false;
      if (_isPomodoro) {
        _remainingSec = _phaseTotalSec();
      } else {
        _elapsedSec = 0;
      }
    });
  }

  /// Full-screen, calm focus view shown while a focus session runs.
  Widget _buildCinemaView(BuildContext context) {
    const teal = Color(0xFF14B8A6);
    final total = _isPomodoro ? _phaseTotalSec() : 3600;
    final current = _isPomodoro ? _remainingSec : _elapsedSec;
    final progress = total > 0 ? (current / total).clamp(0.0, 1.0) : 0.0;
    final label = _isPomodoro
        ? (_phaseIndex == 0 ? 'جلسة تركيز' : 'استراحة')
        : 'تايمر مهمة';
    final task = _taskCtrl.text.trim();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B1120), Color(0xFF13223D), Color(0xFF0B1120)],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: teal.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: teal.withOpacity(0.4)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.movie_filter_rounded,
                                color: teal, size: 16),
                            SizedBox(width: 6),
                            Text(
                              'وضع السينما',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _toggleStartPause,
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white70, size: 18),
                        label: const Text(
                          'إنهاء الجلسة',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  SaatyLottie(
                    assetName:
                        _running ? 'mascot_focus_zen.json' : 'mascot_welcome.json',
                    size: 120,
                    animate: true,
                    accessoryEmoji: widget.settings.mascotAccessory,
                    fallbackIcon: Icons.timer_rounded,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    task.isEmpty ? 'ركّز على مهمتك الحالية' : task,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.6),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 10,
                          backgroundColor: Colors.white.withOpacity(0.08),
                          valueColor:
                              const AlwaysStoppedAnimation<Color>(teal),
                        ),
                        Center(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              _formatSec(current),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 56,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.outlined(
                        onPressed: _resetTimer,
                        icon: const Icon(Icons.refresh, color: Colors.white70),
                        tooltip: 'إعادة ضبط',
                        style: IconButton.styleFrom(
                          side: BorderSide(
                            color: Colors.white.withOpacity(0.25),
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      FilledButton.icon(
                        onPressed: _toggleStartPause,
                        icon: Icon(_running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded),
                        label: Text(_running ? 'إيقاف مؤقت' : 'متابعة'),
                        style: FilledButton.styleFrom(
                          backgroundColor: teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 14,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      IconButton.outlined(
                        onPressed: _saveSessionToJournal,
                        icon: const Icon(Icons.bookmark_add_outlined,
                            color: Colors.white70),
                        tooltip: 'حفظ في الجورنال',
                        style: IconButton.styleFrom(
                          side: BorderSide(
                            color: Colors.white.withOpacity(0.25),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatSec(int totalSec) {
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _saveSessionToJournal() {
    final workedMin = _isPomodoro
        ? ((_phaseTotalSec() - _remainingSec) ~/ 60)
            .clamp(1, widget.settings.focusMinutes)
        : (_elapsedSec ~/ 60).clamp(1, 600);
    final task = _taskCtrl.text.trim();
    final text = task.isNotEmpty
        ? '$task ($workedMin دقيقة)'
        : 'جلسة تركيز لمدة $workedMin دقيقة';
    widget.onOpenCheckin(
      hour: slotStartForHour(
        DateTime.now().hour,
        widget.settings.startHour,
        widget.settings.checkinIntervalHours,
      ),
      prefillText: text,
      prefillGoalId: widget.currentGoalId,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cinemaMode) return _buildCinemaView(context);
    final cs = Theme.of(context).colorScheme;
    final today = formatDateKey(DateTime.now());
    final todayLogs = widget.entries.where((e) => e.date == today).toList()
      ..sort((a, b) => b.hour.compareTo(a.hour));

    final progress = _isPomodoro
        ? (_phaseTotalSec() > 0 ? _remainingSec / _phaseTotalSec() : 1.0)
        : ((_elapsedSec % 3600) / 3600);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // v10.0 Cinema Mode Active Pill (when Pomodoro is running)
        if (_running)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF14B8A6).withOpacity(0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.movie_filter_rounded, color: Color(0xFF14B8A6), size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'وضع السينما مُفعّل — ركّز على مهمتك الحالية فقط',
                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed: _toggleStartPause,
                  child: const Text('إيقاف', style: TextStyle(color: Color(0xFF14B8A6))),
                ),
              ],
            ),
          ),
        // v9.0 Smart Hourly Nudge Card with Mascot 'ساعو'
        Builder(
          builder: (context) {
            final now = DateTime.now();
            final interval = normalizeCheckinInterval(
              widget.settings.checkinIntervalHours,
            );
            final currentSlot = slotStartForHour(
              now.hour,
              widget.settings.startHour,
              interval,
            );
            final prevHour = currentSlot - interval;
            if (prevHour < widget.settings.startHour) {
              return const SizedBox.shrink();
            }
            final todayKey = formatDateKey(now);
            final hasPrev = widget.entries.any(
              (e) =>
                  e.date == todayKey &&
                  e.hour >= prevHour &&
                  e.hour < prevHour + interval,
            );
            if (hasPrev) return const SizedBox.shrink();
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.55),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withOpacity(0.25),
                ),
              ),
              child: Row(
                children: [
                  const SaatyLottie(
                    assetName: 'mascot_hourly_nudge.json',
                    size: 64,
                    fallbackIcon: Icons.access_time_filled_rounded,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'فترة ${formatSlotRangeArabic(prevHour, interval)} لسه متسجلتش!',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'سجّلها في 5 ثواني عشان تحافظ على سلسلتك.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TactileButton(
                    label: 'سجّل',
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    borderRadius: 12,
                    onPressed: () => widget.onOpenCheckin(hour: prevHour),
                  ),
                ],
              ),
            );
          },
        ),
        // v9.0 Quick Access Chips (moved out of crowded AppBar)
        if (widget.onOpenFocusRooms != null ||
            widget.onOpenHealthCoach != null ||
            widget.onOpenWatchMode != null)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                if (widget.onOpenSummary != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.dashboard_customize_rounded, size: 18),
                      label: const Text('ملخص اليوم'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        widget.onOpenSummary!();
                      },
                    ),
                  ),
                if (widget.onOpenShop != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.storefront_rounded, size: 18),
                      label: const Text('متجر XP'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        widget.onOpenShop!();
                      },
                    ),
                  ),
                if (widget.onOpenFocusRooms != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.groups_rounded, size: 18),
                      label: const Text('غرف التركيز'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        widget.onOpenFocusRooms!();
                      },
                    ),
                  ),
                if (widget.onOpenHealthCoach != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.psychology_alt_rounded, size: 18),
                      label: const Text('المدرب الصحي'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        widget.onOpenHealthCoach!();
                      },
                    ),
                  ),

              ],
            ),
          ),
        // v9.5 Interactive Tap-to-Play Mascot 'ساعو'
        Center(
          child: GestureDetector(
            onTap: _pokeMascot,
            child: Column(
              children: [
                if (_quipIndex >= 0)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _mascotQuips[_quipIndex],
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                AnimatedScale(
                  scale: _mascotBouncing ? 1.18 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.elasticOut,
                  child: SaatyLottie(
                    assetName: _running ? 'mascot_focus_zen.json' : 'mascot_welcome.json',
                    size: 104,
                    animate: true,
                    accessoryEmoji: widget.settings.mascotAccessory,
                    fallbackIcon: Icons.timer_rounded,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        // Hourly Check-in Banner
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.amber.shade100,
                      foregroundColor: Colors.amber.shade900,
                      child: Icon(
                        widget.settings.reminderMode == ReminderMode.alarm
                            ? Icons.alarm
                            : Icons.notifications_active_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.settings.reminderMode == ReminderMode.alarm
                                ? 'التنبيه الساعي (منبّه + رد سريع)'
                                : 'التنبيه الساعي (إشعار + رد سريع)',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            widget.settings.checkinIntervalHours <= 1
                                ? 'متبقي $_nextHourCountdown لتسجيل إنجاز الساعة'
                                : 'متبقي $_nextHourCountdown لتسجيل إنجاز الفترة',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => widget.onOpenCheckin(
                          hour: slotStartForHour(
                            DateTime.now().hour,
                            widget.settings.startHour,
                            widget.settings.checkinIntervalHours,
                          ),
                        ),
                        icon: const Icon(Icons.mic_none, size: 18),
                        label: const Text('سجّل الساعة 🎙️'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: widget.onTestReminder,
                      icon: const Icon(Icons.notifications_outlined, size: 18),
                      label: const Text('جرّب'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Focus Timer Card
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('بومودورو')),
                    ButtonSegment(value: false, label: Text('تايمر مهمة')),
                  ],
                  selected: {_isPomodoro},
                  onSelectionChanged: (sel) {
                    _ticker?.cancel();
                    widget.onCinemaModeChanged?.call(false);
                    setState(() {
                      _running = false;
                      _isPomodoro = sel.first;
                    });
                  },
                ),
                if (_isPomodoro) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('تركيز'),
                        selected: _phaseIndex == 0,
                        onSelected: (_) {
                          _ticker?.cancel();
                          widget.onCinemaModeChanged?.call(false);
                          setState(() {
                            _running = false;
                            _phaseIndex = 0;
                            _remainingSec = _phaseTotalSec();
                          });
                        },
                      ),
                      ChoiceChip(
                        label: const Text('راحة قصيرة'),
                        selected: _phaseIndex == 1,
                        onSelected: (_) {
                          _ticker?.cancel();
                          widget.onCinemaModeChanged?.call(false);
                          setState(() {
                            _running = false;
                            _phaseIndex = 1;
                            _remainingSec = _phaseTotalSec();
                          });
                        },
                      ),
                      ChoiceChip(
                        label: const Text('راحة طويلة'),
                        selected: _phaseIndex == 2,
                        onSelected: (_) {
                          _ticker?.cancel();
                          widget.onCinemaModeChanged?.call(false);
                          setState(() {
                            _running = false;
                            _phaseIndex = 2;
                            _remainingSec = _phaseTotalSec();
                          });
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: _taskCtrl,
                  onChanged: widget.onTaskChanged,
                  decoration: const InputDecoration(
                    labelText: 'المهمة التي تعمل عليها الآن',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                    isExpanded: true,
                  value: widget.goals.any((g) => g.id == widget.currentGoalId)
                      ? widget.currentGoalId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'الهدف المرتبط',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون هدف محدد'),
                    ),
                    ...widget.goals.map(
                      (g) => DropdownMenuItem<String?>(
                        value: g.id,
                        child: Text(g.title, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: widget.onGoalChanged,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: 185,
                  height: 185,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        strokeWidth: 9,
                        backgroundColor: cs.surfaceContainerHighest,
                      ),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _isPomodoro
                                  ? (_phaseIndex == 0 ? 'جلسة تركيز' : 'استراحة')
                                  : 'تايمر مهمة',
                              style: TextStyle(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                _formatSec(
                                  _isPomodoro ? _remainingSec : _elapsedSec,
                                ),
                                style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.outlined(
                      onPressed: _resetTimer,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'إعادة ضبط',
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _toggleStartPause,
                      icon: Icon(_running ? Icons.pause : Icons.play_arrow),
                      label: Text(_running ? 'إيقاف مؤقت' : 'ابدأ'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 26,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filledTonal(
                      onPressed: _saveSessionToJournal,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      tooltip: 'حفظ في الجورنال',
                    ),
                  ],
                ),
                const Divider(height: 26),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _StatPill(
                      label: 'تركيز اليوم',
                      value: '${widget.focusMinutesToday} د',
                    ),
                    _StatPill(
                      label: 'بومودورو',
                      value: '${widget.pomodorosToday}',
                    ),
                    _StatPill(
                      label: 'ساعات مسجّلة',
                      value: '${todayLogs.length}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (widget.todayCalendarEvents.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'اجتماعات جوجل كالندر اليوم',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 6),
          ...widget.todayCalendarEvents.map(
            (ev) => Card(
              elevation: 0,
              color: cs.secondaryContainer.withOpacity(0.45),
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.event, size: 18),
                title: Text(ev.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${formatHourArabic(ev.startHour)} - ${formatHourArabic(ev.endHour)}',
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'أحدث ساعات اليوم',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        if (todayLogs.isEmpty)
          const Card(
            elevation: 0,
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: Text('لم تسجّل أي ساعة اليوم بعد.')),
            ),
          )
        else
          ...todayLogs.take(4).map(
                (entry) => Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: cs.outlineVariant),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(entry.mood, style: const TextStyle(fontSize: 18)),
                    ),
                    title: Text(
                      '${formatHourArabic(entry.hour)} • ${entry.category}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(entry.text),
                  ),
                ),
              ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  const _StatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
