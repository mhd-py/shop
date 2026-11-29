import 'package:flutter_test/flutter_test.dart';
import 'package:shop/core/reminder.dart';

void main() {
  test('message includes name, shop and amount', () {
    expect(
      reminderText(name: ' Amal ', shop: 'Sree Stores', amountPaise: 5700),
      'Hello Amal, your pending balance at Sree Stores is ₹57.00. '
      'Please pay at your convenience.',
    );
  });

  test('message works without a shop name', () {
    expect(
      reminderText(name: 'Amal', shop: '  ', amountPaise: 5700),
      'Hello Amal, your pending balance is ₹57.00. '
      'Please pay at your convenience.',
    );
  });

  test('WhatsApp link uses +91 and an encoded message', () {
    final u = whatsAppUri('9876543210', 'Hi there');
    expect(u.toString(), 'https://wa.me/919876543210?text=Hi%20there');
  });
}
