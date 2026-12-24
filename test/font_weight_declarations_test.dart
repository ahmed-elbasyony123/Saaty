// Guards the offline Cairo font setup in pubspec.yaml.
//
// A FontWeight with no matching font file does not fail the build: Flutter
// silently picks the nearest declared weight, so a screen asking for w900
// renders at 700 and the only symptom is type that looks lighter than
// intended. This suite turns that into a failure that names the weight and the
// call sites.
//
// pubspec.yaml is parsed by hand rather than with package:yaml so the guard
// adds no dependency to the app.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The family the app's themes set (lib/app/saaty_app.dart) and pubspec ships.
const String _family = 'Cairo';

/// Weights of the two named FontWeight constants. `wNNN` carries its own.
const Map<String, int> _namedWeights = <String, int>{
  'normal': 400,
  'bold': 700,
};

/// A FontWeight literal in lib/ source: w100..w900, or one of the two names.
final RegExp _weightUse = RegExp(r'FontWeight\.(w[1-9]00|bold|normal)\b');

void main() {
  final File pubspecFile = File('pubspec.yaml');
  final Directory libDir = Directory('lib');

  test('the suite runs from the package root', () {
    expect(
      pubspecFile.existsSync() && libDir.existsSync(),
      isTrue,
      reason:
          'pubspec.yaml or lib/ is not under ${Directory.current.path}; '
          'run `flutter test` from the package root.',
    );
  });

  test('every FontWeight in lib/ has a Cairo font file in pubspec.yaml', () {
    final Map<int, String> declared = parseDeclaredWeights(
      pubspecFile.readAsStringSync(),
      _family,
    );
    expect(
      declared,
      isNotEmpty,
      reason:
          'no "$_family" font weights were found in the `flutter: fonts:` '
          'block of pubspec.yaml, so this guard cannot tell which weights the '
          'app ships. Check that the block still lists `- family: $_family`.',
    );

    final Map<int, Set<String>> used = collectUsedWeights(libDir);
    expect(
      used,
      isNotEmpty,
      reason:
          'no FontWeight literals were found under ${libDir.path}; the '
          'scan is not looking at the app sources.',
    );

    final List<int> missing =
        used.keys.where((int weight) => !declared.containsKey(weight)).toList()
          ..sort();
    expect(
      missing,
      isEmpty,
      reason: missing
          .map((int weight) {
            final List<String> sites = used[weight]!.toList()..sort();
            final String plural = sites.length == 1 ? '' : 's';
            final String shown = sites.length <= 10
                ? sites.join(', ')
                : '${sites.take(10).join(', ')} (+${sites.length - 10} more)';
            return 'FontWeight.w$weight has no $_family font file at weight '
                '$weight in pubspec.yaml, so it silently renders at the nearest '
                'declared weight. Used ${sites.length} time$plural: $shown';
          })
          .join('\n'),
    );
  });

  test('every Cairo font file pubspec.yaml declares exists', () {
    final Map<int, String> declared = parseDeclaredWeights(
      pubspecFile.readAsStringSync(),
      _family,
    );
    for (final MapEntry<int, String> entry in declared.entries) {
      expect(
        File(entry.value).existsSync(),
        isTrue,
        reason:
            'pubspec.yaml declares ${entry.value} at weight '
            '${entry.key}, but that file is missing, so text at '
            'w${entry.key} has nothing to render with.',
      );
    }
  });

  test('the pubspec parser follows families, assets and weights', () {
    // A reformat of the fonts block should fail here instead of quietly
    // leaving the guard above with nothing to check.
    const String snippet = '''
flutter:
  assets:
    - assets/fonts/OFL.txt
  fonts:
    - family: Cairo
      fonts:
        - asset: assets/fonts/Cairo-Regular.ttf
        - asset: assets/fonts/Cairo-Black.ttf
          weight: 900
    - family: Other
      fonts:
        - asset: assets/fonts/Other-Thin.ttf
          weight: 100
''';
    expect(parseDeclaredWeights(snippet, 'Cairo'), <int, String>{
      400: 'assets/fonts/Cairo-Regular.ttf',
      900: 'assets/fonts/Cairo-Black.ttf',
    });
  });
}

/// One `- asset:` entry under a `- family:` block of the pubspec's
/// `flutter: fonts:` section.
class FontAsset {
  FontAsset({required this.family, required this.asset, required this.weight});

