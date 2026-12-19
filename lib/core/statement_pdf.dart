import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/statement_repository.dart';
import 'money.dart';
import 'upi.dart';

const _blue = PdfColor.fromInt(0xFF2563EB);
const _red = PdfColor.fromInt(0xFFB91C1C);
const _soft = PdfColor.fromInt(0xFFF1F5F9);
const _line = PdfColor.fromInt(0xFFCBD5E1);

String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

pw.Widget _cell(String t,
        {bool bold = false,
        pw.TextAlign align = pw.TextAlign.left,
        PdfColor? color,
        PdfColor? bg}) =>
    pw.Container(
      color: bg,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        t,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        ),
      ),
    );

String _age(PendingLine l) => l.date == null
    ? '-'
    : l.daysOld <= 0
        ? 'Today'
        : '${l.daysOld} d';

/// One A4 statement: summary, pending bills, request text and optional QR.
/// Fonts are passed in so this stays testable without Flutter assets.
Future<Uint8List> buildStatementPdf(
  PendingStatement s, {
  required ByteData regularFont,
  required ByteData boldFont,
  required String message,
  String shopName = '',
  String upiId = '',
  bool includeQr = true,
}) async {
  final shop = shopName.trim();
  final doc = pw.Document(
    title: 'Statement - ${s.customerName}',
    author: shop,
  );
  final showQr = includeQr && upiId.trim().isNotEmpty && s.balancePaise > 0;

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regularFont),
      bold: pw.Font.ttf(boldFont),
    ),
    footer: (ctx) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
    ),
    build: (ctx) => [
      // Header
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(shop.isEmpty ? 'Statement of Account' : shop,
                  style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: _blue)),
              if (shop.isNotEmpty)
                pw.Text('Statement of Account',
                    style: const pw.TextStyle(
                        fontSize: 11, color: PdfColors.grey700)),
            ],
          ),
          pw.Text('Date: ${_date(s.generatedAt)}',
              style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
      pw.SizedBox(height: 6),
      pw.Divider(color: _blue, thickness: 1.5),
      pw.SizedBox(height: 8),

      // Customer and total
      pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: _soft,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Customer',
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700)),
                pw.Text(s.customerName,
                    style: pw.TextStyle(
                        fontSize: 14, fontWeight: pw.FontWeight.bold)),
                pw.Text('+91 ${s.phone}',
                    style: const pw.TextStyle(fontSize: 10)),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('Total pending',
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700)),
                pw.Text(formatRupees(s.balancePaise),
                    style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        color: s.balancePaise > 0 ? _red : PdfColors.green800)),
              ],
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 14),

      // Pending bills
      if (s.lines.isEmpty)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 12),
          child: pw.Text('No pending bills. The account is settled.',
              style: const pw.TextStyle(fontSize: 11)),
        )
      else ...[
        pw.Text('Pending bills',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Table(
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(color: _line, width: 0.5),
            bottom: pw.BorderSide(color: _line, width: 0.5),
          ),
          columnWidths: const {
            0: pw.FixedColumnWidth(24),
            1: pw.FlexColumnWidth(3),
            2: pw.FixedColumnWidth(76),
            3: pw.FixedColumnWidth(42),
            4: pw.FixedColumnWidth(78),
            5: pw.FixedColumnWidth(78),
          },
          children: [
            pw.TableRow(
              repeat: true,
              children: [
                _cell('#', bold: true, color: PdfColors.white, bg: _blue),
                _cell('Bill', bold: true, color: PdfColors.white, bg: _blue),
                _cell('Date', bold: true, color: PdfColors.white, bg: _blue),
                _cell('Age', bold: true, color: PdfColors.white, bg: _blue),
                _cell('Bill amount',
                    bold: true,
                    align: pw.TextAlign.right,
                    color: PdfColors.white,
                    bg: _blue),
                _cell('Pending',
                    bold: true,
                    align: pw.TextAlign.right,
                    color: PdfColors.white,
                    bg: _blue),
              ],
            ),
            for (var i = 0; i < s.lines.length; i++)
              pw.TableRow(children: [
                _cell('${i + 1}'),
                _cell(s.lines[i].label),
                _cell(s.lines[i].date == null ? '-' : _date(s.lines[i].date!)),
                _cell(_age(s.lines[i])),
                _cell(formatRupees(s.lines[i].billAmountPaise),
                    align: pw.TextAlign.right),
                _cell(formatRupees(s.lines[i].pendingPaise),
                    align: pw.TextAlign.right, bold: true),
              ]),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Total pending: ${formatRupees(s.balancePaise)}',
              style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: _red)),
        ),
      ],
      pw.SizedBox(height: 18),

      // Request text and QR
      pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _line),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: pw.Text(message, style: const pw.TextStyle(fontSize: 11)),
            ),
            if (showQr) ...[
              pw.SizedBox(width: 14),
              pw.Column(children: [
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: buildUpiUri(
                    upiId: upiId,
                    name: shop,
                    amountPaise: s.balancePaise,
                    note: 'Khata payment',
                  ),
                  width: 90,
                  height: 90,
                  drawText: false,
                ),
                pw.SizedBox(height: 3),
                pw.Text('Scan to pay',
                    style: const pw.TextStyle(fontSize: 8)),
                pw.Text(upiId.trim(),
                    style: const pw.TextStyle(
                        fontSize: 8, color: PdfColors.grey700)),
              ]),
            ],
          ],
        ),
      ),
    ],
  ));

  return doc.save();
}
