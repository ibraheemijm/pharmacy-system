// Permission codes and default roles. Pure data, no Drift.

class PermissionDef {
  const PermissionDef(this.code, this.description);

  final String code;
  final String description;
}

abstract final class Perm {
  static const saleCreate = 'sale.create';
  static const saleDiscount = 'sale.discount';
  static const saleVoid = 'sale.void';
  static const saleReturn = 'sale.return';
  static const shiftOpen = 'shift.open';
  static const shiftClose = 'shift.close';
  static const shiftViewAll = 'shift.view_all';
  static const expenseCreate = 'expense.create';
  static const productManage = 'product.manage';
  static const stockAdjust = 'stock.adjust';
  static const stockCount = 'stock.count';
  static const purchaseManage = 'purchase.manage';
  static const supplierManage = 'supplier.manage';
  static const customerManage = 'customer.manage';
  static const reportView = 'report.view';
  static const userManage = 'user.manage';
  static const settingsManage = 'settings.manage';
}

const allPermissions = <PermissionDef>[
  PermissionDef(Perm.saleCreate, 'إنشاء فواتير بيع'),
  PermissionDef(Perm.saleDiscount, 'منح خصم'),
  PermissionDef(Perm.saleVoid, 'إلغاء فاتورة'),
  PermissionDef(Perm.saleReturn, 'مرتجعات المبيعات'),
  PermissionDef(Perm.shiftOpen, 'فتح وردية'),
  PermissionDef(Perm.shiftClose, 'إغلاق وردية'),
  PermissionDef(Perm.shiftViewAll, 'عرض كل الورديات'),
  PermissionDef(Perm.expenseCreate, 'تسجيل مصروف'),
  PermissionDef(Perm.productManage, 'إدارة الأصناف'),
  PermissionDef(Perm.stockAdjust, 'تسوية المخزون والتالف'),
  PermissionDef(Perm.stockCount, 'الجرد'),
  PermissionDef(Perm.purchaseManage, 'المشتريات'),
  PermissionDef(Perm.supplierManage, 'الموردون'),
  PermissionDef(Perm.customerManage, 'العملاء والآجل'),
  PermissionDef(Perm.reportView, 'التقارير'),
  PermissionDef(Perm.userManage, 'إدارة المستخدمين'),
  PermissionDef(Perm.settingsManage, 'الإعدادات'),
];

const roleOwner = 'owner';
const rolePharmacist = 'pharmacist';
const roleCashier = 'cashier';

/// Role name -> permission codes. Owner always gets everything.
final Map<String, List<String>> defaultRolePermissions = {
  roleOwner: [for (final p in allPermissions) p.code],
  rolePharmacist: [
    Perm.saleCreate,
    Perm.saleDiscount,
    Perm.saleReturn,
    Perm.shiftOpen,
    Perm.shiftClose,
    Perm.expenseCreate,
    Perm.productManage,
    Perm.stockAdjust,
    Perm.stockCount,
    Perm.purchaseManage,
    Perm.supplierManage,
    Perm.customerManage,
    Perm.reportView,
  ],
  roleCashier: [
    Perm.saleCreate,
    Perm.saleReturn,
    Perm.shiftOpen,
    Perm.shiftClose,
    Perm.expenseCreate,
  ],
};
