import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mahsabi_pro/core/database/database_service.dart';

/// اختبارات سلامة المحاسبة: بعد أي عملية يجب أن يتوازن ميزان المراجعة.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = DatabaseService.instance;

  setUp(() async => db.openForTest(inMemoryDatabasePath));
  tearDown(() async => db.close());

  Future<void> expectBalanced() async {
    final tb = await db.getTrialBalance();
    expect((tb.totalDebit - tb.totalCredit).abs() < 0.01, true, reason: 'debit ${tb.totalDebit} vs credit ${tb.totalCredit}');
  }

  Future<int> cashId() async => (await db.getAccountByType('daily_cash'))!.id!;

  test('شراء ثم بيع: المخزون والتكلفة والربح صحيحة والدفاتر متوازنة', () async {
    await db.recordPurchaseInvoice(
      cashAccountId: await cashId(),
      paymentMode: 'cash',
      discount: 0,
      paidAmount: 0,
      items: [
        {'productName': 'شاشة A10', 'qty': 10, 'buyPrice': 100.0, 'sellPrice': 150.0}
      ],
    );
    await expectBalanced();
    var p = (await db.getProducts()).single;
    expect(p.stock, 10);

    final sale = await db.recordSaleInvoice(
      cashAccountId: await cashId(),
      paymentMode: 'cash',
      discount: 0,
      paidAmount: 0,
      items: [
        {'productId': p.id, 'productName': p.name, 'qty': 4, 'unitPrice': 150.0}
      ],
    );
    await expectBalanced();
    p = (await db.getProducts()).single;
    expect(p.stock, 6);
    final pl = await db.getProfitAndLoss(DateTime.now(), DateTime.now());
    expect(pl['revenue'], 600.0);
    expect(pl['cogs'], 400.0);
    expect(pl['netProfit'], 200.0);
    expect(sale.number.startsWith('INV-'), true);
  });

  test('لا يمكن بيع كمية أكبر من المخزون ولا يُحفظ شيء عند الفشل', () async {
    await db.upsertProduct(sku: '', name: 'كفر', category: 'عام', barcode: '', buyPrice: 5, wholesalePrice: 8, sellPrice: 10, stock: 2);
    final p = (await db.getProducts()).single;
    expect(
      () async => db.recordSaleInvoice(cashAccountId: await cashId(), paymentMode: 'cash', discount: 0, paidAmount: 0, items: [
        {'productId': p.id, 'productName': p.name, 'qty': 3, 'unitPrice': 10.0}
      ]),
      throwsException,
    );
    expect((await db.getInvoices(type: 'sale')).length, 0);
    expect((await db.getProducts()).single.stock, 2);
    await expectBalanced();
  });

  test('مرتجع مبيعات يعكس المخزون والإيراد والتكلفة', () async {
    await db.upsertProduct(sku: '', name: 'شاحن', category: 'عام', barcode: '', buyPrice: 20, wholesalePrice: 30, sellPrice: 40, stock: 5);
    final p = (await db.getProducts()).single;
    final sale = await db.recordSaleInvoice(cashAccountId: await cashId(), paymentMode: 'cash', discount: 0, paidAmount: 0, items: [
      {'productId': p.id, 'productName': p.name, 'qty': 2, 'unitPrice': 40.0}
    ]);
    final items = await db.getInvoiceItems(sale.id);
    final ret = await db.recordSaleReturn(invoiceId: sale.id, qtyByItemId: {items.first['id'] as int: 1}, refundMode: 'cash', cashAccountId: await cashId());
    expect(ret.refund, 40.0);
    expect((await db.getProducts()).single.stock, 4);
    final pl = await db.getProfitAndLoss(DateTime.now(), DateTime.now());
    expect(pl['revenue'], 40.0);
    expect(pl['netProfit'], 20.0);
    await expectBalanced();
  });

  test('بيع آجل يرفع ذمة العميل وسند القبض يخفضها', () async {
    final cust = await db.createAccount(name: 'أحمد', code: '1001', type: 'customer');
    await db.upsertProduct(sku: '', name: 'سماعة', category: 'عام', barcode: '', buyPrice: 10, wholesalePrice: 15, sellPrice: 20, stock: 3);
    final p = (await db.getProducts()).single;
    await db.recordSaleInvoice(customerAccountId: cust, cashAccountId: await cashId(), paymentMode: 'partial', discount: 0, paidAmount: 20, items: [
      {'productId': p.id, 'productName': p.name, 'qty': 3, 'unitPrice': 20.0}
    ]);
    var a = (await db.getAccounts(type: 'customer')).single;
    expect(a.currentBalance, 40.0);
    await db.postDoubleEntry(debitAccountId: await cashId(), creditAccountId: cust, amount: 40, referenceType: 'receipt', referenceId: 'R1', description: 'سند قبض');
    a = (await db.getAccounts(type: 'customer')).single;
    expect(a.currentBalance, 0.0);
    await expectBalanced();
  });

  test('رصيد افتتاحي لحساب يبقى الميزان متوازناً', () async {
    await db.createAccount(name: 'مورد', code: '2001', type: 'supplier', openingBalance: 500, openingIsDebit: false);
    await expectBalanced();
  });

  test('الصيانة: العربون ثم التسليم يحصّل المتبقي مرة واحدة فقط', () async {
    await db.createRepairTicket(customerName: 'سالم', customerPhone: '', deviceInfo: 'iPhone', issue: 'شاشة', partsCost: 100, laborCost: 50, paidDeposit: 50);
    final id = (await db.getRepairs()).single['id'] as int;
    expect(await db.deliverRepair(id), 100.0);
    expect(() => db.deliverRepair(id), throwsException);
    final pl = await db.getProfitAndLoss(DateTime.now(), DateTime.now());
    expect(pl['revenue'], 150.0);
    await expectBalanced();
  });

  test('كلمات المرور مملّحة والدخول يعمل', () async {
    final u = await db.verifyLogin('admin', '1234');
    expect(u, isNotNull);
    expect(await db.verifyLogin('admin', 'wrong'), isNull);
    expect(DatabaseService.hashPassword('x') == DatabaseService.hashPassword('x'), false);
  });

  test('نسخة احتياطية ثم استعادة تعيد نفس الأرصدة', () async {
    await db.upsertProduct(sku: '', name: 'صنف', category: 'عام', barcode: '', buyPrice: 10, wholesalePrice: 12, sellPrice: 15, stock: 4);
    final backup = await db.buildBackup();
    await db.adjustProductStock(productId: (await db.getProducts()).single.id!, newStock: 0, reason: 'تلف');
    await db.restoreBackup(backup);
    expect((await db.getProducts()).single.stock, 4);
    await expectBalanced();
  });
}
