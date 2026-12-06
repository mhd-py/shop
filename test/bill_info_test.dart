import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/bill_info.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/table_reader.dart';

({BillInfo info, int sum}) read(String name) {
  final words =
      parseDumpWords(File('test/fixtures/$name.txt').readAsStringSync());
  final tr = readTable(words)!;
  final info = readBillInfo(tr.rows, lastItemRow: tr.layout.end - 1);
  final sum = tr.lines.fold<int>(0, (a, l) => a + (l.totalPaise ?? 0));
  return (info: info, sum: sum);
}

void main() {
  test('GSTIN check character', () {
    expect(gstinChecksumOk('32AARFT4615P1ZL'), true);
    expect(gstinChecksumOk('32AARFT4615P1ZK'), false);
  });

  test('date reading', () {
    expect(parseBillDate('23/112026'), DateTime(2026, 11, 23));
    expect(parseBillDate('23/11/2026'), DateTime(2026, 11, 23));
    expect(parseBillDate('31/02/2026'), null);
  });

  test('bill 2: supplier, GSTIN, invoice, date, printed total', () {
    final r = read('bill2_full');
    final info = r.info;
    expect(info.supplierName, 'TRENDS TODAY BOOKS (KALPETTA) LLP');
    expect(info.gstins.length, 1);
    expect(info.gstins.first.value, '32AARFT4615P1ZL');
    expect(info.gstins.first.checksumOk, true);
    expect(info.invoiceNo, 'A4048/24-25');
    expect(info.date, DateTime(2026, 11, 23));
    expect(info.totalCandidates, contains(31800));
    expect(pickPrintedTotal(info.totalCandidates, r.sum), 31800);
  });

  test('bill 1: no header in the crop, printed total found', () {
    final r = read('bill1_full');
    expect(r.info.supplierName, null);
    expect(r.info.gstins, isEmpty);
    expect(r.info.invoiceNo, null);
    expect(r.info.date, null);
    expect(pickPrintedTotal(r.info.totalCandidates, r.sum), 69794);
  });
}
