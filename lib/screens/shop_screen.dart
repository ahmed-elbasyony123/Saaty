import 'package:flutter/material.dart';
import '../theme/desktop_theme.dart';
import '../theme/desktop_tokens.dart';
import '../widgets/desktop/desktop_grid.dart';
import '../models/app_models.dart';
import '../services/haptic_service.dart';
import '../services/sound_service.dart';
import '../widgets/saaty_lottie.dart';
import '../widgets/tactile_button.dart';

class ShopScreen extends StatefulWidget {
  final int availableXp;
  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;

  const ShopScreen({
    super.key,
    required this.availableXp,
    required this.settings,
    required this.onUpdateSettings,
  });

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  int _selectedCategory = 0; // 0: الكل | 1: أدوات | 2: ثيمات | 3: ساعو | 4: أيقونات

  static const _themes = [
    ('teal', 'زمردي كلاسيكي', 'ثيم ساعتي الأصلي الهادئ', Color(0xFF0F766E), 0),
    ('indigo', 'بنفسجي ليلي', 'أناقة عميقة لجلسات السهر', Color(0xFF4F46E5), 600),
    ('ocean', 'أزرق محيطي', 'صفاء وتركيز عالي', Color(0xFF0284C7), 600),
    ('sunset', 'برتقالي دافئ', 'طاقة وحماس مشتعل', Color(0xFFEA580C), 800),
    ('crimson', 'ياقوتي ناري', 'ثيم الأبطال للوضع الصارم', Color(0xFFDC2626), 950),
    ('forest', 'أخضر غابات', 'هدوء طبيعي ومريح للعين', Color(0xFF15803D), 950),
    ('rose', 'وردي كرزي', 'لمسة عصرية مبهجة', Color(0xFFDB2777), 1100),
    ('amber', 'ذهبي ملكي', 'لون الإنجازات والبطولات', Color(0xFFD97706), 1400),
    ('midnight', 'أزرق فضائي', 'داكن وهادئ للتركيز العميق', Color(0xFF1E3A8A), 1600),
    ('royal', 'أرجواني أسطوري', 'أندر ثيم في متجر ساعتي 👑', Color(0xFF7E22CE), 2200),
  ];

  static const _accessories = [
    ('', 'ساعو الكلاسيكي', 'المظهر الأصلي بدون إكسسوار', 0),
    ('visor', 'قناع التركيز الضوئي', 'نظارة سيبرانية مضيئة بالسيان', 550),
    ('halo', 'هالة الطاقة الذهبية', 'هالة نورانية تطفو فوق ساعو', 700),
    ('shades', 'نظارة شمس كوول 😎', 'ستايل واثق ورايق بعد الإنجاز', 850),
    ('crown', 'تاج الإنجاز الذهبي 👑', 'تاج ملكي مرصّع بالياقوت', 900),
    ('scarf', 'وشاح الأبطال الدافئ 🧣', 'وشاح قرمزي أنيق حول الرقبة', 1000),
    ('headphones', 'سماعة الاستوديو 🎧', 'سماعة عزل ضوضاء للتركيز العميق', 1100),
    ('grad_cap', 'قبعة الامتياز 🎓', 'لأبطال المذاكرة والتفوق', 1250),
    ('wizard', 'قبعة الساحر النجمية 🧙', 'قبعة سحرية مرصّعة بالنجوم', 1500),
    ('wings', 'أجنحة الماس الأسطورية 🪽', 'أندر إكسسوار في المتجر!', 2500),
  ];

