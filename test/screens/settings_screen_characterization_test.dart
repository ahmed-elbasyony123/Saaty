import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Characterization seam over `SettingsScreen`: the categorized hub lists
/// every group, and each group's page keeps the behaviour it had when the
/// sections were stacked on one screen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<AppSettings> changes;
  late int testReminderCalls;
  late int rescheduleCalls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.android(),
    );
    changes = [];
    testReminderCalls = 0;
    rescheduleCalls = 0;
  });

  tearDown(AppDependencies.resetForTest);

  Future<void> pumpSettings(
    WidgetTester tester, {
    AppSettings? settings,
  }) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsScreen(
            settings: settings ?? AppSettings(),
            onSettingsChanged: (value) async => changes.add(value),
            onTestReminder: () => testReminderCalls++,
            onGoogleSignInToggle: () async {},
            onSyncCalendarNow: () async {},
            onCloudSyncNow: () async {},
            onExportObsidian: () async {},
            onSendToNotion: () async {},
            onTestRecap: () {},
            onOpenPro: () {},
            onRescheduleReminders: () async => rescheduleCalls++,
            onClearLocalData: ({required bool onboardingDone}) async {},
            onResetCloudAccount: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openCategory(WidgetTester tester, String title) async {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  testWidgets('the hub lists every settings category', (tester) async {
    await pumpSettings(tester);

    expect(find.text('الحساب والمزامنة'), findsOneWidget);
    expect(find.text('التذكيرات واليوميات'), findsOneWidget);
    expect(find.text('الميزات والتبويبات'), findsOneWidget);
    expect(find.text('الخصوصية والأمان'), findsOneWidget);
    expect(find.text('المظهر والمتقدم'), findsOneWidget);
    expect(find.text('التكاملات'), findsOneWidget);
    expect(find.text('إدارة البيانات'), findsOneWidget);
  });

  testWidgets('the account page carries the sync section', (tester) async {
    await pumpSettings(tester);
    await openCategory(tester, 'الحساب والمزامنة');

    expect(find.text('المزامنة السحابية'), findsOneWidget);
    expect(find.text('مزامنة الآن'), findsOneWidget);
  });

  testWidgets('toggling the periodic reminder reports the new setting', (
    tester,
  ) async {
    await pumpSettings(tester);
    await openCategory(tester, 'التذكيرات واليوميات');

    await tester.tap(find.text('تفعيل التذكير الدوري'));
    await tester.pumpAndSettle();

    expect(changes, hasLength(1));
    expect(changes.single.hourlyEnabled, isNot(AppSettings().hourlyEnabled));
  });

  testWidgets('testing the reminder sound reaches the callback', (
    tester,
  ) async {
    await pumpSettings(tester);
    await openCategory(tester, 'التذكيرات واليوميات');

    await tester.tap(find.text('جرّب الإشعار بصوته المخصص الآن'));
    await tester.pumpAndSettle();

    expect(testReminderCalls, 1);
  });

  testWidgets('the privacy page keeps the app lock controls', (tester) async {
    await pumpSettings(tester);
    await openCategory(tester, 'الخصوصية والأمان');

    expect(find.text('قفل التطبيق والتشفير'), findsOneWidget);
    expect(find.text('حفظ إعدادات الأمان'), findsOneWidget);
  });
}
