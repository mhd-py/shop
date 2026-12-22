/// Splits CSV text into rows of cells. Handles quotes, BOM and any line ending.
List<List<String>> csvDecode(String text) {
  final s = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < s.length && s[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"' && cell.isEmpty) {
      quoted = true;
    } else if (c == ',') {
      endCell();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      endRow();
    } else {
      cell.write(c);
    }
  }
  if (quoted) throw const FormatException('A quote (") is not closed');
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}
