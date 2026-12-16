import 'package:intl/intl.dart';

/// تنسيق موحد للمبالغ والتواريخ في كل التطبيق.
class Fmt {
  static String currency = 'ر.ي';
  static final NumberFormat _n = NumberFormat('#,##0.##', 'en');
  static final DateFormat _dt = DateFormat('yyyy/MM/dd  HH:mm', 'en');
  static final DateFormat _d = DateFormat('yyyy/MM/dd', 'en');

  static String number(num v) => _n.format(v);
static String money(num v) => '${_n.format(v)} $currency';
  static String dateTime(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : _dt.format(d);
  }

  static String date(DateTime d) => _d.format(d);

  static double parse(String s) {
    // يقبل الأرقام العربية الهندية والفاصلة العربية
    const ar = '٠١٢٣٤٥٦٧٨٩';
    final b = StringBuffer();
    for (final ch in s.trim().split('')) {
      final i = ar.indexOf(ch);
      if (i >= 0) {
        b.write(i);
      } else if (ch == '٫' || ch == ',') {
        b.write('.');
      } else {
        b.write(ch);
      }
    }
    return double.tryParse(b.toString()) ?? 0.0;
  }
}
