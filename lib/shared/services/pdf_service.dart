import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/jalali_utils.dart';
import '../../core/utils/persian_utils.dart';

/// یک ردیف جدول فاکتور در خروجی PDF
class PdfInvoiceRow {
  const PdfInvoiceRow({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.total,
  });

  final String name;
  final String quantity;
  final String unitPrice;
  final String total;
}

/// ساخت خروجی‌های PDF فارسی (بند ۱۵):
/// فاکتور فروش/خرید، پیش‌فاکتور، رسید دریافت/پرداخت و جداول گزارش
/// - چیدمان کامل RTL، تاریخ شمسی، جداکننده هزارگان و لوگوی متنی برند
/// - فونت وزیرمتن: ابتدا دارایی باندل‌شده، سپس فایل کش‌شده، و در نبود آن
///   یک‌بار از اینترنت دانلود و در حافظه دستگاه ذخیره می‌شود؛
///   بنابراین کارکرد آفلاین پس از اولین بار حفظ می‌شود.
class PdfService {
  PdfService._();

  static pw.Font? _cachedFont;

  static Future<pw.Font> _loadFont() async {
    if (_cachedFont != null) return _cachedFont!;
    // ۱) دارایی باندل‌شده (اختیاری — طبق README)
    try {
      final data = await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf');
      _cachedFont = pw.Font.ttf(data);
      return _cachedFont!;
    } catch (_) {
      // دارایی اضافه نشده است؛ مسیرهای بعدی امتحان می‌شود.
    }
    // ۲) فایل کش‌شده در پوشه اسناد
    final ByteData? cached = await _cachedFontFile();
    if (cached != null) {
      _cachedFont = pw.Font.ttf(cached);
      return _cachedFont!;
    }
    // ۳) دانلود یک‌باره و ذخیره برای همیشه
    final downloaded = await _downloadFont();
    if (downloaded != null) {
      _cachedFont = pw.Font.ttf(downloaded);
      return _cachedFont!;
    }
    throw Exception(
      'برای تهیه PDF به فونت فارسی نیاز است. یک‌بار با اتصال اینترنت برنامه را '
      'باز کنید تا فونت وزیرمتن ذخیره شود، یا فایل فونت را طبق README در '
      'assets/fonts قرار دهید.',
    );
  }

