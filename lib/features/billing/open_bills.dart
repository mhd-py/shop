import 'package:flutter/foundation.dart';

import 'cart.dart';

class OpenBill {
  OpenBill(this.number);
  final int number;
  final CartController cart = CartController();
}

/// Carts of the customers who are waiting. There is always at least one.
class OpenBills extends ChangeNotifier {
  static const max = 4;

  final List<OpenBill> _bills = [OpenBill(1)];
  late OpenBill _current = _bills.first;

  List<OpenBill> get bills => List.unmodifiable(_bills);
  OpenBill get current => _current;
  bool get canAdd => _bills.length < max;

  int get _freeNumber {
    var n = 1;
    while (_bills.any((b) => b.number == n)) {
      n++;
    }
    return n;
  }

  void add() {
    if (!canAdd) return;
    _current = OpenBill(_freeNumber);
    _bills.add(_current);
    notifyListeners();
  }

  void select(OpenBill bill) {
    _current = bill;
    notifyListeners();
  }

  /// Removes the bill. Closing the only bill leaves a fresh empty one.
  void close(OpenBill bill) {
    final index = _bills.indexOf(bill);
    if (index < 0) return;
    _bills.removeAt(index);
    if (_bills.isEmpty) _bills.add(OpenBill(1));
    if (_current == bill) {
      _current = _bills[index < _bills.length ? index : _bills.length - 1];
    }
    notifyListeners();
  }
}
