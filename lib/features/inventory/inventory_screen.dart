import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  int _tab = 0; // 0: الجرد والإضافة | 1: التسوية | 2: التقارير
  List<ProductModel> _products = [];
  String _search = '';

  final _nameCtrl = TextEditingController();
  String _category = 'هواتف ذكية';
  final _barcodeCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _buyCtrl = TextEditingController(text: '0');
  final _wholesaleCtrl = TextEditingController(text: '0');
  final _sellCtrl = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await DatabaseService.instance.getProducts();
    if (!mounted) return;
    setState(() => _products = list);
  }

  Future<void> _addProduct() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final qty = (int.tryParse(_qtyCtrl.text) ?? 1).clamp(0, 1 << 30).toInt();
    final buy = Fmt.parse(_buyCtrl.text);
    final wholesale = Fmt.parse(_wholesaleCtrl.text);
    final sell = Fmt.parse(_sellCtrl.text);

    await DatabaseService.instance.upsertProduct(
      sku: 'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      name: name,
      category: _category,
      barcode: _barcodeCtrl.text.trim(),
      buyPrice: buy,
      wholesalePrice: wholesale > 0 ? wholesale : sell,
      sellPrice: sell > 0 ? sell : buy,
      stock: qty,
    );

    _nameCtrl.clear();
    _barcodeCtrl.clear();
    _qtyCtrl.text = '1';
    _buyCtrl.text = '0';
    _wholesaleCtrl.text = '0';
    _sellCtrl.text = '0';
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تمت إضافة الصنف إلى المخزون بنجاح')),
    );
  }

  Future<void> _copyWholesalePriceList() async {
    final settings = await DatabaseService.instance.getStoreSettings();
    final buf = StringBuffer();
    buf.writeln('قائمة الجملة • ${settings.shopName}');
    if (settings.phone.isNotEmpty) buf.writeln('جوال: ${settings.phone}');
    buf.writeln('------------------------------');
    for (final p in _products.where((x) => x.stock > 0)) {
      buf.writeln('• ${p.name} — جملة: ${p.wholesalePrice.toStringAsFixed(0)} | قطاعي: ${p.sellPrice.toStringAsFixed(0)} (متوفر: ${p.stock})');
    }
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ قائمة الجملة للمشاركة عبر واتساب')),
    );
  }

  Future<void> _openAdjustDialog(ProductModel p) async {
    final countCtrl = TextEditingController(text: '${p.stock}');
    final reasonCtrl = TextEditingController(text: 'جرد فعلي');
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text('تسوية مخزون: ${p.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('الرصيد الحالي في النظام: ${p.stock}'),
            const SizedBox(height: 10),
            TextField(
              controller: countCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'الكمية الفعلية بعد الجرد'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'سبب التسوية (جرد / تالف / مفقود)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.goldPrimary, foregroundColor: Colors.black),
            onPressed: () async {
              final nextStock = (int.tryParse(countCtrl.text) ?? p.stock).clamp(0, 1 << 30).toInt();
              await DatabaseService.instance.adjustProductStock(
                productId: p.id!,
                newStock: nextStock,
                reason: reasonCtrl.text.trim().isEmpty ? 'تسوية جرد' : reasonCtrl.text.trim(),
              );
              if (!mounted) return;
              Navigator.pop(context);
              await _load();
            },
            child: const Text('اعتماد التسوية'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalStockValue = _products.fold(0.0, (s, p) => s + (p.stock * p.buyPrice));
    final filtered = _products
        .where((p) =>
            p.name.toLowerCase().contains(_search.toLowerCase()) ||
            p.barcode.contains(_search) ||
            p.category.contains(_search))
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF4C1D95),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inventory_2, color: AppTheme.goldPrimary, size: 20),
            SizedBox(width: 8),
            Text('المخزون والجرد'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              _GoldPill(label: 'الجرد', selected: _tab == 0, onTap: () => setState(() => _tab = 0)),
              const SizedBox(width: 8),
              _GoldPill(label: 'التسوية', selected: _tab == 1, onTap: () => setState(() => _tab = 1)),
              const SizedBox(width: 8),
              _GoldPill(label: 'التقارير', selected: _tab == 2, onTap: () => setState(() => _tab = 2)),
            ],
          ),
          const SizedBox(height: 14),
          if (_tab == 0) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.panelDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('إدارة المخزون وقائمة الجملة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            Text('تتبع IMEI والباركود، وتصدير قائمة الجملة للواتساب',
                                style: TextStyle(color: Colors.white54, fontSize: 11.5)),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.receiptTeal, foregroundColor: Colors.white),
                        onPressed: _copyWholesalePriceList,
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('نسخ قائمة الجملة', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'اسم الصنف / الموديل *', hintText: 'iPhone 15 Pro 256GB'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: _category,
                    items: const [
                      DropdownMenuItem(value: 'هواتف ذكية', child: Text('هواتف ذكية')),
                      DropdownMenuItem(value: 'إكسسوارات', child: Text('إكسسوارات')),
                      DropdownMenuItem(value: 'قطع غيار', child: Text('قطع غيار')),
                      DropdownMenuItem(value: 'شواحن وبطاريات', child: Text('شواحن وبطاريات')),
                    ],
                    onChanged: (v) => setState(() => _category = v!),
                    decoration: const InputDecoration(labelText: 'القسم'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _barcodeCtrl,
                    decoration: const InputDecoration(labelText: 'IMEI / باركود', hintText: 'تلقائي أو أدخل IMEI'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الكمية *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _buyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'سعر التكلفة *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _wholesaleCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'سعر الجملة *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _sellCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'سعر القطاعي *'),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.goldPrimary,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _addProduct,
                      child: const Text('+ إضافة للمخزون', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: const InputDecoration(
                labelText: 'بحث في الأصناف المخزنة',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 10),
            ...filtered.map(
              (p) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${p.category} • جملة: ${p.wholesalePrice.toStringAsFixed(0)} • قطاعي: ${p.sellPrice.toStringAsFixed(0)}'),
                  trailing: Text(
                    'الكمية: ${p.stock}',
                    style: TextStyle(
                      color: p.stock <= p.minStock ? AppTheme.paymentCrimson : AppTheme.salesEmerald,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ] else if (_tab == 1) ...[
            const Text('اختر صنفاً لتعديل رصيده الفعلي وتسوية فروقات الجرد:', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 10),
            ..._products.map(
              (p) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('الرصيد الحالي: ${p.stock} • التكلفة: ${p.buyPrice.toStringAsFixed(0)} ${Fmt.currency}'),
                  trailing: OutlinedButton(
                    onPressed: () => _openAdjustDialog(p),
                    child: const Text('تسوية'),
                  ),
                ),
              ),
            ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ملخص تقارير المخزون', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 10),
                    Text('عدد الأصناف المسجلة: ${_products.length}'),
                    Text('إجمالي قيمة المخزون بالتكلفة: ${totalStockValue.toStringAsFixed(0)} ${Fmt.currency}'),
                    Text('الأصناف منخفضة الرصيد: ${_products.where((p) => p.stock <= p.minStock).length}'),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GoldPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _GoldPill({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: selected
                ? const LinearGradient(colors: [Color(0xFFE5C158), Color(0xFFB88A28)])
                : null,
            color: selected ? null : AppTheme.cardDark,
            border: Border.all(color: selected ? Colors.transparent : Colors.white12),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? Colors.black : Colors.white70,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}
