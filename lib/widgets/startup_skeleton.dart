import 'package:flutter/material.dart';

/// Stand-in for the tab content while the startup rows are still loading.
///
/// It mirrors the shape of the screens behind it - a summary card, a row of
/// stat tiles, then the entry rows - so the first frame shows the real layout
/// instead of a blank screen or a spinner over the whole app. Static on
/// purpose: there is no animation to settle, so it costs nothing and cannot
/// stall a widget test.
class StartupSkeleton extends StatelessWidget {
  const StartupSkeleton({super.key, this.rows = 4});

  /// How many list rows to draw under the summary tiles.
  final int rows;

  static const Color _lightBlock = Color(0xFFE9E6E0);
  static const Color _darkBlock = Color(0xFF1E293B);

  @override
  Widget build(BuildContext context) {
    final block =
        Theme.of(context).brightness == Brightness.dark ? _darkBlock : _lightBlock;
    return Semantics(
      label: 'جارٍ تحميل بياناتك',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _Bone(height: 128, radius: 24, color: block),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _Bone(height: 76, radius: 18, color: block)),
              const SizedBox(width: 12),
              Expanded(child: _Bone(height: 76, radius: 18, color: block)),
            ],
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < rows; i++) ...[
            _Bone(height: 64, radius: 16, color: block),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// One placeholder block.
class _Bone extends StatelessWidget {
  const _Bone({
    required this.height,
    required this.radius,
    required this.color,
  });

  final double height;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
