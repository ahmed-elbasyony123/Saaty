import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../services/clerk_auth_service.dart';
import '../services/security_service.dart';
import '../theme/desktop_tokens.dart';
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
  bool _accountRestoredFromCloud = false;
  bool _nameEditedAfterRestore = false;
  bool _settingNameProgrammatically = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.initialSettings.displayName == 'أنت'
          ? ''
          : widget.initialSettings.displayName,
    );
    _nameCtrl.addListener(_onNameChanged);
    _pinCtrl = TextEditingController();
    _mode = widget.initialSettings.reminderMode;
    _interval = normalizeCheckinInterval(
      widget.initialSettings.checkinIntervalHours,
    );
    _startHour = widget.initialSettings.startHour;
    _endHour = widget.initialSettings.endHour;
    _lockEnabled =
        widget.initialSettings.appLockEnabled &&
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

  void _onNameChanged() {
    if (_accountRestoredFromCloud && !_settingNameProgrammatically) {
      _nameEditedAfterRestore = true;
    }
    _persistDraft();
  }

  void _setNameProgrammatically(String value) {
    _settingNameProgrammatically = true;
    try {
      _nameCtrl.text = value;
    } finally {
      _settingNameProgrammatically = false;
    }
  }

  @override
  void didUpdateWidget(covariant OnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incomingSyncAt = widget.initialSettings.lastCloudSyncAt;
    if (incomingSyncAt > oldWidget.initialSettings.lastCloudSyncAt &&
        incomingSyncAt > 0) {
      final incoming = widget.initialSettings;
      final cloudName = incoming.displayName.trim();
      final hasCloudName = cloudName.isNotEmpty && cloudName != 'أنت';
      setState(() {
        _mode = incoming.reminderMode;
        _interval = normalizeCheckinInterval(incoming.checkinIntervalHours);
        _startHour = incoming.startHour;
        _endHour = incoming.endHour;
        _accountRestoredFromCloud = true;
        _nameEditedAfterRestore = false;
        if (hasCloudName) {
          _setNameProgrammatically(cloudName);
        }
      });
      _persistDraft();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('تم استعادة اسم وإعدادات حسابك من السحابة ✓'),
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onNameChanged);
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
    final typedName = _nameCtrl.text.trim();
    final cloudName = widget.initialSettings.displayName.trim();
    final name = (_accountRestoredFromCloud &&
            !_nameEditedAfterRestore &&
            cloudName.isNotEmpty &&
            cloudName != 'أنت')
        ? cloudName
        : (typedName.isEmpty
            ? (cloudName.isNotEmpty ? cloudName : 'أنت')
            : typedName);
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

  /// Window width at which onboarding becomes the two-column composition.
  ///
  /// The same 720 the session screen uses for its content: a phone never
  /// reaches it in portrait, and every tablet and laptop does. The phone keeps
  /// the flow it has always had, unchanged.
  static const double wideBreakpoint = 720;

  /// Width and aspect at which the two columns actually earn their keep.
  ///
  /// Two columns need horizontal room *and* a landscape-ish window. A portrait
  /// tablet (1024x1366) clears the width but would leave the step card 555
  /// wide beside a 1145-tall mascot panel, so it keeps the single column,
  /// centred at [portraitMaxWidth] instead of stretched across the window.
  static const double twoColumnMinWidth = 900;
  static const double twoColumnMinAspect = 1.2;
  static const double portraitMaxWidth = 640;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final showClerk = ClerkAuthService.isConfigured;
    final size = MediaQuery.sizeOf(context);
    final twoColumn =
        size.width >= twoColumnMinWidth &&
        size.width / size.height >= twoColumnMinAspect;
    if (twoColumn) {
      return _wideLayout(context, cs, showClerk);
    }
    return _phoneLayout(
      cs,
      showClerk,
      maxWidth: size.width >= wideBreakpoint ? portraitMaxWidth : null,
    );
  }

  /// The phone composition, exactly as it was: one column, the mascot above
  /// the step, the actions pinned to the bottom.
  Widget _phoneLayout(ColorScheme cs, bool showClerk, {double? maxWidth}) {
    return Scaffold(
      body: SafeArea(
        child: maxWidth == null
            ? _phoneColumn(cs, showClerk)
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: _phoneColumn(
                    cs,
                    showClerk,
                    centerContent: true,
                    segmentedProgress: true,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _phoneColumn(
    ColorScheme cs,
    bool showClerk, {
    bool centerContent = false,
    bool segmentedProgress = false,
  }) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (segmentedProgress)
            _wideProgress(SaatyPalette.of(Theme.of(context).brightness))
          else ...[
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
          ],
          if (centerContent)
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [..._stepWidgets(cs, showClerk)],
                  ),
                ),
              ),
            )
          else ...[
            const Spacer(),
            Expanded(
              flex: 12,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [..._stepWidgets(cs, showClerk)],
                ),
              ),
            ),
            const Spacer(),
          ],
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
    );
  }

  /// The wide composition: the shell's inset system (12 around the window, 24
  /// between panels), a preview column that shows what the step produces, and
  /// the step itself in a card beside it. Same steps, same order, same data.
  Widget _wideLayout(BuildContext context, ColorScheme cs, bool showClerk) {
    final palette = SaatyPalette.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: palette.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(SaatyMetrics.sidebarInset),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _wideProgress(palette),
                  const SizedBox(height: SaatyMetrics.contentGutter),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 640),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              flex: 7,
                              child: Center(
                                child: SingleChildScrollView(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 560,
                                    ),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: palette.card,
                                        borderRadius: BorderRadius.circular(
                                          SaatyShape.cardRadius,
                                        ),
                                        border: Border.all(
                                          color: palette.border,
                                        ),
                                      ),
                                      padding: const EdgeInsets.all(28),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: _stepWidgets(
                                          cs,
                                          showClerk,
                                          showMascot: false,
                                          showHeader: true,
                                          headerAlign: TextAlign.start,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: SaatyMetrics.contentGutter),
                            Expanded(flex: 5, child: _widePreview(palette)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: SaatyMetrics.contentGutter),
                  _wideFooter(cs),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The same four steps, as segments instead of one bar, with the same
  /// "خطوة n من 4" line underneath so nothing is lost.
  Widget _wideProgress(SaatyPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < _totalSteps; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: i <= _step ? palette.accent : palette.track,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'خطوة ${_step + 1} من $_totalSteps',
          style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
        ),
      ],
    );
  }

  /// What this step produces, live: the mascot, the step's title, and a line
  /// that fills in as the step is answered.
  Widget _widePreview(SaatyPalette palette) {
    return Container(
      decoration: BoxDecoration(
        color: palette.sidebar,
        borderRadius: BorderRadius.circular(SaatyShape.cardRadius),
        border: Border.all(color: palette.border),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _stepMascot(200)),
          const SizedBox(height: 16),
          Text(
            'معاينة',
            textAlign: TextAlign.center,
            style: SaatyType.bodyStyle(palette.inkTertiary, size: 11),
          ),
          const SizedBox(height: 6),
          Center(child: _stepSummary(palette, textAlign: TextAlign.center)),
        ],
      ),
    );
  }

  Widget _stepMascot(double size) => switch (_step) {
    1 => SaatyLottie(
      assetName: 'mascot_hourly_nudge.json',
      size: size,
    ),
    2 => SaatyLottie(
      assetName: 'mascot_thinking.json',
      size: size,
    ),
    3 => SaatyLottie(
      assetName: 'mascot_visor.json',
      size: size,
    ),
    _ => SaatyLottie(
      assetName: 'mascot_welcome.json',
      size: size,
    ),
  };

  Widget _stepSummary(SaatyPalette palette, {TextAlign? textAlign}) {
    final style = SaatyType.bodyStyle(palette.inkSecondary, size: 13);
    switch (_step) {
      case 0:
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: _nameCtrl,
          builder: (context, value, _) {
            final name = value.text.trim();
            return Text(
              name.isEmpty ? 'الاسم: لم تكتبه بعد' : 'الاسم: $name',
              style: style,
              textAlign: textAlign,
            );
          },
        );
      case 1:
        return Text(
          '${_intervalLabel(_interval)} · من ${formatHourArabic(_startHour)} '
          'إلى ${formatHourArabic(_endHour)} · '
          '${_mode == ReminderMode.alarm ? 'منبّه واضح' : 'إشعار هادئ'}',
          style: style,
          textAlign: textAlign,
        );
      case 2:
        return Text(
          _accountRestoredFromCloud
              ? 'تم تسجيل الدخول واستعادة بيانات حسابك ✓'
              : 'الحساب: اختياري — تقدر تربطه بعدين من الإعدادات',
          style: style,
          textAlign: textAlign,
        );
      default:
        return Text(
          _lockEnabled ? 'قفل التطبيق: مفعّل' : 'قفل التطبيق: مقفول',
          style: style,
          textAlign: textAlign,
        );
    }
  }

  Widget _wideFooter(ColorScheme cs) {
    return Row(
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
          color: _step < _totalSteps - 1 ? cs.primary : const Color(0xFF58CC02),
          onPressed: _next,
        ),
      ],
    );
  }

  /// The widgets of the current step, in order.
  ///
  /// [showMascot] is false in the wide layout, where the mascot moves to the
  /// preview column instead of sitting above the fields.
  List<Widget> _stepWidgets(
    ColorScheme cs,
    bool showClerk, {
    bool showMascot = true,
    bool showHeader = true,
    TextAlign headerAlign = TextAlign.center,
  }) {
    switch (_step) {
      case 1:
        return _intervalStep(
          cs,
          showMascot: showMascot,
          headerAlign: headerAlign,
        );
      case 2:
        return _loginStep(
          cs,
          showClerk,
          showMascot: showMascot,
          showHeader: showHeader,
          headerAlign: headerAlign,
        );
      case 3:
        return _lockStep(
          cs,
          showMascot: showMascot,
          showHeader: showHeader,
          headerAlign: headerAlign,
        );
      default:
        return _welcomeStep(
          cs,
          showClerk: showClerk,
          showMascot: showMascot,
          showHeader: showHeader,
          headerAlign: headerAlign,
        );
    }
  }

  List<Widget> _welcomeStep(
    ColorScheme cs, {
    bool showClerk = false,
    bool showMascot = true,
    bool showHeader = true,
    TextAlign headerAlign = TextAlign.center,
  }) => [
    if (showMascot)
      const Center(
        child: SaatyLottie(
          assetName: 'mascot_welcome.json',
          size: 150,
        ),
      ),
    if (showMascot) const SizedBox(height: 12),
    if (showHeader) ...[
      Text(
        'أهلاً بك في ساعتي!',
        textAlign: headerAlign,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 8),
      Text(
        'أنا "ساعو"! هساعدك تسجّل كل ساعة من يومك في ثواني، تحافظ على سلسلتك، وتنجز أهدافك بذكاء.',
        textAlign: headerAlign,
      ),
      const SizedBox(height: 22),
    ],
    TextField(
      controller: _nameCtrl,
      decoration: InputDecoration(
        labelText: 'اسمك في الدوري الأسبوعي (اختياري)',
        hintText: 'مثلاً: أحمد',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    if (showClerk) ...[
      const SizedBox(height: 12),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('onboarding-have-account-btn'),
          onPressed: () {
            setState(() => _step = 2);
            _persistDraft();
          },
          icon: const Icon(Icons.login_rounded, size: 18),
          label: const Text('لديك حساب بالفعل؟ سجّل الدخول الآن'),
        ),
      ),
    ],
  ];

  List<Widget> _intervalStep(
    ColorScheme cs, {
    bool showMascot = true,
    TextAlign headerAlign = TextAlign.center,
  }) => [
    if (showMascot)
      const Center(
        child: SaatyLottie(
          assetName: 'mascot_hourly_nudge.json',
          size: 120,
        ),
      ),
    if (showMascot) const SizedBox(height: 8),
    Text(
      'إمتى تحب أذكّرك؟',
      textAlign: headerAlign,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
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
              (h) =>
                  DropdownMenuItem(value: h, child: Text(formatHourArabic(h))),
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
              (h) =>
                  DropdownMenuItem(value: h, child: Text(formatHourArabic(h))),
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
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: ReminderMode.alarm,
          icon: Icon(Icons.alarm),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('منبّه واضح', maxLines: 1, softWrap: false),
          ),
        ),
        ButtonSegment(
          value: ReminderMode.notification,
          icon: Icon(Icons.notifications_none),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('إشعار هادئ', maxLines: 1, softWrap: false),
          ),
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

  List<Widget> _loginStep(
    ColorScheme cs,
    bool showClerk, {
    bool showMascot = true,
    bool showHeader = true,
    TextAlign headerAlign = TextAlign.center,
  }) => [
    if (showMascot)
      const Center(
        child: SaatyLottie(
          assetName: 'mascot_thinking.json',
          size: 110,
        ),
      ),
    if (showMascot) const SizedBox(height: 8),
    if (showHeader) ...[
      Text(
        'احفظ بياناتك وانضم للدوري',
        textAlign: headerAlign,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 8),
      Text(
        'سجّل الدخول عشان مزامنة يومياتك على كل أجهزتك وتظهر في الدوري الأسبوعي. تقدر تتخطى وتعمل ده بعدين من الإعدادات.',
        textAlign: headerAlign,
        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
      ),
      const SizedBox(height: 14),
    ],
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

  List<Widget> _lockStep(
    ColorScheme cs, {
    bool showMascot = true,
    bool showHeader = true,
    TextAlign headerAlign = TextAlign.center,
  }) => [
    if (showMascot)
      const Center(
        child: SaatyLottie(
          assetName: 'mascot_visor.json',
          size: 110,
        ),
      ),
    if (showMascot) const SizedBox(height: 8),
    if (showHeader) ...[
      Text(
        'حماية يومياتك (اختياري)',
        textAlign: headerAlign,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 8),
      Text(
        'فعّل قفل التطبيق برمز PIN من 4 أرقام، وتقدر تفتح بالبصمة كمان. تقدر تفعّله أو تغيّره بعدين من الإعدادات.',
        textAlign: headerAlign,
        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
      ),
      const SizedBox(height: 14),
    ],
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
