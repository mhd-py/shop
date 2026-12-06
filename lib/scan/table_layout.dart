import 'text_utils.dart' show isNumericToken;
import 'ocr_dump.dart';

class TableColumn {
  const TableColumn(this.left, this.right, this.support, this.label, this.role);
  final double left, right;

  /// Number of rows that have a plain number in this column.
  final int support;

  /// Header words above the column, e.g. "Unit Price".
  final String label;

  /// Role hint from the header (qty, rate, mrp, gross, total, gst, disc...).
  final String? role;
  double get cx => (left + right) / 2;
}

class TableLayout {
  const TableLayout({
    required this.headerFrom,
    required this.start,
    required this.end,
    required this.columns,
  });

  /// First header row, or -1 when no header was found.
  final int headerFrom;

  /// Data rows are [start, end).
  final int start, end;
  final List<TableColumn> columns;
}

const _roleWords = <String, Set<String>>{
  'mrp': {'mrp'},
  'qty': {'qty', 'quantity', 'qnty', 'oty', 'gty', 'pcs', 'nos'},
  'rate': {'rate', 'price', 'unit', 'prc'},
  'disc': {'dis', 'disc', 'discount'},
  'gst': {'gst'},
  'tax': {'tax', 'taxable', 'cgst', 'sgst', 'igst'},
  'gross': {'gross'},
  'total': {'total', 'amount', 'amt', 'value'},
  'hsn': {'hsn', 'sac'},
  'serial': {'si', 'sl', 'sno', 'slno', 'srno'},
  'name': {'particulars', 'particular', 'description', 'item', 'items', 'product'},
};

/// When a label matches several roles, the first in this list wins.
const _priority = [
  'mrp', 'qty', 'disc', 'gst', 'tax', 'gross', 'rate', 'hsn', 'serial', 'total'
];

const _stop = {
  'total', 'subtotal', 'grand', 'rupees', 'discount', 'certified', 'bank',
  'cgst', 'sgst', 'igst',
};

List<String> _tokens(String s) => s
    .toLowerCase()
    .split(RegExp(r'[^a-z]+'))
    .where((e) => e.isNotEmpty)
    .toList();

Set<String> rolesIn(String text) {
  final out = <String>{};
  for (final t in _tokens(text)) {
    for (final e in _roleWords.entries) {
      if (e.value.contains(t)) out.add(e.key);
    }
  }
  return out;
}

String? roleOfLabel(String label) {
  final r = rolesIn(label);
  for (final p in _priority) {
    if (r.contains(p)) return p;
  }
  return null;
}

final _plainRe = RegExp(r'^(?:\d+(?:[.,]\d{1,2})?|\.\d{2})$');
bool _plain(String t) =>
    _plainRe.hasMatch(t.replaceAll(RegExp(r'^[(|]+|[)|]+$'), ''));

bool _isStopRow(OcrRow r) =>
    r.words.any((w) => _tokens(w.text).any(_stop.contains));

double _median(List<double> v) {
  final s = [...v]..sort();
  return s[s.length ~/ 2];
}

class _Span {
  _Span(this.l, this.r, int row) {
    rows.add(row);
  }
  double l, r;
  final rows = <int>{};
}

