import '../data/product_repository.dart';

/// A product the scanned name might refer to.
class MatchCandidate {
  const MatchCandidate(this.id, this.name);
  final int id;
  final String name;
}

class ProductSuggestion {
  const ProductSuggestion(this.id, this.name, this.score, this.exact);
  final int id;
  final String name;

  /// 0 to 1. Higher is closer.
  final double score;

  /// Same name after trimming, lower-casing and collapsing spaces.
  final bool exact;
}

const _noise = {'pkt', 'mrp', 'pc', 'pcs', 'no', 'gm', 'gms', 'g', 'ml', 'kg', 'l'};
final _sizeRe = RegExp(r'^(\d+)(g|gm|gms|ml|kg|l|pcs)$');

String _unit(String u) => (u == 'gm' || u == 'gms') ? 'g' : u;

/// Words that identify the product, and its size tokens like "75g".
({Set<String> words, Set<String> sizes}) nameTokens(String name) {
  final raw = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .split(' ')
      .where((e) => e.isNotEmpty)
      .toList();
  final words = <String>{};
  final sizes = <String>{};
  for (var i = 0; i < raw.length; i++) {
    final t = raw[i];
    final joined = _sizeRe.firstMatch(t);
    if (joined != null) {
      sizes.add('${joined[1]}${_unit(joined[2]!)}');
    } else if (RegExp(r'^\d+$').hasMatch(t)) {
      // A number followed by a unit is a size, otherwise it is an MRP etc.
      if (i + 1 < raw.length && RegExp(r'^(g|gm|gms|ml|kg|l)$').hasMatch(raw[i + 1])) {
        sizes.add('$t${_unit(raw[i + 1])}');
        i++;
      }
    } else if (!_noise.contains(t)) {
      words.add(t);
    }
  }
  return (words: words, sizes: sizes);
}

/// Up to [limit] closest products, best first. Needs at least half the words
/// in common, and sizes must not clash.
List<ProductSuggestion> suggestProducts(
  String scanned,
  List<MatchCandidate> products, {
  int limit = 3,
}) {
  final key = ProductRepository.keyOf(scanned);
  final a = nameTokens(scanned);
  final out = <ProductSuggestion>[];
  for (final p in products) {
    if (ProductRepository.keyOf(p.name) == key) {
      out.add(ProductSuggestion(p.id, p.name, 1, true));
      continue;
    }
    final b = nameTokens(p.name);
    if (a.words.isEmpty || b.words.isEmpty) continue;
    if (a.sizes.isNotEmpty &&
        b.sizes.isNotEmpty &&
        a.sizes.intersection(b.sizes).isEmpty) {
      continue;
    }
    final common = a.words.intersection(b.words).length;
    final all = a.words.union(b.words).length;
    final score = common / all;
    if (score >= 0.5) out.add(ProductSuggestion(p.id, p.name, score, false));
  }
  out.sort((x, y) => y.score.compareTo(x.score));
  return out.take(limit).toList();
}
