import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/table_reader.dart';

const _labels = {
  'qty': [['Qty'], ['Quantity'], ['Oty'], ['Pcs']],
  'rate': [['Rate'], ['Price'], ['Unit', 'Price']],
  'gross': [['Gross'], ['Gross', 'Value']],
  'total': [['Total'], ['Amount'], ['Net', 'Amount']],
  'mrp': [['MRP'], ['Mrp']],
  'gst': [['GST', '%'], ['Gst']],
  'disc': [['Disc'], ['Discount']],
};
const _core = {'qty', 'rate', 'gross', 'total'};

String _m(double v) => v.toStringAsFixed(2);

class Truth {
  Truth(this.q, this.rate, this.gross, this.total, this.missing, this.glued);
  final int q, rate, gross, total;
  final bool missing, glued;
}

/// Random bill with real arithmetic, glued qty+rate cells and lost cells.
({List<OcrWord> words, List<Truth> truth}) gen(int seed) {
  final rnd = Random(seed);
  final extras = ['mrp', 'gst', 'disc']..shuffle(rnd);
  final roles = ['qty', 'rate', 'gross', 'total', ...extras.take(rnd.nextInt(4))]
    ..shuffle(rnd);
  final n = 6 + seed % 6;
  final words = <OcrWord>[];
  void add(String t, double l, double top, double wd) =>
      words.add(OcrWord(t, l, top, l + wd, top + 30));
  double right(int c) => 700.0 + c * 300;

  add('SHOP', 100, 40, 120);
  add('Date', 500, 100, 80);
  add('12/11/2026', 600, 100, 200);
  for (var c = 0; c < roles.length; c++) {
    final opts = _labels[roles[c]]!;
    final label = opts[rnd.nextInt(opts.length)];
    final r = right(c);
    if (label.length == 1) {
      add(label[0], r - 90, 170, 90);
    } else {
      add(label[0], r - 180, 170, 85);
      add(label[1], r - 85, 170, 85);
    }
  }

  final qi = roles.indexOf('qty'), ri = roles.indexOf('rate');
  var glueLeft = n ~/ 4;
  final truth = <Truth>[];
  for (var i = 0; i < n; i++) {
    final y = 240 + i * 70 + (rnd.nextDouble() - 0.5) * 8;
    add('Item $i', 100, y, 150);
    final q = rnd.nextInt(40) + 2;
    final rateP = rnd.nextInt(9000) + 100;
    final grossP = q * rateP;
    final pct = [0, 5, 12, 18][rnd.nextInt(4)];
    final totalP = (grossP * (100 + pct) / 100).round();
    final glued = qi + 1 == ri && glueLeft > 0 && rnd.nextInt(3) == 0;
    if (glued) glueLeft--;
    var missing = false;
    final text = {
      'qty': '$q',
      'rate': _m(rateP / 100),
      'gross': _m(grossP / 100),
      'total': _m(totalP / 100),
      'mrp': _m(rateP * 1.3 / 100),
      'gst': _m(pct.toDouble()),
      'disc': '0.00',
    };
    for (var c = 0; c < roles.length; c++) {
      final role = roles[c];
      if (glued && (role == 'qty' || role == 'rate')) continue;
      if (rnd.nextInt(15) == 0) {
        if (_core.contains(role)) missing = true;
        continue;
      }
      final s = text[role]!;
      final wd = 14.0 * s.length;
      add(s, right(c) + (rnd.nextDouble() - 0.5) * 6 - wd, y, wd);
    }
    if (glued) {
      add('$q${_m(rateP / 100)}', right(qi) - 90, y, right(ri) - right(qi) + 90);
    }
    truth.add(Truth(q, rateP, grossP, totalP, missing, glued));
  }

  final fy = 240.0 + n * 70 + 40;
  add('Total', 100, fy, 100);
  add('123.45', right(0) - 90, fy, 90);
  return (words: words, truth: truth);
}

