import 'package:drift/drift.dart';

class Suppliers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withDefault(const Constant(''))();
  TextColumn get gstin => text().unique()();
  TextColumn get phone => text().nullable()();

  /// Saved column roles, left to right, e.g. "ignore,mrp,qty,rate,gross,total".
  TextColumn get layout => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