  static Future<ByteData?> _cachedFontFile() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'fonts', 'Vazirmatn-Regular.ttf'));
      if (!file.existsSync()) return null;
      final bytes = await file.readAsBytes();
      return bytes.buffer.asByteData();
    } catch (_) {
      return null;
    }
  }

  static Future<ByteData?> _downloadFont() async {
    const url =
        'https://cdn.jsdelivr.net/gh/rastikerdar/vazirmatn@v33.003/fonts/ttf/Vazirmatn-Regular.ttf';
    HttpClient? client;
    try {
      client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 15);
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != 200) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.lengthInBytes < 20000) return null;
      final dir = await getApplicationDocumentsDirectory();
      final fontsDir = Directory(p.join(dir.path, 'fonts'));
      if (!fontsDir.existsSync()) fontsDir.createSync(recursive: true);
      final file = File(p.join(fontsDir.path, 'Vazirmatn-Regular.ttf'));
      await file.writeAsBytes(bytes, flush: true);
      return bytes.buffer.asByteData();
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
    }
  }

  static Future<File> _save(pw.Document doc, String name) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(await doc.save());
    return file;
  }

  static pw.Widget _header(String docTypeLabel, int number) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'رحمتی حساب‌یار',
                  style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  'RAHMATI HESABYAR',
                  style: const pw.TextStyle(fontSize: 9, letterSpacing: 2),
                ),
              ],
            ),
            if (number > 0)
              pw.Text(
                '$docTypeLabel شماره ${toFa(number.toString())}',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              )
            else
              pw.Text(
                docTypeLabel,
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
          ],
        ),
        pw.Divider(),
      ],
    );
  }

  // ── فاکتور فروش / خرید / پیش‌فاکتور ──
  static Future<File> invoicePdf({
    required String docTypeLabel,
    required int number,
    required DateTime date,
    required String personLabel,
    required String personName,
    required List<PdfInvoiceRow> rows,
    required List<(String, String)> summary,
    String? notes,
    String? statusLabel,
  }) async {
    final font = await _loadFont();
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: font),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Padding(
            padding: const pw.EdgeInsets.all(28),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _header(docTypeLabel, number),
                pw.SizedBox(height: 10),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('$personLabel: $personName'),
                    pw.Text('تاریخ: ${formatJalaliFull(date)}'),
                  ],
                ),
                if (statusLabel != null && statusLabel.isNotEmpty)
                  pw.Align(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Text('وضعیت: $statusLabel',
                        style: const pw.TextStyle(fontSize: 10)),
                  ),
                pw.SizedBox(height: 14),
                pw.TableHelper.fromTextArray(
                  headers: ['کالا', 'تعداد', 'قیمت واحد (تومان)', 'مبلغ ردیف (تومان)'],
                  data: [
                    for (final row in rows)
                      [row.name, row.quantity, row.unitPrice, row.total],
                  ],
                  headerStyle:
                      pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
                  cellStyle: const pw.TextStyle(fontSize: 10),
                  cellAlignment: pw.Alignment.centerRight,
                  headerAlignment: pw.Alignment.centerRight,
                ),
                pw.SizedBox(height: 14),
                for (final (label, value) in summary)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 2),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(label, style: const pw.TextStyle(fontSize: 11)),
                        pw.Text(
                          value,
                          style: pw.TextStyle(
                            fontSize: 11.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (notes != null && notes.isNotEmpty) ...[
                  pw.SizedBox(height: 10),
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(width: 0.5),
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Text('توضیحات: $notes',
                        style: const pw.TextStyle(fontSize: 10)),
                  ),
                ],
                pw.Spacer(),
                pw.Divider(),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('RAHMATI HESABYAR',
                        style: const pw.TextStyle(fontSize: 8, letterSpacing: 2)),
                    pw.Text('تهیه‌شده در ${formatJalaliDateTime(DateTime.now())}',
                        style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return _save(
        doc, 'rahmati-invoice-$number-${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  // ── رسید دریافت / پرداخت ──
  static Future<File> receiptPdf({
    required String title,
    required String personLabel,
    required String personName,
    required int amount,
    required DateTime date,
    String? description,
  }) async {
    final font = await _loadFont();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        build: (context) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Padding(
            padding: const pw.EdgeInsets.all(24),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _header(title, 0),
                pw.SizedBox(height: 12),
                pw.Text('$personLabel: $personName'),
                pw.SizedBox(height: 6),
                pw.Text('تاریخ: ${formatJalaliFull(date)}'),
                pw.SizedBox(height: 14),
                pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(width: 0.8),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      'مبلغ: ${formatMoney(amount)}',
                      style:
                          pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ),
                if (description != null && description.isNotEmpty) ...[
                  pw.SizedBox(height: 10),
                  pw.Text('توضیحات: $description',
                      style: const pw.TextStyle(fontSize: 10)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return _save(doc, 'rahmati-receipt-${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  // ── گزارش جدولی (فروش، خرید، موجودی، گردش اشخاص و ...) ──
  static Future<File> tableReportPdf({
    required String title,
    String? subtitle,
    required List<String> headers,
    required List<List<String>> rows,
    String? footerNote,
  }) async {
    final font = await _loadFont();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Padding(
            padding: const pw.EdgeInsets.all(28),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Text(
                  'رحمتی حساب‌یار — $title',
                  style:
                      pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  pw.Text(subtitle, style: const pw.TextStyle(fontSize: 10)),
                pw.Divider(),
                pw.SizedBox(height: 8),
                pw.TableHelper.fromTextArray(
                  headers: headers,
                  data: rows,
                  headerStyle:
                      pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
                  cellStyle: const pw.TextStyle(fontSize: 9.5),
                  cellAlignment: pw.Alignment.centerRight,
                  headerAlignment: pw.Alignment.centerRight,
                ),
                pw.Spacer(),
                pw.Divider(),
                if (footerNote != null && footerNote.isNotEmpty)
                  pw.Text(footerNote, style: const pw.TextStyle(fontSize: 9)),
                pw.Text('RAHMATI HESABYAR',
                    style: const pw.TextStyle(fontSize: 8, letterSpacing: 2)),
              ],
            ),
          ),
        ),
      ),
    );
    return _save(doc, 'rahmati-report-${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  /// چاپ یا اشتراک‌گذاری فایل PDF (فایل ذخیره‌شده با همین مسیر قابل استفاده است)
  static Future<void> shareOrPrint(File file, String filename) async {
    await Printing.sharePdf(
      bytes: await file.readAsBytes(),
      filename: filename,
    );
  }
}
