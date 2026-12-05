// ignore_for_file: avoid_print
import 'dart:io';

import 'package:shop/scan/ocr_dump.dart';

/// Usage: dart run tool/dump_rows.dart test/fixtures/bill1.txt
void main(List<String> args) {
  final words = parseDumpWords(File(args.first).readAsStringSync());
  final slope = estimateSlope(words);
  print('words: ${words.length}  slope: ${slope.toStringAsFixed(3)}');
  for (final r in groupRows(words, slope)) {
    print('${r.y.round().toString().padLeft(5)} | ${r.text}');
  }
}
