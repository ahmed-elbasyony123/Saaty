import 'package:flutter/material.dart';

import '../theme/desktop_theme.dart';

/// Clock (and optional battery) pill shown over focus views.
///
/// The battery half renders only when [batteryPercent] is supplied, so callers
/// keep platform capability checks (`supportsBatteryLevel`) on their side.
class ClockPill extends StatelessWidget {
  final DateTime time;
  final int? batteryPercent;
  final bool charging;

  const ClockPill({
    super.key,
    required this.time,
    this.batteryPercent,
    this.charging = false,
  });

  static const _lowBatteryLight = Color(0xFFDC2626);
  static const _midBatteryLight = Color(0xFFB45309);
  static const _fullBatteryLight = Color(0xFF059669);

  static const _lowBatteryDark = Color(0xFFF87171);
  static const _midBatteryDark = Color(0xFFFBBF24);
  static const _fullBatteryDark = Color(0xFF34D399);

  @override
  Widget build(BuildContext context) {
    final palette = SaatyPaletteScope.paletteOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final bat = batteryPercent;
    final batColor = bat == null
        ? palette.inkSecondary
        : (bat <= 20
              ? (isDark ? _lowBatteryDark : _lowBatteryLight)
              : (bat <= 45
                    ? (isDark ? _midBatteryDark : _midBatteryLight)
                    : (isDark ? _fullBatteryDark : _fullBatteryLight)));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: palette.inkPrimary.withValues(alpha: isDark ? 0.10 : 0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.16)
              : palette.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.access_time_rounded,
            color: palette.inkSecondary,
            size: 14,
          ),
          const SizedBox(width: 4),
          Text(
            '$hh:$mm',
            style: TextStyle(
              color: palette.inkPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (bat != null) ...[
            const SizedBox(width: 10),
            Icon(
              charging
                  ? Icons.battery_charging_full_rounded
                  : (bat <= 20
                        ? Icons.battery_alert_rounded
                        : (bat <= 50
                              ? Icons.battery_4_bar_rounded
                              : Icons.battery_full_rounded)),
              color: batColor,
              size: 15,
            ),
            const SizedBox(width: 2),
            Text(
              '$bat%',
              style: TextStyle(
                color: batColor,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
