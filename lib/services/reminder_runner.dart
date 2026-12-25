import 'dart:async';

import '../platform/notification_transport.dart';
import 'app_log.dart';
import 'reminder_dedupe_store.dart';
import 'reminder_scheduler.dart';
import 'reminder_toast_plan.dart';

typedef ReminderInputsReader = Future<ReminderInputs> Function();
typedef ReminderPlanBuilder = ReminderToastPlan Function(ReminderFire fire);
typedef ReminderTimerFactory = Timer Function(
  Duration interval,
  void Function() callback,
);

/// Keeps a [ReminderScheduler] running while the app is open and hands what it
/// decides to the [NotificationTransport].
///
/// The tick is a plain in-process timer that re-reads the wall clock, not a
/// countdown to a fixed instant: a suspended machine resumes with one late tick
/// that the scheduler resolves into the single most recent slot, and a clock
/// jump cannot shift the schedule.
///
/// What this cannot do is fire while Saaty is closed. In-process scheduling is
/// the design the spec chose (no Task Scheduler, no background service on
/// Windows), so a reminder that came due while the app was shut is not shown as
/// a toast; the tight [startupGrace] on the first tick makes a fresh launch
/// consume the slot it missed instead of replaying it.
class ReminderRunner {
  ReminderRunner({
    required ReminderScheduler scheduler,
    required ReminderDedupeStore store,
    required NotificationTransport transport,
    required ReminderInputsReader readInputs,
    required ReminderPlanBuilder buildPlan,
    this.tickInterval = const Duration(seconds: 30),
    this.startupGrace = const Duration(minutes: 5),
    ReminderTimerFactory? timerFactory,
  })  : _scheduler = scheduler,
        _store = store,
        _transport = transport,
        _readInputs = readInputs,
        _buildPlan = buildPlan,
        _timerFactory =
            timerFactory ?? ((interval, callback) => Timer.periodic(interval, (_) => callback()));

  final ReminderScheduler _scheduler;
  final ReminderDedupeStore _store;
  final NotificationTransport _transport;
  final ReminderInputsReader _readInputs;
  final ReminderPlanBuilder _buildPlan;
  final ReminderTimerFactory _timerFactory;

  /// How often the wall clock is re-read.
  final Duration tickInterval;

  /// Grace applied to the very first tick after launch.
  final Duration startupGrace;

  Timer? _timer;
  bool _running = false;
  bool _ticking = false;
  bool _firstTick = true;

  bool get isRunning => _running;

  /// Evaluates once and then keeps ticking until [stop].
  Future<void> start() async {
    if (_running) return;
    _running = true;
    await tick();
    if (!_running) return;
    _timer = _timerFactory(tickInterval, () => unawaited(tick()));
  }

  Future<void> stop() async {
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Evaluates now, for a settings change or a resume from sleep.
  Future<ReminderFire?> poke() => tick();

  /// One evaluation. Returns the reminder that was shown, if any.
  Future<ReminderFire?> tick() async {
    if (_ticking) return null;
    _ticking = true;
    try {
      final inputs = await _readInputs();
      final grace = _firstTick ? startupGrace : null;
      _firstTick = false;
      final decision = _scheduler.evaluate(inputs, grace: grace);
      if (!_sameKeys(decision.lastFiredSlotKeys, inputs.lastFiredSlotKeys)) {
        await _store.save(decision.lastFiredSlotKeys);
      }
      if (!_sameGoalKeys(
        decision.lastFiredGoalDeadlineKeys,
        inputs.lastFiredGoalDeadlineKeys,
      )) {
        await _store.saveGoalDeadlineKeys(decision.lastFiredGoalDeadlineKeys);
      }
      final fire = decision.fire;
      if (fire == null) return null;
      await _transport.showReminder(_buildPlan(fire));
      return fire;
    } catch (e, st) {
      logError('reminderTick', e, st);
      return null;
    } finally {
      _ticking = false;
    }
  }

  bool _sameGoalKeys(Set<String> a, Set<String> b) {
    if (a.length != b.length) return false;
    for (final key in a) {
      if (!b.contains(key)) return false;
    }
    return true;
  }

  bool _sameKeys(Map<ReminderKind, String> a, Map<ReminderKind, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
