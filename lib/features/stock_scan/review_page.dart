import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/supplier_repository.dart';
import '../../scan/ocr_dump.dart';
import '../../scan/product_match.dart';
import '../../scan/review_model.dart';

const _roleNames = {
  'ignore': 'Ignore',
  'qty': 'Quantity',
  'rate': 'Rate',
  'gross': 'Gross (before GST)',
  'total': 'Amount',
  'mrp': 'MRP',
};

/// Phase 3: check and fix the scanned lines. Saving comes in Phase 4.
class ReviewPage extends StatefulWidget {
  const ReviewPage({
    super.key,
    required this.dump,
    required this.products,
    this.suppliers,
  });
  final String dump;
  final List<MatchCandidate> products;

  /// Remembers each supplier's column layout. Null means no memory.
  final SupplierRepository? suppliers;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late final List<OcrWord> _words;
  late List<ReviewLine> _lines;
  late List<int> _candidates;
  bool _readFailed = false;
  List<String> _notes = const [];
  bool _rowWarn = false;
  List<ColumnInfo> _columns = const [];
  List<String>? _choice;
  List<String>? _saved;
  String? _gstin, _supplierName;
  int _fit = 0, _eval = 0;

  @override
  void initState() {
    super.initState();
    _words = parseDumpWords(widget.dump);
    _load();
    _applySaved();
  }

  void _load() {
    final r = buildReview(_words, widget.products,
        columnChoice: _choice, savedLayout: _saved);
    _gstin = r.supplierGstin;
    _supplierName = r.supplierName;
    _fit = r.fitRows;
    _eval = r.evaluated;
    _candidates = r.candidates;
    _lines = r.lines;
    _readFailed = r.readFailed;
    _notes = r.notes;
    _rowWarn = r.missingRows > 0 || r.columnsUnclear;
    _columns = r.columns;
  }

  int get _sum => _lines
      .where((l) => l.ticked)
      .fold(0, (a, l) => a + l.qty * l.costPiecePaise);

  String _productName(ReviewLine l) {
    for (final p in widget.products) {
      if (p.id == l.productId) return p.name;
    }
    return '';
  }

  /// Looks up the layout saved for this bill's supplier and re-reads with it.
  Future<void> _applySaved() async {
    final repo = widget.suppliers;
    final g = _gstin;
    if (repo == null || g == null || _choice != null) return;
    final saved = await repo.layoutFor(g);
    if (saved == null || !mounted || _choice != null) return;
    setState(() {
      _saved = saved;
      _load();
    });
  }

