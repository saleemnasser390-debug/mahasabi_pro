import '../database/database_service.dart';

enum Perm { pos, purchases, inventory, maintenance, accounts, reports, settings, backup }

class Permissions {
  static const _byRole = {
    'admin': Perm.values,
    'cashier': [Perm.pos, Perm.inventory, Perm.accounts, Perm.maintenance],
    'technician': [Perm.maintenance],
  };

  /// عند عدم تفعيل شاشة الدخول لا يوجد مستخدم حالي ⇒ صلاحيات كاملة.
  static bool can(Perm p) {
    final u = DatabaseService.currentUser;
    if (u == null) return true;
    return (_byRole[u.role] ?? const <Perm>[]).contains(p);
  }
}
