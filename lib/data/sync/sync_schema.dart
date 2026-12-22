// What is synchronised with Supabase (D-045) and how a local row maps to a
// cloud row. Order = foreign-key dependency order (parents first).

/// Tables that sync. `append` ones are insert-only on the server (D-004).
const syncTables = <SyncTable>[
  SyncTable('roles'),
  SyncTable('users'),
  SyncTable('suppliers'),
  SyncTable('customers'),
  SyncTable('products'),
  SyncTable('product_barcodes'),
  SyncTable('product_units'),
  SyncTable('purchases'),
  SyncTable('batches'),
  SyncTable('purchase_items'),
  SyncTable('stock_movements', append: true),
  SyncTable('stock_counts'),
  SyncTable('stock_count_items'),
  SyncTable('shifts'),
  SyncTable('invoices'),
  SyncTable('invoice_items'),
  SyncTable('payments', append: true),
  SyncTable('sales_returns', append: true),
  SyncTable('sales_return_items', append: true),
  SyncTable('expenses'),
  SyncTable('customer_ledger', append: true),
  SyncTable('supplier_ledger', append: true),
  SyncTable('supplier_returns', append: true),
  SyncTable('supplier_return_items', append: true),
  SyncTable('audit_log', append: true),
];

class SyncTable {
  const SyncTable(this.name, {this.append = false});

  final String name;
  final bool append;
}

final syncTableNames = {for (final t in syncTables) t.name};

/// Local-only secrets that must never leave the device.
const neverSyncColumns = <String, Set<String>>{
  'users': {'pin_hash', 'pin_salt'},
};

/// Local INTEGER (unix seconds) → cloud timestamptz.
const dateColumns = <String>{
  'created_at', 'updated_at', 'deleted_at', 'purchase_date', 'expiry_date',
  'approved_at', 'opened_at', 'closed_at', 'issued_at',
};

/// Local INTEGER 0/1 → cloud boolean.
const boolColumns = <String>{
  'is_system', 'is_active', 'requires_prescription', 'is_controlled', 'is_base',
};

/// Converts one raw local row (column → value) into the JSON map we upload.
Map<String, Object?> toCloudRow(String table, Map<String, Object?> local) {
  final skip = neverSyncColumns[table] ?? const <String>{};
  final out = <String, Object?>{};
  local.forEach((k, v) {
    if (skip.contains(k)) return;
    if (v == null) {
      out[k] = null;
    } else if (dateColumns.contains(k) && v is int) {
      out[k] = DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true).toIso8601String();
    } else if (boolColumns.contains(k) && v is int) {
      out[k] = v != 0;
    } else {
      out[k] = v;
    }
  });
  return out;
}

/// Reverse of [toCloudRow]: cloud JSON → local column values. Unknown columns
/// (newer server schema) are dropped by the caller using the local column list.
Map<String, Object?> fromCloudRow(Map<String, Object?> cloud) {
  final out = <String, Object?>{};
  cloud.forEach((k, v) {
    if (k == 'server_updated_at') return;
    if (v == null) {
      out[k] = null;
    } else if (dateColumns.contains(k) && v is String) {
      out[k] = DateTime.parse(v).toUtc().millisecondsSinceEpoch ~/ 1000;
    } else if (boolColumns.contains(k) && v is bool) {
      out[k] = v ? 1 : 0;
    } else {
      out[k] = v;
    }
  });
  return out;
}
