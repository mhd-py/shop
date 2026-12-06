import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop/data/database.dart';
import 'package:shop/data/purchase_repository.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/purchase_from_review.dart';
import 'package:shop/scan/review_model.dart';

ReviewResult review(String name) => buildReview(
    parseDumpWords(File('test/fixtures/$name.txt').readAsStringSync()),
    const []);

void main() {
  late AppDatabase db;
  late PurchaseRepository repo;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = PurchaseRepository(db);
  });
  tearDown(() => db.close());

  test('bill 2 becomes a verified purchase with its header facts', () {
    final r = review('bill2_full');
    final i = purchaseFromReview(lines: r.lines, result: r, photoHash: 'h');
    expect(i.lines.length, 3);
    expect(i.supplierGstin, '32AARFT4615P1ZL');
    expect(i.invoiceNo, 'A4048/24-25');
    expect(i.billDate, DateTime(2026, 11, 23));
    expect(i.printedTotalPaise, 31800);
    expect(i.verified, true);
    expect(i.photoHash, 'h');
  });

  test('leaving a line out makes the bill unverified', () {
    final r = review('bill2_full');
    final i = purchaseFromReview(lines: r.lines.take(2).toList(), result: r);
    expect(i.verified, false);
    expect(i.printedTotalPaise, null);
  });

  test('bill 2 saves, shows in the list, blocks a second save, and undoes',
      () async {
    final r = review('bill2_full');
    final input = purchaseFromReview(lines: r.lines, result: r);
    final saved = await repo.save(input);
    expect([saved.added, saved.updated], [3, 0]);

    final bills = await repo.loadBills();
    expect(bills.single.supplierName, 'TRENDS TODAY BOOKS (KALPETTA) LLP');
    expect(bills.single.items.length, 3);
    expect(bills.single.bill.verified, true);

    await expectLater(repo.save(input), throwsA(isA<PurchaseDuplicate>()));
    expect(await db.select(db.products).get(), hasLength(3));

    await repo.undo(saved.billId);
    expect(await db.select(db.products).get(), isEmpty);
    expect((await repo.loadBills()).single.bill.undoneAt, isNotNull);
  });

  test('bill 1 has no header, so the photo fingerprint blocks a repeat',
      () async {
    final r = review('bill1_full');
    final input = purchaseFromReview(
        lines: r.lines, result: r, photoHash: 'a' * 64);
    expect(input.supplierGstin, null);
    await repo.save(input);
    final d = await expectLater(repo.save(input), throwsA(isA<PurchaseDuplicate>()))
        .then((_) => repo.findDuplicate(input));
    expect(d!.reason, 'same photo');
    expect(await db.select(db.products).get(), hasLength(5));
  });
}
