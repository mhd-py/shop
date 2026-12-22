import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../core/share_csv.dart';
import '../../data/product_extensions.dart';
import '../../data/product_import.dart';
import '../../data/product_repository.dart';

/// Pick a CSV, check it, then import. Pops the number of products saved.
class ProductImportPage extends StatefulWidget {
  const ProductImportPage({super.key, required this.repo, this.readFile});
  final ProductRepository repo;

  /// Replaces the file picker in tests.
  final Future<List<int>?> Function()? readFile;

  @override
  State<ProductImportPage> createState() => _ProductImportPageState();
}

class _ProductImportPageState extends State<ProductImportPage> {
  late final _importer = ProductImporter(widget.repo);
  List<ImportRow>? _rows;
  String? _message;
  bool _useNewPrices = false;
  bool _busy = false;

  Future<List<int>?> _pick() async {
    final picked = await FilePicker.pickFile();
    return picked?.readAsBytes();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on FormatException catch (e) {
      _rows = null;
      _message = '${e.message}. Use the template and save as "CSV UTF-8".';
    } catch (e) {
      _message = 'Something went wrong: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _choose() => _run(() async {
        final bytes = await (widget.readFile ?? _pick)();
        if (bytes == null) return;
        _rows = null;
        final rows = await _importer.preview(utf8.decode(bytes));
        _rows = rows;
        if (rows.isEmpty) _message = 'The file has no products.';
      });

  Future<void> _template() => _run(() async {
        final ok = await shareCsv('products_template.csv', importTemplate());
        if (!ok) _message = 'Sharing is not available here. Try on the phone.';
      });

  Future<void> _import() => _run(() async {
        final saved =
            await _importer.apply(_rows!, useNewPrices: _useNewPrices);
        if (mounted) Navigator.pop(context, saved);
      });

  Widget _tile(ImportRow r) {
    final scheme = Theme.of(context).colorScheme;
    final title = Text(r.name.isEmpty ? '(no name)' : r.name);
    if (!r.isValid) {
      return ListTile(
        leading: Icon(Icons.error_outline, color: scheme.error),
        title: title,
        subtitle: Text('Row ${r.line}: ${r.error}',
            style: TextStyle(color: scheme.error)),
      );
    }
    final i = r.input!;
    final old = r.existing;
    final keepOld = old != null && !_useNewPrices;
    final cost = keepOld ? old.costPaise : i.costPaise;
    final piece = keepOld ? old.sellPiecePaise : i.sellPiecePaise;
    final pack = keepOld ? old.sellPackPaise : i.sellPackPaise;
    final added = formatStock(i.stockPieces, i.packSize);
    final stock = old == null
        ? 'Stock $added'
        : 'Stock ${old.stockText} → '
            '${formatStock(old.stock + i.stockPieces, i.packSize)}';
    final price = 'Cost ${formatRupees(cost)} · Sell ${formatRupees(piece)}'
        '${pack == null ? '' : ', pack ${formatRupees(pack)}'}';
    return ListTile(
      leading: Icon(old == null ? Icons.add_circle_outline : Icons.sync,
          color: scheme.primary),
      title: title,
      subtitle: Text('$stock\n$price'),
      trailing: Text(old == null ? 'New' : 'Exists'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows ?? const <ImportRow>[];
    // Problems first, so they are not missed in a long file.
    final sorted = [
      ...rows.where((r) => !r.isValid),
      ...rows.where((r) => r.isValid),
    ];
    final valid = rows.where((r) => r.isValid).length;
    final added = rows.where((r) => r.isNew).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Import products')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              if (_busy) const LinearProgressIndicator(),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _choose,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Choose CSV file'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _template,
                      icon: const Icon(Icons.download),
                      label: const Text('Get template'),
                    ),
                  ],
                ),
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(_message!),
                ),
              if (rows.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text('$added new · ${valid - added} existing · '
                      '${rows.length - valid} with errors (skipped)'),
                ),
              if (valid > added)
                SwitchListTile(
                  title: const Text('Use prices from the file'),
                  subtitle: const Text('For products that already exist'),
                  value: _useNewPrices,
                  onChanged: (v) => setState(() => _useNewPrices = v),
                ),
              Expanded(
                child: ListView.builder(
                  itemCount: sorted.length,
                  itemBuilder: (_, i) => _tile(sorted[i]),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: valid == 0
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _busy ? null : _import,
                  child: Text('Import $valid products'),
                ),
              ),
            ),
    );
  }
}
