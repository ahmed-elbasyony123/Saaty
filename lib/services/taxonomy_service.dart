import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_log.dart';

class CategoryDef {
  final String name;
  final String emoji;
  final int colorValue;

  const CategoryDef({
    required this.name,
    this.emoji = '🏷️',
    this.colorValue = 0xFF0F766E,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'emoji': emoji,
        'color': colorValue,
      };

  factory CategoryDef.fromJson(Map<String, dynamic> json) => CategoryDef(
        name: (json['name'] as String?) ?? 'عام',
        emoji: (json['emoji'] as String?) ?? '🏷️',
        colorValue: (json['color'] as num?)?.toInt() ?? 0xFF0F766E,
      );
}

class TagDef {
  final String label;
  final String category;

  const TagDef({required this.label, required this.category});

  Map<String, dynamic> toJson() => {'label': label, 'category': category};

  factory TagDef.fromJson(Map<String, dynamic> json) => TagDef(
        label: (json['label'] as String?) ?? '',
        category: (json['category'] as String?) ?? 'عمل',
      );
}

/// User-editable categories and quick tags, stored in SharedPreferences.
class TaxonomyService {
  /// The category an entry gets when nothing matched.
  ///
  /// It is a real category the user can see, pick and change; the app just
  /// does not claim to know which one applies. A defaulted work category
  /// inflated every work-hour figure the way an invented statistic would.
  static const String uncategorized = 'غير مصنف';

  static const CategoryDef uncategorizedDef = CategoryDef(
    name: uncategorized,
    emoji: '🏷️',
    colorValue: 0xFF6B7280,
  );

  static const _categoriesKey = 'saaty_categories_v1';
  static const _tagsKey = 'saaty_tags_v1';

  static const List<CategoryDef> defaultCategories = [
    CategoryDef(name: 'عمل', emoji: '💼', colorValue: 0xFF0F766E),
    CategoryDef(name: 'دراسة', emoji: '📚', colorValue: 0xFF2563EB),
    CategoryDef(name: 'شخصي', emoji: '🌱', colorValue: 0xFF16A34A),
    CategoryDef(name: 'صحة', emoji: '💪', colorValue: 0xFFEA580C),
    CategoryDef(name: 'راحة', emoji: '☕', colorValue: 0xFF9333EA),
    CategoryDef(name: 'تشتت', emoji: '⚠️', colorValue: 0xFFDC2626),
    uncategorizedDef,
  ];

  /// Adds a built-in the saved list predates. Only [uncategorizedDef] is
  /// added: a category the user deleted must stay deleted, but the app now
  /// writes this one, so it has to exist in the picker.
  static List<CategoryDef> withBuiltIns(List<CategoryDef> categories) {
    final names = categories.map((c) => c.name).toSet();
    if (names.contains(uncategorized)) return List.of(categories);
    return [...categories, uncategorizedDef];
  }

  static const List<TagDef> defaultTags = [
    TagDef(label: 'برمجة 💻', category: 'عمل'),
    TagDef(label: 'مذاكرة 📚', category: 'دراسة'),
    TagDef(label: 'اجتماع 🤝', category: 'عمل'),
    TagDef(label: 'قراءة 📖', category: 'دراسة'),
    TagDef(label: 'رياضة 🏃', category: 'صحة'),
    TagDef(label: 'راحة ☕', category: 'راحة'),
    TagDef(label: 'تشتت سوشيال ⚠️', category: 'تشتت'),
  ];

  static const List<String> emojiChoices = [
    '💼', '📚', '🌱', '💪', '☕', '⚠️', '🎯', '💡', '🎨', '🎮', '🏠', '❤️', '💰', '✈️', '🧘', '🏷️'
  ];

  static const List<int> colorChoices = [
    0xFF0F766E, 0xFF2563EB, 0xFF16A34A, 0xFFEA580C,
    0xFF9333EA, 0xFFDC2626, 0xFF0891B2, 0xFFCA8A04,
  ];

  static Future<List<CategoryDef>> loadCategories() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_categoriesKey);
      if (raw == null) return List.of(defaultCategories);
      final list = (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(CategoryDef.fromJson)
          .where((c) => c.name.trim().isNotEmpty)
          .toList();
      if (list.isEmpty) return List.of(defaultCategories);
      return withBuiltIns(list);
    } catch (e, st) {
      logError('loadCategories', e, st);
      return List.of(defaultCategories);
    }
  }

  static Future<void> saveCategories(List<CategoryDef> categories) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _categoriesKey,
        jsonEncode(categories.map((c) => c.toJson()).toList()),
      );
    } catch (e, st) {
      logError('saveCategories', e, st);
    }
  }

  static Future<List<TagDef>> loadTags(List<CategoryDef> categories) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_tagsKey);
      if (raw == null) return List.of(defaultTags);
      return (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(TagDef.fromJson)
          .where((t) => t.label.trim().isNotEmpty)
          .toList();
    } catch (e, st) {
      logError('loadTags', e, st);
      return List.of(defaultTags);
    }
  }

  static Future<void> saveTags(List<TagDef> tags) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _tagsKey,
        jsonEncode(tags.map((t) => t.toJson()).toList()),
      );
    } catch (e, st) {
      logError('saveTags', e, st);
    }
  }
}
