import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/platform.dart';
import 'package:saaty_journal/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Does the app actually write the focus widget face when a session starts?
///
/// This is the question a device would answer in one glance, and it is the one
/// that decides whether a widget that "does not change" is an app problem or a
/// launcher one. The `home_widget` channel is mocked, so what is asserted here
/// is exactly what the app hands to the platform.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('home_widget');
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  AppController build() => AppController(
        dependencies: AppDependencies.fake(
          capabilities: const PlatformCapabilities.android(),
          data: InMemoryAppDataStore(),
          settings: InMemorySettingsStore(),
        ),
      );

  Map<String, Object?> saved() => {
        for (final call in calls.where((c) => c.method == 'saveWidgetData'))
          (call.arguments as Map)['id'] as String:
              (call.arguments as Map)['data'] as Object?,
      };

  test('starting a session writes the focus face the widget draws', () async {
    final controller = build();
    addTearDown(controller.dispose);

    controller.timer.startFocusSessionNow();
    await pumpEventQueue();

    final written = saved();
    expect(written['saaty_focus_state'], 'running');
    expect(written['saaty_focus_kicker'], 'وقت التركيز');
    expect(written['saaty_focus_show_countdown'], 1);
    expect(written['saaty_focus_end_ms'], isA<String>());
    expect(written['saaty_focus_end_ms'], isNot('0'));

    // The provider is told to redraw, otherwise the keys would sit unread.
    expect(
      calls.where((c) => c.method == 'updateWidget').map(
            (c) => (c.arguments as Map)['android'],
          ),
      contains('SaatyFocusWidgetProvider'),
    );
  });

  test('the face is pushed once per change, not once per tick', () async {
    final controller = build();
    addTearDown(controller.dispose);

    controller.timer.startFocusSessionNow();
    await pumpEventQueue();
    final afterStart = calls
        .where((c) => c.method == 'saveWidgetData')
        .where((c) => (c.arguments as Map)['id'] == 'saaty_focus_state')
        .length;

    // Nothing changed, so nothing more may be written: a ticking session must
    // not rewrite the widget's preferences every second.
    await pumpEventQueue();
    final afterIdlePumps = calls
        .where((c) => c.method == 'saveWidgetData')
        .where((c) => (c.arguments as Map)['id'] == 'saaty_focus_state')
        .length;
    expect(afterIdlePumps, afterStart);
  });

  test('a session started while cinema mode is already on still pushes', () async {
    // His case on v1.9.5: the app was already on the timer, so setCinemaMode
    // short-circuited and the only app-level notify never happened.
    final controller = build();
    addTearDown(controller.dispose);
    controller.setCinemaMode(true);
    await pumpEventQueue();
    calls.clear();

    controller.timer.startFocusSessionNow();
    await pumpEventQueue();

    expect(saved()['saaty_focus_state'], 'running');
  });

}
