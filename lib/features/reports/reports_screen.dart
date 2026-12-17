import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late DateTimeRange _range;
  String _preset = 'month';
  Map<String, double> _pl = {};
  List<Map<String, dynamic>> _top = [];
  List<({DateTime day, double total})> _days = [];
  List<Map<String, dynamic>> _lowStock = [];
  List<Map<String, dynamic>> _debtors = [];
  ({double totalDebit, double totalCredit})? _tb;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _setPreset('month');
  }

  void _setPreset(String p) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _preset = p;
      _range = switch (p) {
        'today' => DateTimeRange(start: today, end: today),
        'week' => DateTimeRange(start: today.subtract(const Duration(days: 6)), end: today),
        _ => DateTimeRange(start: DateTime(now.year, now.month, 1), end: today),
      };
    });
    _load();
  }

  Future<void> _pickCustom() async {
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDateRange: _range);
    if (r == null) return;
    setState(() {
      _preset = 'custom';
      _range = r;
    });
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = DatabaseService.instance;
    final pl = await db.getProfitAndLoss(_range.start, _range.end);
    final top = await db.getTopProducts(_range.start, _range.end);
    final days = await db.getSalesByDay(7);
    final products = await db.getProducts();
    final accs = await db.getAccounts(type: 'customer');
    final tb = await db.getTrialBalance();
    if (!mounted) return;
    setState(() {
      _pl = pl;
      _top = top;
      _days = days;
      _lowStock = [
        for (final p in products.where((p) => p.stock <= p.minStock)) {'name': p.name, 'stock': p.stock, 'min': p.minStock}
      ];
      _debtors = [
        for (final a in accs.where((a) => a.currentBalance > 0.009)) {'name': a.name, 'balance': a.currentBalance}
      ]..sort((a, b) => (b['balance'] as double).compareTo(a['balance'] as double));
      _tb = (totalDebit: tb.totalDebit, totalCredit: tb.totalCredit);
      _loading = false;
    });
  }

  double _p(String k) => _pl[k] ?? 0.0;

  Widget _row(String label, double v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.normal)),
          Text(Fmt.money(v), style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w600, color: color)),
        ]),
      );

  Widget _card(String title, Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.goldPrimary)),
          const SizedBox(height: 8),
          child,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final net = _p('netProfit');
    final maxDay = _days.fold(1.0, (m, d) => d.total.abs() > m ? d.total.abs() : m);
    final balanced = _tb != null && (_tb!.totalDebit - _tb!.totalCredit).abs() < 0.05;
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير المالية')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.goldPrimary))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(14), children: [
                Wrap(spacing: 8, children: [
                  ChoiceChip(label: const Text('اليوم'), selected: _preset == 'today', onSelected: (_) => _setPreset('today')),
                  ChoiceChip(label: const Text('7 أيام'), selected: _preset == 'week', onSelected: (_) => _setPreset('week')),
                  ChoiceChip(label: const Text('هذا الشهر'), selected: _preset == 'month', onSelected: (_) => _setPreset('month')),
                  ActionChip(avatar: const Icon(Icons.date_range, size: 16), label: Text(_preset == 'custom' ? '${Fmt.date(_range.start)} - ${Fmt.date(_range.end)}' : 'فترة مخصصة'), onPressed: _pickCustom),
                ]),
                const SizedBox(height: 12),
                _card(
                  'قائمة الدخل (${Fmt.date(_range.start)} → ${Fmt.date(_range.end)})',
                  Column(children: [
                    _row('إيرادات المبيعات والصيانة', _p('revenue')),
                    _row('تكلفة البضاعة المباعة', -(_p('cogs'))),
                    const Divider(),
                    _row('مجمل الربح', _p('grossProfit'), bold: true),
                    _row('المصروفات', -(_p('expenses'))),
                    const Divider(),
                    _row('صافي الربح', net, bold: true, color: net >= 0 ? AppTheme.salesEmerald : AppTheme.paymentCrimson),
                  ]),
                ),
                _card(
                  'مبيعات آخر 7 أيام (بعد المرتجعات)',
                  SizedBox(
                    height: 130,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (final d in _days)
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            Text(Fmt.number(d.total), style: const TextStyle(fontSize: 8.5, color: Colors.white60)),
                            const SizedBox(height: 2),
                            Container(
                              height: 80 * (d.total.abs() / maxDay) + 2,
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(color: AppTheme.salesEmerald, borderRadius: BorderRadius.circular(4)),
                            ),
                            const SizedBox(height: 4),
                            Text('${d.day.day}/${d.day.month}', style: const TextStyle(fontSize: 9)),
                          ]),
                        ),
                    ]),
                  ),
                ),
                _card(
                  'الأصناف الأعلى ربحاً',
                  _top.isEmpty
                      ? const Text('لا توجد مبيعات في الفترة')
                      : Column(children: [
                          for (final t in _top)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text('${t['name']}'),
                              subtitle: Text('الكمية ${t['qty']} • مبيعات ${Fmt.money((t['revenue'] as num))}'),
                              trailing: Text(Fmt.money((t['profit'] as num)), style: const TextStyle(color: AppTheme.salesEmerald, fontWeight: FontWeight.bold)),
                            ),
                        ]),
                ),
                _card(
                  'ديون العملاء (ذمم مدينة)',
                  _debtors.isEmpty
                      ? const Text('لا توجد ديون')
                      : Column(children: [
                          for (final d in _debtors) _row('${d['name']}', d['balance'] as double, color: AppTheme.maintenanceAmber),
                        ]),
                ),
                _card(
                  'أصناف تحتاج إعادة طلب',
                  _lowStock.isEmpty
                      ? const Text('المخزون سليم')
                      : Column(children: [
                          for (final p in _lowStock)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Text('${p['name']}'),
                                Text('${p['stock']} / حد ${p['min']}', style: TextStyle(color: (p['stock'] as int) <= 0 ? AppTheme.paymentCrimson : AppTheme.maintenanceAmber)),
                              ]),
                            ),
                        ]),
                ),
                _card(
                  'ميزان المراجعة',
                  Column(children: [
                    _row('إجمالي المدين', _tb?.totalDebit ?? 0.0),
                    _row('إجمالي الدائن', _tb?.totalCredit ?? 0.0),
                    Row(children: [
                      Icon(balanced ? Icons.verified : Icons.warning_amber, size: 18, color: balanced ? AppTheme.salesEmerald : AppTheme.paymentCrimson),
                      const SizedBox(width: 6),
                      Text(balanced ? 'الدفاتر متوازنة' : 'الدفاتر غير متوازنة — راجع القيود', style: TextStyle(color: balanced ? AppTheme.salesEmerald : AppTheme.paymentCrimson)),
                    ]),
                  ]),
                ),
              ]),
            ),
    );
  }
}
