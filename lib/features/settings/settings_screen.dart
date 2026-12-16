import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/services/export_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _shopCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _phone2Ctrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();
  final _sarRateCtrl = TextEditingController(text: '1');
  final _usdRateCtrl = TextEditingController(text: '1');
  final _currencyCtrl = TextEditingController(text: 'ر.ي');
  bool _requireLogin = false;

  List<AppUserModel> _users = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    final s = await DatabaseService.instance.getStoreSettings();
    final u = await DatabaseService.instance.getUsers();
    if (!mounted) return;
    setState(() {
      _shopCtrl.text = s.shopName;
      _phoneCtrl.text = s.phone;
      _phone2Ctrl.text = s.phone2;
      _addressCtrl.text = s.address;
      _footerCtrl.text = s.receiptFooter;
      _sarRateCtrl.text = s.sarRate.toString();
      _usdRateCtrl.text = s.usdRate.toString();
      _requireLogin = s.requireLogin;
      _currencyCtrl.text = s.currency;
      _users = u;
      _loading = false;
    });
  }

  Future<void> _saveSettings() async {
    if (_shopCtrl.text.trim().isEmpty) return;
    await DatabaseService.instance.saveStoreSettings(
      shopName: _shopCtrl.text,
      phone: _phoneCtrl.text,
      phone2: _phone2Ctrl.text,
      address: _addressCtrl.text,
      receiptFooter: _footerCtrl.text,
      sarRate: double.tryParse(_sarRateCtrl.text) ?? 1.0,
      usdRate: double.tryParse(_usdRateCtrl.text) ?? 1.0,
      requireLogin: _requireLogin,
      currency: _currencyCtrl.text,
    );
    Fmt.currency = _currencyCtrl.text.trim().isEmpty ? 'ر.ي' : _currencyCtrl.text.trim();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ بيانات المتجر والإعدادات ليظهر في السندات والإشعارات')),
    );
  }

  Future<void> _showAddUserDialog() async {
    final userCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String role = 'cashier';

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          backgroundColor: AppTheme.cardDark,
          title: const Text('إضافة مستخدم جديد للتطبيق'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'الاسم الكامل للمستخدم'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(labelText: 'اسم الدخول (username)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'كلمة المرور'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: role,
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('مدير (صلاحيات كاملة)')),
                    DropdownMenuItem(value: 'cashier', child: Text('محاسب / كاشير')),
                    DropdownMenuItem(value: 'technician', child: Text('فني صيانة وبرمجة')),
                  ],
                  onChanged: (v) => setD(() => role = v!),
                  decoration: const InputDecoration(labelText: 'الدور الوظيفي'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.goldPrimary, foregroundColor: Colors.black),
              onPressed: () async {
                if (userCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) {
                  return;
                }
                try {
                  await DatabaseService.instance.addUser(
                    username: userCtrl.text,
                    fullName: nameCtrl.text,
                    role: role,
                    password: passCtrl.text,
                  );
                  if (!mounted) return;
                  Navigator.pop(context);
                  await _loadAll();
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                  );
                }
              },
              child: const Text('إضافة المستخدم'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('استعادة نسخة احتياطية'),
        content: const Text('ستُستبدل كل البيانات الحالية ببيانات الملف المختار. يُنصح بأخذ نسخة من البيانات الحالية أولاً. هل تريد المتابعة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: AppTheme.paymentCrimson), onPressed: () => Navigator.pop(context, true), child: const Text('استبدال البيانات')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final done = await ExportService.restoreFromPickedFile();
      if (!mounted || !done) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت الاستعادة بنجاح. أعد تسجيل الدخول.')));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> _showChangePasswordDialog(AppUserModel u) async {
    final passCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text('تغيير كلمة مرور: ${u.fullName}'),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.goldPrimary, foregroundColor: Colors.black),
            onPressed: () async {
              if (passCtrl.text.trim().isEmpty || u.id == null) return;
              try {
                await DatabaseService.instance.updateUserPassword(u.id!, passCtrl.text);
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
                return;
              }
              if (!mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم تحديث كلمة المرور بنجاح')),
              );
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  String _roleAr(String role) {
    switch (role) {
      case 'admin':
        return 'مدير';
      case 'technician':
        return 'فني صيانة';
      default:
        return 'كاشير / محاسب';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.settings, color: AppTheme.goldPrimary, size: 20),
            SizedBox(width: 8),
            Text('الإعدادات والمستخدمون'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.goldPrimary))
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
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
                      const Text('بيانات المتجر (تظهر في السندات والفواتير والإشعارات)',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppTheme.goldPrimary)),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _shopCtrl,
                        decoration: const InputDecoration(labelText: 'اسم المحل / المركز *'),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(labelText: 'رقم الجوال الأساسي'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _phone2Ctrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(labelText: 'رقم جوال إضافي'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _addressCtrl,
                        decoration: const InputDecoration(labelText: 'العنوان'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _currencyCtrl,
                        decoration: const InputDecoration(labelText: 'رمز العملة المعروض (مثل ر.ي أو ر.س)'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _footerCtrl,
                        decoration: const InputDecoration(labelText: 'ملاحظة أسفل السندات والإشعارات'),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('تفعيل شاشة الدخول بكلمة مرور عند فتح التطبيق', style: TextStyle(fontSize: 13.5)),
                        value: _requireLogin,
                        activeColor: AppTheme.goldPrimary,
                        onChanged: (v) => setState(() => _requireLogin = v),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.goldPrimary,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _saveSettings,
                          icon: const Icon(Icons.save),
                          label: const Text('حفظ إعدادات المتجر', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => ExportService.exportFullJsonBackup(),
                            icon: const Icon(Icons.backup),
                            label: const Text('نسخ احتياطي'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.paymentCrimson),
                            onPressed: _restore,
                            icon: const Icon(Icons.restore),
                            label: const Text('استعادة نسخة'),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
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
                          const Text('مستخدمو التطبيق وكلمات المرور',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppTheme.goldPrimary)),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.salesEmerald,
                              foregroundColor: Colors.black,
                            ),
                            onPressed: _showAddUserDialog,
                            icon: const Icon(Icons.person_add, size: 16),
                            label: const Text('إضافة مستخدم', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ..._users.map(
                        (u) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(Icons.person, color: AppTheme.goldPrimary),
                            title: Text('${u.fullName} (${u.username})', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('الصلاحية: ${_roleAr(u.role)}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.lock_reset, color: AppTheme.maintenanceAmber),
                                  tooltip: 'تغيير كلمة المرور',
                                  onPressed: () => _showChangePasswordDialog(u),
                                ),
                                if (_users.length > 1 && u.id != null)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: AppTheme.paymentCrimson),
                                    tooltip: 'حذف المستخدم',
                                    onPressed: () async {
                                      try {
                                        await DatabaseService.instance.deleteUser(u.id!);
                                      } catch (e) {
                                        if (!mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
                                        return;
                                      }
                                      await _loadAll();
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
