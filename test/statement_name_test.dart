import 'package:flutter_test/flutter_test.dart';
import 'package:shop/core/share_pdf.dart';

void main() {
  final d = DateTime(2026, 12, 9);
  test('file name is plain and dated', () {
    expect(statementFileName('Ravi Kumar', d), 'Statement-Ravi_Kumar-20261209.pdf');
    expect(statementFileName('  A/B: C.  ', d), 'Statement-A_B_C-20261209.pdf');
  });
  test('names without plain letters fall back', () {
    expect(statementFileName('രവി', d), 'Statement-Customer-20261209.pdf');
  });
}
