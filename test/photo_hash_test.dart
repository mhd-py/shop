import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/core/photo_hash.dart';

void main() {
  test('same bytes give same hash, different bytes differ', () {
    final a = Uint8List.fromList([1, 2, 3]);
    final b = Uint8List.fromList([1, 2, 3]);
    final c = Uint8List.fromList([1, 2, 4]);
    expect(photoHash(a), photoHash(b));
    expect(photoHash(a), isNot(photoHash(c)));
    expect(photoHash(a).length, 64);
  });
}
