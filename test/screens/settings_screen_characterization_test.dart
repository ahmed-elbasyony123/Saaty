import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Characterization seam over `SettingsScreen`: the behaviour every section
/// must keep once the screen is split into screen-private components.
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

  testWidgets('renders every settings section', (tester) async {
    await pumpSettings(tester);

    expect(find.text('الحساب والمزامنة'), findsOneWidget);
    expect(find.text('التذكيرات واليوميات'), findsOneWidget);
    expect(find.text('الخصوصية'), findsOneWidget);
    expect(find.text('متقدم'), findsOneWidget);
    expect(find.text('إرسال اليوم إلى Notion'), findsOneWidget);
  });

  testWidgets('toggling the periodic reminder reports the new setting', (
    tester,
  ) async {
    await pumpSettings(tester);

    await tester.tap(find.text('تفعيل التذكير الدوري'));
    await tester.pumpAndSettle();

    expect(changes, hasLength(1));
    expect(changes.single.hourlyEnabled, isNot(AppSettings().hourlyEnabled));
  });

  testWidgets('testing the reminder sound reaches the callback', (
    tester,
  ) async {
    await pumpSettings(tester);

    await tester.tap(find.text('جرّب الإشعار بصوته المخصص الآن'));
    await tester.pumpAndSettle();

    expect(testReminderCalls, 1);
  });
}
