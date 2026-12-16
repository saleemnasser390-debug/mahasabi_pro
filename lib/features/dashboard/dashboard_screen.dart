import 'package:flutter/material.dart';
import '../../core/auth/permissions.dart';
import '../../core/database/database_service.dart';
import '../../core/models/accounting_models.dart';
import '../../core/services/export_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../accounts/accounts_screen.dart';
import '../auth/login_screen.dart';
import '../inventory/inventory_screen.dart';
import '../invoices/invoices_screen.dart';
import '../maintenance/maintenance_screen.dart';
import '../pos_sales/pos_sales_screen.dart';
import '../purchases/purchases_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic> _s = {};
  StoreSettingsModel? _settings;
  bool _loading = true;
  bool _defaultPass = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final db = DatabaseService.instance;
    final stats = await db.getDashboardStats();
    final st = await db.getStoreSettings();
    final def = Permissions.can(Perm.settings) ? await db.adminUsesDefaultPassword() : false;
    Fmt.currency = st.currency;
    if (!mounted) return;
    setState(() {
      _s = stats;
      _settings = st;
      _defaultPass = def;
      _loading = false;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _refresh();
  }

  void _logout() {
    DatabaseService.currentUser = null;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  double _d(String k) => ((_s[k] as num?) ?? 0).toDouble();

  @override
  Widget build(BuildContext context) {
    final user = DatabaseService.currentUser;
    final cards = <({Perm perm, String title, String sub, IconData icon, Color color, Widget page})>[
      (perm: Perm.pos, title: 'نقطة البيع', sub: 'فواتير بيع وطباعة', icon: Icons.point_of_sale, color: AppTheme.salesEmerald, page: const PosSalesScreen()),
      (perm: Perm.pos, title: 'سجل الفواتير', sub: 'بحث • مرتجع • طباعة', icon: Icons.receipt_long, color: AppTheme.receiptTeal, page: const InvoicesScreen()),
      (perm: Perm.purchases, title: 'المشتريات', sub: 'فواتير شراء وموردين', icon: Icons.shopping_bag, color: AppTheme.purchasesBlue, page: const PurchasesScreen()),
      (perm: Perm.inventory, title: 'المخزون والجرد', sub: 'أصناف وتسوية', icon: Icons.inventory_2, color: AppTheme.inventoryViolet, page: const InventoryScreen()),
      (perm: Perm.maintenance, title: 'الصيانة والبرمجة', sub: 'تذاكر وتسليم', icon: Icons.build_circle, color: AppTheme.maintenanceAmber, page: const MaintenanceScreen()),
      (perm: Perm.accounts, title: 'الحسابات والذمم', sub: 'صناديق • سندات', icon: Icons.account_balance, color: AppTheme.goldPrimary, page: const AccountsScreen()),
      (perm: Perm.reports, title: 'التقارير المالية', sub: 'أرباح • ميزان مراجعة', icon: Icons.insights, color: const Color(0xFFF472B6), page: const ReportsScreen()),
      (perm: Perm.settings, title: 'الإعدادات', sub: 'المحل • المستخدمون', icon: Icons.settings, color: const Color(0xFF38BDF8), page: const SettingsScreen()),
    ].where((c) => Permissions.can(c.perm)).toList();

    final showMoney = Permissions.can(Perm.reports);

    return Scaffold(
      appBar: AppBar(
        title: Text(_settings?.shopName ?? 'محاسبي برو', style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.goldPrimary)),
        actions: [
          if (user != null) IconButton(tooltip: 'خروج (${user.fullName})', icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.goldPrimary))
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(padding: const EdgeInsets.all(14), children: [
                if (_defaultPass)
                  Card(
                    color: const Color(0xFF7F1D1D),
                    child: ListTile(
                      leading: const Icon(Icons.warning_amber, color: Colors.white),
                      title: const Text('كلمة مرور المدير الافتراضية (1234) لم تتغير'),
                      subtitle: const Text('غيّرها من الإعدادات قبل تسليم النظام للمحل'),
                      onTap: () => _open(const SettingsScreen()),
                    ),
                  ),
                if (showMoney) ...[
                  Row(children: [
                    Expanded(child: _Kpi('مبيعات اليوم (${_s['salesTodayCount'] ?? 0})', Fmt.money(_d('salesTodayTotal')), AppTheme.salesEmerald)),
                    const SizedBox(width: 8),
                    Expanded(child: _Kpi('ربح اليوم', Fmt.money(_d('profitToday')), AppTheme.goldPrimary)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _Kpi('السيولة النقدية', Fmt.money(_d('cash')), AppTheme.purchasesBlue)),
                    const SizedBox(width: 8),
                    Expanded(child: _Kpi('قيمة المخزون', Fmt.money(_d('stockValue')), AppTheme.inventoryViolet)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _Kpi('ديون العملاء', Fmt.money(_d('receivables')), AppTheme.maintenanceAmber)),
                    const SizedBox(width: 8),
                    Expanded(child: _Kpi('ديون الموردين', Fmt.money(_d('payables')), AppTheme.paymentCrimson)),
                  ]),
                  const SizedBox(height: 8),
                ],
                Row(children: [
                  Expanded(child: _Kpi('أجهزة في الصيانة', '${_s['openRepairs'] ?? 0}', AppTheme.maintenanceAmber)),
                  const SizedBox(width: 8),
                  Expanded(child: _Kpi('أصناف منخفضة', '${_s['lowStock'] ?? 0}', (_s['lowStock'] ?? 0) == 0 ? AppTheme.salesEmerald : AppTheme.paymentCrimson)),
                ]),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.35,
                  children: [for (final c in cards) _Tile(c.title, c.sub, c.icon, c.color, () => _open(c.page))],
                ),
                if (Permissions.can(Perm.backup)) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ExportService.exportAccountsCsv(),
                        icon: const Icon(Icons.table_chart, size: 18),
                        label: const Text('تصدير CSV'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ExportService.exportFullJsonBackup(),
                        icon: const Icon(Icons.backup, size: 18),
                        label: const Text('نسخة احتياطية'),
                      ),
                    ),
                  ]),
                ],
              ]),
            ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Kpi(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 16))),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ]),
      );
}

class _Tile extends StatelessWidget {
  final String title, sub;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _Tile(this.title, this.sub, this.icon, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withOpacity(0.45)),
            gradient: LinearGradient(colors: [color.withOpacity(0.16), AppTheme.cardDark], begin: Alignment.topRight, end: Alignment.bottomLeft),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Icon(icon, size: 28, color: color),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              Text(sub, style: const TextStyle(color: Colors.white60, fontSize: 11)),
            ]),
          ]),
        ),
      );
}
