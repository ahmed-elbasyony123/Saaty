import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';

class NotionSyncResult {
  final bool ok;
  final String message;
  NotionSyncResult(this.ok, this.message);
}

class NotionTwoWaySyncResult {
  final bool ok;
  final String message;
  final List<Goal> updatedGoals;
  final int pulledCount;
  final int pushedCount;
  final int updatedCount;

  const NotionTwoWaySyncResult({
    required this.ok,
    required this.message,
    this.updatedGoals = const [],
    this.pulledCount = 0,
    this.pushedCount = 0,
    this.updatedCount = 0,
  });
}

class _NotionDbSchema {
  final String titleProp;
  final String? doneProp;
  final String? doneType; // 'checkbox' | 'status'
  final String? dueProp;
  final String? priorityProp;
  final String? projectProp;
  final String? projectType; // 'select' | 'rich_text'
  final String? tagsProp;
  final String? saatyIdProp;

  const _NotionDbSchema({
    this.titleProp = 'Name',
    this.doneProp,
    this.doneType,
    this.dueProp,
    this.priorityProp,
    this.projectProp,
    this.projectType,
    this.tagsProp,
    this.saatyIdProp,
  });

  factory _NotionDbSchema.fromDatabaseJson(Map<String, dynamic> db) {
    final props = db['properties'];
    if (props is! Map) return const _NotionDbSchema();

    String titleProp = 'Name';
    String? doneProp;
    String? doneType;
    String? dueProp;
    String? priorityProp;
    String? projectProp;
    String? projectType;
    String? tagsProp;
    String? saatyIdProp;

    for (final entry in props.entries) {
      final name = entry.key.toString();
      final lower = name.toLowerCase();
      final def = entry.value;
      if (def is! Map) continue;
      final type = def['type']?.toString() ?? '';

      if (type == 'title') {
        titleProp = name;
      } else if (doneProp == null &&
          (type == 'checkbox' || type == 'status') &&
          (lower == 'done' ||
              lower == 'status' ||
              lower == 'completed' ||
              lower == 'مكتمل' ||
              lower == 'الحالة')) {
        doneProp = name;
        doneType = type;
      } else if (dueProp == null &&
          type == 'date' &&
          (lower == 'due' ||
              lower == 'due date' ||
              lower == 'date' ||
              lower == 'deadline' ||
              lower == 'الموعد' ||
              lower == 'التاريخ')) {
        dueProp = name;
      } else if (priorityProp == null &&
          type == 'select' &&
          (lower == 'priority' || lower == 'الأولوية' || lower == 'اولوية')) {
        priorityProp = name;
      } else if (projectProp == null &&
          (type == 'select' || type == 'rich_text') &&
          (lower == 'project' ||
              lower == 'list' ||
              lower == 'المشروع' ||
              lower == 'القائمة')) {
        projectProp = name;
        projectType = type;
      } else if (tagsProp == null &&
          type == 'multi_select' &&
          (lower == 'tags' || lower == 'tag' || lower == 'الوسوم')) {
        tagsProp = name;
      } else if (saatyIdProp == null &&
          type == 'rich_text' &&
          (lower == 'saatyid' || lower == 'saaty_id' || lower == 'saaty id')) {
        saatyIdProp = name;
      }
    }

    return _NotionDbSchema(
      titleProp: titleProp,
      doneProp: doneProp,
      doneType: doneType,
      dueProp: dueProp,
      priorityProp: priorityProp,
      projectProp: projectProp,
      projectType: projectType,
      tagsProp: tagsProp,
      saatyIdProp: saatyIdProp,
    );
  }
}

class _RemoteNotionPage {
  final String pageId;
  final int lastEditedMs;
  final String title;
  final bool? done;
  final String? dueDate;
  final int? priority;
  final String? project;
  final List<String> tags;
  final String? saatyId;

  const _RemoteNotionPage({
    required this.pageId,
    required this.lastEditedMs,
    required this.title,
    this.done,
    this.dueDate,
    this.priority,
    this.project,
    this.tags = const [],
    this.saatyId,
  });
}