/// Step 2 of the table reader: where the item table is, and its columns.
/// Returns null when no table can be found.
TableLayout? detectTable(List<OcrRow> rows) {
  if (rows.length < 2) return null;
  final nums = [
    for (final r in rows) r.words.where((w) => isNumericToken(w.text)).length
  ];
  final scores = [for (final r in rows) rolesIn(r.text).length];

  // Header: best-scoring row that has data rows right after it.
  int? header, start;
  final cands = [
    for (var i = 0; i < rows.length; i++)
      if (scores[i] >= 2) i
  ]..sort((a, b) {
      final c = scores[b].compareTo(scores[a]);
      return c != 0 ? c : a.compareTo(b);
    });
  for (final h in cands) {
    for (var i = h + 1; i < rows.length && i <= h + 4; i++) {
      if (nums[i] >= 1 && !_isStopRow(rows[i])) {
        header = h;
        start = i;
        break;
      }
    }
    if (start != null) break;
  }

  // No header: longest run of number-rich rows. A run may cross a row with
  // at most one number (a wrapped name, or an item that lost cells) when the
  // next row is number-rich again.
  if (start == null) {
    var bestLen = 0, bestFrom = -1, i = 0;
    while (i < rows.length) {
      if (nums[i] < 2) {
        i++;
        continue;
      }
      var j = i;
      var last = i;
      while (j < rows.length) {
        if (nums[j] >= 2) {
          last = j;
          j++;
        } else if (nums[j] <= 1 &&
            !_isStopRow(rows[j]) &&
            j + 1 < rows.length &&
            nums[j + 1] >= 2) {
          j++;
        } else {
          break;
        }
      }
      final len = last - i + 1;
      if (len > bestLen) {
        bestLen = len;
        bestFrom = i;
      }
      i = j;
    }
    if (bestLen < 2) return null;
    start = bestFrom;
  }

  var from = header ?? -1;
  if (header != null) {
    while (from > 0 && scores[from - 1] >= 2) {
      from--;
    }
  }

  // End of the table.
  var end = start + 1;
  while (end < rows.length && !_isStopRow(rows[end])) {
    end++;
  }
  while (end > start + 1 && nums[end - 1] < 1) {
    end--;
  }

  // Columns: merge the X ranges of plain numbers.
  final region = rows.sublist(start, end);
  final heights = [for (final r in region) ...r.words.map((w) => w.height)];
  final medH = _median(heights);
  // A number lying across two header labels (a glued qty+rate) must not
  // merge two columns into one, so it is left out of column detection.
  final heads = <(double, String)>[];
  if (header != null) {
    for (var ri = from; ri < start; ri++) {
      for (final w in rows[ri].words) {
        final role = roleOfLabel(w.text);
        if (role != null) heads.add((w.cx, role));
      }
    }
  }
  bool bridges(OcrWord w) => {
        for (final h in heads)
          if (h.$1 >= w.left && h.$1 <= w.right) h.$2
      }.length >= 2;

  final cells = <(OcrWord, int)>[];
  for (var i = 0; i < region.length; i++) {
    for (final w in region[i].words) {
      if (_plain(w.text) && !bridges(w)) cells.add((w, i));
    }
  }
  cells.sort((a, b) => a.$1.left.compareTo(b.$1.left));
  final tol = medH * 0.5;
  final spans = <_Span>[];
  for (final (w, row) in cells) {
    if (spans.isNotEmpty && w.left <= spans.last.r + tol) {
      final s = spans.last;
      if (w.right > s.r) s.r = w.right;
      s.rows.add(row);
    } else {
      spans.add(_Span(w.left, w.right, row));
    }
  }
  final numberRows = {for (final c in cells) c.$2}.length;
  final minSupport =
      numberRows <= 2 ? 1 : (0.4 * numberRows).ceil().clamp(2, 1 << 20);
  bool underHeader(_Span s) => heads
      .any((h) => h.$1 >= s.l - 2 * medH && h.$1 <= s.r + 2 * medH);
  spans.removeWhere((s) =>
      s.rows.length < minSupport && !(s.rows.length >= 2 && underHeader(s)));
  if (spans.length < 2) return null;

  // Header words go to the nearest column.
  final labels = List.generate(spans.length, (_) => <String>[]);
  if (header != null) {
    for (var ri = from; ri < start; ri++) {
      for (final w in rows[ri].words) {
        var best = -1;
        var bd = double.infinity;
        for (var c = 0; c < spans.length; c++) {
          if (w.right < spans[c].l - 2 * medH ||
              w.left > spans[c].r + 2 * medH) {
            continue;
          }
          final d = (w.cx - (spans[c].l + spans[c].r) / 2).abs();
          if (d < bd) {
            bd = d;
            best = c;
          }
        }
        if (best >= 0) labels[best].add(w.text);
      }
    }
  }

  // Without a header the table may start on a damaged row (lost cells), so
  // extend upwards over rows with a plain number lying in a detected column.
  var startOut = start;
  if (header == null) {
    final gaps = <double>[
      for (var i = start + 1; i < end; i++) rows[i].y - rows[i - 1].y
    ];
    final maxGap = gaps.isEmpty ? double.infinity : _median(gaps) * 1.6;
    var i = start - 1;
    while (i >= 0 &&
        !_isStopRow(rows[i]) &&
        rows[startOut].y - rows[i].y <= maxGap) {
      final aligned = rows[i].words.any((w) =>
          _plain(w.text) &&
          w.text.replaceAll(RegExp(r'\D'), '').length <= 8 &&
          spans.any((s) => w.cx >= s.l - medH && w.cx <= s.r + medH));
      if (!aligned) break;
      startOut = i;
      i--;
    }
  }

  return TableLayout(
    headerFrom: from,
    start: startOut,
    end: end,
    columns: [
      for (var c = 0; c < spans.length; c++)
        TableColumn(spans[c].l, spans[c].r, spans[c].rows.length,
            labels[c].join(' '), roleOfLabel(labels[c].join(' '))),
    ],
  );
}

/// True for a plain printed number such as "32.14", "32,86", ".00" or "404.96)".
bool isPlainNumber(String t) => _plain(t);
