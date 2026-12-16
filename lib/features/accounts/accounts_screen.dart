import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  List<AccountModel> _accounts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    setState(() => _loading = true);
    final list = await DatabaseService.instance.getAccounts();
    if (!mounted) return;
    setState(() {
      _accounts = list;
      _loading = false;
    });
  }

  double _sumByType(String type) => _accounts
      .where((a) => a.type == type)
      .fold(0.0, (sum, a) => sum + a.currentBalance);

  String _formatAmount(double v) => v.abs().toStringAsFixed(0);

  Future<void> _showAddPartyDialog({
    required String defaultType,
    required String title,
  }) async {
    final nameCtrl = TextEditingController();
    final phoneOrCodeCtrl = TextEditingController();
    final openingCtrl = TextEditingController(text: '0');
    String selectedType = defaultType;
    bool isDebit = defaultType != 'supplier'; // مدين (لك) أو دائن (عليك)

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'الاسم'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneOrCodeCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'رقم الجوال / رمز الحساب'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: selectedType,
                  dropdownColor: AppTheme.cardDark,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'تصنيف الحساب'),
                  items: const [
                    DropdownMenuItem(value: 'customer', child: Text('عميل')),
                    DropdownMenuItem(value: 'supplier', child: Text('مورد')),
                    DropdownMenuItem(value: 'bank', child: Text('بنك / محفظة')),
                    DropdownMenuItem(value: 'expense', child: Text('مصروف / إيجار / نثريات')),
                  ],
                  onChanged: (v) => setD(() {
                    selectedType = v!;
                    isDebit = selectedType != 'supplier';
                  }),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: openingCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'الرصيد الافتتاحي (ر.ي)'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: RadioListTile<bool>(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('مدين (لك)', style: TextStyle(fontSize: 13)),
                        value: true,
                        groupValue: isDebit,
                        onChanged: (v) => setD(() => isDebit = v!),
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<bool>(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('دائن (عليك)', style: TextStyle(fontSize: 13)),
                        value: false,
                        groupValue: isDebit,
                        onChanged: (v) => setD(() => isDebit = v!),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.goldPrimary, foregroundColor: Colors.black),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final openVal = Fmt.parse(openingCtrl.text);
                await DatabaseService.instance.createAccount(
                  name: nameCtrl.text.trim(),
                  code: phoneOrCodeCtrl.text.trim(),
                  type: selectedType,
                  openingBalance: openVal,
                  openingIsDebit: isDebit,
                );
                if (!mounted) return;
                Navigator.pop(context);
                await _loadAccounts();
              },
              child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReceiptSheet({String initialMode = 'customer'}) async {
    String mode = initialMode;
    List<AccountModel> customers = _accounts.where((a) => a.type == 'customer').toList();
    int? selectedCustomerId = customers.isNotEmpty ? customers.first.id : null;
    final otherNameCtrl = TextEditingController();
    String currency = 'ريال يمني (ر.ي)';
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    final receiveAccounts = _accounts
        .where((a) => a.type == 'daily_cash' || a.type == 'main_cash' || a.type == 'bank')
        .toList();
    int? selectedReceiveId = receiveAccounts.isNotEmpty ? receiveAccounts.first.id : null;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgDark,
      builder: (_) => StatefulBuilder(
        builder: (context, setM) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.receiptTeal.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.receiptTeal),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.call_received, color: AppTheme.salesEmerald),
                          SizedBox(width: 8),
                          Text('سند قبض (دخول نقدية للمحل)',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ColorTabButton(
                        label: 'من عميل',
                        selected: mode == 'customer',
                        activeColor: AppTheme.receiptTeal,
                        onTap: () => setM(() => mode = 'customer'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ColorTabButton(
                        label: 'مقبوضات أخرى',
                        selected: mode == 'other',
                        activeColor: AppTheme.receiptTeal,
                        onTap: () => setM(() => mode = 'other'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (mode == 'customer')
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          value: selectedCustomerId,
                          dropdownColor: AppTheme.cardDark,
                          style: const TextStyle(color: Colors.white),
                          decoration: _darkInput('— اختر عميلاً —'),
                          items: customers
                              .map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name)))
                              .toList(),
                          onChanged: (v) => setM(() => selectedCustomerId = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 54,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: AppTheme.salesEmerald),
                          onPressed: () async {
                            await _showAddPartyDialog(defaultType: 'customer', title: 'إضافة عميل جديد');
                            customers = _accounts.where((a) => a.type == 'customer').toList();
                            if (customers.isNotEmpty) selectedCustomerId = customers.first.id;
                            setM(() {});
                          },
                          child: const Text('+ جديد'),
                        ),
                      ),
                    ],
                  )
                else
                  TextField(
                    controller: otherNameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: _darkInput('جهة / بيان المقبوضات الأخرى'),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: currency,
                  dropdownColor: AppTheme.cardDark,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('العملة'),
                  items: const [
                    DropdownMenuItem(value: 'ريال يمني (ر.ي)', child: Text('ريال يمني (ر.ي)')),
                    DropdownMenuItem(value: 'ريال سعودي (ر.س)', child: Text('ريال سعودي (ر.س)')),
                    DropdownMenuItem(value: 'دولار أمريكي (\$)', child: Text('دولار أمريكي (\$)')),
                  ],
                  onChanged: (v) => setM(() => currency = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('المبلغ'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: selectedReceiveId,
                  dropdownColor: AppTheme.cardDark,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('استلام في حساب'),
                  items: receiveAccounts
                      .map(
                        (a) => DropdownMenuItem<int?>(
                          value: a.id,
                          child: Text('${a.name} • ${_formatAmount(a.currentBalance)} ${Fmt.currency}'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setM(() => selectedReceiveId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('ملاحظة'),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.receiptTeal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      final amt = Fmt.parse(amountCtrl.text);
                      if (amt <= 0 || selectedReceiveId == null) return;
                      final ref = 'RCV-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
                      final revAccount = await DatabaseService.instance.getAccountByType('revenue');

                      if (mode == 'customer' && selectedCustomerId != null) {
                        final cust = customers.firstWhere((c) => c.id == selectedCustomerId);
                        await DatabaseService.instance.postDoubleEntry(
                          debitAccountId: selectedReceiveId!,
                          creditAccountId: selectedCustomerId!,
                          amount: amt,
                          referenceType: 'receipt',
                          referenceId: ref,
                          description: noteCtrl.text.trim().isEmpty
                              ? 'سند قبض من العميل ${cust.name} ($currency)'
                              : '${noteCtrl.text.trim()} ($currency)',
                        );
                      } else if (revAccount?.id != null) {
                        final label = otherNameCtrl.text.trim().isEmpty ? 'مقبوضات أخرى' : otherNameCtrl.text.trim();
                        await DatabaseService.instance.postDoubleEntry(
                          debitAccountId: selectedReceiveId!,
                          creditAccountId: revAccount!.id!,
                          amount: amt,
                          referenceType: 'receipt',
                          referenceId: ref,
                          description: noteCtrl.text.trim().isEmpty
                              ? 'سند قبض: $label ($currency)'
                              : '$label - ${noteCtrl.text.trim()} ($currency)',
                        );
                      }

                      if (!mounted) return;
                      Navigator.pop(context);
                      await _loadAccounts();
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('حفظ سند القبض', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPaymentSheet({String initialMode = 'supplier'}) async {
    String mode = initialMode;
    List<AccountModel> suppliers = _accounts.where((a) => a.type == 'supplier').toList();
    int? selectedSupplierId = suppliers.isNotEmpty ? suppliers.first.id : null;
    final targetCtrl = TextEditingController();
    String currency = 'ريال يمني (ر.ي)';
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    final payAccounts = _accounts
        .where((a) => a.type == 'daily_cash' || a.type == 'main_cash' || a.type == 'bank')
        .toList();
    int? selectedPayId = payAccounts.isNotEmpty ? payAccounts.first.id : null;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgDark,
      builder: (_) => StatefulBuilder(
        builder: (context, setM) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.paymentCrimson.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.paymentCrimson),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.call_made, color: AppTheme.paymentCrimson),
                          SizedBox(width: 8),
                          Text('سند صرف (خروج نقدية من المحل)',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ColorTabButton(
                        label: 'لمورد',
                        selected: mode == 'supplier',
                        activeColor: AppTheme.paymentCrimson,
                        onTap: () => setM(() => mode = 'supplier'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ColorTabButton(
                        label: 'لموظف',
                        selected: mode == 'employee',
                        activeColor: AppTheme.paymentCrimson,
                        onTap: () => setM(() => mode = 'employee'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ColorTabButton(
                        label: 'مصروفات',
                        selected: mode == 'expense',
                        activeColor: AppTheme.paymentCrimson,
                        onTap: () => setM(() => mode = 'expense'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (mode == 'supplier')
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          value: selectedSupplierId,
                          dropdownColor: AppTheme.cardDark,
                          style: const TextStyle(color: Colors.white),
                          decoration: _darkInput('— اختر مورداً —'),
                          items: suppliers
                              .map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name)))
                              .toList(),
                          onChanged: (v) => setM(() => selectedSupplierId = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 54,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: AppTheme.paymentCrimson),
                          onPressed: () async {
                            await _showAddPartyDialog(defaultType: 'supplier', title: 'إضافة مورد جديد');
                            suppliers = _accounts.where((a) => a.type == 'supplier').toList();
                            if (suppliers.isNotEmpty) selectedSupplierId = suppliers.first.id;
                            setM(() {});
                          },
                          child: const Text('+ جديد'),
                        ),
                      ),
                    ],
                  )
                else
                  TextField(
                    controller: targetCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: _darkInput(mode == 'employee' ? 'اسم الموظف / راتب أو سلفة' : 'نوع المصروف (إيجار / نثريات)'),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: currency,
                  dropdownColor: AppTheme.cardDark,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('العملة'),
                  items: const [
                    DropdownMenuItem(value: 'ريال يمني (ر.ي)', child: Text('ريال يمني (ر.ي)')),
                    DropdownMenuItem(value: 'ريال سعودي (ر.س)', child: Text('ريال سعودي (ر.س)')),
                    DropdownMenuItem(value: 'دولار أمريكي (\$)', child: Text('دولار أمريكي (\$)')),
                  ],
                  onChanged: (v) => setM(() => currency = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('المبلغ'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: selectedPayId,
                  dropdownColor: AppTheme.cardDark,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('الصرف من حساب'),
                  items: payAccounts
                      .map(
                        (a) => DropdownMenuItem<int?>(
                          value: a.id,
                          child: Text('${a.name} • ${_formatAmount(a.currentBalance)} ${Fmt.currency}'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setM(() => selectedPayId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: _darkInput('ملاحظة'),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.paymentCrimson,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      final amt = Fmt.parse(amountCtrl.text);
                      if (amt <= 0 || selectedPayId == null) return;
                      final ref = 'PAY-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
                      final expAccount = await DatabaseService.instance.getAccountByType('expense');

                      if (mode == 'supplier' && selectedSupplierId != null) {
                        final sup = suppliers.firstWhere((s) => s.id == selectedSupplierId);
                        await DatabaseService.instance.postDoubleEntry(
                          debitAccountId: selectedSupplierId!,
                          creditAccountId: selectedPayId!,
                          amount: amt,
                          referenceType: 'payment',
                          referenceId: ref,
                          description: noteCtrl.text.trim().isEmpty
                              ? 'سند صرف للمورد ${sup.name} ($currency)'
                              : '${noteCtrl.text.trim()} ($currency)',
                        );
                      } else if (expAccount?.id != null) {
                        final tag = mode == 'employee' ? 'موظف' : 'مصروف';
                        final who = targetCtrl.text.trim().isEmpty ? tag : targetCtrl.text.trim();
                        await DatabaseService.instance.postDoubleEntry(
                          debitAccountId: expAccount!.id!,
                          creditAccountId: selectedPayId!,
                          amount: amt,
                          referenceType: 'payment',
                          referenceId: ref,
                          description: noteCtrl.text.trim().isEmpty
                              ? 'سند صرف ($tag): $who ($currency)'
                              : '$who - ${noteCtrl.text.trim()} ($currency)',
                        );
                      }

                      if (!mounted) return;
                      Navigator.pop(context);
                      await _loadAccounts();
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('حفظ سند الصرف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDailyCashSheet() async {
    final dailyAcc = await DatabaseService.instance.getAccountByType('daily_cash');
    List<LedgerEntryModel> entries =
        dailyAcc?.id != null ? await DatabaseService.instance.getAccountLedger(dailyAcc!.id!) : [];
    DateTime selectedDate = DateTime.now();

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgDark,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) {
          final currentDailyBalance = _sumByType('daily_cash');
          final dayStr =
              '${selectedDate.year}/${selectedDate.month.toString().padLeft(2, '0')}/${selectedDate.day.toString().padLeft(2, '0')}';
          final isoDay =
              '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
          final dayEntries = entries.where((e) => e.createdAt.startsWith(isoDay)).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.88,
            maxChildSize: 0.95,
            builder: (_, ctrl) => ListView(
              controller: ctrl,
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('صندوق اليومية', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.panelDark,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('الرصيد الحالي', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _CurrencyBalanceBox(
                              title: 'ريال يمني',
                              value: '${currentDailyBalance.toStringAsFixed(0)} ${Fmt.currency}',
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Expanded(child: _CurrencyBalanceBox(title: 'ريال سعودي', value: '0 ر.س')),
                          const SizedBox(width: 8),
                          const Expanded(child: _CurrencyBalanceBox(title: 'دولار أمريكي', value: '\$0')),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.receiptTeal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          await _openReceiptSheet(initialMode: 'customer');
                          if (dailyAcc?.id != null) {
                            entries = await DatabaseService.instance.getAccountLedger(dailyAcc!.id!);
                          }
                          setD(() {});
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('سند قبض', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.paymentCrimson,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          await _openPaymentSheet(initialMode: 'supplier');
                          if (dailyAcc?.id != null) {
                            entries = await DatabaseService.instance.getAccountLedger(dailyAcc!.id!);
                          }
                          setD(() {});
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('سند صرف', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.goldPrimary,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      final moved = await DatabaseService.instance.transferDailyToMainCash();
                      await _loadAccounts();
                      if (dailyAcc?.id != null) {
                        entries = await DatabaseService.instance.getAccountLedger(dailyAcc!.id!);
                      }
                      setD(() {});
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            moved > 0
                                ? 'تم إغلاق اليومية وترحيل ${moved.toStringAsFixed(0)} ر.ي للصندوق الرئيسي'
                                : 'لا يوجد رصيد في صندوق اليومية للترحيل',
                          ),
                        ),
                      );
                    },
                    child: const Text(
                      'إغلاق اليومية وترحيل للرئيسي',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.panelDark,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: Colors.white70),
                        onPressed: () => setD(() => selectedDate = selectedDate.subtract(const Duration(days: 1))),
                      ),
                      Row(
                        children: [
                          const Icon(Icons.calendar_today, size: 16, color: Colors.white70),
                          const SizedBox(width: 8),
                          Text(dayStr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: Colors.white70),
                        onPressed: () => setD(() => selectedDate = selectedDate.add(const Duration(days: 1))),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text('حركات اليوم (${dayEntries.length})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (dayEntries.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(child: Text('لا توجد حركات', style: TextStyle(color: Colors.white54))),
                  )
                else
                  ...dayEntries.map(
                    (e) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(e.description, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                Text(e.referenceId, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                              ],
                            ),
                          ),
                          Text(
                            e.debit > 0 ? '+${e.debit.toStringAsFixed(0)} ${Fmt.currency}' : '-${e.credit.toStringAsFixed(0)} ${Fmt.currency}',
                            style: TextStyle(
                              color: e.debit > 0 ? AppTheme.salesEmerald : AppTheme.paymentCrimson,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                const Text('سجل إغلاق اليوميات', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ...entries.where((e) => e.referenceType == 'transfer').map(
                      (tr) => Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: AppTheme.panelDark, borderRadius: BorderRadius.circular(10)),
                        child: Text(
                          '${tr.createdAt.substring(0, 10)} • ${tr.description} (${tr.credit.toStringAsFixed(0)} ر.ي)',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                    ),
                if (entries.where((e) => e.referenceType == 'transfer').isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Center(child: Text('لا توجد يوميات مغلقة', style: TextStyle(color: Colors.white54))),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openSectionList({
    required String title,
    required String filterType,
    String? addTitle,
  }) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgDark,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) {
          final items = _accounts.where((a) => a.type == filterType).toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.75,
            builder: (_, ctrl) => ListView(
              controller: ctrl,
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    if (addTitle != null)
                      TextButton.icon(
                        onPressed: () async {
                          await _showAddPartyDialog(defaultType: filterType, title: addTitle);
                          setS(() {});
                        },
                        icon: const Icon(Icons.add, color: AppTheme.goldPrimary),
                        label: const Text('إضافة', style: TextStyle(color: AppTheme.goldPrimary)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('لا توجد حسابات في هذا القسم حالياً', style: TextStyle(color: Colors.white54))),
                  )
                else
                  ...items.map((acc) {
                    final isDebit = acc.currentBalance >= 0;
                    final label = acc.balanceDirectionLabel; // مدين (لك) أو دائن (عليك)
                    final badgeColor = isDebit ? AppTheme.salesEmerald : AppTheme.paymentCrimson;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: AppTheme.cardDark, borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(acc.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: badgeColor.withOpacity(0.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(label, style: TextStyle(color: badgeColor, fontSize: 11.5, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          Text(
                            '${_formatAmount(acc.currentBalance)} ${Fmt.currency}',
                            style: TextStyle(color: badgeColor, fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }

  InputDecoration _darkInput(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white60),
        filled: true,
        fillColor: AppTheme.cardDark,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white12),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sections = [
      ('صندوق اليومية', Icons.point_of_sale, AppTheme.goldPrimary, () => _openDailyCashSheet()),
      ('الصندوق الرئيسي', Icons.savings, AppTheme.goldPrimary, () => _openSectionList(title: 'الصندوق الرئيسي', filterType: 'main_cash')),
      ('البنوك', Icons.account_balance, AppTheme.purchasesBlue, () => _openSectionList(title: 'البنوك والمحافظ', filterType: 'bank', addTitle: 'إضافة بنك أو محفظة')),
      ('نثريات المحل', Icons.account_balance_wallet, AppTheme.maintenanceAmber, () => _openSectionList(title: 'نثريات المحل', filterType: 'expense', addTitle: 'إضافة بند نثريات')),
      ('حسابات الموردين', Icons.local_shipping, AppTheme.paymentCrimson, () => _openSectionList(title: 'حسابات الموردين', filterType: 'supplier', addTitle: 'إضافة مورد جديد')),
      ('حسابات العملاء', Icons.groups, AppTheme.salesEmerald, () => _openSectionList(title: 'حسابات العملاء', filterType: 'customer', addTitle: 'إضافة عميل جديد')),
      ('الإيجارات', Icons.home_work, AppTheme.maintenanceAmber, () => _openSectionList(title: 'الإيجارات', filterType: 'expense', addTitle: 'إضافة حساب إيجار')),
      ('حسابات الموظفين', Icons.badge, AppTheme.purchasesBlue, () => _openSectionList(title: 'حسابات الموظفين', filterType: 'expense', addTitle: 'إضافة حساب موظف')),
      ('القيود اليومية', Icons.menu_book, AppTheme.goldPrimary, () => _openDailyCashSheet()),
      ('الخرج اليومي', Icons.receipt_long, AppTheme.paymentCrimson, () => _openPaymentSheet(initialMode: 'expense')),
      ('تقارير الحسابات', Icons.bar_chart, AppTheme.purchasesBlue, () => _openSectionList(title: 'تقارير الأرصدة (البنوك)', filterType: 'bank')),
      ('سندات القبض والصرف', Icons.request_quote, AppTheme.salesEmerald, () => _openReceiptSheet(initialMode: 'customer')),
    ];

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: IconButton(
                icon: const Icon(Icons.arrow_forward, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(width: 10),
            const Icon(Icons.balance, color: AppTheme.goldPrimary, size: 20),
            const SizedBox(width: 6),
            const Text('الحسابات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.goldPrimary))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.panelDark,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('الحسابات', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    const Text(
                      'الصناديق والبنوك والعملاء والموردون والموظفون والقيود والتقارير',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: sections.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 1.55,
                      ),
                      itemBuilder: (context, i) {
                        final item = sections[i];
                        final accent = item.$3;
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: item.$4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                            decoration: BoxDecoration(
                              color: AppTheme.cardDark,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: accent.withOpacity(0.35)),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(item.$2, color: accent, size: 28),
                                const SizedBox(height: 8),
                                Text(
                                  item.$1,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ColorTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _ColorTabButton({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected ? activeColor : AppTheme.cardDark,
          border: Border.all(color: selected ? activeColor : Colors.white12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _CurrencyBalanceBox extends StatelessWidget {
  final String title;
  final String value;

  const _CurrencyBalanceBox({required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Text(title, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
        ],
      ),
    );
  }
}