class NotionService {
  static const String _notionVersion = '2022-06-28';
  static const String _inboxGoalId = 'goal_notion_sync';

  static Map<String, String> _headers(String token) => {
        'Authorization': 'Bearer $token',
        'Notion-Version': _notionVersion,
        'Content-Type': 'application/json',
      };

  static Future<NotionSyncResult> publishDayToNotion({
    required AppSettings settings,
    required String dateKey,
    required List<JournalEntry> entries,
  }) async {
    final token = settings.notionToken.trim();
    final dbId = settings.notionDatabaseId.trim();
    if (token.isEmpty || dbId.isEmpty) {
      return NotionSyncResult(
        false,
        'أضف Notion Integration Token ومعرّف الـ Database من الإعدادات أولاً.',
      );
    }

    final dayEntries = entries.where((e) => e.date == dateKey).toList()
      ..sort((a, b) => a.hour.compareTo(b.hour));
    if (dayEntries.isEmpty) {
      return NotionSyncResult(false, 'لا توجد ساعات مسجّلة اليوم لإرسالها.');
    }

    try {
      final children = dayEntries.map((e) {
        final moodPart =
            (e.mood != null && e.mood!.trim().isNotEmpty) ? ' ${e.mood}' : '';
        return {
          'object': 'block',
          'type': 'bulleted_list_item',
          'bulleted_list_item': {
            'rich_text': [
              {
                'type': 'text',
                'text': {
                  'content':
                      '${formatHourArabic(e.hour)} [${e.category}]$moodPart: ${e.text}',
                },
              },
            ],
          },
        };
      }).toList();

      final res = await http
          .post(
            Uri.parse('https://api.notion.com/v1/pages'),
            headers: _headers(token),
            body: jsonEncode({
              'parent': {'database_id': dbId},
              'properties': {
                'Name': {
                  'title': [
                    {
                      'text': {'content': 'جورنال ساعتي — $dateKey'},
                    },
                  ],
                },
              },
              'children': children,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return NotionSyncResult(
          true,
          'تم إرسال ${dayEntries.length} ساعات إلى Notion بنجاح ✓',
        );
      }
      return NotionSyncResult(
        false,
        'فشل الإرسال إلى Notion (${res.statusCode}). تأكد من مشاركة الـ Database مع الـ Integration.',
      );
    } catch (e) {
      return NotionSyncResult(false, 'تعذر الاتصال بـ Notion: $e');
    }
  }

  /// Bidirectional Last-Write-Wins sync between Saaty goals/milestones and a
  /// Notion database.
  ///
  /// Uses [AppSettings.notionTasksDatabaseId] when set, falling back to
  /// [AppSettings.notionDatabaseId]. Automatically inspects database schema so
  /// optional columns (`Done`/`Status`, `Due`, `Priority`, `Project`, `Tags`,
  /// `SaatyID`) are synced when present and skipped cleanly when absent.
  static Future<NotionTwoWaySyncResult> syncGoalsAndTasksTwoWay({
    required AppSettings settings,
    required List<Goal> goals,
    http.Client? client,
  }) async {
    final token = settings.notionToken.trim();
    final tasksDbId = settings.notionTasksDatabaseId.trim();
    final dbId = tasksDbId.isNotEmpty
        ? tasksDbId
        : settings.notionDatabaseId.trim();
    if (token.isEmpty || dbId.isEmpty) {
      return const NotionTwoWaySyncResult(
        ok: false,
        message: 'أضف Notion Token ومعرّف قاعدة البيانات من الإعدادات أولاً.',
      );
    }

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    final headers = _headers(token);

    try {
      // 1. Inspect database schema to discover property names safely.
      final dbRes = await httpClient
          .get(
            Uri.parse('https://api.notion.com/v1/databases/$dbId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 15));
      if (dbRes.statusCode < 200 || dbRes.statusCode >= 300) {
        return NotionTwoWaySyncResult(
          ok: false,
          message:
              'تعذّر قراءة قاعدة بيانات Notion (${dbRes.statusCode}). تأكد من مشاركتها مع الـ Integration.',
        );
      }
      final dbJson = jsonDecode(dbRes.body) as Map<String, dynamic>;
      final schema = _NotionDbSchema.fromDatabaseJson(dbJson);

      // 2. Query pages currently in the database.
      final queryRes = await httpClient
          .post(
            Uri.parse('https://api.notion.com/v1/databases/$dbId/query'),
            headers: headers,
            body: jsonEncode({'page_size': 100}),
          )
          .timeout(const Duration(seconds: 15));
      if (queryRes.statusCode < 200 || queryRes.statusCode >= 300) {
        return NotionTwoWaySyncResult(
          ok: false,
          message: 'تعذّر جلب المهام من Notion (${queryRes.statusCode}).',
        );
      }
      final queryJson = jsonDecode(queryRes.body) as Map<String, dynamic>;
      final rawResults = queryJson['results'];
      final remotePages = <_RemoteNotionPage>[];
      if (rawResults is List) {
        for (final item in rawResults) {
          if (item is! Map) continue;
          final parsed = _parseRemotePage(
            Map<String, dynamic>.from(item),
            schema,
          );
          if (parsed != null && parsed.title.isNotEmpty) {
            remotePages.add(parsed);
          }
        }
      }

      // Mutable working copy of live goals.
      final workingGoals = [
        for (final g in goals)
          if (!g.isDeleted) g,
      ];
      final localUpdatedAtByGoalId = <String, int>{
        for (final g in workingGoals) g.id: g.updatedAt,
      };
      final changedGoalIds = <String>{};
      final matchedGoalIds = <String>{};
      final pulledGoalIds = <String>{};
      final pulledMilestoneIds = <String>{};
      final remoteByGoalId = <String, _RemoteNotionPage>{};
      final remoteByMilestoneId = <String, _RemoteNotionPage>{};

      var pulledCount = 0;
      var updatedCount = 0;
      var pushedCount = 0;

      // 3. Pull (Notion -> Saaty) using LWW on last_edited_time vs updatedAt.
      for (final page in remotePages) {
        final goalIdx = _findMatchingGoalIndex(workingGoals, page);
        if (goalIdx >= 0) {
          final g = workingGoals[goalIdx];
          matchedGoalIds.add(g.id);
          remoteByGoalId[g.id] = page;
          if (page.lastEditedMs > g.updatedAt) {
            workingGoals[goalIdx] = g.copyWith(
              title: page.title,
              deadline: page.dueDate ?? g.deadline,
              project: page.project ?? g.project,
              tags: page.tags.isNotEmpty ? page.tags : g.tags,
              updatedAt: page.lastEditedMs,
            );
            changedGoalIds.add(g.id);
            pulledGoalIds.add(g.id);
            updatedCount++;
          }
          continue;
        }

        final msMatch = _findMatchingMilestone(workingGoals, page);
        if (msMatch != null) {
          final (gIdx, mIdx) = msMatch;
          final g = workingGoals[gIdx];
          final m = g.milestones[mIdx];
          remoteByMilestoneId[m.id] = page;
          if (page.lastEditedMs > (localUpdatedAtByGoalId[g.id] ?? g.updatedAt)) {
            final nextMs = List<GoalMilestone>.of(g.milestones);
            nextMs[mIdx] = m.copyWith(
              text: page.title,
              done: page.done ?? m.done,
              dueDate: page.dueDate ?? m.dueDate,
              priority: page.priority ?? m.priority,
            );
            workingGoals[gIdx] = g.copyWith(
              milestones: nextMs,
              updatedAt: page.lastEditedMs > g.updatedAt
                  ? page.lastEditedMs
                  : g.updatedAt,
            );
            changedGoalIds.add(g.id);
            pulledMilestoneIds.add(m.id);
            updatedCount++;
          }
          continue;
        }

        // Unmatched Notion page -> pull into matching project goal or Notion inbox goal.
        final targetIdx = _ensureTargetGoalForImport(
          workingGoals,
          project: page.project,
          updatedAt: page.lastEditedMs,
        );
        final targetGoal = workingGoals[targetIdx];
        final msId = 'notion_${page.pageId.replaceAll('-', '')}';
        final imported = GoalMilestone(
          id: msId,
          goalId: targetGoal.id,
          text: page.title,
          done: page.done ?? false,
          dueDate: page.dueDate,
          priority: page.priority,
        );
        remoteByMilestoneId[msId] = page;
        pulledMilestoneIds.add(msId);
        workingGoals[targetIdx] = targetGoal.copyWith(
          milestones: [...targetGoal.milestones, imported],
          tags: page.tags.isNotEmpty
              ? Goal.parseTags([...targetGoal.tags, ...page.tags])
              : targetGoal.tags,
          updatedAt: page.lastEditedMs > targetGoal.updatedAt
              ? page.lastEditedMs
              : targetGoal.updatedAt,
        );
        changedGoalIds.add(targetGoal.id);
        pulledCount++;
      }

      // 4. Push (Saaty -> Notion) for new or newer local goals & milestones.
      for (final g in workingGoals) {
        final preSyncUpdatedAt = localUpdatedAtByGoalId[g.id] ?? 0;
        final existingPage = remoteByGoalId[g.id];
        if (existingPage != null) {
          if (!pulledGoalIds.contains(g.id) &&
              preSyncUpdatedAt > existingPage.lastEditedMs) {
            final props = _buildPropertiesForGoal(g, schema);
            final patchRes = await httpClient
                .patch(
                  Uri.parse('https://api.notion.com/v1/pages/${existingPage.pageId}'),
                  headers: headers,
                  body: jsonEncode({'properties': props}),
                )
                .timeout(const Duration(seconds: 15));
            if (patchRes.statusCode >= 200 && patchRes.statusCode < 300) {
              updatedCount++;
            }
          }
        } else if (!matchedGoalIds.contains(g.id) &&
            g.id != _inboxGoalId &&
            !remoteByMilestoneId.keys.any(
              (msId) => g.milestones.any((m) => m.id == msId),
            )) {
          final props = _buildPropertiesForGoal(g, schema);
          final children = [
            for (final m in g.milestones)
              {
                'object': 'block',
                'type': 'to_do',
                'to_do': {
                  'checked': m.done,
                  'rich_text': [
                    {
                      'type': 'text',
                      'text': {'content': m.text},
                    },
                  ],
                },
              },
          ];
          final createRes = await httpClient
              .post(
                Uri.parse('https://api.notion.com/v1/pages'),
                headers: headers,
                body: jsonEncode({
                  'parent': {'database_id': dbId},
                  'properties': props,
                  if (children.isNotEmpty) 'children': children,
                }),
              )
              .timeout(const Duration(seconds: 15));
          if (createRes.statusCode >= 200 && createRes.statusCode < 300) {
            pushedCount++;
          }
        }

        // Also update any milestone pages that were linked from Notion and changed locally.
        for (final m in g.milestones) {
          final linkedPage = remoteByMilestoneId[m.id];
          if (linkedPage != null &&
              !pulledMilestoneIds.contains(m.id) &&
              preSyncUpdatedAt > linkedPage.lastEditedMs) {
            final props = _buildPropertiesForMilestone(g, m, schema);
            final patchRes = await httpClient
                .patch(
                  Uri.parse('https://api.notion.com/v1/pages/${linkedPage.pageId}'),
                  headers: headers,
                  body: jsonEncode({'properties': props}),
                )
                .timeout(const Duration(seconds: 15));
            if (patchRes.statusCode >= 200 && patchRes.statusCode < 300) {
              updatedCount++;
            }
          }
        }
      }

      final updatedGoals = [
        for (final g in workingGoals)
          if (changedGoalIds.contains(g.id)) g,
      ];

      return NotionTwoWaySyncResult(
        ok: true,
        updatedGoals: updatedGoals,
        pulledCount: pulledCount,
        pushedCount: pushedCount,
        updatedCount: updatedCount,
        message:
            'اكتملت مزامنة Notion ⇄ (استيراد: $pulledCount • إرسال: $pushedCount • تحديث: $updatedCount)',
      );
    } catch (e) {
      return NotionTwoWaySyncResult(
        ok: false,
        message: 'تعذرت مزامنة Notion: $e',
      );
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  static int _findMatchingGoalIndex(List<Goal> goals, _RemoteNotionPage page) {
    if (page.saatyId != null && page.saatyId!.isNotEmpty) {
      final byId = goals.indexWhere((g) => g.id == page.saatyId);
      if (byId >= 0) return byId;
    }
    final lowerTitle = page.title.toLowerCase();
    return goals.indexWhere((g) => g.title.trim().toLowerCase() == lowerTitle);
  }

  static (int, int)? _findMatchingMilestone(
    List<Goal> goals,
    _RemoteNotionPage page,
  ) {
    final deterministicId = 'notion_${page.pageId.replaceAll('-', '')}';
    final lowerTitle = page.title.toLowerCase();
    for (var gi = 0; gi < goals.length; gi++) {
      final ms = goals[gi].milestones;
      for (var mi = 0; mi < ms.length; mi++) {
        final m = ms[mi];
        if (m.id == deterministicId ||
            (page.saatyId != null && m.id == page.saatyId) ||
            m.text.trim().toLowerCase() == lowerTitle) {
          return (gi, mi);
        }
      }
    }
    return null;
  }

  static int _ensureTargetGoalForImport(
    List<Goal> goals, {
    required String? project,
    required int updatedAt,
  }) {
    if (project != null && project.isNotEmpty) {
      final byProject = goals.indexWhere(
        (g) => g.project?.toLowerCase() == project.toLowerCase(),
      );
      if (byProject >= 0) return byProject;
    }
    final inboxIdx = goals.indexWhere((g) => g.id == _inboxGoalId);
    if (inboxIdx >= 0) return inboxIdx;
    goals.add(
      Goal(
        id: _inboxGoalId,
        title: 'مهام Notion',
        category: 'عمل',
        targetHours: 10,
        project: project,
        updatedAt: updatedAt,
      ),
    );
    return goals.length - 1;
  }

  static _RemoteNotionPage? _parseRemotePage(
    Map<String, dynamic> page,
    _NotionDbSchema schema,
  ) {
    final pageId = page['id']?.toString() ?? '';
    if (pageId.isEmpty) return null;
    final editedIso = page['last_edited_time']?.toString() ?? '';
    final lastEditedMs = DateTime.tryParse(editedIso)?.millisecondsSinceEpoch ?? 0;
    final props = page['properties'];
    if (props is! Map) return null;

    String readPlainText(Object? prop) {
      if (prop is! Map) return '';
      final list = prop['title'] ?? prop['rich_text'];
      if (list is! List) return '';
      return list
          .whereType<Map>()
          .map((t) => t['plain_text']?.toString() ?? '')
          .join()
          .trim();
    }

    final title = readPlainText(props[schema.titleProp]);
    if (title.isEmpty) return null;

    bool? done;
    if (schema.doneProp != null) {
      final raw = props[schema.doneProp];
      if (raw is Map) {
        if (schema.doneType == 'checkbox') {
          done = raw['checkbox'] as bool?;
        } else if (schema.doneType == 'status') {
          final statusName = (raw['status']?['name']?.toString() ?? '').toLowerCase();
          if (statusName.contains('done') ||
              statusName.contains('complete') ||
              statusName.contains('مكتمل')) {
            done = true;
          } else if (statusName.isNotEmpty) {
            done = false;
          }
        }
      }
    }

    String? dueDate;
    if (schema.dueProp != null) {
      final start = props[schema.dueProp]?['date']?['start']?.toString();
      if (start != null && start.length >= 10) {
        dueDate = start.substring(0, 10);
      }
    }

    int? priority;
    if (schema.priorityProp != null) {
      final pName = props[schema.priorityProp]?['select']?['name']?.toString() ?? '';
      final m = RegExp(r'[1-4]').firstMatch(pName);
      if (m != null) priority = int.tryParse(m.group(0)!);
    }

    String? project;
    if (schema.projectProp != null) {
      final raw = props[schema.projectProp];
      if (schema.projectType == 'select') {
        project = Goal.parseProject(raw?['select']?['name']);
      } else {
        project = Goal.parseProject(readPlainText(raw));
      }
    }

    final tags = <String>[];
    if (schema.tagsProp != null) {
      final multi = props[schema.tagsProp]?['multi_select'];
      if (multi is List) {
        for (final item in multi) {
          if (item is Map && item['name'] != null) {
            tags.add(item['name'].toString());
          }
        }
      }
    }

    final saatyId = schema.saatyIdProp != null
        ? readPlainText(props[schema.saatyIdProp])
        : null;

    return _RemoteNotionPage(
      pageId: pageId,
      lastEditedMs: lastEditedMs,
      title: title,
      done: done,
      dueDate: dueDate,
      priority: priority,
      project: project,
      tags: Goal.parseTags(tags),
      saatyId: (saatyId == null || saatyId.isEmpty) ? null : saatyId,
    );
  }

  static Map<String, dynamic> _buildPropertiesForGoal(
    Goal g,
    _NotionDbSchema schema,
  ) {
    final props = <String, dynamic>{
      schema.titleProp: {
        'title': [
          {
            'text': {'content': g.title},
          },
        ],
      },
    };
    if (schema.doneProp != null && schema.doneType == 'checkbox') {
      props[schema.doneProp!] = {'checkbox': g.progressPercent >= 100};
    }
    if (schema.dueProp != null && g.deadline != null && g.deadline!.isNotEmpty) {
      props[schema.dueProp!] = {
        'date': {'start': g.deadline},
      };
    }
    if (schema.projectProp != null && g.project != null) {
      if (schema.projectType == 'select') {
        props[schema.projectProp!] = {
          'select': {'name': g.project},
        };
      } else {
        props[schema.projectProp!] = {
          'rich_text': [
            {
              'text': {'content': g.project},
            },
          ],
        };
      }
    }
    if (schema.tagsProp != null && g.tags.isNotEmpty) {
      props[schema.tagsProp!] = {
        'multi_select': [
          for (final t in g.tags) {'name': t},
        ],
      };
    }
    if (schema.saatyIdProp != null) {
      props[schema.saatyIdProp!] = {
        'rich_text': [
          {
            'text': {'content': g.id},
          },
        ],
      };
    }
    return props;
  }

  static Map<String, dynamic> _buildPropertiesForMilestone(
    Goal g,
    GoalMilestone m,
    _NotionDbSchema schema,
  ) {
    final props = <String, dynamic>{
      schema.titleProp: {
        'title': [
          {
            'text': {'content': m.text},
          },
        ],
      },
    };
    if (schema.doneProp != null && schema.doneType == 'checkbox') {
      props[schema.doneProp!] = {'checkbox': m.done};
    }
    if (schema.dueProp != null && m.dueDate != null && m.dueDate!.isNotEmpty) {
      props[schema.dueProp!] = {
        'date': {'start': m.dueDate},
      };
    }
    if (schema.priorityProp != null && m.priority != null) {
      props[schema.priorityProp!] = {
        'select': {'name': 'P${m.priority}'},
      };
    }
    if (schema.projectProp != null && g.project != null) {
      if (schema.projectType == 'select') {
        props[schema.projectProp!] = {
          'select': {'name': g.project},
        };
      } else {
        props[schema.projectProp!] = {
          'rich_text': [
            {
              'text': {'content': g.project},
            },
          ],
        };
      }
    }
    if (schema.saatyIdProp != null) {
      props[schema.saatyIdProp!] = {
        'rich_text': [
          {
            'text': {'content': m.id},
          },
        ],
      };
    }
    return props;
  }
}
