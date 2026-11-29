import 'money.dart';

/// Default WhatsApp reminder. The owner can edit it before sending.
String reminderText({
  required String name,
  required String shop,
  required int amountPaise,
}) {
  final at = shop.trim().isEmpty ? '' : ' at ${shop.trim()}';
  return 'Hello ${name.trim()}, your pending balance$at is '
      '${formatRupees(amountPaise)}. Please pay at your convenience.';
}

/// WhatsApp chat link. [phone] is the 10-digit number stored for the customer.
Uri whatsAppUri(String phone, String text) =>
    Uri.parse('https://wa.me/91$phone?text=${Uri.encodeComponent(text)}');
