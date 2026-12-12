import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('roles and users: uuid id, FK to role', () async {
    final role = await db
        .into(db.roles)
        .insertReturning(RolesCompanion.insert(name: 'cashier'));
    expect(role.id.length, 36); // uuid v4 string

    final user = await db.into(db.users).insertReturning(
          UsersCompanion.insert(
            username: 'ali',
            displayName: 'Ali',
            pinHash: 'h',
            pinSalt: 's',
            roleId: role.id,
          ),
        );
    expect(user.isActive, isTrue);
    expect(user.deletedAt, isNull);
  });

  test('user with unknown role is rejected (foreign keys on)', () async {
    await expectLater(
      db.into(db.users).insert(
            UsersCompanion.insert(
              username: 'x',
              displayName: 'X',
              pinHash: 'h',
              pinSalt: 's',
              roleId: 'missing-role',
            ),
          ),
      throwsA(anything),
    );
  });

  test('role permissions link', () async {
    final role = await db
        .into(db.roles)
        .insertReturning(RolesCompanion.insert(name: 'owner'));
    await db
        .into(db.permissions)
        .insert(PermissionsCompanion.insert(code: 'shift.close'));
    await db.into(db.rolePermissions).insert(
          RolePermissionsCompanion.insert(
            roleId: role.id,
            permissionCode: 'shift.close',
          ),
        );
    final rows = await db.select(db.rolePermissions).get();
    expect(rows.single.permissionCode, 'shift.close');
  });

  test('product with several barcodes and unit ladder', () async {
    final p = await db.into(db.products).insertReturning(
          ProductsCompanion.insert(
            name: 'Panadol',
            activeIngredient: const Value('paracetamol'),
          ),
        );
    await db.into(db.productBarcodes).insert(
        ProductBarcodesCompanion.insert(productId: p.id, barcode: '111'));
    await db.into(db.productBarcodes).insert(
        ProductBarcodesCompanion.insert(productId: p.id, barcode: '222'));
    await db.into(db.productUnits).insert(ProductUnitsCompanion.insert(
        productId: p.id, name: 'pill', factorToBase: 1, isBase: const Value(true)));
    await db.into(db.productUnits).insert(ProductUnitsCompanion.insert(
        productId: p.id, name: 'strip', factorToBase: 10));
    await db.into(db.productUnits).insert(ProductUnitsCompanion.insert(
        productId: p.id, name: 'box', factorToBase: 100));

    final codes = await (db.select(db.productBarcodes)
          ..where((b) => b.productId.equals(p.id)))
        .get();
    expect(codes.map((c) => c.barcode).toSet(), {'111', '222'});
    expect(p.minStock, 0);
    expect(p.requiresPrescription, isFalse);
  });

  test('barcode must be unique', () async {
    final a = await db
        .into(db.products)
        .insertReturning(ProductsCompanion.insert(name: 'A'));
    final b = await db
        .into(db.products)
        .insertReturning(ProductsCompanion.insert(name: 'B'));
    await db.into(db.productBarcodes).insert(
        ProductBarcodesCompanion.insert(productId: a.id, barcode: '999'));
    await expectLater(
      db.into(db.productBarcodes).insert(
          ProductBarcodesCompanion.insert(productId: b.id, barcode: '999')),
      throwsA(anything),
    );
  });

  test('unit factor must be positive', () async {
    final p = await db
        .into(db.products)
        .insertReturning(ProductsCompanion.insert(name: 'A'));
    await expectLater(
      db.into(db.productUnits).insert(
          ProductUnitsCompanion.insert(productId: p.id, name: 'bad', factorToBase: 0)),
      throwsA(anything),
    );
  });

  test('suppliers and customers defaults', () async {
    final s = await db
        .into(db.suppliers)
        .insertReturning(SuppliersCompanion.insert(name: 'Supplier'));
    final c = await db
        .into(db.customers)
        .insertReturning(CustomersCompanion.insert(name: 'Customer'));
    expect(s.id, isNot(c.id));
    expect(c.creditLimit, 0);
  });
}
