import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  List<Map<String, dynamic>> _tickets = [];
  String _filter = 'open'; // open | all | delivered
  String _search = '';

  static const statuses = {
    'checking': 'قيد الفحص',
    'waiting_part': 'بانتظار قطعة غيار',
    'repairing': 'قيد الصيانة',
    'done': 'جاهز للتسليم',
    'delivered': 'تم التسليم',
  };
  static const _editable = ['checking', 'waiting_part', 'repairing', 'done'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseService.instance.getRepairs();
    if (!mounted) return;
    setState(() => _tickets = rows);
  }

  void _snack(Object e) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));

  double _net(Map<String, dynamic> t) =>
      (((t['partsCost'] as num) + (t['laborCost'] as num) - (t['discount'] as num)).toDouble()).clamp(0.0, double.infinity).toDouble();

  Color _statusColor(String s) => switch (s) {
        'done' => AppTheme.salesEmerald,
        'delivered' => Colors.white38,
        'waiting_part' => AppTheme.paymentCrimson,
        _ => AppTheme.maintenanceAmber,
      };

  Future<void> _newTicketDialog() async {
    final custCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final devCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final issueCtrl = TextEditingController();
    final partsCtrl = TextEditingController(text: '0');
    final laborCtrl = TextEditingController(text: '0');
    final depCtrl = TextEditingController(text: '0');
    String kind = 'hardware';

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('استلام جهاز للصيانة'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: custCtrl, decoration: const InputDecoration(labelText: 'اسم العميل *')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الجوال')),
              const SizedBox(height: 8),
              TextField(controller: devCtrl, decoration: const InputDecoration(labelText: 'نوع وموديل الجهاز *')),
              const SizedBox(height: 8),
              TextField(controller: passCtrl, decoration: const InputDecoration(labelText: 'رمز القفل (اختياري)')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: kind,
                decoration: const InputDecoration(labelText: 'نوع الخدمة'),
                items: const [
                  DropdownMenuItem(value: 'hardware', child: Text('صيانة عتاد')),
                  DropdownMenuItem(value: 'software', child: Text('برمجة / سوفتوير')),
                ],
                onChanged: (v) => setD(() => kind = v!),
              ),
              const SizedBox(height: 8),
              TextField(controller: issueCtrl, decoration: const InputDecoration(labelText: 'العطل المطلوب إصلاحه *')),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: partsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تكلفة القطع'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: laborCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'أجور اليد'))),
              ]),
              const SizedBox(height: 8),
              TextField(controller: depCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عربون مستلم في اليومية')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.maintenanceAmber, foregroundColor: Colors.black),
              onPressed: () async {
                if (custCtrl.text.trim().isEmpty || devCtrl.text.trim().isEmpty || issueCtrl.text.trim().isEmpty) return;
                try {
                  final code = await DatabaseService.instance.createRepairTicket(
                    serviceKind: kind,
                    customerName: custCtrl.text.trim(),
                    customerPhone: phoneCtrl.text.trim(),
                    deviceInfo: devCtrl.text.trim(),
                    passcode: passCtrl.text.trim(),
                    issue: issueCtrl.text.trim(),
                    partsCost: Fmt.parse(partsCtrl.text),
                    laborCost: Fmt.parse(laborCtrl.text),
                    paidDeposit: Fmt.parse(depCtrl.text),
                  );
                  if (!mounted) return;
                  Navigator.pop(context);
                  await _load();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم فتح التذكرة $code')));
                } catch (e) {
                  _snack(e);
                }
              },
              child: const Text('حفظ التذكرة', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDetails(Map<String, dynamic> t) async {
    final delivered = t['status'] == 'delivered';
    final techCtrl = TextEditingController(text: '${t['technicianName'] ?? ''}');
    final diagCtrl = TextEditingController(text: '${t['diagnosis'] ?? ''}');
    final partsCtrl = TextEditingController(text: Fmt.number(t['partsCost'] as num).replaceAll(',', ''));
    final laborCtrl = TextEditingController(text: Fmt.number(t['laborCost'] as num).replaceAll(',', ''));
    final discCtrl = TextEditingController(text: Fmt.number(t['discount'] as num).replaceAll(',', ''));
    String status = t['status'] as String;
    final deposit = (t['paidDeposit'] as num).toDouble();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.cardDark,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) {
          final net = (Fmt.parse(partsCtrl.text) + Fmt.parse(laborCtrl.text) - Fmt.parse(discCtrl.text)).clamp(0.0, double.infinity);
          final remaining = (net - deposit).clamp(0.0, double.infinity);
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                Text('${t['ticketCode']} • ${t['deviceInfo']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text('${t['customerName']}  ${t['customerPhone'] ?? ''}\nالعطل: ${t['issue']}${(t['passcode'] ?? '').toString().isNotEmpty ? '\nالقفل: ${t['passcode']}' : ''}',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 10),
                if (!delivered) ...[
                  DropdownButtonFormField<String>(
                    value: _editable.contains(status) ? status : 'checking',
                    decoration: const InputDecoration(labelText: 'الحالة'),
                    items: _editable.map((k) => DropdownMenuItem(value: k, child: Text(statuses[k]!))).toList(),
                    onChanged: (v) => setS(() => status = v!),
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: techCtrl, decoration: const InputDecoration(labelText: 'الفني المسؤول')),
                  const SizedBox(height: 8),
                  TextField(controller: diagCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'التشخيص / ملاحظات')),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: partsCtrl, keyboardType: TextInputType.number, onChanged: (_) => setS(() {}), decoration: const InputDecoration(labelText: 'القطع'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: laborCtrl, keyboardType: TextInputType.number, onChanged: (_) => setS(() {}), decoration: const InputDecoration(labelText: 'الأجور'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: discCtrl, keyboardType: TextInputType.number, onChanged: (_) => setS(() {}), decoration: const InputDecoration(labelText: 'خصم'))),
                  ]),
                ],
                const SizedBox(height: 10),
                Text('الإجمالي: ${Fmt.money(net)}  •  العربون: ${Fmt.money(deposit)}  •  المتبقي: ${Fmt.money(remaining)}',
                    style: const TextStyle(color: AppTheme.goldPrimary, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                if (!delivered)
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          try {
                            await DatabaseService.instance.updateRepairDetails(
                              id: t['id'] as int,
                              status: status,
                              technicianName: techCtrl.text.trim(),
                              partsCost: Fmt.parse(partsCtrl.text),
                              laborCost: Fmt.parse(laborCtrl.text),
                              discount: Fmt.parse(discCtrl.text),
                              diagnosis: diagCtrl.text.trim(),
                            );
                            if (!mounted) return;
                            Navigator.pop(context);
                            await _load();
                          } catch (e) {
                            _snack(e);
                          }
                        },
                        child: const Text('حفظ التعديلات'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.salesEmerald, foregroundColor: Colors.black),
                        onPressed: () async {
                          try {
                            // احفظ التعديلات المالية أولاً ثم سلّم وحصّل المتبقي
                            await DatabaseService.instance.updateRepairDetails(
                              id: t['id'] as int,
                              status: status,
                              technicianName: techCtrl.text.trim(),
                              partsCost: Fmt.parse(partsCtrl.text),
                              laborCost: Fmt.parse(laborCtrl.text),
                              discount: Fmt.parse(discCtrl.text),
                              diagnosis: diagCtrl.text.trim(),
                            );
                            final got = await DatabaseService.instance.deliverRepair(t['id'] as int);
                            if (!mounted) return;
                            Navigator.pop(context);
                            await _load();
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم التسليم • حُصّل ${Fmt.money(got)} في صندوق اليومية')));
                          } catch (e) {
                            _snack(e);
                          }
                        },
                        child: const Text('تسليم وتحصيل', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ]),
              ]),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final list = _tickets.where((t) {
      if (_filter == 'open' && t['status'] == 'delivered') return false;
      if (_filter == 'delivered' && t['status'] != 'delivered') return false;
      if (q.isEmpty) return true;
      return '${t['ticketCode']} ${t['customerName']} ${t['customerPhone']} ${t['deviceInfo']}'.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(backgroundColor: const Color(0xFF78350F), title: const Text('مركز صيانة الجوالات')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.maintenanceAmber,
        foregroundColor: Colors.black,
        onPressed: _newTicketDialog,
        icon: const Icon(Icons.build),
        label: const Text('استلام جهاز', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'بحث بالاسم أو الجوال أو رقم التذكرة',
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
            for (final e in const {'open': 'قيد العمل', 'delivered': 'المسلّمة', 'all': 'الكل'}.entries)
              ChoiceChip(label: Text(e.value), selected: _filter == e.key, onSelected: (_) => setState(() => _filter = e.key)),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('لا توجد تذاكر'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final t = list[i];
                    final st = t['status'] as String;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => _openDetails(t),
                        title: Text('${t['ticketCode']} • ${t['deviceInfo']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${t['customerName']} — ${t['issue']}\nالإجمالي ${Fmt.money(_net(t))} | عربون ${Fmt.money(t['paidDeposit'] as num)}'),
                        isThreeLine: true,
                        trailing: Chip(
                          label: Text(statuses[st] ?? st, style: const TextStyle(fontSize: 11, color: Colors.black)),
                          backgroundColor: _statusColor(st),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
