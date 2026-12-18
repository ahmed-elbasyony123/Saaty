import 'package:flutter/material.dart';

class ProScreen extends StatelessWidget {
  const ProScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('مميزات ساعتي')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F766E), Color(0xFF4F46E5)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '✨ جميع المميزات مفتوحة لك مجاناً',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'استمتع بكل أدوات التركيز والمزامنة والذكاء الاصطناعي في هذا الإصدار بدون أي قيود أو اشتراكات.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const _FeatureRow(
            icon: Icons.cloud_sync_rounded,
            title: 'مزامنة سحابية آمنة وتشفير طرف لطرف',
            subtitle: 'بياناتك محفوظة ويمكنك مزامنتها أو أخذ نسخة احتياطية منها في أي وقت.',
          ),
          const _FeatureRow(
            icon: Icons.auto_awesome,
            title: 'مراجعات أسبوعية ذكية وتحليل أهداف',
            subtitle: 'تحليل عميق لعاداتك وسجل جلسات البومودورو وأوقات ذروة تركيزك.',
          ),
          const _FeatureRow(
            icon: Icons.lock_clock_rounded,
            title: 'الوضع الصارم + قلب الهاتف للتركيز',
            subtitle: 'تثبيت الشاشة ومؤثرات صوتية واهتزازات مدمجة لأقصى تركيز ممكن.',
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withOpacity(0.45),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cs.primary.withOpacity(0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_rounded, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'كل المميزات مفعّلة بالكامل في حسابك الحالي — استمتع بالتجربة!',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: CircleAvatar(child: Icon(icon)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle),
    );
  }
}
