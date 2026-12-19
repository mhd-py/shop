import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/core/reminder.dart';
import 'package:shop/core/statement_pdf.dart';
import 'package:shop/data/statement_repository.dart';

ByteData _font(String n) =>
    ByteData.sublistView(File('assets/fonts/$n').readAsBytesSync());

PendingLine _line(int i, {int pending = 12500}) => PendingLine(
      label: 'Bill 2026120${i % 9 + 1}-00${i % 9 + 1}',
      date: DateTime(2026, 12, 1 + i % 18),
      billAmountPaise: pending + 5000,
      pendingPaise: pending,
      daysOld: 18 - i % 18,
    );

PendingStatement _stmt(List<PendingLine> lines, {int? balance}) =>
    PendingStatement(
      customerName: 'Ravi Kumar',
      phone: '9876543210',
      balancePaise: balance ?? lines.fold(0, (a, l) => a + l.pendingPaise),
      lines: lines,
      generatedAt: DateTime(2026, 12, 19),
    );

Future<Uint8List> _build(PendingStatement s,
        {String shop = 'Sree Stores', String upi = 'shop@upi'}) =>
    buildStatementPdf(
      s,
      regularFont: _font('statement-regular.ttf'),
      boldFont: _font('statement-bold.ttf'),
      shopName: shop,
      upiId: upi,
      message: reminderText(
          name: s.customerName, shop: shop, amountPaise: s.balancePaise),
    );

bool _isPdf(Uint8List b) => String.fromCharCodes(b.take(5)) == '%PDF-';

void main() {
  test('sample statement is a valid PDF (see build/sample_statement.pdf)',
      () async {
    final s = _stmt([
      PendingLine(
          label: 'Earlier balance',
          date: null,
          billAmountPaise: 4000,
          pendingPaise: 4000,
          daysOld: 0),
      _line(1),
      _line(2, pending: 99900),
      _line(3),
    ]);
    final bytes = await _build(s);
    expect(_isPdf(bytes), isTrue);
    Directory('build').createSync(recursive: true);
    File('build/sample_statement.pdf').writeAsBytesSync(bytes);
  });

  test('a long list flows onto several pages', () async {
    final bytes = await _build(_stmt([for (var i = 0; i < 80; i++) _line(i)]));
    expect(_isPdf(bytes), isTrue);
    Directory('build').createSync(recursive: true);
    File('build/sample_long.pdf').writeAsBytesSync(bytes);
  });

  test('settled account, no shop name and no UPI still builds', () async {
    final bytes = await _build(_stmt(const [], balance: 0), shop: '', upi: '');
    expect(_isPdf(bytes), isTrue);
  });
}
