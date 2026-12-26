import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_grid.dart';
import '../models/app_models.dart';
import '../services/focus_room_service.dart';
import '../services/haptic_service.dart';
import '../services/notification_service.dart';
import '../services/pomodoro_service.dart';
import '../services/sound_service.dart';
import '../widgets/share_feedback.dart';

class FocusRoomsScreen extends StatefulWidget {
  final AppSettings settings;
  final String userName;
  final String userAvatar;
  final ValueChanged<int> onCompleteRoomSessionXp;
  final String? initialRoomCode;

  const FocusRoomsScreen({
    super.key,
    required this.settings,
    required this.userName,
    required this.userAvatar,
    required this.onCompleteRoomSessionXp,
    this.initialRoomCode,
  });

  @override
  State<FocusRoomsScreen> createState() => _FocusRoomsScreenState();
}

class _FocusRoomsScreenState extends State<FocusRoomsScreen> with WidgetsBindingObserver {
  FocusRoom? _activeRoom;
  int _remainingSec = 0;
  int? _endTimeEpochMs;
  bool _running = false;
  Timer? _ticker;
  Timer? _heartbeatTimer;
  Timer? _membersTimer;
  final _joinCodeCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();

  List<FocusRoom> _rooms = [];
  List<FocusRoomMember> _members = [];
  bool _loadingRooms = true;
  String? _roomsError;
  String? _latestCheer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadRooms();
    final initialCode = widget.initialRoomCode?.trim() ?? '';
    if (initialCode.isNotEmpty) {
      _joinCodeCtrl.text = initialCode;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _joinByCode();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncRoomClock();
    }
  }

  void _syncRoomClock() {
    if (!mounted || !_running || _endTimeEpochMs == null) return;
    final rem = PomodoroService.computeRemainingSeconds(
      endTimeEpochMs: _endTimeEpochMs!,
      nowEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (rem <= 0) {
      _ticker?.cancel();
      _endTimeEpochMs = null;
      unawaited(NotificationService.instance.cancelPomodoroEnd());
      setState(() {
        _remainingSec = 0;
        _running = false;
      });
      HapticService.success();
      SoundService.pomodoroComplete();
      widget.onCompleteRoomSessionXp(30);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أحسنت! أنهيت جلسة التركيز الجماعي (+30 XP) 🎉')),
        );
      }
    } else if (rem != _remainingSec) {
      setState(() => _remainingSec = rem);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_activeRoom != null || _running) {
      unawaited(NotificationService.instance.cancelPomodoroEnd());
    }
    _ticker?.cancel();
    _heartbeatTimer?.cancel();
    _membersTimer?.cancel();
    _joinCodeCtrl.dispose();
    _titleCtrl.dispose();
    if (_activeRoom != null) {
      unawaited(FocusRoomService.leaveRoom(widget.settings, _activeRoom!.id));
    }
    super.dispose();
  }

  Future<void> _loadRooms() async {
    setState(() {
      _loadingRooms = true;
      _roomsError = null;
    });
    try {
      final rooms = await FocusRoomService.fetchPublicRooms(widget.settings);
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _loadingRooms = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _roomsError = 'تعذر تحميل الغرف.';
        _loadingRooms = false;
      });
    }
  }

  Future<void> _enterRoom(FocusRoom room) async {
    if (!FocusRoomService.canUse(widget.settings)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الدخول أولاً من الإعدادات للانضمام إلى غرف التركيز.')),
      );
      return;
    }
    final ok = await FocusRoomService.upsertMember(
      widget.settings,
      roomId: room.id,
      displayName: widget.userName,
      avatarEmoji: widget.userAvatar,
      statusText: 'يركّز الآن 🔥',
    );
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر الانضمام إلى الغرفة.')),
        );
      }
      return;
    }
    if (!mounted) return;
    HapticService.medium();
    _ticker?.cancel();
    _heartbeatTimer?.cancel();
    _membersTimer?.cancel();
    final totalSec = room.durationMin * 60;
    final endMs = DateTime.now().millisecondsSinceEpoch + (totalSec * 1000);
    setState(() {
      _activeRoom = room;
      _remainingSec = totalSec;
      _endTimeEpochMs = endMs;
      _running = true;
      _latestCheer = null;
      _members = [];
    });
    unawaited(
      NotificationService.instance.schedulePomodoroEnd(
        endTime: DateTime.fromMillisecondsSinceEpoch(endMs),
        phase: PomodoroPhase.focus,
        taskTitle: room.title,
      ),
    );
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _syncRoomClock());
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_activeRoom == null) return;
      FocusRoomService.heartbeat(widget.settings, _activeRoom!.id);
    });
    _refreshMembers();
    _membersTimer = Timer.periodic(const Duration(seconds: 10), (_) => _refreshMembers());
  }

  Future<void> _refreshMembers() async {
    if (_activeRoom == null) return;
    final list = await FocusRoomService.fetchActiveMembers(widget.settings, _activeRoom!.id);
    if (!mounted || _activeRoom == null) return;
    setState(() => _members = list);
  }

  Future<void> _leaveRoom() async {
    HapticService.tap();
    final room = _activeRoom;
    _ticker?.cancel();
    _heartbeatTimer?.cancel();
    _membersTimer?.cancel();
    _endTimeEpochMs = null;
    unawaited(NotificationService.instance.cancelPomodoroEnd());
    setState(() {
      _activeRoom = null;
      _running = false;
    });
    if (room != null) {
      await FocusRoomService.leaveRoom(widget.settings, room.id);
    }
  }

  Future<void> _createRoom() async {
    if (!FocusRoomService.canUse(widget.settings)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الدخول أولاً من الإعدادات.')),
      );
      return;
    }
    const presetDurations = [15, 25, 45, 50, 60, 90];
    int selectedDuration = widget.settings.focusMinutes.clamp(5, 120);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          title: const Text('إنشاء غرفة خاصة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'اسم الغرفة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'مدة الجلسة: $selectedDuration دقيقة',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final min in presetDurations)
                      ChoiceChip(
                        key: Key('focus_room_duration_$min'),
                        label: Text('$min د'),
                        selected: selectedDuration == min,
                        onSelected: (_) {
                          HapticService.select();
                          setDialogState(() => selectedDuration = min);
                        },
                      ),
                  ],
                ),
                Slider(
                  key: const Key('focus_room_duration_slider'),
                  value: selectedDuration.toDouble().clamp(5, 120),
                  min: 5,
                  max: 120,
                  divisions: 23,
                  label: '$selectedDuration دقيقة',
                  onChanged: (v) {
                    setDialogState(() => selectedDuration = v.round());
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dCtx).pop(true),
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final title = _titleCtrl.text.trim().isEmpty
        ? 'غرفة ${widget.userName} الخاصة'
        : _titleCtrl.text.trim();
    _titleCtrl.clear();
    final res = await FocusRoomService.createRoom(
      widget.settings,
      title: title,
      durationMin: selectedDuration,
      isPrivate: true,
    );
    if (!res.ok || res.data == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.message.isEmpty ? 'تعذر إنشاء الغرفة.' : res.message)),
        );
      }
      return;
    }
    final room = res.data!;
    final code = res.message;
    if (mounted) {
      await shareTextWithFeedback(context, _roomInviteText(room, code));
    }
    if (!mounted) return;
    await _enterRoom(room);
  }

  Future<void> _joinByCode() async {
    final code = _joinCodeCtrl.text.trim();
    if (code.isEmpty) return;
    if (!FocusRoomService.canUse(widget.settings)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الدخول أولاً من الإعدادات.')),
      );
      return;
    }
    final res = await FocusRoomService.findRoomByCode(widget.settings, code);
    if (!mounted) return;
    if (!res.ok || res.data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message.isEmpty ? 'تعذر العثور على الغرفة.' : res.message)),
      );
      return;
    }
    await _enterRoom(res.data!);
  }

  String _roomInviteText(FocusRoom room, String code) =>
      'انضم معي الآن في غرفة التركيز "${room.title}" على تطبيق ساعتي!\nالرابط المباشر: saaty://room/$code\nالكود: $code';

  PreferredSizeWidget _buildRoomAppBar(BuildContext context, FocusRoom room) =>
      AppBar(
        title: Text('${room.emoji} ${room.title}'),
        leading: IconButton(
          onPressed: _leaveRoom,
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'مشاركة كود الغرفة',
            onPressed: () async {
              await shareTextWithFeedback(
                context,
                _roomInviteText(room, room.code),
              );
            },
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      );

  Future<void> _sendCheer(String status) async {
    HapticService.tap();
    final room = _activeRoom;
    if (room == null) return;
    await FocusRoomService.updateStatus(widget.settings, roomId: room.id, statusText: status);
    if (!mounted) return;
    setState(() => _latestCheer = '$status — ${widget.userName}');
    await _refreshMembers();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    if (desktop != null) {
      return _activeRoom != null
          ? _buildDesktopRoom(context)
          : _buildDesktopList(context);
    }

    if (_activeRoom != null) {
      final r = _activeRoom!;
      final clock = PomodoroService.formatClock(_remainingSec);
      final pct = (r.durationMin * 60) > 0 ? _remainingSec / (r.durationMin * 60) : 1.0;

      return Scaffold(
        appBar: _buildRoomAppBar(context, r),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: Chip(
                  label: Text('كود الغرفة: ${r.code}'),
                  avatar: const Icon(Icons.meeting_room_outlined, size: 18),
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: pct.clamp(0.0, 1.0),
                        strokeWidth: 10,
                        backgroundColor: cs.surfaceContainerHighest,
                      ),
                      Center(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            clock,
                            style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton.tonal(
                    onPressed: () => _sendCheer('🔥 واصلوا!'),
                    child: const Text('🔥 واصلوا!'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () => _sendCheer('👏 أحسنتم'),
                    child: const Text('👏 أحسنتم'),
                  ),
                ],
              ),
              if (_latestCheer != null) ...[
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    _latestCheer!,
                    style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              Text(
                'المشاركون النشطون (${_members.length})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 8),
              Card(
                elevation: 0,
                color: cs.primaryContainer.withOpacity(0.45),
                child: ListTile(
                  leading: CircleAvatar(child: Text(widget.userAvatar)),
                  title: Text('${widget.userName} (أنت)'),
                  trailing: Text(_running ? 'يركّز الآن 🔥' : 'أنهى الجلسة ✓'),
                ),
              ),
              ..._members
                  .where((mem) => mem.userId != widget.settings.syncUserId)
                  .map(
                    (mem) => Card(
                      elevation: 0,
                      child: ListTile(
                        leading: CircleAvatar(child: Text(mem.avatarEmoji)),
                        title: Text(mem.displayName),
                        trailing: Text(mem.statusText),
                      ),
                    ),
                  ),
              if (_members
                  .where((mem) => mem.userId != widget.settings.syncUserId)
                  .isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'لا يوجد مشاركون آخرون حالياً.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 16),
              SafeArea(
                top: false,
                child: OutlinedButton.icon(
                  onPressed: _leaveRoom,
                  icon: const Icon(Icons.exit_to_app),
                  label: const Text('مغادرة الغرفة'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('غرف التركيز الجماعي')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!FocusRoomService.canUse(widget.settings)) ...[
              Card(
                elevation: 0,
                color: cs.surfaceContainerHighest.withOpacity(0.5),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('سجّل الدخول من الإعدادات للانضمام إلى غرف التركيز الحقيقية.'),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _joinCodeCtrl,
                    decoration: const InputDecoration(
                      hintText: 'أدخل كود غرفة صديقك...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _joinByCode,
                  child: const Text('انضمام'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _createRoom,
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('إنشاء غرفة تركيز خاصة ومشاركتها (+30 XP)'),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'غرف مفتوحة الآن',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث',
                  onPressed: _loadRooms,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_loadingRooms)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_roomsError != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_roomsError!),
              )
            else if (_rooms.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'لا توجد غرف عامة الآن — أنشئ غرفة خاصة وشارك الكود.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              for (final r in _rooms) _roomRow(context, r),
          ],
        ),
      ),
    );
  }
  /// The desktop room list: the shell hosts the route, so the page keeps its
  /// own AppBar for the way back, but the body sits on the grid: the join and
  /// create controls in one card, the open rooms in a card beside it.
  Widget _buildDesktopList(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('غرف التركيز الجماعي')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesktopScreenHeader(
              title: 'غرف التركيز الجماعي',
              subtitle: '${_rooms.length} غرفة مفتوحة الآن',
              trailing: IconButton(
                tooltip: 'تحديث',
                onPressed: _loadRooms,
                icon: const Icon(Icons.refresh, size: 20),
              ),
            ),
            const SizedBox(height: SaatyMetrics.gridGutter),
            DesktopGridRow(
              cells: [
                DesktopCell(
                  4,
                  DesktopCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'انضم أو أنشئ غرفة',
                          style: SaatyType.headingStyle(
                            palette.inkPrimary,
                            size: 15,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (!FocusRoomService.canUse(widget.settings)) ...[
                          Text(
                            'سجّل الدخول من الإعدادات للانضمام إلى غرف التركيز الحقيقية.',
                            style: SaatyType.bodyStyle(
                              palette.inkTertiary,
                              size: 12,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _joinCodeCtrl,
                                decoration: const InputDecoration(
                                  hintText: 'أدخل كود غرفة صديقك...',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: _joinByCode,
                              child: const Text('انضمام'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: _createRoom,
                          icon: const Icon(Icons.add_circle_outline),
                          label: const Text(
                            'إنشاء غرفة تركيز خاصة ومشاركتها (+30 XP)',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                DesktopCell(
                  8,
                  DesktopCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'غرف مفتوحة الآن',
                          style: SaatyType.headingStyle(
                            palette.inkPrimary,
                            size: 15,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_loadingRooms)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (_roomsError != null)
                          Text(
                            _roomsError!,
                            style: SaatyType.bodyStyle(palette.inkSecondary),
                          )
                        else if (_rooms.isEmpty)
                          Text(
                            'لا توجد غرف عامة الآن — أنشئ غرفة خاصة وشارك الكود.',
                            style: SaatyType.bodyStyle(
                              palette.inkTertiary,
                              size: 12,
                            ),
                          )
                        else
                          for (final r in _rooms) _roomRow(context, r),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The desktop room: the countdown as the hero beside the people in it.
  Widget _buildDesktopRoom(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final r = _activeRoom!;
    final clock = PomodoroService.formatClock(_remainingSec);
    final pct = (r.durationMin * 60) > 0
        ? _remainingSec / (r.durationMin * 60)
        : 1.0;
    final others = _members
        .where((mem) => mem.userId != widget.settings.syncUserId)
        .toList();
    return Scaffold(
      appBar: _buildRoomAppBar(context, r),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesktopScreenHeader(
              title: '${r.emoji} ${r.title}',
              subtitle: 'كود الغرفة: ${r.code}',
              trailing: OutlinedButton.icon(
                onPressed: _leaveRoom,
                icon: const Icon(Icons.exit_to_app, size: 18),
                label: const Text('مغادرة الغرفة'),
              ),
            ),
            const SizedBox(height: SaatyMetrics.gridGutter),
            DesktopGridRow(
              cells: [
                DesktopCell(
                  7,
                  DesktopCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: SaatyPaletteScope.metricsOf(context)
                              .timerRingSize,
                          height: SaatyPaletteScope.metricsOf(context)
                              .timerRingSize,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CircularProgressIndicator(
                                value: pct.clamp(0.0, 1.0),
                                strokeWidth: 10,
                                backgroundColor: palette.sidebar,
                              ),
                              Center(
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    clock,
                                    style: SaatyType.clockStyle(
                                      palette.inkPrimary,
                                      size: SaatyPaletteScope.metricsOf(context)
                                          .countdownFontSize,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FilledButton.tonal(
                              onPressed: () => _sendCheer('🔥 واصلوا!'),
                              child: const Text('🔥 واصلوا!'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () => _sendCheer('👏 أحسنتم'),
                              child: const Text('👏 أحسنتم'),
                            ),
                          ],
                        ),
                        if (_latestCheer != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _latestCheer!,
                            style: SaatyType.labelStyle(palette.accentText),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                DesktopCell(
                  5,
                  DesktopCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'المشاركون النشطون (${_members.length})',
                          style: SaatyType.headingStyle(
                            palette.inkPrimary,
                            size: 15,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(child: Text(widget.userAvatar)),
                          title: Text('${widget.userName} (أنت)'),
                          trailing: Text(
                            _running ? 'يركّز الآن 🔥' : 'أنهى الجلسة ✓',
                          ),
                        ),
                        for (final mem in others)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(child: Text(mem.avatarEmoji)),
                            title: Text(mem.displayName),
                            trailing: Text(mem.statusText),
                          ),
                        if (others.isEmpty)
                          Text(
                            'لا يوجد مشاركون آخرون حالياً.',
                            style: SaatyType.bodyStyle(
                              palette.inkTertiary,
                              size: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// One open room, shared by the mobile list and the desktop card.
  Widget _roomRow(BuildContext context, FocusRoom r) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: ListTile(
        leading: CircleAvatar(
          child: Text(r.emoji, style: const TextStyle(fontSize: 22)),
        ),
        title: Text(
          r.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${r.durationMin} دقيقة • ${r.activeMembers} مشاركين الآن • الكود: ${r.code}',
        ),
        trailing: FilledButton(
          onPressed: () => _enterRoom(r),
          child: const Text('دخول'),
        ),
      ),
    );
  }

}
