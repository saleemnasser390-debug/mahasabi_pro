import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/services/receipt_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  List<Map<String, dynamic>> _rows = [];
  String? _type = 'sale';
  String _search = '';

  static const _labels = {'sale': 'مبيعات', 'purchase': 'مشتريات', 'sale_return': 'مرتجعات'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseService.instance.getInvoices(type: _type);
    if (!mounted) return;
    setState(() => _rows = rows);
  }

  void _snack(Object e) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));

  Future<void> _details(Map<String, dynamic> inv) async {
    final items = await DatabaseService.instance.getInvoiceItems(inv['id'] as int);
    if (!mounted) return;
    final isSale = inv['invoiceType'] == 'sale';
    final canReturn = isSale && items.any((i) => (i['qty'] as int) > (i['returnedQty'] as int));
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.cardDark,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (context, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
          Text('${inv['invoiceNumber']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppTheme.goldPrimary)),
          Text('${Fmt.dateTime(inv['createdAt'] as String)}${inv['partyName'] != null ? ' • ${inv['partyName']}' : ''}${(inv['createdBy'] ?? '').toString().isNotEmpty ? ' • ${inv['createdBy']}' : ''}',
              style: const TextStyle(color: Colors.white60)),
          const Divider(),
          for (final it in items)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${it['productName']}'),
              subtitle: Text('${it['qty']} × ${Fmt.number(it['unitPrice'] as num)}${(it['returnedQty'] as int) > 0 ? '  (مرتجع ${it['returnedQty']})' : ''}'),
              trailing: Text(Fmt.number(it['lineTotal'] as num), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          const Divider(),
          if ((inv['discount'] as num) > 0) Text('الخصم: ${Fmt.money(inv['discount'] as num)}'),
          Text('الإجمالي: ${Fmt.money(inv['total'] as num)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          if (isSale) Text('المدفوع: ${Fmt.money(inv['paidAmount'] as num)}  •  المتبقي: ${Fmt.money((inv['total'] as num) - (inv['paidAmount'] as num))}'),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  await ReceiptService.printInvoice(inv['id'] as int);
                } catch (e) {
                  _snack(e);
                }
              },
              icon: const Icon(Icons.print),
              label: const Text('طباعة'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  await ReceiptService.shareInvoicePdf(inv['id'] as int, '${inv['invoiceNumber']}');
                } catch (e) {
                  _snack(e);
                }
              },
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('PDF'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final t = await ReceiptService.invoiceText(inv['id'] as int);
                await Share.share(t);
              },
              icon: const Icon(Icons.chat),
              label: const Text('نص / واتساب'),
            ),
            if (canReturn)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.paymentCrimson),
                onPressed: () {
                  Navigator.pop(context);
                  _returnDialog(inv, items);
                },
                icon: const Icon(Icons.assignment_return),
                label: const Text('مرتجع'),
              ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _returnDialog(Map<String, dynamic> inv, List<Map<String, dynamic>> items) async {
    final qty = <int, int>{};
    final cash = [...await DatabaseService.instance.getAccounts(type: 'daily_cash'), ...await DatabaseService.instance.getAccounts(type: 'bank')];
    int? cashId = cash.isNotEmpty ? cash.first.id : null;
    final hasParty = inv['partyAccountId'] != null;
    String mode = 'cash';
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: Text('مرتجع على ${inv['invoiceNumber']}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final it in items)
                if ((it['qty'] as int) > (it['returnedQty'] as int))
                  Builder(builder: (_) {
                    final max = (it['qty'] as int) - (it['returnedQty'] as int);
                    final cur = qty[it['id'] as int] ?? 0;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${it['productName']}'),
                      subtitle: Text('المتاح للإرجاع: $max'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: cur > 0 ? () => setD(() => qty[it['id'] as int] = cur - 1) : null),
                        Text('$cur'),
                        IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: cur < max ? () => setD(() => qty[it['id'] as int] = cur + 1) : null),
                      ]),
                    );
                  }),
              DropdownButtonFormField<String>(
                value: mode,
                decoration: const InputDecoration(labelText: 'طريقة الرد'),
                items: [
                  const DropdownMenuItem(value: 'cash', child: Text('رد نقدي من الصندوق')),
                  if (hasParty) const DropdownMenuItem(value: 'credit', child: Text('خصم من ذمة العميل')),
                ],
                onChanged: (v) => setD(() => mode = v!),
              ),
              if (mode == 'cash' && cash.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: cashId,
                  decoration: const InputDecoration(labelText: 'من حساب'),
                  items: cash.map((AccountModel a) => DropdownMenuItem(value: a.id!, child: Text(a.name))).toList(),
                  onChanged: (v) => setD(() => cashId = v),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () async {
                try {
                  final r = await DatabaseService.instance.recordSaleReturn(invoiceId: inv['id'] as int, qtyByItemId: qty, refundMode: mode, cashAccountId: cashId);
                  if (!mounted) return;
                  Navigator.pop(context);
                  await _load();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم المرتجع ${r.number} بقيمة ${Fmt.money(r.refund)}')));
                } catch (e) {
                  _snack(e);
                }
              },
              child: const Text('تأكيد المرتجع'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final list = _rows.where((r) => q.isEmpty || '${r['invoiceNumber']} ${r['partyName'] ?? ''}'.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('سجل الفواتير والمرتجعات')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'بحث برقم الفاتورة أو اسم العميل',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: AppTheme.cardDark,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(spacing: 8, children: [
            for (final e in _labels.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: _type == e.key,
                onSelected: (_) {
                  setState(() => _type = e.key);
                  _load();
                },
              ),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('لا توجد فواتير'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final r = list[i];
                    final rest = (r['total'] as num) - (r['paidAmount'] as num);
                    return Card(
                      child: ListTile(
                        onTap: () => _details(r),
                        title: Text('${r['invoiceNumber']}  •  ${Fmt.money(r['total'] as num)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${Fmt.dateTime(r['createdAt'] as String)}${r['partyName'] != null ? '\n${r['partyName']}' : ''}'),
                        trailing: r['invoiceType'] == 'sale' && rest > 0.001
                            ? Chip(label: Text('آجل ${Fmt.number(rest)}', style: const TextStyle(fontSize: 11, color: Colors.black)), backgroundColor: AppTheme.maintenanceAmber, visualDensity: VisualDensity.compact)
                            : const Icon(Icons.chevron_left),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
