import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;
import '../models/app_models.dart';
import '../services/haptic_service.dart';
import '../services/pomodoro_service.dart';
import '../widgets/saaty_lottie.dart';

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
  PomodoroPhase _phase = PomodoroPhase.focus;
  int _focusDoneInCycle = 0;
  int _remainingSec = 25 * 60;
  bool _running = false;
  Timer? _ticker;
  late TextEditingController _taskCtrl;

  @override
  void initState() {
    super.initState();
    _remainingSec = widget.settings.focusMinutes * 60;
    _taskCtrl = TextEditingController(text: widget.currentTask);
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentTask != widget.currentTask &&
        _taskCtrl.text != widget.currentTask) {
      _taskCtrl.text = widget.currentTask;
    }
    if (!_running &&
        oldWidget.settings.focusMinutes != widget.settings.focusMinutes &&
        _phase == PomodoroPhase.focus) {
      _remainingSec = widget.settings.focusMinutes * 60;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _taskCtrl.dispose();
    super.dispose();
  }

  int _phaseTotalSec() => PomodoroService.durationSeconds(
        _phase,
        focusMinutes: widget.settings.focusMinutes,
        shortBreakMinutes: widget.settings.shortBreakMinutes,
        longBreakMinutes: widget.settings.longBreakMinutes,
      );

  void _toggleStartPause() {
    HapticService.medium();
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
      if (_remainingSec > 0) {
        setState(() => _remainingSec--);
        if (_phase == PomodoroPhase.focus && _remainingSec % 60 == 0) {
          widget.onStatsUpdated(1, false);
        }
      } else {
        _ticker?.cancel();
        final finished = _phase;
        final next = PomodoroService.advance(
          finished: finished,
          focusDoneInCycle: _focusDoneInCycle,
        );
        setState(() {
          _running = false;
          _phase = next.phase;
          _focusDoneInCycle = next.focusDoneInCycle;
          _remainingSec = _phaseTotalSec();
        });
        widget.onCinemaModeChanged?.call(false);
        if (finished == PomodoroPhase.focus) {
          HapticService.success();
          widget.onStatsUpdated(0, true);
        } else {
          HapticService.medium();
        }
        final nextLabel = PomodoroService.phaseLabelArabic(next.phase);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              finished == PomodoroPhase.focus
                  ? 'أحسنت! انتهت جلسة التركيز — التالي: $nextLabel'
                  : 'انتهت الراحة — جاهز لـ $nextLabel؟',
            ),
          ),
        );
      }
    });
  }

  void _resetTimer() {
    HapticService.tap();
    _ticker?.cancel();
    widget.onCinemaModeChanged?.call(false);
    setState(() {
      _running = false;
      _remainingSec = _phaseTotalSec();
    });
  }

  /// One-tap start: begins a focus Pomodoro session right away.
  void _startPomodoroNow() {
    _ticker?.cancel();
    setState(() {
      _running = false;
      _phase = PomodoroPhase.focus;
      _remainingSec = widget.settings.focusMinutes * 60;
    });
    _toggleStartPause();
  }

  /// Full-screen, calm focus view shown while a focus session runs.
  Widget _buildCinemaView(BuildContext context) {
    const teal = Color(0xFF14B8A6);
    final total = _phaseTotalSec();
    final progress = total > 0 ? (_remainingSec / total).clamp(0.0, 1.0) : 0.0;
    final label = PomodoroService.phaseLabelArabic(_phase);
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
                    assetName: _running
                        ? 'mascot_focus_zen.json'
                        : 'mascot_welcome.json',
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
                              _formatSec(_remainingSec),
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
    HapticService.tap();
    final workedMin =
        ((_phaseTotalSec() - _remainingSec) ~/ 60).clamp(1, widget.settings.focusMinutes);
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

  int _currentStreak(List<JournalEntry> entries) {
    final dates = entries.map((e) => e.date).toSet();
    final now = DateTime.now();
    var cursor = DateTime(now.year, now.month, now.day);
    if (!dates.contains(formatDateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (dates.contains(formatDateKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cinemaMode) return _buildCinemaView(context);
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final todayKey = formatDateKey(now);
    final todayLogs = widget.entries.where((e) => e.date == todayKey).toList()
      ..sort((a, b) => b.hour.compareTo(a.hour));

    final interval =
        normalizeCheckinInterval(widget.settings.checkinIntervalHours);
    final slotStarts = buildDaySlotStarts(
      widget.settings.startHour,
      widget.settings.endHour,
      interval,
    );
    final outsideDayRange = now.hour < widget.settings.startHour ||
        now.hour > widget.settings.endHour;
    final currentSpan = outsideDayRange ? 1 : interval;
    // Outside the configured day hours, show the real current hour instead
    // of clamping to the day start hour.
    final currentSlot = outsideDayRange
        ? now.hour
        : slotStartForHour(now.hour, widget.settings.startHour, interval);
    final loggedSlots = slotStarts
        .where((slot) => todayLogs.any(
              (e) => e.hour >= slot && e.hour < slot + interval,
            ))
        .length;
    final totalSlots = slotStarts.isEmpty ? 1 : slotStarts.length;
    final progress = (loggedSlots / totalSlots).clamp(0.0, 1.0);
    final streak = _currentStreak(widget.entries);
    final loggedToday = todayLogs.isNotEmpty;

    // Saaty mood: happy, worried or sad.
    final String moodText;
    final String mascotAsset;
    final Color moodColor;
    if (loggedToday) {
      moodText = 'عاش! سلسلتك $streak ${streak == 1 ? 'يوم' : 'أيام'} مستمرة 🔥';
      mascotAsset = 'mascot_welcome.json';
      moodColor = const Color(0xFF16A34A);
    } else if (streak > 0) {
      moodText = 'سلسلتك $streak ${streak == 1 ? 'يوم' : 'أيام'} في خطر! سجّل دلوقتي ⏳';
      mascotAsset = 'mascot_hourly_nudge.json';
      moodColor = const Color(0xFFEA580C);
    } else if (widget.entries.isNotEmpty) {
      moodText = 'وحشتني.. ارجع ابدأ سلسلة جديدة اليوم';
      mascotAsset = 'mascot_empty_state.json';
      moodColor = const Color(0xFF2563EB);
    } else {
      moodText = 'ابدأ سلسلتك الأولى اليوم 🔥';
      mascotAsset = 'mascot_welcome.json';
      moodColor = cs.primary;
    }

    final currentEntry = todayLogs
        .where((e) => e.hour >= currentSlot && e.hour < currentSlot + currentSpan)
        .toList();
    final displaySlots = [...slotStarts];
    if (outsideDayRange &&
        currentEntry.isNotEmpty &&
        !displaySlots.contains(currentSlot)) {
      displaySlots.add(currentSlot);
      displaySlots.sort();
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1) Compact top summary: progress + streak + Saaty state
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Row(
            children: [
              SaatyLottie(
                assetName: mascotAsset,
                size: 56,
                animate: true,
                accessoryEmoji: widget.settings.mascotAccessory,
                fallbackIcon: Icons.mood_rounded,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      moodText,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: moodColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'تقدّم اليوم: $loggedSlots من $totalSlots فترة',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2) Hero card for the current period
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [cs.primary, cs.primary.withOpacity(0.82)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الفترة الحالية',
                style: TextStyle(
                  color: cs.onPrimary.withOpacity(0.85),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatSlotRangeArabic(currentSlot, currentSpan),
                      style: TextStyle(
                        color: cs.onPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Icon(
                    currentEntry.isNotEmpty
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    color: cs.onPrimary,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                currentEntry.isNotEmpty
                    ? 'مسجّلة ✓ ${currentEntry.first.text}'
                    : 'لسه متسجّلتش — دقيقة واحدة وتخلص',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cs.onPrimary.withOpacity(0.9),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'المهمة التي تعمل عليها الآن',
                style: TextStyle(
                  color: cs.onPrimary.withOpacity(0.9),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _taskCtrl,
                onChanged: (v) {
                  HapticService.select();
                  widget.onTaskChanged(v);
                },
                style: TextStyle(color: cs.onPrimary),
                decoration: InputDecoration(
                  hintText: 'اكتب مهمتك الحالية...',
                  hintStyle: TextStyle(
                    color: cs.onPrimary.withOpacity(0.6),
                    fontSize: 13,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.14),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        HapticService.tap();
                        widget.onOpenCheckin(hour: currentSlot);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.onPrimary,
                        foregroundColor: cs.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text(
                        'سجّل الآن',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _startPomodoroNow,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: cs.onPrimary,
                        side: BorderSide(color: cs.onPrimary.withOpacity(0.7)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 20),
                      label: const Text(
                        'ابدأ بومودورو',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3) Today's periods list
        Text(
          'فترات اليوم',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        ...displaySlots.map((slot) {
          final slotSpan =
              (outsideDayRange && slot == currentSlot) ? 1 : interval;
          final entries = todayLogs
              .where((e) => e.hour >= slot && e.hour < slot + slotSpan)
              .toList()
            ..sort((a, b) => a.hour.compareTo(b.hour));
          final isCurrent = now.hour >= slot &&
              now.hour < slot + slotSpan &&
              todayKey == formatDateKey(now);
          return Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isCurrent ? cs.primary : cs.outlineVariant,
                width: isCurrent ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                HapticService.tap();
                if (entries.isNotEmpty) {
                  widget.onOpenCheckin(hour: entries.first.hour);
                } else {
                  widget.onOpenCheckin(hour: slot);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      entries.isNotEmpty
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: entries.isNotEmpty ? cs.primary : cs.outline,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatSlotRangeArabic(slot, slotSpan),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          if (entries.isNotEmpty)
                            Text(
                              entries
                                  .map((e) => e.text)
                                  .join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          else
                            Text(
                              'فترة فارغة',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (entries.isNotEmpty)
                      Text(
                        entries.first.mood,
                        style: const TextStyle(fontSize: 18),
                      )
                    else
                      Icon(Icons.add, size: 20, color: cs.primary),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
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
        if (widget.todayCalendarEvents.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...widget.todayCalendarEvents.take(3).map(
                (ev) => Card(
                  elevation: 0,
                  color: cs.secondaryContainer.withOpacity(0.4),
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.event, size: 18),
                    title: Text(
                      ev.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${formatHourArabic(ev.startHour)} - ${formatHourArabic(ev.endHour)}',
                    ),
                  ),
                ),
              ),
        ],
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