List<OcrWord> wordsOf(String name) =>
    parseDumpWords(File('test/fixtures/$name.txt').readAsStringSync());

void main() {
  test('200 random bills: verified lines are exactly right, none silently wrong',
      () {
    var unverified = 0, total = 0;
    for (var seed = 0; seed < 200; seed++) {
      final g = gen(seed);
      final tr = readTable(g.words);
      expect(tr, isNotNull, reason: 'seed $seed: no table read');
      expect(tr!.confident, true, reason: 'seed $seed: roles not confident');
      expect(tr.lines.length, g.truth.length, reason: 'seed $seed: line count');
      for (var i = 0; i < g.truth.length; i++) {
        final l = tr.lines[i], t = g.truth[i];
        final tag = 'seed $seed row $i (missing ${t.missing}, glued ${t.glued}) '
            'got q=${l.qty} r=${l.ratePaise} g=${l.grossPaise} '
            't=${l.totalPaise} repairs=${l.repairs} amb=${l.ambiguous}';
        expect(l.name, 'Item $i', reason: tag);
        total++;
        if (l.verified) {
          expect([l.qty, l.ratePaise, l.grossPaise, l.totalPaise],
              [t.q, t.rate, t.gross, t.total],
              reason: 'WRONG BUT VERIFIED: $tag');
        } else {
          unverified++;
          expect(t.missing || t.glued, true,
              reason: 'undamaged row left unverified: $tag');
        }
      }
    }
    // Damaged rows are a minority, so most lines must be verified.
    expect(unverified, lessThan(total * 0.15), reason: '$unverified of $total');
  });

  test('bill 1 (real): five verified lines', () {
    final tr = readTable(wordsOf('bill1_full'))!;
    expect(tr.lines.length, 5);
    final want = [
      ('Chandrika 75g Classic(38)', 12, 3214, 38568, 40496, 3800),
      ('GM DYNA LIME(40)', 2, 3286, 6572, 6900, 4000),
      ('GM DYNA ROSE(40)', 2, 3286, 6572, 6900, 4000),
      ('GM DYNA WHITE(40)', 2, 3286, 6572, 6900, 4000),
      ('Kopiko Cappuccino (PKT)100', 1, 8190, 8190, 8598, 10000),
    ];
    for (var i = 0; i < 5; i++) {
      final l = tr.lines[i], w = want[i];
      final tag = 'line $i: ${l.name} q=${l.qty} r=${l.ratePaise} '
          'g=${l.grossPaise} t=${l.totalPaise} ${l.repairs}';
      expect(l.name, w.$1, reason: tag);
      expect([l.qty, l.ratePaise, l.grossPaise, l.totalPaise, l.mrpPaise],
          [w.$2, w.$3, w.$4, w.$5, w.$6],
          reason: tag);
      expect(l.verified, true, reason: tag);
    }
  });

  test('bill 2 (real): glued qty+rate split by the maths', () {
    final tr = readTable(wordsOf('bill2_full'))!;
    expect(tr.lines.length, 3);
    final want = [
      ('INDEX 6S GSM A4 500PCS PKT4802', 1, 17797, 17797, 21001, 32400),
      ('FC SCALE 15CM', 10, 318, 3178, 3750, 500),
      ('BALAJI WAX CRAYONS', 10, 700, 7000, 7000, 1200),
    ];
    for (var i = 0; i < 3; i++) {
      final l = tr.lines[i], w = want[i];
      final tag = 'line $i: ${l.name} q=${l.qty} r=${l.ratePaise} '
          'g=${l.grossPaise} t=${l.totalPaise} ${l.repairs} '
          'roles ${tr.roles.byRole}';
      expect(l.name, w.$1, reason: tag);
      expect([l.qty, l.ratePaise, l.grossPaise, l.totalPaise, l.mrpPaise],
          [w.$2, w.$3, w.$4, w.$5, w.$6],
          reason: tag);
      expect(l.verified, true, reason: tag);
    }
    expect(tr.lines[0].repairs, contains('glued qty+rate'));
  });
}
