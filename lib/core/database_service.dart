import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/accounting_models.dart';

/// الطبقة المحاسبية: كل عملية مالية تُنفَّذ داخل معاملة (Transaction) واحدة،
/// فإما أن تُحفظ الفاتورة والمخزون والقيود معاً أو لا يُحفظ شيء.
class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static Database? _db;
  static AppUserModel? currentUser;
  static const int schemaVersion = 4;

  static double r2(num v) => (v * 100).roundToDouble() / 100;

  // ───────────────────────── فتح قاعدة البيانات ─────────────────────────
  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    _db = await _open(join(dbPath, 'mahsabi_pro_v2.db'));
    return _db!;
  }

  /// للاختبارات: قاعدة بيانات مستقلة (مثلاً inMemoryDatabasePath).
  Future<void> openForTest(String path) async {
    await _db?.close();
    _db = await _open(path);
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<Database> _open(String path) {
    return openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, v) async {
        await _createTables(db);
        await _seedInitialData(db);
      },
      onUpgrade: (db, oldV, newV) async {
        if (oldV < 3) await _ensureSettingsAndUsers(db);
        if (oldV < 4) await _migrateToV4(db);
      },
    );
  }

  // ───────────────────────── كلمات المرور ─────────────────────────
  static String _sha(String salt, String plain) =>
      sha256.convert(utf8.encode('$salt:${plain.trim()}')).toString();

  static String hashPassword(String plain) {
    final rnd = Random.secure();
    final salt = base64Url.encode(List<int>.generate(12, (_) => rnd.nextInt(256)));
    return 'sha256\$$salt\$${_sha(salt, plain)}';
  }

  /// تحقق من كلمة المرور بالصيغة الجديدة أو القديمة (FNV) للترحيل التلقائي.
  static bool _verify(String stored, String plain) {
    if (stored.startsWith('sha256\$')) {
      final parts = stored.split('\$');
      if (parts.length != 3) return false;
      return _sha(parts[1], plain) == parts[2];
    }
    return stored == _legacyHash(plain);
  }

  static String _legacyHash(String plain) {
    final bytes = utf8.encode(plain.trim());
    int h1 = 0x811c9dc5;
    int h2 = 0x01000193;
    for (final b in bytes) {
      h1 ^= b;
      h1 = (h1 * 0x01000193) & 0xffffffff;
      h2 = ((h2 << 5) + h2 + b) & 0xffffffff;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  // ───────────────────────── المخطط ─────────────────────────
  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        code TEXT DEFAULT '',
        type TEXT NOT NULL,
        openingBalance REAL NOT NULL DEFAULT 0,
        openingIsDebit INTEGER NOT NULL DEFAULT 1,
        currentBalance REAL NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE ledger_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        accountId INTEGER NOT NULL,
        referenceType TEXT NOT NULL,
        referenceId TEXT NOT NULL,
        description TEXT NOT NULL,
        debit REAL NOT NULL DEFAULT 0,
        credit REAL NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL,
        FOREIGN KEY (accountId) REFERENCES accounts(id)
      )''');
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sku TEXT DEFAULT '',
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'عام',
        barcode TEXT DEFAULT '',
        buyPrice REAL NOT NULL DEFAULT 0,
        wholesalePrice REAL NOT NULL DEFAULT 0,
        sellPrice REAL NOT NULL DEFAULT 0,
        stock INTEGER NOT NULL DEFAULT 0,
        minStock INTEGER NOT NULL DEFAULT 3
      )''');
    await db.execute('''
      CREATE TABLE invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoiceNumber TEXT NOT NULL,
        invoiceType TEXT NOT NULL,
        partyAccountId INTEGER,
        paymentMode TEXT NOT NULL,
        subtotal REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0,
        total REAL NOT NULL DEFAULT 0,
        paidAmount REAL NOT NULL DEFAULT 0,
        refInvoiceId INTEGER,
        createdBy TEXT DEFAULT '',
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoiceId INTEGER NOT NULL,
        productId INTEGER,
        productName TEXT NOT NULL,
        qty INTEGER NOT NULL,
        unitPrice REAL NOT NULL,
        unitCost REAL NOT NULL DEFAULT 0,
        returnedQty INTEGER NOT NULL DEFAULT 0,
        lineTotal REAL NOT NULL,
        FOREIGN KEY (invoiceId) REFERENCES invoices(id)
      )''');
    await db.execute('''
      CREATE TABLE repairs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ticketCode TEXT NOT NULL,
        serviceKind TEXT NOT NULL DEFAULT 'hardware',
        customerName TEXT NOT NULL,
        customerPhone TEXT DEFAULT '',
        deviceInfo TEXT NOT NULL,
        passcode TEXT DEFAULT '',
        issue TEXT NOT NULL,
        diagnosis TEXT DEFAULT '',
        technicianName TEXT DEFAULT '',
        partsCost REAL NOT NULL DEFAULT 0,
        laborCost REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0,
        paidDeposit REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'checking',
        createdAt TEXT NOT NULL,
        deliveredAt TEXT
      )''');
    await _ensureSettingsAndUsers(db);
    await _ensureIndexes(db);
  }

  Future<void> _ensureIndexes(Database db) async {
    await db.execute('CREATE INDEX IF NOT EXISTS idx_ledger_acc ON ledger_entries(accountId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_ledger_date ON ledger_entries(createdAt)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_inv_date ON invoices(createdAt)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_items_inv ON invoice_items(invoiceId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_prod_name ON products(name)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_prod_barcode ON products(barcode)');
  }

  Future<void> _ensureSettingsAndUsers(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS store_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        shopName TEXT NOT NULL,
        phone TEXT NOT NULL,
        phone2 TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL,
        receiptFooter TEXT NOT NULL DEFAULT '',
        sarRate REAL NOT NULL DEFAULT 1.0,
        usdRate REAL NOT NULL DEFAULT 1.0,
        requireLogin INTEGER NOT NULL DEFAULT 0,
        currency TEXT NOT NULL DEFAULT 'ر.ي'
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        fullName TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'cashier',
        passwordHash TEXT NOT NULL,
        isActive INTEGER NOT NULL DEFAULT 1
      )''');
    if ((await db.query('store_settings', where: 'id = 1')).isEmpty) {
      await db.insert('store_settings', {
        'id': 1,
        'shopName': 'محاسبي برو للجوالات والصيانة',
        'phone': '',
        'phone2': '',
        'address': '',
        'receiptFooter': 'شكراً لتعاملكم معنا • يرجى الاحتفاظ بالفاتورة للمراجعة',
        'sarRate': 1.0,
        'usdRate': 1.0,
        'requireLogin': 0,
        'currency': 'ر.ي',
      });
    }
    if ((await db.query('app_users')).isEmpty) {
      await db.insert('app_users', {
        'username': 'admin',
        'fullName': 'مدير النظام',
        'role': 'admin',
        'passwordHash': hashPassword('1234'),
        'isActive': 1,
      });
    }
  }

  Future<void> _seedInitialData(Database db) async {
    Future<void> acc(String name, String code, String type, bool debitNature) => db.insert('accounts', {
          'name': name,
          'code': code,
          'type': type,
          'openingBalance': 0,
          'openingIsDebit': debitNature ? 1 : 0,
          'currentBalance': 0,
        });
    await acc('صندوق اليومية', '101', 'daily_cash', true);
    await acc('الصندوق الرئيسي', '102', 'main_cash', true);
    await acc('المخزون', '103', 'inventory', true);
    await acc('رأس المال والأرصدة الافتتاحية', '301', 'equity', false);
    await acc('إيرادات المبيعات والصيانة', '401', 'revenue', false);
    await acc('تكلفة البضاعة المباعة', '501', 'cogs', true);
    await acc('المصروفات التشغيلية', '502', 'expense', true);
  }

  /// ترحيل القواعد القديمة: إضافة حسابات المخزون والتكلفة ورأس المال،
  /// وتسجيل قيد افتتاحي لقيمة المخزون الموجود حتى تتوازن الدفاتر.
  Future<void> _migrateToV4(Database db) async {
    await db.execute('ALTER TABLE invoices ADD COLUMN refInvoiceId INTEGER');
    await db.execute("ALTER TABLE invoices ADD COLUMN createdBy TEXT DEFAULT ''");
    await db.execute('ALTER TABLE invoice_items ADD COLUMN unitCost REAL NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE invoice_items ADD COLUMN returnedQty INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE repairs ADD COLUMN deliveredAt TEXT');
    try {
      await db.execute("ALTER TABLE store_settings ADD COLUMN currency TEXT NOT NULL DEFAULT 'ر.ي'");
    } catch (_) {}
    await _ensureIndexes(db);

    Future<int> ensure(String name, String code, String type, bool debitNature) async {
      final rows = await db.query('accounts', where: 'type = ?', whereArgs: [type], limit: 1);
      if (rows.isNotEmpty) return rows.first['id'] as int;
      return db.insert('accounts', {
        'name': name,
        'code': code,
        'type': type,
        'openingBalance': 0,
        'openingIsDebit': debitNature ? 1 : 0,
        'currentBalance': 0,
      });
    }

    final invId = await ensure('المخزون', '103', 'inventory', true);
    final eqId = await ensure('رأس المال والأرصدة الافتتاحية', '301', 'equity', false);
    await ensure('تكلفة البضاعة المباعة', '501', 'cogs', true);
    await ensure('المصروفات التشغيلية', '502', 'expense', true);

    // موازنة الأرصدة الافتتاحية القديمة التي سُجّلت بقيد من طرف واحد
    final oldOpening = await db.query('ledger_entries', where: "referenceType = 'opening'");
    final now = DateTime.now().toIso8601String();
    for (final e in oldOpening) {
      final d = (e['debit'] as num).toDouble();
      final c = (e['credit'] as num).toDouble();
      await _postTxn(db, debitId: d > 0 ? e['accountId'] as int : eqId, creditId: d > 0 ? eqId : e['accountId'] as int, amount: d > 0 ? d : c, type: 'opening_balance', ref: 'MIG-${e['id']}', desc: 'موازنة رصيد افتتاحي (ترحيل)', at: now, onlyCounterpart: eqId);
    }

    // قيمة المخزون الحالية
    final prods = await db.query('products');
    double value = 0;
    for (final p in prods) {
      value += ((p['stock'] as int?) ?? 0) * ((p['buyPrice'] as num?)?.toDouble() ?? 0);
    }
    value = r2(value);
    if (value > 0) {
      await _postTxn(db, debitId: invId, creditId: eqId, amount: value, type: 'opening_stock', ref: 'MIG-STOCK', desc: 'قيمة المخزون الافتتاحية (ترحيل)', at: now);
    }
  }

  // ───────────────────────── محرك القيد المزدوج ─────────────────────────
  Future<int?> _accIdByType(DatabaseExecutor ex, String type) async {
    final rows = await ex.query('accounts', columns: ['id'], where: 'type = ?', whereArgs: [type], orderBy: 'id ASC', limit: 1);
    return rows.isEmpty ? null : rows.first['id'] as int;
  }

  /// يسجل قيداً مزدوجاً. [onlyCounterpart] يُستعمل في الترحيل لتحديث طرف واحد فقط
  /// (الطرف الآخر مُسجَّل مسبقاً في قيد افتتاحي قديم).
  Future<void> _postTxn(
    DatabaseExecutor ex, {
    required int debitId,
    required int creditId,
    required double amount,
    required String type,
    required String ref,
    required String desc,
    required String at,
    int? onlyCounterpart,
  }) async {
    final a = r2(amount);
    if (a <= 0) return;
    if (debitId == creditId) throw Exception('لا يمكن أن يكون الطرفان نفس الحساب');
    Future<void> side(int accountId, double d, double c) async {
      await ex.insert('ledger_entries', {
        'accountId': accountId,
        'referenceType': type,
        'referenceId': ref,
        'description': desc,
        'debit': d,
        'credit': c,
        'createdAt': at,
      });
      await ex.rawUpdate('UPDATE accounts SET currentBalance = ROUND(currentBalance + ?, 2) WHERE id = ?', [d - c, accountId]);
    }

    if (onlyCounterpart == null || debitId == onlyCounterpart) await side(debitId, a, 0);
    if (onlyCounterpart == null || creditId == onlyCounterpart) await side(creditId, 0, a);
  }

  Future<void> postDoubleEntry({
    required int debitAccountId,
    required int creditAccountId,
    required double amount,
    required String referenceType,
    required String referenceId,
    required String description,
    String? customDate,
  }) async {
    if (amount <= 0) return;
    final db = await database;
    await db.transaction((txn) => _postTxn(txn,
        debitId: debitAccountId,
        creditId: creditAccountId,
        amount: amount,
        type: referenceType,
        ref: referenceId,
        desc: description,
        at: customDate ?? DateTime.now().toIso8601String()));
  }

  // ───────────────────────── الإعدادات والمستخدمون ─────────────────────────
  Future<StoreSettingsModel> getStoreSettings() async {
    final db = await database;
    final rows = await db.query('store_settings', where: 'id = 1');
    return StoreSettingsModel.fromMap(rows.first);
  }

  Future<void> saveStoreSettings({
    required String shopName,
    required String phone,
    required String phone2,
    required String address,
    required String receiptFooter,
    required double sarRate,
    required double usdRate,
    required bool requireLogin,
    String currency = 'ر.ي',
  }) async {
    final db = await database;
    await db.update(
      'store_settings',
      {
        'shopName': shopName.trim(),
        'phone': phone.trim(),
        'phone2': phone2.trim(),
        'address': address.trim(),
        'receiptFooter': receiptFooter.trim(),
        'sarRate': sarRate,
        'usdRate': usdRate,
        'requireLogin': requireLogin ? 1 : 0,
        'currency': currency.trim().isEmpty ? 'ر.ي' : currency.trim(),
      },
      where: 'id = 1',
    );
  }

  Future<List<AppUserModel>> getUsers() async {
    final db = await database;
    final rows = await db.query('app_users', orderBy: 'id ASC');
    return rows.map(AppUserModel.fromMap).toList();
  }

  Future<void> addUser({
    required String username,
    required String fullName,
    required String role,
    required String password,
  }) async {
    if (username.trim().isEmpty || password.trim().length < 4) {
      throw Exception('اسم المستخدم مطلوب وكلمة المرور 4 خانات على الأقل');
    }
    final db = await database;
    try {
      await db.insert('app_users', {
        'username': username.trim(),
        'fullName': fullName.trim(),
        'role': role,
        'passwordHash': hashPassword(password),
        'isActive': 1,
      });
    } on DatabaseException {
      throw Exception('اسم المستخدم مستخدم من قبل');
    }
  }

  Future<void> updateUserPassword(int userId, String newPassword) async {
    if (newPassword.trim().length < 4) throw Exception('كلمة المرور 4 خانات على الأقل');
    final db = await database;
    await db.update('app_users', {'passwordHash': hashPassword(newPassword)}, where: 'id = ?', whereArgs: [userId]);
  }

  Future<void> deleteUser(int userId) async {
    final db = await database;
    final all = await db.query('app_users');
    if (all.length <= 1) throw Exception('يجب الإبقاء على مستخدم واحد على الأقل في النظام');
    final target = all.where((u) => u['id'] == userId).toList();
    if (target.isNotEmpty && target.first['role'] == 'admin') {
      final admins = all.where((u) => u['role'] == 'admin').length;
      if (admins <= 1) throw Exception('لا يمكن حذف المدير الوحيد للنظام');
    }
    await db.delete('app_users', where: 'id = ?', whereArgs: [userId]);
  }

  Future<AppUserModel?> verifyLogin(String username, String password) async {
    final db = await database;
    final rows = await db.query('app_users', where: 'username = ? AND isActive = 1', whereArgs: [username.trim()]);
    if (rows.isEmpty) return null;
    final user = AppUserModel.fromMap(rows.first);
    if (!_verify(user.passwordHash, password)) return null;
    if (!user.passwordHash.startsWith('sha256\$')) {
      await db.update('app_users', {'passwordHash': hashPassword(password)}, where: 'id = ?', whereArgs: [user.id]);
    }
    currentUser = user;
    return user;
  }

  Future<bool> adminUsesDefaultPassword() async {
    final db = await database;
    final rows = await db.query('app_users', where: "username = 'admin'");
    if (rows.isEmpty) return false;
    return _verify(rows.first['passwordHash'] as String, '1234');
  }

  // ───────────────────────── الحسابات ─────────────────────────
  Future<List<AccountModel>> getAccounts({String? type}) async {
    final db = await database;
    final rows = type == null
        ? await db.query('accounts', orderBy: 'id ASC')
        : await db.query('accounts', where: 'type = ?', whereArgs: [type], orderBy: 'id ASC');
    return rows.map(AccountModel.fromMap).toList();
  }

  Future<AccountModel?> getAccountByType(String type) async {
    final list = await getAccounts(type: type);
    return list.isNotEmpty ? list.first : null;
  }

  Future<int> createAccount({
    required String name,
    required String code,
    required String type,
    double openingBalance = 0,
    bool openingIsDebit = true,
  }) async {
    final db = await database;
    final ob = r2(openingBalance.abs());
    return db.transaction((txn) async {
      final id = await txn.insert('accounts', {
        'name': name.trim(),
        'code': code,
        'type': type,
        'openingBalance': ob,
        'openingIsDebit': openingIsDebit ? 1 : 0,
        'currentBalance': 0,
      });
      if (ob > 0) {
        final eq = await _accIdByType(txn, 'equity');
        if (eq == null) throw Exception('حساب رأس المال غير موجود');
        await _postTxn(txn,
            debitId: openingIsDebit ? id : eq,
            creditId: openingIsDebit ? eq : id,
            amount: ob,
            type: 'opening',
            ref: 'OPN-$id',
            desc: 'رصيد افتتاحي (${openingIsDebit ? "مدين (لك)" : "دائن (عليك)"})',
            at: DateTime.now().toIso8601String());
      }
      return id;
    });
  }

  Future<List<LedgerEntryModel>> getAccountLedger(int accountId) async {
    final db = await database;
    final rows = await db.query('ledger_entries', where: 'accountId = ?', whereArgs: [accountId], orderBy: 'id DESC');
    return rows.map(LedgerEntryModel.fromMap).toList();
  }

  Future<double> transferDailyToMainCash() async {
    final daily = await getAccountByType('daily_cash');
    final main = await getAccountByType('main_cash');
    if (daily?.id == null || main?.id == null || daily!.currentBalance <= 0) return 0.0;
    final amount = daily.currentBalance;
    await postDoubleEntry(
      debitAccountId: main!.id!,
      creditAccountId: daily.id!,
      amount: amount,
      referenceType: 'transfer',
      referenceId: 'TRF-${DateTime.now().millisecondsSinceEpoch}',
      description: 'إغلاق وترحيل صندوق اليومية إلى الصندوق الرئيسي',
    );
    return amount;
  }

  // ───────────────────────── الأصناف والمخزون ─────────────────────────
  Future<List<ProductModel>> getProducts() async {
    final db = await database;
    final rows = await db.query('products', orderBy: 'id DESC');
    return rows.map(ProductModel.fromMap).toList();
  }

  /// إضافة/زيادة صنف مباشرة من شاشة المخزون (بضاعة أول المدة): مدين المخزون / دائن رأس المال.
  Future<void> upsertProduct({
    required String sku,
    required String name,
    required String category,
    required String barcode,
    required double buyPrice,
    required double wholesalePrice,
    required double sellPrice,
    required int stock,
    int minStock = 3,
  }) async {
    if (name.trim().isEmpty) throw Exception('اسم الصنف مطلوب');
    if (stock < 0) throw Exception('الكمية لا يمكن أن تكون سالبة');
    final db = await database;
    await db.transaction((txn) async {
      final existing = await txn.query('products', where: 'name = ?', whereArgs: [name.trim()]);
      if (existing.isNotEmpty) {
        final p = existing.first;
        final oldStock = (p['stock'] as int?) ?? 0;
        final oldCost = (p['buyPrice'] as num?)?.toDouble() ?? 0;
        final newCost = (stock > 0 && buyPrice > 0 && oldStock + stock > 0)
            ? r2((oldStock * oldCost + stock * buyPrice) / (oldStock + stock))
            : (buyPrice > 0 ? buyPrice : oldCost);
        await txn.update(
          'products',
          {
            'sku': sku.isEmpty ? (p['sku'] ?? '') : sku,
            'category': category,
            'barcode': barcode.isEmpty ? (p['barcode'] ?? '') : barcode,
            'buyPrice': newCost,
            'wholesalePrice': wholesalePrice > 0 ? wholesalePrice : (p['wholesalePrice'] ?? sellPrice),
            'sellPrice': sellPrice > 0 ? sellPrice : p['sellPrice'],
            'stock': oldStock + stock,
            'minStock': minStock,
          },
          where: 'id = ?',
          whereArgs: [p['id']],
        );
      } else {
        await txn.insert('products', {
          'sku': sku,
          'name': name.trim(),
          'category': category,
          'barcode': barcode,
          'buyPrice': buyPrice,
          'wholesalePrice': wholesalePrice > 0 ? wholesalePrice : sellPrice,
          'sellPrice': sellPrice,
          'stock': stock,
          'minStock': minStock,
        });
      }
      final value = r2(stock * buyPrice);
      if (value > 0) {
        final inv = await _accIdByType(txn, 'inventory');
        final eq = await _accIdByType(txn, 'equity');
        if (inv != null && eq != null) {
          await _postTxn(txn,
              debitId: inv,
              creditId: eq,
              amount: value,
              type: 'opening_stock',
              ref: 'STK-${DateTime.now().millisecondsSinceEpoch}',
              desc: 'إدخال بضاعة للمخزون: ${name.trim()} × $stock',
              at: DateTime.now().toIso8601String());
        }
      }
    });
  }

  Future<void> deleteProduct(int id) async {
    final db = await database;
    final rows = await db.query('products', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    if (((rows.first['stock'] as int?) ?? 0) > 0) {
      throw Exception('لا يمكن حذف صنف له رصيد في المخزون. قم بتسوية الرصيد إلى صفر أولاً');
    }
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateProductPrices({required int id, required double sellPrice, required double wholesalePrice, required int minStock}) async {
    final db = await database;
    await db.update('products', {'sellPrice': sellPrice, 'wholesalePrice': wholesalePrice, 'minStock': minStock}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> adjustProductStock({
    required int productId,
    required int newStock,
    required String reason,
  }) async {
    if (newStock < 0) throw Exception('الكمية لا يمكن أن تكون سالبة');
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
      if (rows.isEmpty) return;
      final oldStock = (rows.first['stock'] as int?) ?? 0;
      final diff = newStock - oldStock;
      if (diff == 0) return;
      final cost = (rows.first['buyPrice'] as num?)?.toDouble() ?? 0;
      await txn.update('products', {'stock': newStock}, where: 'id = ?', whereArgs: [productId]);
      final inv = await _accIdByType(txn, 'inventory');
      final exp = await _accIdByType(txn, 'expense');
      final value = r2(diff.abs() * cost);
      if (inv == null || exp == null || value <= 0) return;
      final ref = 'ADJ-${DateTime.now().millisecondsSinceEpoch}';
      final at = DateTime.now().toIso8601String();
      if (diff < 0) {
        await _postTxn(txn, debitId: exp, creditId: inv, amount: value, type: 'inventory_adj', ref: ref, desc: 'عجز/تالف مخزون ($reason) • ${rows.first['name']} × ${diff.abs()}', at: at);
      } else {
        await _postTxn(txn, debitId: inv, creditId: exp, amount: value, type: 'inventory_adj', ref: ref, desc: 'زيادة جرد ($reason) • ${rows.first['name']} × $diff', at: at);
      }
    });
  }

  // ───────────────────────── الفواتير ─────────────────────────
  Future<String> _stampNumber(DatabaseExecutor ex, int id, String prefix) async {
    final number = '$prefix-${id.toString().padLeft(6, '0')}';
    await ex.update('invoices', {'invoiceNumber': number}, where: 'id = ?', whereArgs: [id]);
    return number;
  }

  /// فاتورة بيع: مخزون ↘ + إيراد + تكلفة بضاعة، كلها في معاملة واحدة.
  Future<({int id, String number})> recordSaleInvoice({
    int? customerAccountId,
    required int cashAccountId,
    required String paymentMode, // cash | credit | partial
    required double discount,
    required double paidAmount,
    required List<Map<String, dynamic>> items, // productId, productName, qty, unitPrice
  }) async {
    if (items.isEmpty) throw Exception('الفاتورة فارغة');
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return db.transaction((txn) async {
      double subtotal = 0;
      double costTotal = 0;
      final prepared = <Map<String, dynamic>>[];
      for (final it in items) {
        final pid = it['productId'] as int?;
        final qty = it['qty'] as int;
        final price = (it['unitPrice'] as num).toDouble();
        if (qty <= 0) throw Exception('كمية غير صالحة');
        double cost = 0;
        if (pid != null) {
          final p = await txn.query('products', where: 'id = ?', whereArgs: [pid]);
          if (p.isEmpty) throw Exception('الصنف "${it['productName']}" لم يعد موجوداً');
          final stock = (p.first['stock'] as int?) ?? 0;
          if (stock < qty) throw Exception('الكمية المطلوبة من "${it['productName']}" ($qty) أكبر من المتوفر ($stock)');
          cost = (p.first['buyPrice'] as num?)?.toDouble() ?? 0;
          await txn.rawUpdate('UPDATE products SET stock = stock - ? WHERE id = ?', [qty, pid]);
        }
        subtotal += qty * price;
        costTotal += qty * cost;
        prepared.add({...it, 'cost': cost});
      }
      subtotal = r2(subtotal);
      final disc = r2(discount.clamp(0.0, subtotal));
      final total = r2(subtotal - disc);
      final paid = paymentMode == 'cash' ? total : (paymentMode == 'credit' ? 0.0 : r2(paidAmount.clamp(0.0, total)));
      final remaining = r2(total - paid);
      if (remaining > 0 && customerAccountId == null) {
        throw Exception('يرجى اختيار عميل مسجل عند البيع الآجل أو الجزئي');
      }

      final invId = await txn.insert('invoices', {
        'invoiceNumber': 'TMP',
        'invoiceType': 'sale',
        'partyAccountId': customerAccountId,
        'paymentMode': paymentMode,
        'subtotal': subtotal,
        'discount': disc,
        'total': total,
        'paidAmount': paid,
        'createdBy': currentUser?.username ?? '',
        'createdAt': now,
      });
      final number = await _stampNumber(txn, invId, 'INV');
      for (final it in prepared) {
        final qty = it['qty'] as int;
        final price = (it['unitPrice'] as num).toDouble();
        await txn.insert('invoice_items', {
          'invoiceId': invId,
          'productId': it['productId'],
          'productName': it['productName'],
          'qty': qty,
          'unitPrice': price,
          'unitCost': it['cost'],
          'lineTotal': r2(qty * price),
        });
      }

      final rev = await _accIdByType(txn, 'revenue');
      final cogs = await _accIdByType(txn, 'cogs');
      final inv = await _accIdByType(txn, 'inventory');
      if (rev == null) throw Exception('حساب الإيرادات غير موجود');
      if (paid > 0) {
        await _postTxn(txn, debitId: cashAccountId, creditId: rev, amount: paid, type: 'sale', ref: number, desc: 'فاتورة مبيعات رقم $number', at: now);
      }
      if (remaining > 0) {
        await _postTxn(txn, debitId: customerAccountId!, creditId: rev, amount: remaining, type: 'sale_credit', ref: number, desc: 'ذمم بيع آجل • فاتورة $number', at: now);
      }
      if (cogs != null && inv != null && costTotal > 0) {
        await _postTxn(txn, debitId: cogs, creditId: inv, amount: costTotal, type: 'cogs', ref: number, desc: 'تكلفة البضاعة المباعة • فاتورة $number', at: now);
      }
      return (id: invId, number: number);
    });
  }

  /// فاتورة شراء: مدين المخزون / دائن الصندوق أو المورد، مع متوسط تكلفة مرجّح.
  Future<({int id, String number})> recordPurchaseInvoice({
    int? supplierAccountId,
    required int cashAccountId,
    required String paymentMode,
    required double discount,
    required double paidAmount,
    required List<Map<String, dynamic>> items, // productName, qty, buyPrice, sellPrice, [wholesalePrice, sku, category, barcode]
  }) async {
    if (items.isEmpty) throw Exception('الفاتورة فارغة');
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return db.transaction((txn) async {
      double subtotal = 0;
      for (final it in items) {
        subtotal += (it['qty'] as int) * (it['buyPrice'] as num).toDouble();
      }
      subtotal = r2(subtotal);
      final disc = r2(discount.clamp(0.0, subtotal));
      final total = r2(subtotal - disc);
      final paid = paymentMode == 'cash' ? total : (paymentMode == 'credit' ? 0.0 : r2(paidAmount.clamp(0.0, total)));
      final remaining = r2(total - paid);
      if (remaining > 0 && supplierAccountId == null) {
        throw Exception('يرجى اختيار مورد مسجل عند الشراء الآجل أو الجزئي');
      }
      final ratio = subtotal > 0 ? total / subtotal : 1.0; // توزيع الخصم على التكلفة

      final invId = await txn.insert('invoices', {
        'invoiceNumber': 'TMP',
        'invoiceType': 'purchase',
        'partyAccountId': supplierAccountId,
        'paymentMode': paymentMode,
        'subtotal': subtotal,
        'discount': disc,
        'total': total,
        'paidAmount': paid,
        'createdBy': currentUser?.username ?? '',
        'createdAt': now,
      });
      final number = await _stampNumber(txn, invId, 'PUR');

      for (final it in items) {
        final qty = it['qty'] as int;
        final buy = (it['buyPrice'] as num).toDouble();
        final effBuy = r2(buy * ratio);
        final sell = ((it['sellPrice'] as num?) ?? 0).toDouble();
        final whole = ((it['wholesalePrice'] as num?) ?? 0).toDouble();
        final name = it['productName'] as String;
        final existing = await txn.query('products', where: 'name = ?', whereArgs: [name]);
        int pid;
        if (existing.isNotEmpty) {
          final p = existing.first;
          pid = p['id'] as int;
          final oldStock = (p['stock'] as int?) ?? 0;
          final oldCost = (p['buyPrice'] as num?)?.toDouble() ?? 0;
          final avg = r2((oldStock * oldCost + qty * effBuy) / (oldStock + qty));
          await txn.update(
            'products',
            {
              'stock': oldStock + qty,
              'buyPrice': avg,
              if (sell > 0) 'sellPrice': sell,
              if (whole > 0) 'wholesalePrice': whole,
            },
            where: 'id = ?',
            whereArgs: [pid],
          );
        } else {
          pid = await txn.insert('products', {
            'sku': it['sku'] ?? '',
            'name': name,
            'category': it['category'] ?? 'عام',
            'barcode': it['barcode'] ?? '',
            'buyPrice': effBuy,
            'wholesalePrice': whole > 0 ? whole : (sell > 0 ? sell : effBuy),
            'sellPrice': sell > 0 ? sell : effBuy,
            'stock': qty,
            'minStock': 3,
          });
        }
        await txn.insert('invoice_items', {
          'invoiceId': invId,
          'productId': pid,
          'productName': name,
          'qty': qty,
          'unitPrice': buy,
          'unitCost': effBuy,
          'lineTotal': r2(qty * buy),
        });
      }

      final inv = await _accIdByType(txn, 'inventory');
      if (inv == null) throw Exception('حساب المخزون غير موجود');
      if (paid > 0) {
        await _postTxn(txn, debitId: inv, creditId: cashAccountId, amount: paid, type: 'purchase', ref: number, desc: 'فاتورة مشتريات نقدية رقم $number', at: now);
      }
      if (remaining > 0) {
        await _postTxn(txn, debitId: inv, creditId: supplierAccountId!, amount: remaining, type: 'purchase_credit', ref: number, desc: 'ذمم شراء آجل • فاتورة $number', at: now);
      }
      return (id: invId, number: number);
    });
  }

  /// مرتجع مبيعات: يعيد البضاعة للمخزون، ويعكس الإيراد والتكلفة، ويردّ المبلغ نقداً أو يخصمه من ذمة العميل.
  Future<({int id, String number, double refund})> recordSaleReturn({
    required int invoiceId,
    required Map<int, int> qtyByItemId, // itemId -> qty
    required String refundMode, // cash | credit
    int? cashAccountId,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return db.transaction((txn) async {
      final invRows = await txn.query('invoices', where: 'id = ? AND invoiceType = ?', whereArgs: [invoiceId, 'sale']);
      if (invRows.isEmpty) throw Exception('فاتورة البيع غير موجودة');
      final inv = invRows.first;
      final party = inv['partyAccountId'] as int?;
      final subtotal = (inv['subtotal'] as num).toDouble();
      final discount = (inv['discount'] as num).toDouble();
      final k = subtotal > 0 ? (1 - discount / subtotal) : 1.0;

      double refund = 0;
      double costBack = 0;
      final lines = <Map<String, dynamic>>[];
      for (final e in qtyByItemId.entries) {
        if (e.value <= 0) continue;
        final rows = await txn.query('invoice_items', where: 'id = ? AND invoiceId = ?', whereArgs: [e.key, invoiceId]);
        if (rows.isEmpty) continue;
        final item = rows.first;
        final qty = item['qty'] as int;
        final returned = (item['returnedQty'] as int?) ?? 0;
        if (e.value > qty - returned) throw Exception('كمية المرتجع من "${item['productName']}" أكبر من المتاح للإرجاع (${qty - returned})');
        final price = (item['unitPrice'] as num).toDouble();
        final cost = (item['unitCost'] as num?)?.toDouble() ?? 0;
        refund += e.value * price * k;
        costBack += e.value * cost;
        lines.add({'item': item, 'qty': e.value});
        await txn.rawUpdate('UPDATE invoice_items SET returnedQty = returnedQty + ? WHERE id = ?', [e.value, e.key]);
        if (item['productId'] != null) {
          await txn.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [e.value, item['productId']]);
        }
      }
      if (lines.isEmpty) throw Exception('اختر كمية مرتجعة واحدة على الأقل');
      refund = r2(refund);
      costBack = r2(costBack);
      if (refundMode == 'credit' && party == null) throw Exception('الخصم من الذمة يتطلب عميلاً مسجلاً في الفاتورة');
      if (refundMode == 'cash' && cashAccountId == null) throw Exception('اختر حساب الصرف');

      final retId = await txn.insert('invoices', {
        'invoiceNumber': 'TMP',
        'invoiceType': 'sale_return',
        'partyAccountId': party,
        'paymentMode': refundMode,
        'subtotal': refund,
        'discount': 0,
        'total': refund,
        'paidAmount': refundMode == 'cash' ? refund : 0,
        'refInvoiceId': invoiceId,
        'createdBy': currentUser?.username ?? '',
        'createdAt': now,
      });
      final number = await _stampNumber(txn, retId, 'RET');
      for (final l in lines) {
        final item = l['item'] as Map<String, dynamic>;
        final q = l['qty'] as int;
        final price = (item['unitPrice'] as num).toDouble();
        await txn.insert('invoice_items', {
          'invoiceId': retId,
          'productId': item['productId'],
          'productName': item['productName'],
          'qty': q,
          'unitPrice': price,
          'unitCost': item['unitCost'],
          'lineTotal': r2(q * price),
        });
      }
      final rev = await _accIdByType(txn, 'revenue');
      final cogs = await _accIdByType(txn, 'cogs');
      final invAcc = await _accIdByType(txn, 'inventory');
      // الإيراد المردود: من حساب الإيراد إلى الصندوق/العميل
      await _postTxn(txn,
          debitId: rev!,
          creditId: refundMode == 'cash' ? cashAccountId! : party!,
          amount: refund,
          type: 'sale_return',
          ref: number,
          desc: 'مرتجع مبيعات $number على الفاتورة ${inv['invoiceNumber']}',
          at: now);
      if (cogs != null && invAcc != null && costBack > 0) {
        await _postTxn(txn, debitId: invAcc, creditId: cogs, amount: costBack, type: 'cogs_return', ref: number, desc: 'عكس تكلفة البضاعة • مرتجع $number', at: now);
      }
      return (id: retId, number: number, refund: refund);
    });
  }

  Future<List<Map<String, dynamic>>> getInvoices({String? type, int limit = 300}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT i.*, a.name AS partyName FROM invoices i
      LEFT JOIN accounts a ON a.id = i.partyAccountId
      ${type == null ? '' : 'WHERE i.invoiceType = ?'}
      ORDER BY i.id DESC LIMIT $limit''', type == null ? [] : [type]);
  }

  Future<List<Map<String, dynamic>>> getInvoiceItems(int invoiceId) async {
    final db = await database;
    return db.query('invoice_items', where: 'invoiceId = ?', whereArgs: [invoiceId], orderBy: 'id ASC');
  }

  // ───────────────────────── الصيانة ─────────────────────────
  Future<List<Map<String, dynamic>>> getRepairs() async {
    final db = await database;
    return db.query('repairs', orderBy: 'id DESC');
  }

  Future<String> createRepairTicket({
    String serviceKind = 'hardware',
    required String customerName,
    required String customerPhone,
    required String deviceInfo,
    String passcode = '',
    required String issue,
    String technicianName = '',
    required double partsCost,
    required double laborCost,
    double discount = 0,
    required double paidDeposit,
    int? depositAccountId,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return db.transaction((txn) async {
      final id = await txn.insert('repairs', {
        'ticketCode': 'TMP',
        'serviceKind': serviceKind,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'deviceInfo': deviceInfo,
        'passcode': passcode,
        'issue': issue,
        'diagnosis': '',
        'technicianName': technicianName,
        'partsCost': partsCost,
        'laborCost': laborCost,
        'discount': discount,
        'paidDeposit': paidDeposit,
        'status': 'checking',
        'createdAt': now,
      });
      final code = 'REP-${id.toString().padLeft(5, '0')}';
      await txn.update('repairs', {'ticketCode': code}, where: 'id = ?', whereArgs: [id]);
      if (paidDeposit > 0) {
        final cash = depositAccountId ?? await _accIdByType(txn, 'daily_cash');
        final rev = await _accIdByType(txn, 'revenue');
        if (cash != null && rev != null) {
          await _postTxn(txn, debitId: cash, creditId: rev, amount: paidDeposit, type: 'repair_deposit', ref: code, desc: 'عربون صيانة ($deviceInfo - $customerName) • $code', at: now);
        }
      }
      return code;
    });
  }

  Future<void> updateRepairDetails({
    required int id,
    required String status,
    required String technicianName,
    required double partsCost,
    required double laborCost,
    required double discount,
    required String diagnosis,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('repairs', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      if (rows.first['status'] == 'delivered') throw Exception('الجهاز مُسلَّم ولا يمكن تعديل تذكرته');
      if (status == 'delivered') throw Exception('استخدم زر "تسليم وتحصيل" لإغلاق التذكرة');
      await txn.update(
        'repairs',
        {'status': status, 'technicianName': technicianName, 'partsCost': partsCost, 'laborCost': laborCost, 'discount': discount, 'diagnosis': diagnosis},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> updateRepairStatus(int id, String status) async {
    if (status == 'delivered') throw Exception('استخدم زر "تسليم وتحصيل" لإغلاق التذكرة');
    final db = await database;
    await db.update('repairs', {'status': status}, where: 'id = ? AND status != ?', whereArgs: [id, 'delivered']);
  }

  /// تسليم الجهاز وتحصيل المتبقي (قيد واحد مع تغيير الحالة).
  Future<double> deliverRepair(int id, {int? cashAccountId}) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('repairs', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) throw Exception('التذكرة غير موجودة');
      final t = rows.first;
      if (t['status'] == 'delivered') throw Exception('الجهاز مُسلَّم مسبقاً');
      final net = r2(((t['partsCost'] as num).toDouble() + (t['laborCost'] as num).toDouble() - (t['discount'] as num).toDouble()).clamp(0.0, double.infinity));
      final remaining = r2((net - (t['paidDeposit'] as num).toDouble()).clamp(0.0, double.infinity));
      final now = DateTime.now().toIso8601String();
      await txn.update('repairs', {'status': 'delivered', 'deliveredAt': now}, where: 'id = ?', whereArgs: [id]);
      if (remaining > 0) {
        final cash = cashAccountId ?? await _accIdByType(txn, 'daily_cash');
        final rev = await _accIdByType(txn, 'revenue');
        if (cash == null || rev == null) throw Exception('حسابات الصندوق أو الإيراد غير موجودة');
        await _postTxn(txn, debitId: cash, creditId: rev, amount: remaining, type: 'repair_delivery', ref: t['ticketCode'] as String, desc: 'تحصيل باقي أجور صيانة (${t['deviceInfo']} - ${t['customerName']}) • ${t['ticketCode']}', at: now);
      }
      return remaining;
    });
  }

  // ───────────────────────── التقارير ─────────────────────────
  static String dayStart(DateTime d) => DateTime(d.year, d.month, d.day).toIso8601String();
  static String dayEnd(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59, 59, 999).toIso8601String();

  /// قائمة الدخل لفترة: الإيرادات − تكلفة البضاعة − المصروفات.
  Future<Map<String, double>> getProfitAndLoss(DateTime from, DateTime to) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT a.type AS type, a.name AS name,
             IFNULL(SUM(l.debit),0) AS d, IFNULL(SUM(l.credit),0) AS c
      FROM ledger_entries l JOIN accounts a ON a.id = l.accountId
      WHERE a.type IN ('revenue','cogs','expense')
        AND l.referenceType NOT IN ('opening','opening_balance','opening_stock')
        AND l.createdAt BETWEEN ? AND ?
      GROUP BY a.type''', [dayStart(from), dayEnd(to)]);
    double revenue = 0, cogs = 0, expenses = 0;
    for (final r in rows) {
      final d = (r['d'] as num).toDouble();
      final c = (r['c'] as num).toDouble();
      switch (r['type']) {
        case 'revenue':
          revenue += c - d;
          break;
        case 'cogs':
          cogs += d - c;
          break;
        case 'expense':
          expenses += d - c;
          break;
      }
    }
    return {
      'revenue': r2(revenue),
      'cogs': r2(cogs),
      'grossProfit': r2(revenue - cogs),
      'expenses': r2(expenses),
      'netProfit': r2(revenue - cogs - expenses),
    };
  }

  /// ميزان المراجعة: مجموع المدين يساوي مجموع الدائن دائماً.
  Future<({List<AccountModel> accounts, double totalDebit, double totalCredit})> getTrialBalance() async {
    final accs = await getAccounts();
    double d = 0, c = 0;
    for (final a in accs) {
      if (a.currentBalance >= 0) {
        d += a.currentBalance;
      } else {
        c += a.currentBalance.abs();
      }
    }
    return (accounts: accs, totalDebit: r2(d), totalCredit: r2(c));
  }

  Future<Map<String, dynamic>> getDashboardStats() async {
    final db = await database;
    final now = DateTime.now();
    final today = await getProfitAndLoss(now, now);
    final salesToday = await db.rawQuery(
        "SELECT COUNT(*) AS n, IFNULL(SUM(total),0) AS t FROM invoices WHERE invoiceType='sale' AND createdAt BETWEEN ? AND ?",
        [dayStart(now), dayEnd(now)]);
    final stockVal = await db.rawQuery('SELECT IFNULL(SUM(stock*buyPrice),0) AS v FROM products');
    final low = await db.rawQuery('SELECT COUNT(*) AS n FROM products WHERE stock <= minStock');
    final open = await db.rawQuery("SELECT COUNT(*) AS n FROM repairs WHERE status != 'delivered'");
    final accs = await getAccounts();
    double cash = 0, recv = 0, pay = 0;
    for (final a in accs) {
      if (a.type == 'daily_cash' || a.type == 'main_cash' || a.type == 'bank') cash += a.currentBalance;
      if (a.type == 'customer' && a.currentBalance > 0) recv += a.currentBalance;
      if (a.type == 'supplier' && a.currentBalance < 0) pay += a.currentBalance.abs();
    }
    return {
      'salesTodayCount': salesToday.first['n'],
      'salesTodayTotal': (salesToday.first['t'] as num).toDouble(),
      'profitToday': today['netProfit'],
      'stockValue': (stockVal.first['v'] as num).toDouble(),
      'lowStock': low.first['n'],
      'openRepairs': open.first['n'],
      'cash': r2(cash),
      'receivables': r2(recv),
      'payables': r2(pay),
    };
  }

  /// مبيعات آخر [days] يوماً (صافي المرتجعات) للرسم البياني.
  Future<List<({DateTime day, double total})>> getSalesByDay(int days) async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: days - 1));
    final rows = await db.rawQuery('''
      SELECT substr(createdAt,1,10) AS d,
             SUM(CASE WHEN invoiceType='sale' THEN total WHEN invoiceType='sale_return' THEN -total ELSE 0 END) AS t
      FROM invoices WHERE invoiceType IN ('sale','sale_return') AND createdAt >= ?
      GROUP BY d''', [start.toIso8601String()]);
    final map = {for (final r in rows) r['d'] as String: (r['t'] as num).toDouble()};
    return List.generate(days, (i) {
      final day = start.add(Duration(days: i));
      final key = day.toIso8601String().substring(0, 10);
      return (day: day, total: map[key] ?? 0.0);
    });
  }

  Future<List<Map<String, dynamic>>> getTopProducts(DateTime from, DateTime to, {int limit = 10}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT it.productName AS name, SUM(it.qty - it.returnedQty) AS qty,
             SUM((it.qty - it.returnedQty) * it.unitPrice) AS revenue,
             SUM((it.qty - it.returnedQty) * (it.unitPrice - it.unitCost)) AS profit
      FROM invoice_items it JOIN invoices i ON i.id = it.invoiceId
      WHERE i.invoiceType = 'sale' AND i.createdAt BETWEEN ? AND ?
      GROUP BY it.productName HAVING qty > 0
      ORDER BY profit DESC LIMIT $limit''', [dayStart(from), dayEnd(to)]);
  }

  // ───────────────────────── النسخ الاحتياطي والاستعادة ─────────────────────────
  static const backupTables = ['store_settings', 'app_users', 'accounts', 'ledger_entries', 'products', 'invoices', 'invoice_items', 'repairs'];

  Future<Map<String, dynamic>> buildBackup() async {
    final db = await database;
    final payload = <String, dynamic>{'app': 'mahsabi_pro', 'version': schemaVersion, 'exportedAt': DateTime.now().toIso8601String()};
    for (final t in backupTables) {
      payload[t] = await db.query(t);
    }
    return payload;
  }

  /// استعادة كاملة (تستبدل البيانات الحالية). النسخ ذات الإصدار الأقدم تُقبل وتُكمَّل الأعمدة الناقصة بقيم افتراضية.
  Future<void> restoreBackup(Map<String, dynamic> data) async {
    if (data['app'] != 'mahsabi_pro') throw Exception('الملف ليس نسخة احتياطية لمحاسبي برو');
    final ver = (data['version'] as num?)?.toInt() ?? 0;
    if (ver > schemaVersion) throw Exception('النسخة أحدث من إصدار التطبيق، حدّث التطبيق أولاً');
    final db = await database;
    await db.transaction((txn) async {
      await txn.execute('PRAGMA defer_foreign_keys = ON');
      for (final t in backupTables.reversed) {
        await txn.delete(t);
      }
      for (final t in backupTables) {
        final cols = (await txn.rawQuery('PRAGMA table_info($t)')).map((c) => c['name'] as String).toSet();
        final rows = (data[t] as List?) ?? const [];
        for (final r in rows) {
          final row = Map<String, dynamic>.from(r as Map)..removeWhere((k, _) => !cols.contains(k));
          await txn.insert(t, row);
        }
      }
    });
    if (ver < 4) {
      // نسخة قديمة: أعد حساب الأرصدة وأنشئ حسابات المخزون/التكلفة ورأس المال
      await _migrateRestoredLegacy();
    }
    currentUser = null;
  }

  Future<void> _migrateRestoredLegacy() async {
    final db = await database;
    await db.transaction((txn) async {
      Future<int> ensure(String name, String code, String type, bool d) async {
        final rows = await txn.query('accounts', where: 'type = ?', whereArgs: [type], limit: 1);
        if (rows.isNotEmpty) return rows.first['id'] as int;
        return txn.insert('accounts', {'name': name, 'code': code, 'type': type, 'openingBalance': 0, 'openingIsDebit': d ? 1 : 0, 'currentBalance': 0});
      }

      final inv = await ensure('المخزون', '103', 'inventory', true);
      final eq = await ensure('رأس المال والأرصدة الافتتاحية', '301', 'equity', false);
      await ensure('تكلفة البضاعة المباعة', '501', 'cogs', true);
      await ensure('المصروفات التشغيلية', '502', 'expense', true);
      final now = DateTime.now().toIso8601String();
      final old = await txn.query('ledger_entries', where: "referenceType = 'opening'");
      for (final e in old) {
        final d = (e['debit'] as num).toDouble();
        final c = (e['credit'] as num).toDouble();
        final acc = e['accountId'] as int;
        await _postTxn(txn, debitId: d > 0 ? acc : eq, creditId: d > 0 ? eq : acc, amount: d > 0 ? d : c, type: 'opening_balance', ref: 'MIG-${e['id']}', desc: 'موازنة رصيد افتتاحي (ترحيل)', at: now, onlyCounterpart: eq);
      }
      final prods = await txn.query('products');
      double value = 0;
      for (final p in prods) {
        value += ((p['stock'] as int?) ?? 0) * ((p['buyPrice'] as num?)?.toDouble() ?? 0);
      }
      if (r2(value) > 0) {
        await _postTxn(txn, debitId: inv, creditId: eq, amount: value, type: 'opening_stock', ref: 'MIG-STOCK', desc: 'قيمة المخزون الافتتاحية (ترحيل)', at: now);
      }
    });
  }
}
