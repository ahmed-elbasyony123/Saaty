import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/screens/settings/data_management_section.dart';

void main() {
  Widget buildSection({
    required Future<void> Function({required bool onboardingDone}) onClear,
    Future<void> Function()? onResetCloud,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DataManagementSection(
            onClearLocalData: onClear,
            onResetCloudAccount: onResetCloud ?? () async {},
          ),
        ),
      ),
    );
  }

  testWidgets('wipe dialog uses platform-neutral copy and discloses sign-out',
      (tester) async {
    await tester.pumpWidget(
      buildSection(onClear: ({required bool onboardingDone}) async {}),
    );

    await tester.tap(find.text('مسح بيانات هذا الجهاز'));
    await tester.pumpAndSettle();

    expect(find.text('مسح بيانات هذا الجهاز؟'), findsOneWidget);
    expect(find.textContaining('الموبايل فقط'), findsNothing);
    expect(find.textContaining('على هذا الجهاز فقط'), findsOneWidget);
    expect(find.textContaining('تسجيل الخروج من الحساب'), findsOneWidget);
  });

  testWidgets('cancelling wipe dialog does not invoke callback', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      buildSection(
        onClear: ({required bool onboardingDone}) async => calls++,
      ),
    );

    await tester.tap(find.text('مسح بيانات هذا الجهاز'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });

  testWidgets('confirming wipe invokes callback with onboarding flag',
      (tester) async {
    final received = <bool>[];
    await tester.pumpWidget(
      buildSection(
        onClear: ({required bool onboardingDone}) async =>
            received.add(onboardingDone),
      ),
    );

    // Default: reopen onboarding checked -> onboardingDone: false.
    await tester.tap(find.text('مسح بيانات هذا الجهاز'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مسح البيانات'));
    await tester.pumpAndSettle();
    expect(received, [false]);

    // Unchecked -> onboardingDone: true.
    await tester.tap(find.text('مسح بيانات هذا الجهاز'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة فتح شاشة البداية'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مسح البيانات'));
    await tester.pumpAndSettle();
    expect(received, [false, true]);
  });
}
