import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/services/receipt_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

class PosSalesScreen extends StatefulWidget {
  const PosSalesScreen({super.key});

  @override
  State<PosSalesScreen> createState() => _PosSalesScreenState();
}

class _PosSalesScreenState extends State<PosSalesScreen> {
  List<ProductModel> _products = [];
  List<AccountModel> _customers = [];
  List<AccountModel> _cashAccounts = [];
  final List<Map<String, dynamic>> _cart = [];

  int? _customerId;
  int? _cashAccountId;
  String _mode = 'cash';
  bool _wholesale = false;
  final _discountCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');
  String _search = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final db = DatabaseService.instance;
    final prods = await db.getProducts();
    final custs = await db.getAccounts(type: 'customer');
    final cash = [...await db.getAccounts(type: 'daily_cash'), ...await db.getAccounts(type: 'bank')];
    if (!mounted) return;
    setState(() {
      _products = prods;
      _customers = custs;
      _cashAccounts = cash;
      if (cash.isNotEmpty) _cashAccountId ??= cash.first.id;
    });
  }

  double get _subtotal => _cart.fold(0.0, (s, i) => s + (i['qty'] as int) * (i['unitPrice'] as double));
  double get _discount => Fmt.parse(_discountCtrl.text).clamp(0.0, _subtotal).toDouble();
  double get _total => _subtotal - _discount;

  void _snack(String m, {Color? color}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), backgroundColor: color));

  void _add(ProductModel p) {
    final idx = _cart.indexWhere((x) => x['productId'] == p.id);
    final inCart = idx >= 0 ? _cart[idx]['qty'] as int : 0;
    if (p.stock <= inCart) {
      _snack(p.stock <= 0 ? 'الصنف "${p.name}" نفد من المخزون' : 'لا يتوفر أكثر من ${p.stock} من "${p.name}"');
      return;
    }
    setState(() {
      if (idx >= 0) {
        _cart[idx]['qty'] = inCart + 1;
      } else {
        _cart.add({'productId': p.id, 'productName': p.name, 'qty': 1, 'unitPrice': _wholesale ? p.wholesalePrice : p.sellPrice, 'stock': p.stock});
      }
    });
  }

  void _changeQty(int idx, int delta) {
    final it = _cart[idx];
    final q = (it['qty'] as int) + delta;
    if (q <= 0) {
      setState(() => _cart.removeAt(idx));
    } else if (q <= (it['stock'] as int)) {
      setState(() => it['qty'] = q);
    }
  }

  Future<void> _editPrice(int idx) async {
    final c = TextEditingController(text: '${_cart[idx]['unitPrice']}');
    final v = await showDialog<double>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('سعر ${_cart[idx]['productName']}'),
        content: TextField(controller: c, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, Fmt.parse(c.text)), child: const Text('تطبيق')),
        ],
      ),
    );
    if (v != null && v > 0) setState(() => _cart[idx]['unitPrice'] = v);
  }

  void _onSubmitSearch(String v) {
    final hit = _products.where((p) => v.isNotEmpty && (p.barcode == v.trim() || p.sku == v.trim())).toList();
    if (hit.length == 1) {
      _add(hit.first);
      setState(() => _search = '');
    }
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) return;
    if (_mode != 'credit' && _cashAccountId == null) {
      _snack('لا يوجد حساب استلام (صندوق/بنك)');
      return;
    }
    setState(() => _saving = true);
    try {
      final res = await DatabaseService.instance.recordSaleInvoice(
        customerAccountId: _customerId,
        cashAccountId: _cashAccountId ?? 0,
        paymentMode: _mode,
        discount: _discount,
        paidAmount: Fmt.parse(_paidCtrl.text),
        items: _cart,
      );
      if (!mounted) return;
      final total = _total;
      setState(() {
        _cart.clear();
        _discountCtrl.text = '0';
        _paidCtrl.text = '0';
        _saving = false;
      });
      await _loadData();
      if (!mounted) return;
      await _showDone(res.id, res.number, total);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _showDone(int id, String number, double total) {
    return showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Row(children: [Icon(Icons.check_circle, color: AppTheme.salesEmerald), SizedBox(width: 8), Text('تم حفظ الفاتورة')]),
        content: Text('$number\nالإجمالي: ${Fmt.money(total)}'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              try {
                await ReceiptService.printInvoice(id);
              } catch (e) {
                _snack('تعذرت الطباعة: $e');
              }
            },
            icon: const Icon(Icons.print),
            label: const Text('طباعة'),
          ),
          TextButton.icon(
            onPressed: () async {
              try {
                await ReceiptService.shareInvoicePdf(id, number);
              } catch (e) {
                _snack('تعذرت المشاركة: $e');
              }
            },
            icon: const Icon(Icons.share),
            label: const Text('PDF'),
          ),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.toLowerCase();
    final filtered = _products.where((p) => p.name.toLowerCase().contains(q) || p.sku.toLowerCase().contains(q) || p.barcode.contains(_search)).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.salesEmeraldDark,
        title: const Text('فاتورة مبيعات (POS)'),
        actions: [
          Row(children: [
            const Text('جملة', style: TextStyle(fontSize: 12)),
            Switch(
              value: _wholesale,
              activeColor: AppTheme.goldPrimary,
              onChanged: _cart.isNotEmpty ? null : (v) => setState(() => _wholesale = v),
            ),
          ]),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            onSubmitted: _onSubmitSearch,
            decoration: InputDecoration(
              hintText: 'بحث بالاسم أو الكود أو الباركود (Enter للإضافة)',
              prefixIcon: const Icon(Icons.search, color: AppTheme.salesEmerald),
              filled: true,
              fillColor: AppTheme.cardDark,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: filtered.isEmpty
              ? const Center(child: Text('لا توجد أصناف مطابقة'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final p = filtered[i];
                    final out = p.stock <= 0;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        enabled: !out,
                        title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${p.category} • المتوفر: ${p.stock}${p.stock <= p.minStock ? '  ⚠' : ''}'),
                        trailing: Text(Fmt.money(_wholesale ? p.wholesalePrice : p.sellPrice),
                            style: const TextStyle(color: AppTheme.salesEmerald, fontWeight: FontWeight.w800)),
                        onTap: out ? null : () => _add(p),
                      ),
                    );
                  },
                ),
        ),
        Expanded(
          flex: 5,
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.panelDark,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.salesEmerald.withOpacity(0.5)),
            ),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('السلة (${_cart.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('الصافي: ${Fmt.money(_total)}', style: const TextStyle(color: AppTheme.salesEmerald, fontWeight: FontWeight.w900, fontSize: 16)),
              ]),
              Expanded(
                child: ListView.builder(
                  itemCount: _cart.length,
                  itemBuilder: (_, i) {
                    final it = _cart[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${it['productName']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: GestureDetector(
                        onTap: () => _editPrice(i),
                        child: Text('${Fmt.number(it['unitPrice'] as double)} × ${it['qty']} = ${Fmt.number((it['qty'] as int) * (it['unitPrice'] as double))}  ✎'),
                      ),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove_circle_outline), onPressed: () => _changeQty(i, -1)),
                        Text('${it['qty']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add_circle_outline), onPressed: () => _changeQty(i, 1)),
                      ]),
                    );
                  },
                ),
              ),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _mode,
                    decoration: const InputDecoration(labelText: 'الدفع', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('نقدي / تحويل')),
                      DropdownMenuItem(value: 'credit', child: Text('آجل')),
                      DropdownMenuItem(value: 'partial', child: Text('جزئي')),
                    ],
                    onChanged: (v) => setState(() => _mode = v!),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    value: _customerId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'العميل', isDense: true),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('عميل نقدي')),
                      ..._customers.map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))),
                    ],
                    onChanged: (v) => setState(() => _customerId = v),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                if (_mode != 'credit')
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _cashAccountId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'حساب الاستلام', isDense: true),
                      items: _cashAccounts.map((a) => DropdownMenuItem<int>(value: a.id!, child: Text(a.name, overflow: TextOverflow.ellipsis))).toList(),
                      onChanged: (v) => setState(() => _cashAccountId = v),
                    ),
                  ),
                if (_mode == 'partial') ...[
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: _paidCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدفوع', isDense: true))),
                ],
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  child: TextField(controller: _discountCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'خصم', isDense: true)),
                ),
              ]),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.salesEmerald, foregroundColor: Colors.black),
                  onPressed: _saving || _cart.isEmpty ? null : _checkout,
                  icon: const Icon(Icons.check_circle),
                  label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الفاتورة', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
