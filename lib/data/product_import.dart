import '../core/csv.dart';
import '../core/csv_decode.dart';
import 'database.dart';
import 'product_repository.dart';

const importHeader = [
  'Name',
  'Pieces per pack',
  'Cost price',
  'Piece price',
  'Pack price',
  'Packs in stock',
  'Pieces in stock',
];

String importTemplate() => csvEncode([importHeader]);

/// One file row: either [error] is set, or [input] is ready to import.
class ImportRow {
  ImportRow(this.line, this.name, {this.input, this.existing, this.error});

  /// Row number as shown in the spreadsheet.
  final int line;
  final String name;
  ProductInput? input;
  Product? existing;
  String? error;

  bool get isValid => error == null;
  bool get isNew => isValid && existing == null;
}

class ProductImporter {
  ProductImporter(this._repo);
  final ProductRepository _repo;

  /// Reads and checks the file. Saves nothing.
  Future<List<ImportRow>> preview(String csv) async {
    final table = csvDecode(csv);
    if (table.isEmpty || !_isHeader(table.first)) {
      throw const FormatException(
          'The first row does not match the template');
    }
    final rows = <ImportRow>[];
    for (var i = 1; i < table.length; i++) {
      if (table[i].every((c) => c.trim().isEmpty)) continue;
      rows.add(_read(i + 1, table[i]));
    }

    final count = <String, int>{};
    for (final r in rows) {
      final key = ProductRepository.keyOf(r.name);
      count[key] = (count[key] ?? 0) + 1;
    }
    for (final r in rows) {
      if (!r.isValid) continue;
      if (count[ProductRepository.keyOf(r.name)]! > 1) {
        r.error = 'This name is in the file more than once';
        continue;
      }
      r.existing = await _repo.findByName(r.name);
      final old = r.existing;
      if (old != null && old.packSize != r.input!.packSize) {
        r.error = 'Already saved with pack size ${old.packSize}';
      }
    }
    return rows;
  }

  /// Saves all valid rows, or nothing if any of them fails.
  Future<int> apply(List<ImportRow> rows, {bool useNewPrices = false}) =>
      _repo.database.transaction(() async {
        var saved = 0;
        for (final r in rows.where((r) => r.isValid)) {
          final input = r.input!;
          final old = await _repo.findByName(input.name);
          if (old == null) {
            await _repo.add(input);
          } else if (old.packSize == input.packSize) {
            await _repo.merge(old, input, useNewPrices: useNewPrices);
          } else {
            throw StateError('${old.name}: pack size changed, preview again');
          }
          saved++;
        }
        return saved;
      });

  bool _isHeader(List<String> cells) {
    if (cells.length < importHeader.length) return false;
    for (var i = 0; i < importHeader.length; i++) {
      if (cells[i].trim().toLowerCase() != importHeader[i].toLowerCase()) {
        return false;
      }
    }
    return true;
  }

  ImportRow _read(int line, List<String> cells) {
    String at(int i) => i < cells.length ? cells[i].trim() : '';
    final name = at(0);
    ImportRow fail(String why) => ImportRow(line, name, error: why);

    if (name.isEmpty) return fail('Name is missing');
    if (name.length > 100) return fail('Name is too long');
    if (cells.skip(importHeader.length).any((c) => c.trim().isNotEmpty)) {
      return fail('Too many columns');
    }

    final size = _whole(at(1), blank: 1);
    if (size == null || size < 1) return fail('Check pieces per pack');
    final cost = _money(at(2));
    if (cost == null) return fail('Check cost price');
    final piece = _money(at(3));
    if (piece == null || piece == 0) return fail('Check piece price');
    final pack = _money(at(4));
    if (size > 1 && (pack == null || pack == 0)) {
      return fail('Check pack price');
    }
    if (size == 1 && at(4).isNotEmpty) {
      return fail('Pack price needs pieces per pack of 2 or more');
    }
    final packs = _whole(at(5), blank: 0);
    final loose = _whole(at(6), blank: 0);
    if (packs == null || loose == null) return fail('Check stock');
    if (size == 1 && packs > 0) {
      return fail('For single items, use Pieces in stock only');
    }

    return ImportRow(
      line,
      name,
      input: ProductInput(
        name: name,
        packSize: size,
        costPaise: cost,
        sellPiecePaise: piece,
        sellPackPaise: size > 1 ? pack : null,
        stockPieces: packs * size + loose,
      ),
    );
  }

  static int? _whole(String text, {required int blank}) {
    if (text.isEmpty) return blank;
    return RegExp(r'^\d{1,6}$').hasMatch(text) ? int.parse(text) : null;
  }

  /// Accepts 1250, 1250.50, 1,250 and 1,00,000. Rejects 32,86.
  static int? _money(String text) {
    var t = text.replaceAll('₹', '').trim();
    final grouped = RegExp(r'^(\d{1,3}(,\d{3})+|\d{1,2}(,\d{2})*,\d{3})(\.\d+)?$');
    if (grouped.hasMatch(t)) t = t.replaceAll(',', '');
    if (!RegExp(r'^\d{1,7}(\.\d{1,2})?$').hasMatch(t)) return null;
    return (double.parse(t) * 100).round();
  }
}
