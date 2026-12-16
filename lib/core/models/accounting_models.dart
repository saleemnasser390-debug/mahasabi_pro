class AccountModel {
  final int? id;
  final String name;
  final String code;
  final String type;
  final double openingBalance;
  final bool openingIsDebit;
  final double currentBalance;

  AccountModel({
    this.id,
    required this.name,
    required this.code,
    required this.type,
    this.openingBalance = 0,
    this.openingIsDebit = true,
    this.currentBalance = 0,
  });

  bool get isDebit => currentBalance >= 0;
  String get balanceDirectionLabel => currentBalance >= 0 ? 'مدين (لك)' : 'دائن (عليك)';

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'code': code,
        'type': type,
        'openingBalance': openingBalance,
        'openingIsDebit': openingIsDebit ? 1 : 0,
        'currentBalance': currentBalance,
      };

  factory AccountModel.fromMap(Map<String, dynamic> m) => AccountModel(
        id: m['id'] as int?,
        name: m['name'] as String,
        code: m['code'] as String? ?? '',
        type: m['type'] as String,
        openingBalance: (m['openingBalance'] as num?)?.toDouble() ?? 0.0,
        openingIsDebit: ((m['openingIsDebit'] as int?) ?? 1) == 1,
        currentBalance: (m['currentBalance'] as num?)?.toDouble() ?? 0.0,
      );
}

class LedgerEntryModel {
  final int? id;
  final int accountId;
  final String referenceType;
  final String referenceId;
  final String description;
  final double debit;
  final double credit;
  final String createdAt;

  LedgerEntryModel({
    this.id,
    required this.accountId,
    required this.referenceType,
    required this.referenceId,
    required this.description,
    this.debit = 0,
    this.credit = 0,
    required this.createdAt,
  });

  factory LedgerEntryModel.fromMap(Map<String, dynamic> m) => LedgerEntryModel(
        id: m['id'] as int?,
        accountId: m['accountId'] as int,
        referenceType: m['referenceType'] as String,
        referenceId: m['referenceId'] as String,
        description: m['description'] as String,
        debit: (m['debit'] as num?)?.toDouble() ?? 0.0,
        credit: (m['credit'] as num?)?.toDouble() ?? 0.0,
        createdAt: m['createdAt'] as String,
      );
}

class ProductModel {
  final int? id;
  final String sku;
  final String name;
  final String category;
  final String barcode;
  final double buyPrice;
  final double wholesalePrice;
  final double sellPrice;
  final int stock;
  final int minStock;

  ProductModel({
    this.id,
    required this.sku,
    required this.name,
    required this.category,
    this.barcode = '',
    required this.buyPrice,
    double? wholesalePrice,
    required this.sellPrice,
    required this.stock,
    this.minStock = 3,
  }) : wholesalePrice = wholesalePrice ?? sellPrice;

  Map<String, dynamic> toMap() => {
        'id': id,
        'sku': sku,
        'name': name,
        'category': category,
        'barcode': barcode,
        'buyPrice': buyPrice,
        'wholesalePrice': wholesalePrice,
        'sellPrice': sellPrice,
        'stock': stock,
        'minStock': minStock,
      };

  factory ProductModel.fromMap(Map<String, dynamic> m) => ProductModel(
        id: m['id'] as int?,
        sku: m['sku'] as String? ?? '',
        name: m['name'] as String,
        category: m['category'] as String? ?? 'عام',
        barcode: m['barcode'] as String? ?? '',
        buyPrice: (m['buyPrice'] as num?)?.toDouble() ?? 0.0,
        wholesalePrice: (m['wholesalePrice'] as num?)?.toDouble() ?? ((m['sellPrice'] as num?)?.toDouble() ?? 0.0),
        sellPrice: (m['sellPrice'] as num?)?.toDouble() ?? 0.0,
        stock: (m['stock'] as int?) ?? 0,
        minStock: (m['minStock'] as int?) ?? 3,
      );
}

class StoreSettingsModel {
  final String shopName;
  final String phone;
  final String phone2;
  final String address;
  final String receiptFooter;
  final double sarRate;
  final double usdRate;
  final bool requireLogin;
  final String currency;

  const StoreSettingsModel({
    required this.shopName,
    required this.phone,
    required this.phone2,
    required this.address,
    required this.receiptFooter,
    required this.sarRate,
    required this.usdRate,
    required this.requireLogin,
    this.currency = 'ر.ي',
  });

  factory StoreSettingsModel.fromMap(Map<String, dynamic> m) => StoreSettingsModel(
        shopName: m['shopName'] as String? ?? 'محاسبي برو للجوالات والصيانة',
        phone: m['phone'] as String? ?? '',
        phone2: m['phone2'] as String? ?? '',
        address: m['address'] as String? ?? '',
        receiptFooter: m['receiptFooter'] as String? ?? 'شكراً لتعاملكم معنا • يرجى الاحتفاظ بالسند للمراجعة',
        sarRate: (m['sarRate'] as num?)?.toDouble() ?? 1.0,
        usdRate: (m['usdRate'] as num?)?.toDouble() ?? 1.0,
        requireLogin: ((m['requireLogin'] as int?) ?? 0) == 1,
        currency: m['currency'] as String? ?? 'ر.ي',
      );
}

class AppUserModel {
  final int? id;
  final String username;
  final String fullName;
  final String role;
  final String passwordHash;
  final bool isActive;

  AppUserModel({
    this.id,
    required this.username,
    required this.fullName,
    required this.role,
    required this.passwordHash,
    this.isActive = true,
  });

  factory AppUserModel.fromMap(Map<String, dynamic> m) => AppUserModel(
        id: m['id'] as int?,
        username: m['username'] as String,
        fullName: m['fullName'] as String,
        role: m['role'] as String? ?? 'cashier',
        passwordHash: m['passwordHash'] as String,
        isActive: ((m['isActive'] as int?) ?? 1) == 1,
      );
}