  static const _flags = [
    ('flag_eg', 'ساعو بعلم مصر 🇪🇬', 'يرفع علم مصر بفخر أثناء التركيز', 1600),
    ('flag_ps', 'ساعو بعلم فلسطين 🇵🇸', 'يرفع علم فلسطين في كل إنجاز', 1600),
    ('flag_sa', 'ساعو بعلم السعودية 🇸🇦', 'علم المملكة الأخضر برفقة ساعو', 1800),
    ('flag_ae', 'ساعو بعلم الإمارات 🇦🇪', 'إصدار خاص بعلم الإمارات', 1800),
    ('flag_ma', 'ساعو بعلم المغرب 🇲🇦', 'يرفع علم المغرب مع ساعو', 1600),
    ('flag_jp', 'ساعو بعلم اليابان 🇯🇵', 'روح الانضباط الياباني في المذاكرة', 2000),
    ('flag_kr', 'ساعو بعلم كوريا 🇰🇷', 'تركيز عالي على الطريقة الكورية', 2000),
    ('flag_de', 'ساعو بعلم ألمانيا 🇩🇪', 'دقة والتزام بالوقت الألماني', 1900),
    ('flag_br', 'ساعو بعلم البرازيل 🇧🇷', 'حماس وطاقة إيجابية للجلسات', 2100),
    ('flag_it', 'ساعو بعلم إيطاليا 🇮🇹', 'موطن تقنية البومودورو الأصلية!', 1900),
  ];

  static const _avatarBadges = [
    ('🔥', 'شعلة الإنجاز', 0),
    ('⚡', 'صاعقة التركيز', 400),
    ('🚀', 'صاروخ الإنتاجية', 500),
    ('🦁', 'قلب الأسد', 700),
    ('🐉', 'تنين الالتزام', 950),
    ('💎', 'الماسة النقية', 1200),
    ('🛸', 'رائد الفضاء', 1400),
    ('🌌', 'سيد المجرة', 1800),
  ];

