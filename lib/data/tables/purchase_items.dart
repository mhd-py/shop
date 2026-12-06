import 'package:drift/drift.dart';

import 'purchase_bills.dart';

/// One line of a supplier bill. Money is in paise, qty in pieces.
class PurchaseItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get billId => integer().references(PurchaseBills, #id)();

  /// Plain int: the product may be deleted later.
  IntColumn get productId => integer().nullable()();
  TextColumn get productName => text()();
  IntColumn get quantity => integer()();
  IntColumn get costPiecePaise => integer()();
  IntColumn get mrpPaise => integer().nullable()();
}
