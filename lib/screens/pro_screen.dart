import 'package:flutter/material.dart';

class ProScreen extends StatelessWidget {
  const ProScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('ساعتي Pro')),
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
                  '✨ ساعتي Pro',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'الميزات الأساسية مجانية للأبد — باقة Pro مصممة للمزامنة السحابية والذكاء الاصطناعي وتكاملات الإنتاجية.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _FeatureRow(
            icon: Icons.cloud_sync_rounded,
            title: 'مزامنة سحابية لحظية بين الموبايل والويب',
            subtitle: 'بياناتك محفوظة دائماً في المزامنة السحابية حتى عند تغيير جهازك.',
          ),
          _FeatureRow(
            icon: Icons.auto_awesome,
            title: 'مراجعات أسبوعية غير محدودة بالذكاء الاصطناعي',
            subtitle: 'تحليل عميق لعاداتك وأوقات ذروة تركيزك عبر Gemini API.',
          ),
          _FeatureRow(
            icon: Icons.integration_instructions_outlined,
            title: 'تكامل تلقائي مع Notion وObsidian',
            subtitle: 'تصدير يومي بضغطة زر إلى قاعدة بيانات Notion أو ملفات Markdown.',
          ),
          _FeatureRow(
            icon: Icons.ac_unit_rounded,
            title: 'درع تجميد سلسلة غير محدود ❄️',
            subtitle: 'احمِ سلسلتك في أيام الإجازة والسفر بدون قلق.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'جاهز للربط مع RevenueCat (purchases_flutter) عند النشر على Google Play وApp Store.',
                  ),
                ),
              );
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              backgroundColor: cs.primary,
            ),
            child: const Text(
              'تفعيل باقة Pro (جاهز للربط مع المتجر)',
              style: TextStyle(fontWeight: FontWeight.bold),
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
