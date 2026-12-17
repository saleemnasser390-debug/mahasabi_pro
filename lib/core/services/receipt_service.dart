import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../database/database_service.dart';
import '../utils/format.dart';

/// فواتير PDF عربية (رول 80مم) + نص جاهز للمشاركة عبر واتساب.
class ReceiptService {
  static pw.ThemeData? _theme;

  static Future<pw.ThemeData> _loadTheme() async {
    if (_theme != null) return _theme!;
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
    return _theme = pw.ThemeData.withFont(base: regular, bold: bold);
  }

  static const _titles = {
    'sale': 'فاتورة مبيعات',
    'purchase': 'فاتورة مشتريات',
    'sale_return': 'مرتجع مبيعات',
  };

  static Future<Map<String, dynamic>?> _load(int invoiceId) async {
    final db = await DatabaseService.instance.database;
    final inv = await db.rawQuery(
        'SELECT i.*, a.name AS partyName FROM invoices i LEFT JOIN accounts a ON a.id = i.partyAccountId WHERE i.id = ?', [invoiceId]);
    if (inv.isEmpty) return null;
    return {'invoice': inv.first, 'items': await DatabaseService.instance.getInvoiceItems(invoiceId)};
  }

  static Future<Uint8List> buildPdf(int invoiceId) async {
    final data = await _load(invoiceId);
    if (data == null) throw Exception('الفاتورة غير موجودة');
    final inv = data['invoice'] as Map<String, dynamic>;
    final items = data['items'] as List<Map<String, dynamic>>;
    final st = await DatabaseService.instance.getStoreSettings();
    final theme = await _loadTheme();
    final total = (inv['total'] as num).toDouble();
    final paid = (inv['paidAmount'] as num).toDouble();
    final disc = (inv['discount'] as num).toDouble();

    pw.Widget line(String a, String b, {bool bold = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text(a, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, fontSize: 10)),
            pw.Text(b, style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, fontSize: 10)),
          ]),
        );

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.roll80.copyWith(marginLeft: 10, marginRight: 10, marginTop: 12, marginBottom: 12),
      textDirection: pw.TextDirection.rtl,
      theme: theme,
      build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Center(child: pw.Text(st.shopName, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold))),
        if (st.address.isNotEmpty) pw.Center(child: pw.Text(st.address, style: const pw.TextStyle(fontSize: 9))),
        if (st.phone.isNotEmpty) pw.Center(child: pw.Text('جوال: ${st.phone}', style: const pw.TextStyle(fontSize: 9))),
        pw.Divider(thickness: 0.6),
        pw.Center(child: pw.Text(_titles[inv['invoiceType']] ?? 'فاتورة', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold))),
        line('رقم', '${inv['invoiceNumber']}'),
        line('التاريخ', Fmt.dateTime(inv['createdAt'] as String)),
        if (inv['partyName'] != null) line('الحساب', '${inv['partyName']}'),
        pw.Divider(thickness: 0.6),
        for (final it in items)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('${it['productName']}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                pw.Text('${it['qty']} × ${Fmt.number((it['unitPrice'] as num))}', style: const pw.TextStyle(fontSize: 9)),
                pw.Text(Fmt.number((it['lineTotal'] as num)), style: const pw.TextStyle(fontSize: 10)),
              ]),
            ]),
          ),
        pw.Divider(thickness: 0.6),
        if (disc > 0) line('الخصم', Fmt.money(disc)),
        line('الإجمالي', Fmt.money(total), bold: true),
        if (inv['invoiceType'] == 'sale') ...[
          line('المدفوع', Fmt.money(paid)),
          if (total - paid > 0.001) line('المتبقي (ذمة)', Fmt.money(total - paid), bold: true),
        ],
        pw.SizedBox(height: 8),
        if (st.receiptFooter.isNotEmpty) pw.Center(child: pw.Text(st.receiptFooter, style: const pw.TextStyle(fontSize: 8.5), textAlign: pw.TextAlign.center)),
      ]),
    ));
    return doc.save();
  }

  static Future<void> printInvoice(int invoiceId) async {
    final bytes = await buildPdf(invoiceId);
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'invoice_$invoiceId');
  }

  static Future<void> shareInvoicePdf(int invoiceId, String number) async {
    final bytes = await buildPdf(invoiceId);
    await Printing.sharePdf(bytes: bytes, filename: '$number.pdf');
  }

  /// نص منسق للصقه في واتساب.
  static Future<String> invoiceText(int invoiceId) async {
    final data = await _load(invoiceId);
    if (data == null) return '';
    final inv = data['invoice'] as Map<String, dynamic>;
    final items = data['items'] as List<Map<String, dynamic>>;
    final st = await DatabaseService.instance.getStoreSettings();
    final b = StringBuffer()
      ..writeln(st.shopName)
      ..writeln('${_titles[inv['invoiceType']] ?? 'فاتورة'} ${inv['invoiceNumber']}')
      ..writeln(Fmt.dateTime(inv['createdAt'] as String))
      ..writeln('────────────');
    for (final it in items) {
      b.writeln('• ${it['productName']}  ${it['qty']} × ${Fmt.number(it['unitPrice'] as num)} = ${Fmt.number(it['lineTotal'] as num)}');
    }
    b
      ..writeln('────────────')
      ..writeln('الإجمالي: ${Fmt.money(inv['total'] as num)}');
    final rest = (inv['total'] as num) - (inv['paidAmount'] as num);
    if (inv['invoiceType'] == 'sale' && rest > 0.001) b.writeln('المتبقي: ${Fmt.money(rest)}');
    if (st.receiptFooter.isNotEmpty) b.writeln(st.receiptFooter);
    return b.toString();
  }
}
