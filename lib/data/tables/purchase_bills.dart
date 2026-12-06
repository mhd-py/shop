import 'package:drift/drift.dart';

/// A supplier bill whose stock was added. Money is in paise.
class PurchaseBills extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Plain int (no foreign key). Null when the supplier was not found.
  IntColumn get supplierId => integer().nullable()();
  TextColumn get invoiceNo => text().nullable()();
  DateTimeColumn get billDate => dateTime().nullable()();
  IntColumn get printedTotalPaise => integer().nullable()();
  IntColumn get sumPaise => integer()();
  BoolColumn get verified => boolean().withDefault(const Constant(false))();
  TextColumn get photoHash => text().nullable()();

  /// supplier + invoice no. + date while the bill is active. Set to null when
  /// the bill is undone, which frees the key. Many nulls are allowed.
  TextColumn get dedupeKey => text().nullable().unique()();
  DateTimeColumn get undoneAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
