import 'package:flutter/material.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_grid.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../services/database_service.dart';
import '../services/google_calendar_sync_service.dart';
import '../services/taxonomy_service.dart';

class JournalScreen extends StatefulWidget {
  final AppSettings settings;
  final List<JournalEntry> entries;
  final List<Goal> goals;
  final List<CalendarEventItem> todayCalendarEvents;
  final void Function({
    int? hour,
    JournalEntry? existing,
    String? dateKey,
    String? prefillText,
  }) onOpenCheckin;
  final ValueChanged<String> onDeleteEntry;
  final Future<void> Function(JournalEntry entry) onSyncEntryToCalendar;

  const JournalScreen({
    super.key,
    required this.settings,
    required this.entries,
    required this.goals,
    required this.todayCalendarEvents,
    required this.onOpenCheckin,
    required this.onDeleteEntry,
    required this.onSyncEntryToCalendar,
  });

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  DateTime _selectedDate = DateTime.now();
  String _categoryFilter = 'الكل';
  final _searchCtrl = TextEditingController();
  List<JournalEntry>? _searchResults;

  List<String> _categories = [
    'الكل',
    ...TaxonomyService.defaultCategories.map((c) => c.name),
  ];

  @override
  void initState() {
    super.initState();
    TaxonomyService.loadCategories().then((cats) {
      if (!mounted) return;
      setState(() {
        _categories = ['الكل', ...cats.map((c) => c.name)];
        if (!_categories.contains(_categoryFilter)) _categoryFilter = 'الكل';
      });
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int _searchToken = 0;

  Future<void> _runSearch(String query) async {
    final token = ++_searchToken;
    if (query.trim().isEmpty) {
      setState(() => _searchResults = null);
      return;
    }
    final found = await DatabaseService.instance.searchEntries(query);
    if (!mounted || token != _searchToken || _searchCtrl.text.trim().isEmpty) {
      return;
    }
    setState(() => _searchResults = found);
  }

  String _eventTimeLabel(CalendarEventItem ev) {
    String fmt(int hour) => formatHourArabic(hour.clamp(0, 23));
    return '${fmt(ev.startHour)} – ${fmt(ev.endHour)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateKey = formatDateKey(_selectedDate);
    final dayEntries = widget.entries.where((e) => e.date == dateKey).toList();
    final isToday = dateKey == formatDateKey(DateTime.now());
    final nowHour = DateTime.now().hour;

    final interval =
        normalizeCheckinInterval(widget.settings.checkinIntervalHours);
    final slotStarts = buildDaySlotStarts(
      widget.settings.startHour,
      widget.settings.endHour,
      interval,
    );

    // Calendar events of the selected day, sorted by exact start hour.
    final dayEvents = widget.todayCalendarEvents
        .where((ev) => ev.date == dateKey)
        .toList()
      ..sort((a, b) => a.startHour.compareTo(b.startHour));
    final usedEventIds = <String>{};

    final rows = <_JournalRow>[];
    final usedEntryIds = <String>{};
    for (final slotStart in slotStarts) {
      final matches = dayEntries
          .where((e) =>
              e.hour >= slotStart &&
              e.hour < slotStart + interval &&
              !usedEntryIds.contains(e.id))
          .toList()
        ..sort((a, b) => a.hour.compareTo(b.hour));
      for (final e in matches) {
        usedEntryIds.add(e.id);
      }
      // Calendar events belong to the slot that contains their start hour.
      final eventsInSlot = dayEvents
          .where((ev) =>
              ev.startHour >= slotStart &&
              ev.startHour < slotStart + interval &&
              !usedEventIds.contains(ev.id))
          .toList()
        ..sort((a, b) => a.startHour.compareTo(b.startHour));
      for (final ev in eventsInSlot) {
        usedEventIds.add(ev.id);
      }
      rows.add(_JournalRow(
        startHour: slotStart,
        interval: interval,
        entries: matches,
        calendarEvents: eventsInSlot,
      ));
    }
    // Keep old entries that do not fit the new slot grid visible.
    for (final e in dayEntries) {
      if (!usedEntryIds.contains(e.id)) {
        usedEntryIds.add(e.id);
        rows.add(_JournalRow(
          startHour: e.hour,
          interval: 1,
          entries: [e],
        ));
      }
    }
    // Calendar events outside the day range stay visible too.
    final leftoverEvents =
        dayEvents.where((ev) => !usedEventIds.contains(ev.id)).toList();
    for (final ev in leftoverEvents) {
      rows.add(_JournalRow(
        startHour: ev.startHour,
        interval: 1,
        calendarEvents: [ev],
      ));
    }
    rows.sort((a, b) => a.startHour.compareTo(b.startHour));

    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    if (desktop != null) {
      return _buildDesktop(
        context,
        rows: rows,
        dateKey: dateKey,
        isToday: isToday,
        nowHour: nowHour,
      );
    }

    return Column(
      children: [
        // SQLite Search Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchCtrl,
            onChanged: _runSearch,
            decoration: InputDecoration(
              hintText: 'ابحث في يومياتك وملاحظاتك...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        _runSearch('');
                      },
                      icon: const Icon(Icons.clear),
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              isDense: true,
            ),
          ),
        ),

        if (_searchResults != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Text(
                  'نتائج البحث (${_searchResults!.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          Expanded(
            child: _searchResults!.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SaatyLottie(assetName: 'mascot_empty_state.json', size: 120),
                        SizedBox(height: 8),
                        Text('لا توجد نتائج مطابقة.', style: TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: _searchResults!.length,
                    itemBuilder: (context, idx) {
                      final entry = _searchResults![idx];
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: cs.outlineVariant),
                        ),
                        child: ListTile(
                          leading: Text(entry.mood ?? '', style: const TextStyle(fontSize: 22)),
                          title: Text(
                            '${entry.date} • ${formatHourArabic(entry.hour)} • ${entry.category}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                          subtitle: Text(entry.text),
                          onTap: () => widget.onOpenCheckin(existing: entry),
                        ),
                      );
                    },
                  ),
          ),
        ] else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => setState(
                    () => _selectedDate =
                        _selectedDate.subtract(const Duration(days: 1)),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
                Text(
                  isToday ? 'اليوم ($dateKey)' : dateKey,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                IconButton(
                  onPressed: () => setState(
                    () => _selectedDate = _selectedDate.add(const Duration(days: 1)),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: _categories.map((cat) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: _categoryFilter == cat,
                    onSelected: (_) => setState(() => _categoryFilter = cat),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                final entries = row.entries;

                if (_categoryFilter != 'الكل' &&
                    !entries.any((e) => e.category == _categoryFilter)) {
                  return const SizedBox.shrink();
                }
                return _slotCard(
                  context,
                  row,
                  dateKey: dateKey,
                  isToday: isToday,
                  nowHour: nowHour,
                );
              },
            ),
          ),
        ],
      ],
    );
  }


  /// The desktop journal: the shell hosts the screen, so there is no second
  /// AppBar and no fixed mobile strip. The day controls sit on the title line,
  /// the categories under it, and the day's slots run three to a grid row so a
  /// whole day is readable without scrolling past one card at a time.
  Widget _buildDesktop(
    BuildContext context, {
    required List<_JournalRow> rows,
    required String dateKey,
    required bool isToday,
    required int nowHour,
  }) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final results = _searchResults;
    final visibleRows = results != null
        ? const <_JournalRow>[]
        : rows
            .where(
              (row) =>
                  _categoryFilter == 'الكل' ||
                  row.entries.any((e) => e.category == _categoryFilter),
            )
            .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopScreenHeader(
            title: 'الجورنال',
            subtitle: isToday ? 'اليوم • $dateKey' : dateKey,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'اليوم السابق',
                  onPressed: () => setState(
                    () => _selectedDate =
                        _selectedDate.subtract(const Duration(days: 1)),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
                IconButton(
                  tooltip: 'اليوم التالي',
                  onPressed: () => setState(
                    () => _selectedDate =
                        _selectedDate.add(const Duration(days: 1)),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 280,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _runSearch,
                    decoration: InputDecoration(
                      hintText: 'ابحث في يومياتك وملاحظاتك...',
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                _runSearch('');
                              },
                              icon: const Icon(Icons.clear, size: 18),
                            )
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final cat in _categories)
                ChoiceChip(
                  label: Text(cat),
                  selected: _categoryFilter == cat,
                  onSelected: (_) => setState(() => _categoryFilter = cat),
                ),
            ],
          ),
          const SizedBox(height: SaatyMetrics.gridGutter),
          if (results != null)
            results.isEmpty
                ? DesktopCard(
                    child: Text(
                      'لا توجد نتائج مطابقة.',
                      style: SaatyType.bodyStyle(palette.inkSecondary),
                    ),
                  )
                : DesktopGridFlow(
                    span: 4,
                    children: [
                      for (final entry in results)
                        DesktopCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    entry.mood ?? '',
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${entry.date} • ${formatHourArabic(entry.hour)} • ${entry.category}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                entry.text,
                                style:
                                    SaatyType.bodyStyle(palette.inkSecondary),
                              ),
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () =>
                                      widget.onOpenCheckin(existing: entry),
                                  icon:
                                      const Icon(Icons.edit_outlined, size: 16),
                                  label: const Text('تعديل'),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  )
          else
            DesktopGridFlow(
              span: 4,
              children: [
                for (final row in visibleRows)
                  _slotCard(
                    context,
                    row,
                    dateKey: dateKey,
                    isToday: isToday,
                    nowHour: nowHour,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// One slot of the day, shared by the mobile list and the desktop grid so a
  /// slot reads the same in both compositions.
  Widget _slotCard(
    BuildContext context,
    _JournalRow row, {
    required String dateKey,
    required bool isToday,
    required int nowHour,
  }) {
    final cs = Theme.of(context).colorScheme;
    final slotStart = row.startHour;
    final slotInterval = row.interval;
    final entries = row.entries;
    final calEvents = row.calendarEvents;
    final showEvents = _categoryFilter == 'الكل';
    final isCurrent = isToday &&
        nowHour >= slotStart &&
        nowHour < slotStart + slotInterval;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isCurrent ? cs.primary : cs.outlineVariant,
          width: isCurrent ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  formatSlotRangeArabic(slotStart, slotInterval),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (isCurrent) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'الفترة الحالية',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: cs.primary,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (entries.isNotEmpty)
                  Text(
                    entries.first.mood ?? '',
                    style: const TextStyle(fontSize: 20),
                  ),
              ],
            ),
            // Calendar events inside this slot, sorted by time.
            if (showEvents && calEvents.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...calEvents.map((ev) {
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => widget.onOpenCheckin(
                    hour: slotStart,
                    dateKey: dateKey,
                    prefillText: ev.title,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('📅 ', style: TextStyle(fontSize: 12)),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: _eventTimeLabel(ev),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: cs.secondary,
                                  ),
                                ),
                                TextSpan(
                                  text: '  ${ev.title}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Icon(
                          Icons.add_circle_outline,
                          size: 16,
                          color: cs.primary,
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
            if (entries.isEmpty && !(showEvents && calEvents.isNotEmpty)) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'فترة فارغة — لم يتم التسجيل',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => widget.onOpenCheckin(
                      hour: slotStart,
                      dateKey: dateKey,
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('املأ'),
                  ),
                ],
              ),
            ],
            if (entries.isEmpty && showEvents && calEvents.isNotEmpty) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => widget.onOpenCheckin(
                    hour: slotStart,
                    dateKey: dateKey,
                    prefillText: calEvents.first.title,
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('سجّل هذه الفترة'),
                ),
              ),
            ],
            // All manual entries of this slot, grouped and sorted.
            for (final entry in entries) ...[
              const Divider(height: 16),
              _buildEntryBlock(context, entry, isToday),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEntryBlock(
    BuildContext context,
    JournalEntry entry,
    bool isToday,
  ) {
    final cs = Theme.of(context).colorScheme;
    final linkedMatches = widget.goals
        .where((g) => g.id == entry.goalId)
        .map((g) => g.title)
        .toList();
    final linkedGoal = linkedMatches.isNotEmpty ? linkedMatches.first : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              formatHourArabic(entry.hour),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Chip(
              label: Text(entry.category, style: const TextStyle(fontSize: 11)),
              visualDensity: VisualDensity.compact,
            ),
            if (entry.syncedToCalendar) ...[
              const SizedBox(width: 4),
              Icon(Icons.cloud_done_outlined, size: 16, color: cs.primary),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(entry.text, style: const TextStyle(fontSize: 14)),
        if (linkedGoal != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.flag_outlined, size: 14, color: cs.primary),
              const SizedBox(width: 4),
              Text(
                linkedGoal,
                style: TextStyle(fontSize: 12, color: cs.primary),
              ),
            ],
          ),
        ],
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: GoogleCalendarSyncService.instance.isSignedIn
                  ? 'رفع إلى Google Calendar'
                  : 'فتح في Google Calendar',
              onPressed: () => widget.onSyncEntryToCalendar(entry),
              icon: const Icon(Icons.calendar_month_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'تعديل',
              onPressed: () => widget.onOpenCheckin(existing: entry),
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'حذف',
              onPressed: () => widget.onDeleteEntry(entry.id),
              icon: const Icon(Icons.delete_outline, size: 20),
            ),
          ],
        ),
      ],
    );
  }
}

class _JournalRow {
  final int startHour;
  final int interval;
  final List<JournalEntry> entries;
  final List<CalendarEventItem> calendarEvents;

  _JournalRow({
    required this.startHour,
    required this.interval,
    this.entries = const [],
    this.calendarEvents = const [],
  });
}
