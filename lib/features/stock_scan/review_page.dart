import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../scan/ocr_dump.dart';
import '../../scan/product_match.dart';
import '../../scan/review_model.dart';

/// Phase 3: check and fix the scanned lines. Saving comes in Phase 4.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.dump, required this.products});
  final String dump;
  final List<MatchCandidate> products;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late final List<ReviewLine> _lines;
  late final List<int> _candidates;
  bool _readFailed = false;
  List<String> _notes = const [];
  bool _rowWarn = false;

  @override
  void initState() {
    super.initState();
    final words = parseDumpWords(widget.dump);
    final r = buildReview(words, widget.products);
    _candidates = r.candidates;
    _lines = r.lines;
    _readFailed = r.readFailed;
    _notes = r.notes;
    _rowWarn = r.missingRows > 0 || r.columnsUnclear;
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

  Widget _checkBar() {
    var s = checkStatus(_sum, _candidates);
    if (s == CheckStatus.green && _rowWarn) s = CheckStatus.orange;
    final (color, icon, text) = switch (s) {
      CheckStatus.green => (Colors.green, Icons.check_circle, 'Total matches the bill'),
      CheckStatus.orange => (
          Colors.orange,
          Icons.help,
          _candidates.isEmpty
              ? 'Printed total not read. Check by eye'
              : 'Total matches, but read the notes below'
        ),
      CheckStatus.red => (Colors.red, Icons.error, 'Total does not match the bill. Check the lines'),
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
                  onChanged: (v) => setState(
                      () => l.costPiecePaise = parseRupees(v) ?? 0),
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
              const SizedBox(height: 8),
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
