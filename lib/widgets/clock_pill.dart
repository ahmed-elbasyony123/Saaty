import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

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

  static const _lowBattery = Color(0xFFEF4444);
  static const _midBattery = Color(0xFFF59E0B);
  static const _fullBattery = Color(0xFF34D399);

  @override
  Widget build(BuildContext context) {
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final bat = batteryPercent;
    final batColor = bat == null
        ? Colors.white70
        : (bat <= 20 ? _lowBattery : (bat <= 45 ? _midBattery : _fullBattery));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.access_time_rounded,
            color: Colors.white70,
            size: 14,
          ),
          const SizedBox(width: 4),
          Text(
            '$hh:$mm',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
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
