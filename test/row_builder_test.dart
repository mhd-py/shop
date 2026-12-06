import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/table_reader.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/row_builder.dart';

/// A made-up table with tilt, curve, jitter and missing cells.
List<OcrWord> synth(int seed, int nRows) {
  final rnd = Random(seed);
  final slope = (rnd.nextDouble() - 0.5) * 0.08;
  final curve = rnd.nextDouble() * 0.000007 * (rnd.nextBool() ? 1 : -1);
  final out = <OcrWord>[];
  for (var r = 0; r < nRows; r++) {
    for (var c = 0; c < 6; c++) {
      if (c > 1 && rnd.nextInt(8) == 0) continue;
      final x = 100 + c * 420.0 + rnd.nextInt(30);
      final h = 28 + rnd.nextInt(6).toDouble();
      final y = 200 +
          r * 75.0 +
          slope * x +
          curve * (x - 1300) * (x - 1300) +
          (rnd.nextDouble() - 0.5) * 8;
      out.add(OcrWord('r${r}c$c', x, y, x + 150, y + h));
    }
  }
  return out;
}

void main() {
  test('200 random tilted and curved tables group into the right rows', () {
    for (var seed = 0; seed < 200; seed++) {
      final n = 4 + seed % 9;
      final rows = buildRows(synth(seed, n)).rows;
      expect(rows.length, n, reason: 'seed $seed: row count');
      for (var i = 0; i < rows.length; i++) {
        for (final w in rows[i].words) {
          expect(w.text.startsWith('r${i}c'), true,
              reason: 'seed $seed: ${w.text} landed in row $i');
        }
      }
    }
  });

  test('cleanWords drops specks and empty words', () {
    final words = [
      for (var i = 0; i < 6; i++) OcrWord('w$i', i * 100.0, 0, i * 100.0 + 50, 30),
      const OcrWord('.', 0, 0, 3, 4),
      const OcrWord(' ', 0, 0, 50, 30),
    ];
    expect(cleanWords(words).length, 6);
  });

  for (final f in [('bill1_full', 5), ('bill2_full', 3)]) {
    test('${f.$1}: real dump still gives ${f.$2} lines', () {
      final words = parseDumpWords(File('test/fixtures/${f.$1}.txt').readAsStringSync());
      expect(readTable(words)!.lines.length, f.$2);
    });
  }
}
