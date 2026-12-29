import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/state/coordinators/timer_session_controller.dart';
import 'package:saaty_journal/theme/desktop_theme.dart';
import 'package:saaty_journal/theme/desktop_tokens.dart';
import 'package:saaty_journal/widgets/cross_device_session_banner.dart';
import 'package:saaty_journal/widgets/desktop/desktop_timer_card.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: buildDesktopTheme(brightness: Brightness.dark),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SaatyPaletteScope(
        palette: SaatyPalette.dark,
        metrics: SaatyMetrics.forWidth(1400),
        child: Scaffold(
          body: Center(
            child: SizedBox(width: 620, child: child),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('owner running shows hand-off button and invokes callback',
      (tester) async {
    var requested = 0;
    await tester.pumpWidget(
      _host(
        CrossDeviceSessionBanner(
          role: CrossDeviceSessionRole.owner,
          canRequestHandoff: true,
          isHandoffRequestedByMe: false,
          canAcceptRemoteHandoff: false,
          isRemoteLeaseStale: false,
          onRequestHandoff: () => requested += 1,
        ),
      ),
    );

    expect(find.text('متابعة على جهاز آخر'), findsOneWidget);
    await tester.tap(find.text('متابعة على جهاز آخر'));
    await tester.pump();
    expect(requested, 1);
  });

  testWidgets('owner waiting for hand-off shows pending copy and cancel action',
      (tester) async {
    var cancelled = 0;
    await tester.pumpWidget(
      _host(
        CrossDeviceSessionBanner(
          role: CrossDeviceSessionRole.owner,
          canRequestHandoff: false,
          isHandoffRequestedByMe: true,
          canAcceptRemoteHandoff: false,
          isRemoteLeaseStale: false,
          onCancelHandoff: () => cancelled += 1,
        ),
      ),
    );

    expect(find.text('في انتظار جهاز آخر للاستلام…'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pump();
    expect(cancelled, 1);
  });

  testWidgets(
      'follower with hand-off request hides timer controls and accepts hand-off',
      (tester) async {
    var accepted = 0;
    await tester.pumpWidget(
      _host(
        DesktopTimerCard(
          phaseLabel: 'جارية على الموبايل',
          sessionLabel: null,
          remaining: '18:40',
          taskName: 'مذاكرة',
          meta: '25 دقيقة',
          progress: 0.25,
          isRunning: true,
          isRemoteControlled: true,
          crossDeviceBanner: CrossDeviceSessionBanner(
            role: CrossDeviceSessionRole.follower,
            canRequestHandoff: false,
            isHandoffRequestedByMe: false,
            canAcceptRemoteHandoff: true,
            isRemoteLeaseStale: false,
            remoteOwnerPlatform: 'android',
            onAcceptHandoff: () => accepted += 1,
          ),
        ),
      ),
    );

    expect(find.text('ابدأ بومودورو'), findsNothing);
    expect(find.text('إيقاف مؤقت'), findsNothing);
    expect(find.text('إنهاء الجلسة'), findsNothing);
    expect(find.text('جلسة جارية على الموبايل'), findsOneWidget);
    await tester.tap(find.text('متابعة هنا'));
    await tester.pump();
    expect(accepted, 1);
  });

  testWidgets('follower with stale lease offers takeover button', (tester) async {
    var tookOver = 0;
    await tester.pumpWidget(
      _host(
        CrossDeviceSessionBanner(
          role: CrossDeviceSessionRole.follower,
          canRequestHandoff: false,
          isHandoffRequestedByMe: false,
          canAcceptRemoteHandoff: false,
          isRemoteLeaseStale: true,
          remoteOwnerPlatform: 'android',
          onTakeOverStale: () => tookOver += 1,
        ),
      ),
    );

    expect(find.text('الجهاز الآخر غير متصل'), findsOneWidget);
    await tester.tap(find.text('استلام الجلسة هنا'));
    await tester.pump();
    expect(tookOver, 1);
  });

  testWidgets(
      'yielded state shows explicit label and gates take-back behind confirm dialog',
      (tester) async {
    var tookBack = 0;
    await tester.pumpWidget(
      _host(
        DesktopTimerCard(
          phaseLabel: 'تم النقل إلى اللابتوب',
          sessionLabel: null,
          remaining: '12:15',
          taskName: 'قراءة',
          meta: '25 دقيقة',
          progress: 0.5,
          isRunning: false,
          isRemoteControlled: true,
          crossDeviceBanner: CrossDeviceSessionBanner(
            role: CrossDeviceSessionRole.yielded,
            canRequestHandoff: false,
            isHandoffRequestedByMe: false,
            canAcceptRemoteHandoff: false,
            isRemoteLeaseStale: false,
            remoteOwnerPlatform: 'windows',
            remainingClock: '12:15',
            onTakeBackYielded: () => tookBack += 1,
          ),
        ),
      ),
    );

    expect(find.text('ابدأ بومودورو'), findsNothing);
    expect(find.text('إيقاف مؤقت'), findsNothing);
    expect(find.text('تم النقل إلى اللابتوب'), findsWidgets);
    expect(find.text('متبقي 12:15 — الجلسة مستمرة على اللابتوب'), findsOneWidget);

    // Open confirm dialog -> cancel -> callback must NOT run.
    await tester.tap(find.text('استرجاع الجلسة هنا'));
    await tester.pumpAndSettle();
    expect(find.text('استرجاع الجلسة هنا؟'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(tookBack, 0);

    // Re-open -> confirm -> callback runs exactly once.
    await tester.tap(find.text('استرجاع الجلسة هنا'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('استرجاع هنا'));
    await tester.pumpAndSettle();
    expect(tookBack, 1);
  });

  testWidgets('an ended remote session shows a quiet line that can be dismissed',
      (tester) async {
    var dismissed = 0;
    await tester.pumpWidget(
      _host(
        CrossDeviceSessionBanner(
          role: CrossDeviceSessionRole.local,
          canRequestHandoff: false,
          isHandoffRequestedByMe: false,
          canAcceptRemoteHandoff: false,
          isRemoteLeaseStale: false,
          remoteEndedPlatform: 'android',
          onDismissRemoteEnded: () => dismissed += 1,
        ),
      ),
    );

    expect(find.text('انتهت الجلسة على الموبايل'), findsOneWidget);
    expect(find.text('استلام الجلسة هنا'), findsNothing);
    await tester.tap(find.byTooltip('إخفاء'));
    await tester.pump();
    expect(dismissed, 1);
  });
}
