import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_system/data/db/app_database.dart';

void main() {
  test('upgrading a schema-4 database adds and backfills products.search_key',
      () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      // The products table exactly as it was in schema version 4.
      raw.execute('''
CREATE TABLE products (
  id TEXT NOT NULL PRIMARY KEY,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER NULL,
  name TEXT NOT NULL,
  trade_name TEXT NULL,
  active_ingredient TEXT NULL,
  category TEXT NULL,
  dosage_form TEXT NULL,
  manufacturer TEXT NULL,
  requires_prescription INTEGER NOT NULL DEFAULT 0,
  is_controlled INTEGER NOT NULL DEFAULT 0,
  min_stock INTEGER NOT NULL DEFAULT 0,
  is_active INTEGER NOT NULL DEFAULT 1
)''');
      raw.execute('INSERT INTO products (id, created_at, updated_at, name, '
          'trade_name, active_ingredient) VALUES '
          "('p1', 0, 0, 'أموكسيسيلين', 'Amoxil', 'Amoxicillin')");
      raw.execute('PRAGMA user_version = 4');
    }));
    addTearDown(db.close);

    final rows = await db.select(db.products).get();
    expect(rows.single.name, 'أموكسيسيلين');
    expect(rows.single.searchKey, 'اموكسيسيلين amoxil amoxicillin');
    expect(db.schemaVersion, greaterThanOrEqualTo(5));
  });
}
