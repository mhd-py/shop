import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/product_match.dart';

const products = [
  MatchCandidate(1, 'Dyna Lime'),
  MatchCandidate(2, 'Dyna Rose'),
  MatchCandidate(3, 'Kopiko Cappuccino'),
  MatchCandidate(4, 'Chandrika 100g Classic'),
  MatchCandidate(5, 'Balaji Wax Crayons'),
];

void main() {
  test('token cleanup ignores MRP, units and filler', () {
    final t = nameTokens('GM DYNA LIME(40)');
    expect(t.words, {'dyna', 'lime'});
    expect(t.sizes, isEmpty);
    expect(nameTokens('Dyna Lime 39 GM').sizes, {'39g'});
    expect(nameTokens('Chandrika 75g Classic(38)').sizes, {'75g'});
  });

  test('closest product is suggested, others are not', () {
    final s = suggestProducts('GM DYNA LIME(40)', products);
    expect(s.map((e) => e.id), [1]);
    expect(s.first.exact, false);
    expect(suggestProducts('GM DYNA ROSE(40)', products).first.id, 2);
  });

  test('exact name is marked exact', () {
    final s = suggestProducts('  balaji   WAX crayons ', products);
    expect(s.first.id, 5);
    expect(s.first.exact, true);
  });

  test('pack word and MRP are ignored', () {
    final s = suggestProducts('Kopiko Cappuccino (PKT)100', products);
    expect(s.first.id, 3);
  });

  test('different size is never suggested', () {
    expect(suggestProducts('Chandrika 75g Classic(38)', products), isEmpty);
  });

  test('unknown product gets no suggestion', () {
    expect(suggestProducts('Index 6S GSM A4', products), isEmpty);
  });
}