  final String family;
  final String asset;
  final int? weight;
}

/// Every font asset the pubspec declares, in file order.
List<FontAsset> parseFontAssets(String pubspec) {
  final List<FontAsset> assets = <FontAsset>[];
  final _CommentStripper stripper = _CommentStripper();
  String? family;
  String? asset;
  int? weight;
  bool inFonts = false;
  int fontsIndent = 0;

  void flush() {
    if (asset != null) {
      assets.add(
        FontAsset(family: family ?? '', asset: asset!, weight: weight),
      );
    }
    asset = null;
    weight = null;
  }

  for (final String rawLine in pubspec.split('\n')) {
    final String line = stripper.strip(rawLine);
    final String text = line.trim();
    if (text.isEmpty) {
      continue;
    }
    final int indent = line.length - line.trimLeft().length;
    if (!inFonts) {
      if (text == 'fonts:') {
        inFonts = true;
        fontsIndent = indent;
      }
      continue;
    }
    if (indent <= fontsIndent) {
      flush();
      inFonts = false;
      continue;
    }
    if (text.startsWith('- family:')) {
      flush();
      family = _value(text, '- family:');
      continue;
    }
    if (text.startsWith('- asset:')) {
      flush();
      asset = _value(text, '- asset:');
      continue;
    }
    if (text.startsWith('weight:')) {
      weight = int.tryParse(_value(text, 'weight:'));
    }
  }
  flush();
  return assets;
}

/// The weight -> asset map for one family, with Flutter's default weight of
/// 400 applied to entries that omit `weight:`.
Map<int, String> parseDeclaredWeights(String pubspec, String family) {
  final Map<int, String> weights = <int, String>{};
  for (final FontAsset font in parseFontAssets(pubspec)) {
    if (font.family != family) {
      continue;
    }
    weights[font.weight ?? 400] = font.asset;
  }
  return weights;
}

/// Every FontWeight used under [lib], as weight -> `path:line` call sites.
Map<int, Set<String>> collectUsedWeights(Directory lib) {
  final Map<int, Set<String>> used = <int, Set<String>>{};
  final List<File> files =
      lib
          .listSync(recursive: true)
          .whereType<File>()
          .where((File file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((File a, File b) => a.path.compareTo(b.path));
  for (final File file in files) {
    final String shown = file.path.replaceAll('\\', '/');
    final _CommentStripper stripper = _CommentStripper();
    final List<String> lines = file.readAsLinesSync();
    for (int line = 0; line < lines.length; line++) {
      for (final RegExpMatch match in _weightUse.allMatches(
        stripper.strip(lines[line]),
      )) {
        final String token = match.group(1)!;
        final int weight =
            _namedWeights[token] ?? int.parse(token.substring(1));
        used.putIfAbsent(weight, () => <String>{}).add('$shown:${line + 1}');
      }
    }
  }
  return used;
}

String _value(String line, String key) =>
    line.substring(key.length).trim().replaceAll("'", '').replaceAll('"', '');

/// Removes `//` and `/* */` comments one line at a time, so a weight named in a
/// comment is not mistaken for a call site. String literals are tracked so the
/// `//` in a URL survives.
class _CommentStripper {
  bool _inBlock = false;

  String strip(String line) {
    final StringBuffer kept = StringBuffer();
    String quote = '';
    int index = 0;
    while (index < line.length) {
      if (_inBlock) {
        final int end = line.indexOf('*/', index);
        if (end < 0) {
          return kept.toString();
        }
        _inBlock = false;
        index = end + 2;
        continue;
      }
      final String char = line[index];
      if (quote.isNotEmpty) {
        kept.write(char);
        if (char == '\\' && index + 1 < line.length) {
          kept.write(line[index + 1]);
          index += 2;
          continue;
        }
        if (char == quote) {
          quote = '';
        }
        index++;
        continue;
      }
      if (char == "'" || char == '"') {
        quote = char;
        kept.write(char);
        index++;
        continue;
      }
      if (char == '/' && index + 1 < line.length) {
        final String next = line[index + 1];
        if (next == '/') {
          return kept.toString();
        }
        if (next == '*') {
          _inBlock = true;
          index += 2;
          continue;
        }
      }
      kept.write(char);
      index++;
    }
    return kept.toString();
  }
}
