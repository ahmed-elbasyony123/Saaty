import 'package:flutter_test/flutter_test.dart';
import 'package:saaty_journal/platform/desktop/desktop_shell_policy.dart';
import 'package:saaty_journal/platform/desktop/mini_mode_policy.dart';
import 'package:saaty_journal/platform/desktop_shell.dart';

void main() {
  const display = DisplayWorkArea(x: 0, y: 0, width: 1920, height: 1080);

  group('surface sizes', () {
    test('card is the default style and owns its two sizes', () {
      expect(MiniModePolicy.sizeFor(MiniModeStyle.card, MiniModeSurface.timer).width, 320);
      expect(MiniModePolicy.sizeFor(MiniModeStyle.card, MiniModeSurface.timer).height, 228);
      expect(MiniModePolicy.sizeFor(MiniModeStyle.card, MiniModeSurface.checkin).height, 376);
    });

    test('pill and dock match the locked prototype sizes', () {
      expect(MiniModePolicy.sizeFor(MiniModeStyle.pill, MiniModeSurface.timer).height, 72);
      expect(MiniModePolicy.sizeFor(MiniModeStyle.pill, MiniModeSurface.checkin).width, 392);
      expect(MiniModePolicy.sizeFor(MiniModeStyle.dock, MiniModeSurface.timer).width, 264);
      expect(MiniModePolicy.sizeFor(MiniModeStyle.dock, MiniModeSurface.checkin).height, 454);
    });

    test('the PIN gate is at least 304x372 whichever style is selected', () {
      for (final style in MiniModeStyle.values) {
        final size = MiniModePolicy.sizeFor(style, MiniModeSurface.locked);
        expect(size.width, greaterThanOrEqualTo(304));
        expect(size.height, greaterThanOrEqualTo(372));
      }
    });

    test('the minimum size is the smallest surface of that style', () {
      expect(MiniModePolicy.minimumSizeFor(MiniModeStyle.pill).height, 72);
      expect(MiniModePolicy.minimumSizeFor(MiniModeStyle.dock).width, 264);
    });
  });

  group('placement', () {
    test('keeps the top-left corner the full window had', () {
      final bounds = MiniModePolicy.place(
        anchor: const WindowBounds(x: 400, y: 300, width: 1120, height: 760),
        workAreas: const [display],
        size: MiniModePolicy.cardTimer,
      );
      expect(bounds.x, 400);
      expect(bounds.y, 300);
      expect(bounds.width, 320);
      expect(bounds.height, 228);
    });

    test('pulls a window that would hang off the display back inside', () {
      final bounds = MiniModePolicy.place(
        anchor: const WindowBounds(x: 1800, y: 1000, width: 1120, height: 760),
        workAreas: const [display],
        size: MiniModePolicy.dockCheckin,
      );
      expect(bounds.x + bounds.width, lessThanOrEqualTo(1920));
      expect(bounds.y + bounds.height, lessThanOrEqualTo(1080));
    });

    test('a window on a display that is gone lands on the first display', () {
      final bounds = MiniModePolicy.place(
        anchor: const WindowBounds(x: 3000, y: 40, width: 400, height: 400),
        workAreas: const [display],
        size: MiniModePolicy.pillTimer,
      );
      expect(bounds.x + bounds.width, lessThanOrEqualTo(1920));
      expect(bounds.y, 40);
    });

    test('no display at all still returns a usable size', () {
      final bounds = MiniModePolicy.place(
        anchor: null,
        workAreas: const [],
        size: MiniModePolicy.cardTimer,
      );
      expect(bounds.width, 320);
      expect(bounds.height, 228);
    });
  });

  test('restoring Full Mode clamps to the full window minimum', () {
    final restored = MiniModePolicy.restoreBounds(
      saved: const WindowBounds(x: 0, y: 0, width: 200, height: 100),
      workAreas: const [display],
    );
    expect(restored.width, DesktopShellPolicy.minWidth);
    expect(restored.height, DesktopShellPolicy.minHeight);
  });
}
