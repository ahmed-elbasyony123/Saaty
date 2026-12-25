import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaty_journal/models/app_models.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/screens/settings/settings_category.dart';
import 'package:saaty_journal/screens/settings/settings_category_page.dart';
import 'package:saaty_journal/screens/settings_screen.dart';

/// Settings on desktop is a pane inside the shell (#32): a 262 px category
/// rail beside the detail body, a status row pinned at the bottom, and the
/// pushed hub page kept for the phone.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppDependencies.current = AppDependencies.fake(
      capabilities: const PlatformCapabilities.windows(),
    );
  });

  tearDown(AppDependencies.resetForTest);

  SettingsScreen build({
    SettingsCategory? embedded,
    ValueChanged<SettingsCategory>? onSelect,
    VoidCallback? onClose,
  }) {
    return SettingsScreen(
      settings: AppSettings(),
      onSettingsChanged: (_) async {},
      onTestReminder: () {},
      onGoogleSignInToggle: () async {},
      onSyncCalendarNow: () async {},
      onCloudSyncNow: () async {},
      onExportObsidian: () async {},
      onSendToNotion: () async {},
      onTestRecap: () {},
      onOpenPro: () {},
      onRescheduleReminders: () async {},
      onClearLocalData: ({required bool onboardingDone}) async {},
      onResetCloudAccount: () async {},
      embeddedCategory: embedded,
      onSelectCategory: onSelect,
      onClose: onClose,
    );
  }

  testWidgets('the pane is a 262 px rail beside the detail body',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var closed = 0;
    var selected = SettingsCategory.accountSync;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => build(
              embedded: selected,
              onSelect: (category) => setState(() => selected = category),
              onClose: () => closed++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(SettingsScreen.categoryRailWidth, 262);
    expect(
      tester
          .widgetList<SizedBox>(find.byType(SizedBox))
          .any((box) => box.width == 262),
      isTrue,
    );
    expect(find.text('كل تغيير بيتحفظ فوراً على الجهاز ده'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-rail-desktop')));
    await tester.pumpAndSettle();
    expect(selected, SettingsCategory.desktop);
    expect(find.text('سطح المكتب وشريط النظام'), findsNWidgets(2));

    await tester.tap(find.text('رجوع إلى التطبيق'));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });

  testWidgets('without a pane the screen is still the hub that pushes a page',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: build())));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-rail-desktop')), findsNothing);
    expect(find.text('الحساب والمزامنة'), findsOneWidget);

    await tester.tap(find.text('الحساب والمزامنة'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsCategoryPage), findsOneWidget);
  });
}
