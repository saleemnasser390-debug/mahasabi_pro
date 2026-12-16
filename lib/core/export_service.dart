import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../database/database_service.dart';
import '../utils/format.dart';

class ExportService {
  static Future<void> exportFullJsonBackup() async {
    final payload = await DatabaseService.instance.buildBackup();
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    final file = File('${dir.path}/mahsabi_backup_$stamp.json');
    await file.writeAsString(const JsonEncoder.withIndent(' ').convert(payload), flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'نسخة احتياطية كاملة لنظام محاسبي برو');
  }

  /// يختار ملف نسخة احتياطية ويستعيده. يعيد false عند الإلغاء.
  static Future<bool> restoreFromPickedFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    final path = res?.files.single.path;
    if (path == null) return false;
    final data = jsonDecode(await File(path).readAsString());
    if (data is! Map<String, dynamic>) throw Exception('ملف غير صالح');
    await DatabaseService.instance.restoreBackup(data);
    return true;
  }

  static String _q(Object? v) => '"${'$v'.replaceAll('"', '""')}"';

  static Future<void> exportAccountsCsv() async {
    final settings = await DatabaseService.instance.getStoreSettings();
    final accounts = await DatabaseService.instance.getAccounts();
    final buffer = StringBuffer('\uFEFF');
    buffer.writeln('${_q('المتجر: ${settings.shopName}')},${_q('جوال: ${settings.phone}')},${_q('التاريخ: ${Fmt.dateTime(DateTime.now().toIso8601String())}')}');
    buffer.writeln('رقم الحساب,اسم الحساب,النوع,الرصيد الصافي,الحالة');
    for (final a in accounts) {
      final status = a.currentBalance >= 0 ? 'مدين (لك)' : 'دائن (عليك)';
      buffer.writeln('${_q(a.code)},${_q(a.name)},${_q(a.type)},${a.currentBalance.abs().toStringAsFixed(2)},${_q(status)}');
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/accounts_report_${DateTime.now().millisecondsSinceEpoch}.csv');
    await file.writeAsString(buffer.toString(), flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'تقرير الحسابات والأرصدة (CSV)');
  }

  static Future<void> exportLedgerCsv(int accountId, String accountName) async {
    final entries = await DatabaseService.instance.getAccountLedger(accountId);
    final buffer = StringBuffer('\uFEFF');
    buffer.writeln('التاريخ,المرجع,البيان,مدين,دائن');
    for (final e in entries.reversed) {
      buffer.writeln('${_q(Fmt.dateTime(e.createdAt))},${_q(e.referenceId)},${_q(e.description)},${e.debit.toStringAsFixed(2)},${e.credit.toStringAsFixed(2)}');
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/ledger_$accountId.csv');
    await file.writeAsString(buffer.toString(), flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'كشف حساب: $accountName');
  }
}
