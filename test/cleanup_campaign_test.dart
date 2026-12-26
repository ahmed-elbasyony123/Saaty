import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saaty_journal/app/app_deep_link_router.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/models/date_keys.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/eisenhower_screen.dart';
import 'package:saaty_journal/screens/home_screen.dart';
import 'package:saaty_journal/screens/onboarding_screen.dart';
import 'package:saaty_journal/services/active_session_service.dart';
import 'package:saaty_journal/services/ai_reflection_service.dart';
import 'package:saaty_journal/services/achievement_service.dart';
import 'package:saaty_journal/services/arabic_quick_add_parser.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';
import 'package:saaty_journal/services/database_encryption.dart';
import 'package:saaty_journal/services/focus_room_service.dart';
import 'package:saaty_journal/services/notion_service.dart';
import 'package:saaty_journal/services/pomodoro_service.dart';
import 'package:saaty_journal/services/security_service.dart';
import 'package:saaty_journal/services/settings_service.dart';
import 'package:saaty_journal/services/social_league_service.dart';
import 'package:saaty_journal/services/streak_service.dart';
import 'package:saaty_journal/services/update_check_service.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:saaty_journal/state/app_session_state.dart';
import 'package:saaty_journal/state/coordinators/journal_goals_controller.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/state/session_hooks.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/widgets/app_tour_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Security & Privacy cleanup regressions', () {
    test('SettingsService strips Notion secrets from prefs and migrates them to SecureSecretStore', () async {
      SharedPreferences.setMockInitialValues({
        'saaty_settings_v2': jsonEncode({
          'syncUserId': 'u_test123',
          'notionToken': 'secret_notion_abc',
          'notionDatabaseId': 'db_12345',
        }),
      });
      final secrets = InMemorySecretStore();
      final service = SettingsService(secrets: secrets);

      final loaded = await service.loadSettings();
      expect(loaded.notionToken, 'secret_notion_abc');
      expect(loaded.notionDatabaseId, 'db_12345');
      expect(await secrets.read(SecretKeys.notionToken), 'secret_notion_abc');
      expect(await secrets.read(SecretKeys.notionDatabaseId), 'db_12345');

      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(prefs.getString('saaty_settings_v2')!) as Map<String, dynamic>;
      expect(raw.containsKey('notionToken'), isFalse);
      expect(raw.containsKey('notionDatabaseId'), isFalse);

      final encoded = jsonDecode(SettingsService.encodeForPrefs(loaded)) as Map<String, dynamic>;
      expect(encoded.containsKey('e2eePassphrase'), isFalse);
      expect(encoded.containsKey('notionToken'), isFalse);
      expect(encoded.containsKey('notionDatabaseId'), isFalse);
    });

    test('AiReflectionService stays local when e2eeEnabled is true', () async {
      final now = DateTime.now();
      final entries = List<JournalEntry>.generate(
        8,
        (i) => JournalEntry(
          id: 'e_$i',
          date: dateKeyOfLocalDay(addLocalDays(now, -(i % 4))),
          hour: 9 + (i % 3),
          text: 'ملاحظة سرية رقم $i',
          category: 'عمل',
          mood: 'مركز 🔥',
        ),
      );
      final settings = AppSettings(
        e2eeEnabled: true,
        e2eePassphrase: 'strong-passphrase-value',
        // Even with a bogus Supabase URL, E2EE must never attempt a cloud call.
        supabaseUrl: 'https://invalid.example.invalid',
        supabaseAnonKey: 'sb_publishable_fake',
      );

      final reflection = await AiReflectionService.generate(
        settings: settings,
        entries: entries,
        goals: const [],
      );
      expect(reflection.fromCloudAi, isFalse);
    });

    test('UpdateCheckService.isTrustedUpdateUrl accepts only trusted GitHub HTTPS URLs', () {
      expect(
        UpdateCheckService.isTrustedUpdateUrl(
          'https://github.com/ahmed-elbasyony123/Saaty/releases/tag/v1.8.6',
          repo: 'ahmed-elbasyony123/Saaty',
        ),
        isTrue,
      );
      expect(
        UpdateCheckService.isTrustedUpdateUrl(
          'https://objects.githubusercontent.com/some/asset.exe',
          repo: 'ahmed-elbasyony123/Saaty',
        ),
        isTrue,
      );
      expect(
        UpdateCheckService.isTrustedUpdateUrl(
          'http://github.com/ahmed-elbasyony123/Saaty/releases/tag/v1.8.6',
          repo: 'ahmed-elbasyony123/Saaty',
        ),
        isFalse,
      );
      expect(
        UpdateCheckService.isTrustedUpdateUrl(
          'file:///C:/Windows/System32/cmd.exe',
          repo: 'ahmed-elbasyony123/Saaty',
        ),
        isFalse,
      );
      expect(
        UpdateCheckService.isTrustedUpdateUrl(
          'https://evil.example.com/Saaty-Windows-Setup.exe',
          repo: 'ahmed-elbasyony123/Saaty',
        ),
        isFalse,
      );
    });

    test('SupabaseActiveSessionRealtime.toRealtimeWsUrl rejects cleartext http', () {
      expect(
        SupabaseActiveSessionRealtime.toRealtimeWsUrl('http://example.supabase.co'),
        isNull,
      );
      expect(
        SupabaseActiveSessionRealtime.toRealtimeWsUrl('https://example.supabase.co/'),
        'wss://example.supabase.co/realtime/v1',
      );
    });

    test('AppDeepLinkRouter.extractFocusRoomCode validates code format', () {
      expect(
        AppDeepLinkRouter.extractFocusRoomCode(Uri.parse('saaty://room/ROOM-AB12CD34')),
        'ROOM-AB12CD34',
      );
      expect(
        AppDeepLinkRouter.extractFocusRoomCode(Uri.parse('saaty://room/a')),
        isNull,
      );
      expect(
        AppDeepLinkRouter.extractFocusRoomCode(Uri.parse('saaty://room/bad%20code!')),
        isNull,
      );
    });

    test('SecurityService.decryptText rejects malformed v3/v2 salt and IV lengths', () {
      final shortB64 = base64.encode(List<int>.filled(4, 1));
      final cipherB64 = base64.encode(List<int>.filled(16, 2));
      final tagB64 = base64.encode(List<int>.filled(32, 3));

      expect(
        SecurityService.decryptText(
          'ENC3::20000:$shortB64:$cipherB64:$cipherB64:$tagB64',
          'passphrase',
        ),
        SecurityService.failedDecryptMessage,
      );
      expect(
        SecurityService.decryptText(
          'ENC2::$shortB64:$cipherB64:$cipherB64',
          'passphrase',
        ),
        SecurityService.failedDecryptMessage,
      );
    });
  });

  group('DST-safe calendar helpers', () {
    test('date_keys helpers compute Monday weeks and calendar days cleanly', () {
      final sat = DateTime(2026, 4, 25); // Egypt DST spring-forward weekend
      expect(dateKeyOfLocalDay(addLocalDays(sat, 1)), '2026-04-26');
      expect(dateKeyOfLocalDay(mondayOfLocalWeek(sat)), '2026-04-20');
      expect(weekStartDateKey(sat), '2026-04-20');
      expect(dateKeyToLocalMidnight('2026-02-30'), isNull);
      expect(dateKeyToLocalMidnight('2026-04-25'), DateTime(2026, 4, 25));
    });

    test('buildHabitWeek produces 7 distinct consecutive dates across DST', () {
      final habit = Habit(id: 'h1', name: 'قراءة');
      final week = buildHabitWeek(
        habit: habit,
        checkins: const [],
        now: DateTime(2026, 10, 30), // Egypt DST fall-back week
      );
      final keys = week.days.map((d) => d.dateKey).toList();
      expect(keys.toSet().length, 7);
      expect(keys.first, '2026-10-26');
      expect(keys.last, '2026-11-01');
    });

    test('ArabicQuickAddParser resolves tomorrow cleanly on DST fall-back day', () {
      final parsed = ArabicQuickAddParser().parse(
        'مراجعة بكره',
        now: DateTime(2026, 10, 29, 23, 30),
      );
      expect(parsed.date, '2026-10-30');
    });

    test('ArabicQuickAddParser extracts explicit priority without eating ordinary words', () {
      final parser = ArabicQuickAddParser();
      final now = DateTime(2026, 12, 26, 10, 0);

      final p1 = parser.parse('مراجعة التقرير P1', now: now);
      expect(p1.priority, 1);
      expect(p1.cleanTitle, 'مراجعة التقرير');

      final bang2 = parser.parse('تسليم المشروع !2 بكره', now: now);
      expect(bang2.priority, 2);
      expect(bang2.date, '2026-12-27');
      expect(bang2.cleanTitle, 'تسليم المشروع');

      final urgent = parser.parse('إرسال الإيميل عاجل', now: now);
      expect(urgent.priority, 1);
      expect(urgent.cleanTitle, 'إرسال الإيميل');

      final ordinary = parser.parse('مهمة بكرة', now: now);
      expect(ordinary.priority, isNull);
      expect(ordinary.cleanTitle, 'مهمة');
    });
  });

  group('Copy & leaderboard fixes', () {
    test('total focus achievement replaces old tier-1 label', () {
      final summary = StreakService.compute(
        entries: const [],
        goals: const [],
        totalPomodoros: 0,
        bonusXp: 0,
      );
      final list = AchievementService.compute(
        summary: summary,
        settings: AppSettings(),
        entries: const [],
        goals: const [],
        pomodoroSessions: const [],
        claimedKeys: const {},
      );
      final deep = list.firstWhere((a) => a.id == 'deep_minutes');
      expect(deep.tiers.first.customTitle, 'انطلاقة قوية');
      expect(deep.description.contains('طير حديد'), isFalse);
      expect(deep.description.contains('انطلاقة قوية'), isTrue);
    });

    test('SocialLeagueService avoids publishing placeholder أنت name', () {
      expect(SocialLeagueService.publicDisplayName(''), 'مستخدم ساعتي');
      expect(SocialLeagueService.publicDisplayName('أنت'), 'مستخدم ساعتي');
      expect(SocialLeagueService.publicDisplayName('أحمد'), 'أحمد');
    });
  });

  group('Onboarding & App Tour upgrades', () {
    testWidgets('OnboardingScreen restores cloud name and schedule after sync update', (tester) async {
      SharedPreferences.setMockInitialValues({});
      AppSettings? completed;

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OnboardingScreen(
              initialSettings: AppSettings(),
              onCompleted: (s) => completed = s,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // User types a temporary different name on Step 0 before signing in.
      await tester.enterText(find.byType(TextField).first, 'اسم مؤقت');
      await tester.pump();

      // Simulate signing in and cloud sync pulling the existing account profile.
      final cloudSynced = AppSettings(
        displayName: 'أحمد البسيوني',
        checkinIntervalHours: 2,
        startHour: 9,
        endHour: 22,
        lastCloudSyncAt: 1700000001000,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OnboardingScreen(
              initialSettings: cloudSynced,
              onCompleted: (s) => completed = s,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('أحمد البسيوني'), findsWidgets);
      expect(find.text('تم استعادة اسم وإعدادات حسابك من السحابة ✓'), findsOneWidget);

      // Step through to finish and confirm cloud name & interval were preserved.
      await tester.tap(find.text('التالي'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('التالي'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('التالي'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('ابدأ الآن 🚀'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(completed, isNotNull);
      expect(completed!.displayName, 'أحمد البسيوني');
      expect(completed!.checkinIntervalHours, 2);
      expect(completed!.startHour, 9);
      expect(completed!.endHour, 22);
    });

    for (final size in [const Size(360, 780), const Size(1280, 800)]) {
      testWidgets('AppTourOverlay navigates all 9 steps cleanly at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var finished = false;
        final tabs = <int>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Stack(
                  children: [
                    AppTourOverlay(
                      onSwitchTab: tabs.add,
                      onFinished: () => finished = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('جولة ساعتي (1 من 9)'), findsOneWidget);

        // Navigate through all 9 steps and confirm the XP breakdown step appears.
        var sawXpStep = false;
        for (var step = 1; step < 9; step++) {
          await tester.tap(find.text('التالي'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 260));
          expect(find.text('جولة ساعتي (${step + 1} من 9)'), findsOneWidget);
          if (find.text('إزاي تكسب XP وتعلى مستواك؟ ⚡').evaluate().isNotEmpty) {
            sawXpStep = true;
            expect(find.textContaining('2 XP/دقيقة'), findsOneWidget);
            expect(find.textContaining('+15 XP'), findsOneWidget);
            expect(find.textContaining('+50 XP'), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        }
        expect(sawXpStep, isTrue);

        await tester.tap(find.text('ابدأ الاستخدام 🚀'));
        await tester.pump();
        expect(finished, isTrue);
        expect(tabs, isNotEmpty);
      });
    }
  });

  group('Batch C: Goal Projects & Tags, Notion 2-Way Sync, Eisenhower Matrix', () {
    test('Goal project & tags round-trip through DB and Cloud JSON', () {
      final original = Goal(
        id: 'g_proj_1',
        title: 'إطلاق تطبيق ساعتي',
        category: 'عمل',
        targetHours: 40,
        project: '  إطلاق النسخة 2  ',
        tags: const ['تطوير', '#موبايل', 'تطوير', '  '],
        updatedAt: 1700000005000,
      );

      expect(original.project, 'إطلاق النسخة 2');
      expect(original.tags, ['تطوير', 'موبايل']);

      final fromDb = Goal.fromDbMap(original.toDbMap());
      expect(fromDb.project, 'إطلاق النسخة 2');
      expect(fromDb.tags, ['تطوير', 'موبايل']);

      final fromCloud = CloudSyncService.goalFromRemote(
        original.toCloudJson(userId: 'u_1'),
      );
      expect(fromCloud.project, 'إطلاق النسخة 2');
      expect(fromCloud.tags, ['تطوير', 'موبايل']);

      final fromLegacyString = CloudSyncService.goalFromRemote({
        'id': 'g_legacy',
        'title': 'هدف قديم',
        'project': '',
        'tags_json': jsonEncode(['دراسة', 'تركيز']),
      });
      expect(fromLegacyString.project, isNull);
      expect(fromLegacyString.tags, ['دراسة', 'تركيز']);
    });

    test('NotionService.syncGoalsAndTasksTwoWay pulls, updates (LWW), and pushes', () async {
      final requests = <String>[];
      final postedBodies = <Map<String, dynamic>>[];
      final patchedBodies = <Map<String, dynamic>>[];

      final mockClient = MockClient((req) async {
        requests.add('${req.method} ${req.url.path}');
        final utf8Headers = const {
          'content-type': 'application/json; charset=utf-8',
        };
        if (req.method == 'GET' && req.url.path == '/v1/databases/db_tasks') {
          return http.Response(
            jsonEncode({
              'properties': {
                'Name': {'type': 'title'},
                'Done': {'type': 'checkbox'},
                'Due': {'type': 'date'},
                'Priority': {'type': 'select'},
                'Project': {'type': 'select'},
                'Tags': {'type': 'multi_select'},
                'SaatyID': {'type': 'rich_text'},
              },
            }),
            200,
            headers: utf8Headers,
          );
        }
        if (req.method == 'POST' && req.url.path == '/v1/databases/db_tasks/query') {
          return http.Response(
            jsonEncode({
              'results': [
                // 1. Newer remote milestone matched by SaatyID -> updates local.
                {
                  'id': 'page-ms-1',
                  'last_edited_time': '2026-12-26T12:00:00.000Z',
                  'properties': {
                    'Name': {
                      'title': [
                        {'plain_text': 'مراجعة الواجهة المحدّثة'},
                      ],
                    },
                    'Done': {'checkbox': true},
                    'Due': {
                      'date': {'start': '2026-12-30'},
                    },
                    'Priority': {
                      'select': {'name': 'P1'},
                    },
                    'Project': {
                      'select': {'name': 'المشروع أ'},
                    },
                    'Tags': {
                      'multi_select': [
                        {'name': 'تصميم'},
                      ],
                    },
                    'SaatyID': {
                      'rich_text': [
                        {'plain_text': 'ms_existing'},
                      ],
                    },
                  },
                },
                // 2. Unmatched remote task -> pulled into matching project goal.
                {
                  'id': 'page-new-2',
                  'last_edited_time': '2026-12-26T13:00:00.000Z',
                  'properties': {
                    'Name': {
                      'title': [
                        {'plain_text': 'مهمة قادمة من Notion'},
                      ],
                    },
                    'Done': {'checkbox': false},
                    'Due': {
                      'date': {'start': '2026-12-28'},
                    },
                    'Priority': {
                      'select': {'name': 'P2'},
                    },
                    'Project': {
                      'select': {'name': 'المشروع أ'},
                    },
                    'Tags': {
                      'multi_select': [
                        {'name': 'تخطيط'},
                      ],
                    },
                  },
                },
                // 3. Older remote goal page -> local is newer so Saaty patches Notion.
                {
                  'id': 'page-goal-old',
                  'last_edited_time': '2026-12-20T10:00:00.000Z',
                  'properties': {
                    'Name': {
                      'title': [
                        {'plain_text': 'هدف محلي أحدث'},
                      ],
                    },
                    'SaatyID': {
                      'rich_text': [
                        {'plain_text': 'g_newer_local'},
                      ],
                    },
                  },
                },
              ],
            }),
            200,
            headers: utf8Headers,
          );
        }
        if (req.method == 'POST' && req.url.path == '/v1/pages') {
          postedBodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'id': 'created-page'}),
            200,
            headers: utf8Headers,
          );
        }
        if (req.method == 'PATCH' && req.url.path.startsWith('/v1/pages/')) {
          patchedBodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'id': 'patched-page'}),
            200,
            headers: utf8Headers,
          );
        }
        return http.Response('{}', 404, headers: utf8Headers);
      });

      final olderMs = DateTime.parse('2026-12-26T09:00:00.000Z').millisecondsSinceEpoch;
      final newerMs = DateTime.parse('2026-12-26T15:00:00.000Z').millisecondsSinceEpoch;

      final localGoals = [
        Goal(
          id: 'g_proj_a',
          title: 'تطوير المنتج',
          category: 'عمل',
          targetHours: 20,
          project: 'المشروع أ',
          tags: const ['أساسي'],
          updatedAt: olderMs,
          milestones: [
            GoalMilestone(
              id: 'ms_existing',
              goalId: 'g_proj_a',
              text: 'مراجعة الواجهة',
              done: false,
            ),
          ],
        ),
        Goal(
          id: 'g_newer_local',
          title: 'هدف محلي أحدث',
          category: 'دراسة',
          targetHours: 10,
          project: 'بحث',
          updatedAt: newerMs,
        ),
        Goal(
          id: 'g_push_only',
          title: 'هدف جديد يُرسل لـ Notion',
          category: 'شخصي',
          targetHours: 5,
          tags: const ['عاجل'],
          updatedAt: newerMs,
        ),
      ];

      final res = await NotionService.syncGoalsAndTasksTwoWay(
        settings: AppSettings(
          notionToken: 'ntn_test_token',
          notionTasksDatabaseId: 'db_tasks',
        ),
        goals: localGoals,
        client: mockClient,
      );

      expect(res.ok, isTrue);
      expect(res.pulledCount, 1);
      expect(res.pushedCount, 1);
      // 1 pulled LWW update (ms_existing) + 1 pushed LWW PATCH (g_newer_local)
      expect(res.updatedCount, 2);

      final updatedProjA = res.updatedGoals.firstWhere((g) => g.id == 'g_proj_a');
      final existingMs = updatedProjA.milestones.firstWhere((m) => m.id == 'ms_existing');
      expect(existingMs.text, 'مراجعة الواجهة المحدّثة');
      expect(existingMs.done, isTrue);
      expect(existingMs.priority, 1);
      expect(
        updatedProjA.milestones.any((m) => m.text == 'مهمة قادمة من Notion'),
        isTrue,
      );
      expect(updatedProjA.tags, contains('تخطيط'));

      expect(postedBodies.length, 1);
      expect(
        postedBodies.first['properties']['Name']['title'][0]['text']['content'],
        'هدف جديد يُرسل لـ Notion',
      );
      expect(patchedBodies.length, 1);
      expect(
        patchedBodies.first['properties']['SaatyID']['rich_text'][0]['text']['content'],
        'g_newer_local',
      );
      expect(requests, contains('GET /v1/databases/db_tasks'));
    });

    test('classifyMilestoneForEisenhower covers all 4 quadrants', () {
      final now = DateTime(2026, 12, 26, 10, 0);

      expect(
        classifyMilestoneForEisenhower(
          GoalMilestone(id: '1', goalId: 'g', text: 'P1', priority: 1),
          now: now,
        ),
        EisenhowerQuadrant.doNow,
      );
      expect(
        classifyMilestoneForEisenhower(
          GoalMilestone(
            id: '2',
            goalId: 'g',
            text: 'P2 urgent',
            priority: 2,
            dueDate: '2026-12-27',
          ),
          now: now,
        ),
        EisenhowerQuadrant.doNow,
      );
      expect(
        classifyMilestoneForEisenhower(
          GoalMilestone(
            id: '3',
            goalId: 'g',
            text: 'P2 planned',
            priority: 2,
            dueDate: '2027-01-10',
          ),
          now: now,
        ),
        EisenhowerQuadrant.schedule,
      );
      expect(
        classifyMilestoneForEisenhower(
          GoalMilestone(id: '4', goalId: 'g', text: 'P3', priority: 3),
          now: now,
        ),
        EisenhowerQuadrant.delegate,
      );
      expect(
        classifyMilestoneForEisenhower(
          GoalMilestone(
            id: '5',
            goalId: 'g',
            text: 'No priority due soon',
            dueDate: '2026-12-26',
          ),
          now: now,
        ),
        EisenhowerQuadrant.delegate,
      );
      expect(
        classifyMilestoneForEisenhower(
          GoalMilestone(id: '6', goalId: 'g', text: 'P4', priority: 4),
          now: now,
        ),
        EisenhowerQuadrant.eliminate,
      );
      expect(
        classifyMilestoneForEisenhower(
          GoalMilestone(id: '7', goalId: 'g', text: 'Unranked no date'),
          now: now,
        ),
        EisenhowerQuadrant.eliminate,
      );
    });

    for (final size in [const Size(360, 780), const Size(1280, 800)]) {
      testWidgets('EisenhowerScreen renders cleanly at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final goals = [
          Goal(
            id: 'g1',
            title: 'مشروع التخرج',
            category: 'دراسة',
            targetHours: 30,
            milestones: [
              GoalMilestone(id: 'm1', goalId: 'g1', text: 'تسليم الملخص', priority: 1),
              GoalMilestone(id: 'm2', goalId: 'g1', text: 'تنظيم المراجع', priority: 2, dueDate: '2027-01-15'),
              GoalMilestone(id: 'm3', goalId: 'g1', text: 'الرد على البريد', priority: 3),
              GoalMilestone(id: 'm4', goalId: 'g1', text: 'ترتيب الأرشيف', priority: 4),
            ],
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: EisenhowerScreen(
                  goals: goals,
                  now: DateTime(2026, 12, 26, 10, 0),
                  onToggleMilestone: (_, __, ___) {},
                  onSetMilestonePriority: (_, __, ___) {},
                  onFocusGoal: (_) {},
                  onAddForQuadrant: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('مصفوفة أيزنهاور'), findsOneWidget);
        expect(find.textContaining('افعل الآن'), findsWidgets);
        expect(find.textContaining('خطّط له'), findsWidgets);
        expect(find.textContaining('فوّض / قلّص'), findsWidgets);
        expect(find.textContaining('لاحقاً / احذف'), findsWidgets);
        expect(find.text('تسليم الملخص'), findsOneWidget);
        if (find.byType(ListView).evaluate().isNotEmpty) {
          await tester.scrollUntilVisible(
            find.text('ترتيب الأرشيف'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('ترتيب الأرشيف'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('SnackBar floating island, break skip, and journal XP guard', () {
    testWidgets('Floating island SnackBar auto-dismisses even with accessibleNavigation=true', (tester) async {
      final deps = AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: InMemoryAppDataStore(),
        settings: InMemorySettingsStore(),
      );
      final controller = AppController(dependencies: deps);
      addTearDown(controller.dispose);

      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: controller.messengerKey,
          theme: buildDesktopTheme(brightness: Brightness.light),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(1280, 800),
              accessibleNavigation: true,
            ),
            child: Scaffold(
              body: Builder(
                builder: (ctx) {
                  captured = ctx;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );

      final barTheme = Theme.of(captured).snackBarTheme;
      expect(barTheme.behavior, SnackBarBehavior.floating);
      expect(barTheme.showCloseIcon, isTrue);

      controller.showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 200),
          content: const Text('تم حذف الساعة'),
          action: SnackBarAction(label: 'تراجع', onPressed: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('تم حذف الساعة'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 900));
      await tester.pumpAndSettle();
      expect(find.text('تم حذف الساعة'), findsNothing);
    });

    test('TimerSessionController.skipBreak returns cleanly to focus with 0 XP', () async {
      final data = InMemoryAppDataStore();
      final settingsStore = InMemorySettingsStore();
      final state = AppSessionState();
      state.settings = state.settings.copyWith(focusMinutes: 25, shortBreakMinutes: 5);
      final deps = AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      );
      final hooks = SessionHooks(
        onChanged: () {},
        refreshWidgets: () async {},
        showSnack: (_) {},
        showSnackBar: (_) {},
        scheduleCloudSync: () {},
        syncStreakRiskReminder: () async {},
        navigatorContext: () => null,
        updateSettings: (updated) async {
          state.settings = updated;
          await settingsStore.saveSettings(updated);
        },
        rescheduleReminders: () async {},
      );
      final timer = TimerSessionController(
        dependencies: deps,
        state: state,
        hooks: hooks,
      );
      addTearDown(timer.dispose);

      timer.timer.advanceTo(PomodoroPhase.shortBreak, 5 * 60);
      expect(timer.phase, PomodoroPhase.shortBreak);

      timer.skipBreak();
      expect(timer.phase, PomodoroPhase.focus);
      expect(timer.running, isFalse);
      expect(timer.remainingSec, 25 * 60);
      expect(state.pomodoroSessions, isEmpty);
    });

    testWidgets('HomeScreen desktop hides end button when idle and skips break without opening checkin', (tester) async {
      useDesktopWindow(tester);
      final data = InMemoryAppDataStore();
      final settingsStore = InMemorySettingsStore();
      final state = AppSessionState();
      state.settings = state.settings.copyWith(focusMinutes: 25, shortBreakMinutes: 5);
      final deps = AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      );
      AppDependencies.current = deps;
      final hooks = SessionHooks(
        onChanged: () {},
        refreshWidgets: () async {},
        showSnack: (_) {},
        showSnackBar: (_) {},
        scheduleCloudSync: () {},
        syncStreakRiskReminder: () async {},
        navigatorContext: () => null,
        updateSettings: (updated) async {
          state.settings = updated;
          await settingsStore.saveSettings(updated);
        },
        rescheduleReminders: () async {},
      );
      final session = TimerSessionController(
        dependencies: deps,
        state: state,
        hooks: hooks,
      );
      addTearDown(session.dispose);

      var checkinOpened = false;
      Widget buildHome() => desktopHost(
            HomeScreen(
              controller: session,
              settings: state.settings,
              entries: const [],
              goals: const [],
              todayCalendarEvents: const [],
              currentTask: 'مهمة اختبار',
              currentGoalId: null,
              focusMinutesToday: 0,
              pomodorosToday: 0,
              onTaskChanged: (_) {},
              onGoalChanged: (_) {},
              onOpenCheckin: ({
                int? hour,
                String? dateKey,
                String? prefillText,
                String? prefillGoalId,
              }) {
                checkinOpened = true;
              },
            ),
          );

      // Idle focus: neither end session nor skip break is shown.
      await tester.pumpWidget(buildHome());
      await tester.pump();
      expect(find.text('إنهاء الجلسة'), findsNothing);
      expect(find.text('تخطّي الراحة'), findsNothing);

      // During break: shows "تخطّي الراحة" and returns to focus without opening journal check-in.
      session.timer.advanceTo(PomodoroPhase.shortBreak, 5 * 60);
      await tester.pumpWidget(buildHome());
      await tester.pump();
      expect(find.text('تخطّي الراحة'), findsOneWidget);
      expect(find.text('إنهاء الجلسة'), findsNothing);

      await tester.tap(find.text('تخطّي الراحة'));
      await tester.pump();
      expect(session.phase, PomodoroPhase.focus);
      expect(checkinOpened, isFalse);
    });

    test('JournalGoalsController.saveEntry does not double-award +15 XP on same hour slot', () async {
      SharedPreferences.setMockInitialValues({});
      final data = InMemoryAppDataStore();
      final settingsStore = InMemorySettingsStore();
      final state = AppSessionState();
      final snacks = <String>[];
      final deps = AppDependencies.fake(
        capabilities: const PlatformCapabilities.windows(),
        data: data,
        settings: settingsStore,
      );
      final hooks = SessionHooks(
        onChanged: () {},
        refreshWidgets: () async {},
        showSnack: snacks.add,
        showSnackBar: (_) {},
        scheduleCloudSync: () {},
        syncStreakRiskReminder: () async {},
        navigatorContext: () => null,
        updateSettings: (updated) async {
          state.settings = updated;
          await settingsStore.saveSettings(updated);
        },
        rescheduleReminders: () async {},
      );
      final journal = JournalGoalsController(
        dependencies: deps,
        state: state,
        hooks: hooks,
      );

      final todayKey = formatDateKey(DateTime.now());
      await journal.saveEntry(
        JournalEntry(
          id: 'e_slot_1',
          date: todayKey,
          hour: 14,
          text: 'أول تسجيل',
          category: 'عمل',
        ),
      );
      expect(state.streakSummary.totalXp, 15);
      expect(snacks.last, 'تم تسجيل الساعة (+15 XP) ✓');

      await journal.saveEntry(
        JournalEntry(
          id: 'e_slot_2',
          date: todayKey,
          hour: 14,
          text: 'تحديث نفس الساعة',
          category: 'عمل',
        ),
      );
      expect(state.streakSummary.totalXp, 15);
      expect(snacks.last, 'تم تحديث الساعة ✓');
    });
  });

  group('v1.8.7 hardening: SQLCipher helpers, Focus Room RPC, anon revoke, pubspec cleanup', () {
    test('database_encryption detects plaintext SQLite headers and escapes literals', () {
      final magic = utf8.encode('SQLite format 3\x00extra-bytes');
      expect(isPlaintextSqliteHeader(magic), isTrue);
      expect(isPlaintextSqliteHeader(List<int>.filled(16, 0x42)), isFalse);
      expect(isPlaintextSqliteHeader(const [0x53, 0x51]), isFalse);
      expect(escapeSqlLiteral("a'b''c"), "a''b''''c");
    });

    test('resolveOrCreateDatabaseKey generates unique 256-bit keys and enforces allowCreate', () async {
      final secrets = InMemorySecretStore();
      await expectLater(
        () => resolveOrCreateDatabaseKey(secrets, allowCreate: false),
        throwsStateError,
      );

      final k1 = await resolveOrCreateDatabaseKey(secrets, allowCreate: true);
      final k2 = await resolveOrCreateDatabaseKey(secrets, allowCreate: true);
      final other = generateDatabaseEncryptionKey();

      expect(k1.length, 43);
      expect(k1.contains('='), isFalse);
      expect(k2, k1);
      expect(other, isNot(k1));
      expect(await secrets.read(SecretKeys.localDbEncryptionKey), k1);
    });

    test('FocusRoomService.findRoomByCode uses saaty_find_focus_room_by_code RPC', () async {
      Uri? calledUri;
      String? calledMethod;
      Map<String, dynamic>? calledBody;
      final mockClient = MockClient((req) async {
        calledUri = req.url;
        calledMethod = req.method;
        calledBody = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode([
            {
              'id': 'room_1',
              'code': 'ROOM-AB12CD34',
              'title': 'جلسة تركيز خاصة',
              'emoji': '🔒',
              'duration_min': 25,
              'is_private': true,
            },
          ]),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final res = await FocusRoomService.findRoomByCode(
        AppSettings(
          supabaseUrl: 'https://example.supabase.co',
          supabaseAnonKey: 'sb_publishable_test',
          syncUserId: 'user_1',
        ),
        '  room-ab12cd34 ',
        client: mockClient,
      );

      expect(res.ok, isTrue);
      expect(res.data?.code, 'ROOM-AB12CD34');
      expect(calledMethod, 'POST');
      expect(calledUri?.path, '/rest/v1/rpc/saaty_find_focus_room_by_code');
      expect(calledBody, {'p_code': 'ROOM-AB12CD34'});
    });

    test('20261230000000 migration revokes anon and avoids destructive SQL', () {
      final sql = File(
        'supabase/migrations/20261230000000_revoke_anon_and_tighten_focus_rooms.sql',
      ).readAsStringSync();
      expect(sql, contains('revoke all on table public.%I from anon'));
      expect(sql, contains('saaty_find_focus_room_by_code'));
      expect(sql, contains('saaty_is_room_member'));
      expect(sql, contains('saaty_can_view_room'));
      expect(sql, contains('is_private = false'));
      expect(
        RegExp(
          r'\b(drop\s+table|drop\s+column|truncate|delete\s+from)\b',
          caseSensitive: false,
        ).hasMatch(sql),
        isFalse,
      );
    });

    test('pubspec.yaml removes unused/redundant direct deps and keeps required libs', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(RegExp(r'^\s*flutter_local_notifications_windows:', multiLine: true).hasMatch(pubspec), isFalse);
      expect(RegExp(r'^\s*sqlite3:', multiLine: true).hasMatch(pubspec), isFalse);
      expect(RegExp(r'^\s*flutter_lints:', multiLine: true).hasMatch(pubspec), isFalse);
      expect(RegExp(r'^\s*sqlite3_flutter_libs:', multiLine: true).hasMatch(pubspec), isTrue);
      expect(RegExp(r'^\s*sqflite_sqlcipher:', multiLine: true).hasMatch(pubspec), isTrue);
    });

    test('Android overlay receiver drops late/duplicate burst alarms and notifications expire', () {
      final receiver = File('android_config/SaatyOverlayReceiver.kt.tmpl').readAsStringSync();
      expect(receiver, contains('EXTRA_SCHEDULED_HOUR'));
      expect(receiver, contains('MAX_LATE_MINUTES'));
      expect(receiver, contains('KEY_LAST_SLOT'));
      expect(receiver, contains('nowHour != scheduledHour || nowMinute > MAX_LATE_MINUTES'));

      final notif = File('lib/services/notification_service.dart').readAsStringSync();
      expect(notif, contains("groupKey = 'saaty_hourly_checkin'"));
      expect(notif, contains('groupKey: groupKey'));
      expect(notif, contains('timeoutAfter: timeoutAfterMs'));
    });
  });
}