  void _buyOrEquip(
    BuildContext context, {
    required int cost,
    required bool alreadyOwned,
    String? ownedItemId,
    required AppSettings updated,
    required String msg,
  }) {
    if (!alreadyOwned && widget.availableXp < cost) {
      SoundService.warning();
      HapticService.error();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تحتاج $cost XP — رصيدك المتاح حالياً ${widget.availableXp} XP',
          ),
        ),
      );
      return;
    }
    HapticService.medium();
    SoundService.celebrate();
    final s = widget.settings;
    final newOwned = (ownedItemId != null && !s.ownedShopItems.contains(ownedItemId))
        ? [...s.ownedShopItems, ownedItemId]
        : s.ownedShopItems;
    final finalSettings = alreadyOwned
        ? updated.copyWith(ownedShopItems: newOwned)
        : updated.copyWith(
            spentXp: s.spentXp + cost,
            ownedShopItems: newOwned,
          );
    widget.onUpdateSettings(finalSettings);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  @override
  Widget build(BuildContext context) {
    final desktop = SaatyPaletteScope.maybeMetricsOf(context);
    if (desktop != null) {
      return Scaffold(
        appBar: _shopAppBar(context),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesktopScreenHeader(
                title: 'متجر الـ XP',
                subtitle:
                    'الشراء لا يخفض مستواك أو دوريك • مملوك: ${widget.settings.ownedShopItems.length} عنصر',
                trailing: _xpBadge(context),
              ),
              const SizedBox(height: SaatyMetrics.gridGutter),
              ..._sections(context),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: _shopAppBar(context),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        children: _sections(context),
      ),
    );
  }

  PreferredSizeWidget _shopAppBar(BuildContext context) {
    return AppBar(
      title: const Text('متجر الـ XP وساعو'),
      actions: [_xpBadge(context)],
    );
  }

  Widget _xpBadge(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFC800).withOpacity(0.22),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('⚡ ', style: TextStyle(fontSize: 14)),
          Text(
            '${widget.availableXp} XP',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: Color(0xFFB45309),
            ),
          ),
        ],
      ),
    );
  }

  /// The two protection tools, kept in one list so the desktop grid can put
  /// them side by side and the phone can keep them stacked.
  List<Widget> _toolCards(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = widget.settings;
    return [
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
      title: const Text(
        'تجميد السلسلة الإضافي',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        'معك حالياً: ${s.streakFreezes} تجميد • يحمي سلسلتك لو فاتك يوم',
      ),
      trailing: TactileButton(
        label: '500 XP',
        color: const Color(0xFF1CB0F6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        borderRadius: 12,
        onPressed: () => _buyOrEquip(
          context,
          cost: 500,
          alreadyOwned: false,
          updated: s.copyWith(streakFreezes: s.streakFreezes + 1),
          msg: 'تم شراء تجميد سلسلة إضافي ❄️',
        ),
      ),
    ),
  ),
  const SizedBox(height: 8),
  Card(
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.all(14),
      leading: const CircleAvatar(
        backgroundColor: Color(0xFF0284C7),
        child: Text('🧊', style: TextStyle(fontSize: 22)),
      ),
      title: const Text(
        'حزمة 3 تجميدات (توفير 250 XP)',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: const Text('أفضل عرض لحماية سلسلتك لشهر كامل'),
      trailing: TactileButton(
        label: '1250 XP',
        color: const Color(0xFF0284C7),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        borderRadius: 12,
        onPressed: () => _buyOrEquip(
          context,
          cost: 1250,
          alreadyOwned: false,
          updated: s.copyWith(streakFreezes: s.streakFreezes + 3),
          msg: 'تمت إضافة 3 تجميدات سلسلة لحسابك 🧊',
        ),
      ),
    ),
  ),

    ];
  }

  /// One list of shop sections, used by both compositions. On the desktop each
  /// section's items flow three to a grid row instead of one per full-width
  /// band; the sections themselves keep their order.
  List<Widget> _sections(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = widget.settings;
    final showTools = _selectedCategory == 0 || _selectedCategory == 1;
    final showThemes = _selectedCategory == 0 || _selectedCategory == 2;
    final showAccs = _selectedCategory == 0 || _selectedCategory == 3;
    final showFlags = _selectedCategory == 0 || _selectedCategory == 4;
    final showBadges = _selectedCategory == 0 || _selectedCategory == 5;
    return [
          Center(
            child: SaatyLottie(
              assetName: 'mascot_party.json',
              size: 136,
              interactive: true,
              accessoryKey: s.mascotAccessory,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'الشراء لا يخفض مستواك أو دوريك — يُخصم فقط من رصيد المتجر • مملوك: ${s.ownedShopItems.length} عنصر',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),

          // Category Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const [
                  (0, 'الكل'),
                  (1, '⚡ أدوات'),
                  (2, '🎨 ثيمات (10)'),
                  (3, '👑 ساعو (10)'),
                  (4, '🏳️ أعلام (10)'),
                  (5, '🏅 أيقونات (8)'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _selectedCategory == item.$1,
                      onSelected: (_) {
                        HapticService.select();
                        setState(() => _selectedCategory = item.$1);
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (showTools) ...[
            const Text(
              '⚡ أدوات وحزم حماية السلسلة',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            const SizedBox(height: 8),
            ..._flow(context, _toolCards(context)),
            const SizedBox(height: 18),
          ],

          if (showThemes) ...[
            const Text(
              '🎨 ألوان ثيم التطبيق',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            const SizedBox(height: 8),
            ..._flow(context, _themes.map((t) {
              final (key, label, sub, col, cost) = t;
              final active = s.themeColorKey == key;
              final itemId = 'theme:$key';
              final owned = cost == 0 || s.ownedShopItems.contains(itemId);
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: active ? col : cs.outlineVariant,
                    width: active ? 2 : 1,
                  ),
                ),
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: col, radius: 17),
                  title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
                  trailing: active
                      ? const Chip(label: Text('مُفعّل ✓'))
                      : FilledButton.tonal(
                          onPressed: () => _buyOrEquip(
                            context,
                            cost: cost,
                            alreadyOwned: owned,
                            ownedItemId: itemId,
                            updated: s.copyWith(themeColorKey: key),
                            msg: 'تم تفعيل ثيم $label 🎨',
                          ),
                          child: Text(owned ? 'تفعيل' : '$cost XP'),
                        ),
                ),
              );
            }).toList()),
            const SizedBox(height: 18),
          ],

          if (showAccs) ...[
            const Text(
              '👑 إكسسوارات شخصية ساعو (Vector)',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            const SizedBox(height: 8),
            ..._flow(context, _accessories.map((a) {
              final (key, label, sub, cost) = a;
              final active = s.mascotAccessory == key;
              final itemId = 'acc:$key';
              final owned = cost == 0 || s.ownedShopItems.contains(itemId);
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: active ? cs.primary : cs.outlineVariant,
                    width: active ? 2 : 1,
                  ),
                ),
                child: ListTile(
                  leading: SaatyLottie(
                    assetName: 'mascot_welcome.json',
                    size: 50,
                    accessoryKey: key,
                  ),
                  title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
                  trailing: active
                      ? const Chip(label: Text('يرتديه ✓'))
                      : FilledButton.tonal(
                          onPressed: () => _buyOrEquip(
                            context,
                            cost: cost,
                            alreadyOwned: owned,
                            ownedItemId: itemId,
                            updated: s.copyWith(mascotAccessory: key),
                            msg: 'ساعو يرتدي الآن: $label',
                          ),
                          child: Text(owned ? 'اختيار' : '$cost XP'),
                        ),
                ),
              );
            }).toList()),
            const SizedBox(height: 18),
          ],

          if (showFlags) ...[
            const Text(
              '🏳️ ساعو بأعلام الدول (إصدارات مميزة)',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            const SizedBox(height: 8),
            ..._flow(context, _flags.map((f) {
              final (key, label, sub, cost) = f;
              final active = s.mascotAccessory == key;
              final itemId = 'acc:$key';
              final owned = s.ownedShopItems.contains(itemId);
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: active ? cs.primary : cs.outlineVariant,
                    width: active ? 2 : 1,
                  ),
                ),
                child: ListTile(
                  leading: SaatyLottie(
                    assetName: 'mascot_proud.json',
                    size: 54,
                    accessoryKey: key,
                  ),
                  title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
                  trailing: active
                      ? const Chip(label: Text('يرفعه ✓'))
                      : FilledButton.tonal(
                          onPressed: () => _buyOrEquip(
                            context,
                            cost: cost,
                            alreadyOwned: owned,
                            ownedItemId: itemId,
                            updated: s.copyWith(mascotAccessory: key),
                            msg: 'ساعو يرفع الآن: $label',
                          ),
                          child: Text(owned ? 'اختيار' : '$cost XP'),
                        ),
                ),
              );
            }).toList()),
            const SizedBox(height: 18),
          ],

          if (showBadges) ...[
            const Text(
              '🏅 أيقونات البروفايل والدوري',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount:
                    SaatyPaletteScope.maybeMetricsOf(context) != null ? 4 : 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.45,
              ),
              itemCount: _avatarBadges.length,
              itemBuilder: (context, idx) {
                final (emoji, label, cost) = _avatarBadges[idx];
                final active = s.avatarEmoji == emoji;
                final itemId = 'badge:$emoji';
                final owned = cost == 0 || s.ownedShopItems.contains(itemId);
                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: active ? cs.primary : cs.outlineVariant,
                      width: active ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Text(emoji, style: const TextStyle(fontSize: 28)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              label,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(
                        width: double.infinity,
                        height: 32,
                        child: active
                            ? const Center(
                                child: Text(
                                  'مُفعّلة ✓',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F766E),
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: () => _buyOrEquip(
                                  context,
                                  cost: cost,
                                  alreadyOwned: owned,
                                  ownedItemId: itemId,
                                  updated: s.copyWith(avatarEmoji: emoji),
                                  msg: 'تم تفعيل أيقونة $label $emoji',
                                ),
                                child: Text(
                                  owned ? 'اختيار' : '$cost XP',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
    ];
  }

  /// On the desktop the items are laid out on the shell grid; on a phone they
  /// stay the single column they were.
  List<Widget> _flow(BuildContext context, List<Widget> items) {
    if (SaatyPaletteScope.maybeMetricsOf(context) == null) return items;
    return [DesktopGridFlow(span: 4, children: items)];
  }
}
