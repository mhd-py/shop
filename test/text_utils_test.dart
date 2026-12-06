import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/text_utils.dart';

void main() {
  test('number cleanup', () {
    expect(numbersIn('65.722.50'), [65.72, 2.5]);
    expect(numbersIn('32,86'), [32.86]);
    expect(numbersIn('404.96)'), [404.96]);
    expect(numbersIn('81.90|2.50'), [81.9, 2.5]);
    expect(numbersIn('.00'), [0.0]);
    expect(isNumericToken('Classic(38)'), false);
    expect(isNumericToken('2|FC'), false);
    expect(isNumericToken('404.96)'), true);
  });

  test('name cleanup', () {
    expect(cleanName(['2|FC', 'SCALE', '15CM']), 'FC SCALE 15CM');
    expect(cleanName(['3BALAJI', 'WAX', 'CRAYONS', 'MRP']),
        'BALAJI WAX CRAYONS');
    expect(cleanName(['34011190o', 'GM', 'DYNA', 'WHITE(40)']),
        'GM DYNA WHITE(40)');
  });
}