  /// Stores the chosen columns for this supplier, if the numbers fit them.
  Future<void> _rememberLayout(List<String> roles) async {
    final repo = widget.suppliers;
    if (repo == null) return;
    final g = _gstin;
    String msg;
    if (g == null) {
      msg = 'Supplier not found on this bill, so the columns were not remembered';
    } else if (_eval == 0 || _fit < 0.8 * _eval) {
      msg = 'The numbers do not fit this choice, so it was not remembered';
    } else {
      await repo.saveLayout(
          gstin: g, name: _supplierName ?? '', roles: roles);
      msg = 'Columns remembered for this supplier';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  String? _problem(List<String> r) {
    for (final k in ['qty', 'rate', 'total']) {
      if (!r.contains(k)) return 'Pick a column for ${_roleNames[k]}';
    }
    for (final k in ['qty', 'rate', 'total', 'gross', 'mrp']) {
      if (r.where((e) => e == k).length > 1) {
        return '${_roleNames[k]} is picked twice';
      }
    }
    return null;
  }

  Future<void> _fixColumns() async {
    final roles = [for (final c in _columns) c.role];
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final problem = _problem(roles);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Which column is which?',
                      style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text('Pick Quantity, Rate and Amount at least. The '
                      'lines are read again, and edits you made to lines are '
                      'lost.'),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (var i = 0; i < _columns.length; i++)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(_columns[i].label.isEmpty
                                ? 'Column ${i + 1}'
                                : _columns[i].label),
                            subtitle: Text(_columns[i].samples.join('   ·   ')),
                            trailing: DropdownButton<String>(
                              value: roles[i],
                              items: [
                                for (final e in _roleNames.entries)
                                  DropdownMenuItem(
                                      value: e.key, child: Text(e.value)),
                              ],
                              onChanged: (v) =>
                                  setLocal(() => roles[i] = v ?? 'ignore'),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (problem != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(problem,
                          style: const TextStyle(color: Colors.red)),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed:
                          problem == null ? () => Navigator.pop(ctx, roles) : null,
                      child: const Text('Read again'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _choice = picked;
      _load();
    });
    await _rememberLayout(picked);
  }

  Widget _checkBar() {
    var s = checkStatus(_sum, _candidates);
    if (s == CheckStatus.green && _rowWarn) s = CheckStatus.orange;
    final (color, icon, text) = switch (s) {
      CheckStatus.green => (
          Colors.green,
          Icons.check_circle,
          'Total matches the bill'
        ),
      CheckStatus.orange => (
          Colors.orange,
          Icons.help,
          _candidates.isEmpty
              ? 'Printed total not read. Check by eye'
              : 'Total matches, but read the notes below'
        ),
      CheckStatus.red => (
          Colors.red,
          Icons.error,
          'Total does not match the bill. Check the lines'
        ),
    };
    return Card(
      color: color.withValues(alpha: 0.12),
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(text),
        subtitle: Text(
            ['Ticked lines: ${formatRupees(_sum)}', ..._notes].join('\n')),
      ),
    );
  }

  Widget _card(ReviewLine l) {
    final sug = l.suggestions.where((s) => s.id != l.productId).toList();
    return Card(
      key: ObjectKey(l),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Checkbox(
                  value: l.ticked,
                  onChanged: (v) => setState(() => l.ticked = v ?? false)),
              Expanded(
                child: TextFormField(
                  initialValue: l.name,
                  decoration: const InputDecoration(
                      labelText: 'Product name',
                      border: OutlineInputBorder()),
                  onChanged: (v) => l.name = v.trim(),
                ),
              ),
              IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _lines.remove(l))),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextFormField(
                  initialValue: '${l.qty}',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Qty (pcs)', border: OutlineInputBorder()),
                  onChanged: (v) =>
                      setState(() => l.qty = int.tryParse(v.trim()) ?? 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  initialValue: (l.costPiecePaise / 100).toStringAsFixed(2),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Cost/pc',
                      prefixText: '₹ ',
                      border: OutlineInputBorder()),
                  onChanged: (v) =>
                      setState(() => l.costPiecePaise = parseRupees(v) ?? 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  initialValue: l.mrpPaise == null
                      ? ''
                      : (l.mrpPaise! / 100).toStringAsFixed(2),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'MRP',
                      prefixText: '₹ ',
                      border: OutlineInputBorder()),
                  onChanged: (v) => l.mrpPaise = parseRupees(v),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (l.productId != null)
                InputChip(
                  avatar: const Icon(Icons.link, size: 18),
                  label: Text('Adds to: ${_productName(l)}'),
                  onDeleted: () => setState(() => l.productId = null),
                )
              else
                const Chip(label: Text('New product')),
              for (final s in sug)
                ActionChip(
                  label: Text('Use: ${s.name}'),
                  onPressed: () => setState(() => l.productId = s.id),
                ),
              if (l.repairs.isNotEmpty)
                Chip(label: Text('Repaired: ${l.repairs.join(', ')}')),
              if (!l.verified && !l.ambiguous)
                const Chip(label: Text('Not verified. Check')),
              if (l.ambiguous) const Chip(label: Text('Unclear reading. Check')),
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Review bill')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _readFailed
                  ? const Card(
                      child: ListTile(
                        leading: Icon(Icons.error_outline, color: Colors.red),
                        title: Text('Could not read the bill'),
                        subtitle:
                            Text('Retake the photo, or add the lines by hand.'),
                      ),
                    )
                  : _checkBar(),
              if (!_readFailed && _columns.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _fixColumns,
                    icon: const Icon(Icons.view_column_outlined),
                    label: const Text('Fix columns'),
                  ),
                ),
              const SizedBox(height: 4),
              for (final l in _lines) _card(l),
              OutlinedButton.icon(
                onPressed: () => setState(() => _lines.add(ReviewLine(
                    name: '', qty: 1, costPiecePaise: 0, ticked: true))),
                icon: const Icon(Icons.add),
                label: const Text('Add line'),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: FilledButton(
              onPressed: null, child: Text('Save (comes next)')),
        ),
      ),
    );
  }
}
