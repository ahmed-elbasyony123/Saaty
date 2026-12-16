import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../widgets/saaty_lottie.dart';
import '../services/database_service.dart';
import '../services/google_calendar_sync_service.dart';

class JournalScreen extends StatefulWidget {
  final AppSettings settings;
  final List<JournalEntry> entries;
  final List<Goal> goals;
  final List<CalendarEventItem> todayCalendarEvents;
  final void Function({int? hour, JournalEntry? existing, String? dateKey})
      onOpenCheckin;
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

  static const _categories = ['الكل', 'عمل', 'دراسة', 'شخصي', 'صحة', 'راحة', 'تشتت'];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _searchResults = null);
      return;
    }
    final found = await DatabaseService.instance.searchEntries(query);
    if (mounted) setState(() => _searchResults = found);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateKey = formatDateKey(_selectedDate);
    final dayEntries = widget.entries.where((e) => e.date == dateKey).toList();
    final isToday = dateKey == formatDateKey(DateTime.now());
    final nowHour = DateTime.now().hour;

    final hours = <int>[];
    for (int h = widget.settings.startHour; h <= widget.settings.endHour; h++) {
      hours.add(h);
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
                          leading: Text(entry.mood, style: const TextStyle(fontSize: 22)),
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
              itemCount: hours.length,
              itemBuilder: (context, index) {
                final h = hours[index];
                final match = dayEntries.where((e) => e.hour == h).toList();
                final entry = match.isNotEmpty ? match.first : null;
                final calEvents = isToday
                    ? widget.todayCalendarEvents
                        .where((ev) => h >= ev.startHour && h < ev.endHour)
                        .toList()
                    : <CalendarEventItem>[];

                if (_categoryFilter != 'الكل' &&
                    (entry == null || entry.category != _categoryFilter)) {
                  return const SizedBox.shrink();
                }

                final isCurrent = isToday && h == nowHour;

                if (entry == null) {
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: isCurrent ? cs.primary : cs.outlineVariant,
                      ),
                    ),
                    child: ListTile(
                      title: Text(
                        formatHourArabic(h),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        calEvents.isNotEmpty
                            ? '📅 ${calEvents.first.title}'
                            : 'ساعة فارغة — لم يتم التسجيل',
                      ),
                      trailing: TextButton.icon(
                        onPressed: () => widget.onOpenCheckin(
                          hour: h,
                          dateKey: dateKey,
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('املأ'),
                      ),
                    ),
                  );
                }

                final linkedMatches = widget.goals
                    .where((g) => g.id == entry.goalId)
                    .map((g) => g.title)
                    .toList();
                final linkedGoal =
                    linkedMatches.isNotEmpty ? linkedMatches.first : null;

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
                              formatHourArabic(h),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Chip(
                              label: Text(entry.category,
                                  style: const TextStyle(fontSize: 11)),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (entry.syncedToCalendar) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.cloud_done_outlined,
                                  size: 16, color: cs.primary),
                            ],
                            const Spacer(),
                            Text(entry.mood, style: const TextStyle(fontSize: 20)),
                          ],
                        ),
                        if (calEvents.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '📅 ${calEvents.first.title}',
                            style: TextStyle(fontSize: 12, color: cs.secondary),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(entry.text, style: const TextStyle(fontSize: 14)),
                        if (linkedGoal != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(Icons.flag_outlined,
                                  size: 14, color: cs.primary),
                              const SizedBox(width: 4),
                              Text(
                                linkedGoal,
                                style: TextStyle(fontSize: 12, color: cs.primary),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              tooltip: GoogleCalendarSyncService.instance.isSignedIn
                                  ? 'رفع إلى Google Calendar'
                                  : 'فتح في Google Calendar',
                              onPressed: () => widget.onSyncEntryToCalendar(entry),
                              icon: const Icon(Icons.calendar_month_outlined,
                                  size: 20),
                            ),
                            IconButton(
                              tooltip: 'تعديل',
                              onPressed: () =>
                                  widget.onOpenCheckin(existing: entry),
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
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
