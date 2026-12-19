import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';

class ShopScreen extends StatelessWidget {
  final int availableXp;
  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;

  const ShopScreen({
    super.key,
    required this.availableXp,
    required this.settings,
    required this.onUpdateSettings,
  });

  static const _themes = [
    ('teal', 'زمردي (الافتراضي)', Color(0xFF0F766E), 0),
    ('indigo', 'بنفسجي ليلي', Color(0xFF4F46E5), 60),
    ('ocean', 'أزرق محيطي', Color(0xFF0284C7), 60),
    ('sunset', 'برتقالي دافئ', Color(0xFFEA580C), 80),
  ];

  static const _accessories = [
    ('', 'ساعو الكلاسيكي (بدون إكسسوار)', 0),
    ('crown', 'تاج الإنجاز الذهبي (Vector مدمج)', 70),
    ('visor', 'قناع التركيز الضوئي (Vector مدمج)', 50),
    ('halo', 'هالة الطاقة الذهبية (Vector مدمج)', 60),
  ];

  void _buyOrEquip(
    BuildContext context, {
    required int cost,
    required bool alreadyOwned,
    String? ownedItemId,
    required AppSettings updated,
    required String msg,
  }) {
    if (!alreadyOwned && availableXp < cost) {
      SoundService.warning();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تحتاج $cost XP — رصيدك المتاح $availableXp XP')),
      );
      return;
    }
    HapticService.medium();
    SoundService.celebrate();
    final newOwned = (ownedItemId != null && !settings.ownedShopItems.contains(ownedItemId))
        ? [...settings.ownedShopItems, ownedItemId]
        : settings.ownedShopItems;
    final finalSettings = alreadyOwned
        ? updated.copyWith(ownedShopItems: newOwned)
        : updated.copyWith(
            spentXp: settings.spentXp + cost,
            ownedShopItems: newOwned,
          );
    onUpdateSettings(finalSettings);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('متجر الـ XP وساعو'),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFFC800).withOpacity(0.22),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Text('⚡ ', style: TextStyle(fontSize: 14)),
                Text(
                  '$availableXp XP',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFB45309),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Center(
            child: SaatyLottie(
              assetName: 'mascot_party.json',
              size: 134,
              interactive: true,
              accessoryEmoji: settings.mascotAccessory,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'الشراء لا يخفض مستواك أو دوريك — يُخصم فقط من رصيد المتجر',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),

          // Streak Freeze Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outlineVariant),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF1CB0F6),
                child: Text('❄️', style: TextStyle(fontSize: 22)),
              ),
              title: const Text('تجميد السلسلة الإضافي', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('معك حالياً: ${settings.streakFreezes} تجميد • يحمي سلسلتك لو فاتك يوم'),
              trailing: TactileButton(
                label: '50 XP',
                color: const Color(0xFF1CB0F6),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                borderRadius: 12,
                onPressed: () => _buyOrEquip(
                  context,
                  cost: 50,
                  alreadyOwned: false,
                  updated: settings.copyWith(streakFreezes: settings.streakFreezes + 1),
                  msg: 'تم شراء تجميد سلسلة إضافي ❄️',
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          const Text('🎨 ألوان ثيم التطبيق', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 8),
          ..._themes.map((t) {
            final (key, label, col, cost) = t;
            final active = settings.themeColorKey == key;
            final itemId = 'theme:$key';
            final owned = cost == 0 || settings.ownedShopItems.contains(itemId);
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: active ? col : cs.outlineVariant, width: active ? 2 : 1),
              ),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: col, radius: 16),
                title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: active
                    ? const Chip(label: Text('مُفعّل ✓'))
                    : FilledButton.tonal(
                        onPressed: () => _buyOrEquip(
                          context,
                          cost: cost,
                          alreadyOwned: owned,
                          ownedItemId: itemId,
                          updated: settings.copyWith(themeColorKey: key),
                          msg: 'تم تفعيل ثيم $label 🎨',
                        ),
                        child: Text(owned ? 'تفعيل' : '$cost XP'),
                      ),
              ),
            );
          }),
          const SizedBox(height: 16),

          const Text('👑 إكسسوارات شخصية ساعو', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 8),
          ..._accessories.map((a) {
            final (emoji, label, cost) = a;
            final active = settings.mascotAccessory == emoji;
            final itemId = 'acc:$emoji';
            final owned = cost == 0 || settings.ownedShopItems.contains(itemId);
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: active ? cs.primary : cs.outlineVariant, width: active ? 2 : 1),
              ),
              child: ListTile(
                leading: SaatyLottie(assetName: 'mascot_welcome.json', size: 48, accessoryKey: emoji),
                title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: active
                    ? const Chip(label: Text('يرتديه ✓'))
                    : FilledButton.tonal(
                        onPressed: () => _buyOrEquip(
                          context,
                          cost: cost,
                          alreadyOwned: owned,
                          ownedItemId: itemId,
                          updated: settings.copyWith(mascotAccessory: emoji),
                          msg: 'ساعو يرتدي الآن: $label',
                        ),
                        child: Text(owned ? 'اختيار' : '$cost XP'),
                      ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
