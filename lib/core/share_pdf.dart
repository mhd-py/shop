import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet with the PDF and an optional message.
Future<ShareResultStatus> sharePdf(
  String fileName,
  Uint8List bytes, {
  String? text,
}) async {
  final result = await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName)],
    fileNameOverrides: [fileName],
    text: text,
    subject: fileName,
  ));
  return result.status;
}

/// "Statement-Ravi_Kumar-20261219.pdf". Falls back to "Customer" for names
/// with no plain letters or digits.
String statementFileName(String customerName, DateTime date) {
  String two(int n) => n.toString().padLeft(2, '0');
  var clean = customerName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
  clean = clean.replaceAll(RegExp(r'^_+|_+$'), '');
  if (clean.isEmpty) clean = 'Customer';
  return 'Statement-$clean-${date.year}${two(date.month)}${two(date.day)}.pdf';
}
