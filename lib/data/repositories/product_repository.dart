import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/money.dart';
import '../../domain/search_text.dart';
import '../../domain/units.dart';
import '../db/app_database.dart';
import 'audit.dart';

/// One level of a product's unit ladder, e.g. box=100, strip=10, pill=1.
class UnitInput {
  const UnitInput({
    required this.name,
    required this.factor,
    this.salePrice,
    this.id,
  });

  /// Existing row id when editing (null for a new unit).
  final String? id;
  final String name;

  /// How many BASE units (factor 1) this unit contains.
  final int factor;

  /// Selling price of one of this unit, whole pounds (D-021). Null = not set.
  final int? salePrice;
}

class ProductInput {
  const ProductInput({
    required this.name,
    required this.units,
    this.tradeName,
    this.activeIngredient,
    this.category,
    this.dosageForm,
    this.manufacturer,
    this.requiresPrescription = false,
    this.isControlled = false,
    this.minStock = 0,
    this.isActive = true,
    this.barcodes = const [],
  });

  final String name;
  final String? tradeName;
  final String? activeIngredient;
  final String? category;
  final String? dosageForm;
  final String? manufacturer;
  final bool requiresPrescription;
  final bool isControlled;

  /// Reorder level in base units.
  final int minStock;
  final bool isActive;
  final List<UnitInput> units;
  final List<String> barcodes;
}

class DuplicateBarcodeException implements Exception {
  const DuplicateBarcodeException(this.barcode);

  final String barcode;

  @override
  String toString() => 'DuplicateBarcodeException($barcode)';
}

/// A search result: the product plus what the cashier needs at a glance.
class ProductHit {
  const ProductHit({
    required this.product,
    required this.units,
    required this.sellableStockBase,
    required this.nearestExpiry,
    required this.exactBarcode,
  });

  final Product product;

  /// Unit ladder, biggest unit first.
  final List<ProductUnit> units;

  /// Stock in base units that can still be sold (expired batches excluded).
  final int sellableStockBase;

  /// Earliest expiry among sellable batches that still have stock (UTC).
  final DateTime? nearestExpiry;

  /// True when the query was exactly one of the product's barcodes.
  final bool exactBarcode;

  List<UnitLevel> get ladder =>
      [for (final u in units) UnitLevel(u.name, u.factorToBase)];
}

/// A product with everything the edit form needs.
class ProductDetails {
  const ProductDetails({
    required this.product,
    required this.units,
    required this.barcodes,
  });

  final Product product;

  /// Active units, biggest first.
  final List<ProductUnit> units;

  /// Active barcodes, oldest first.
  final List<String> barcodes;
}

typedef _Clean = ({
  String name,
  String? tradeName,
  String? activeIngredient,
  String? category,
  String? dosageForm,
  String? manufacturer,
  List<UnitInput> units,
  List<String> barcodes,
});

class ProductRepository {
  ProductRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  static String? _clean(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  _Clean _validate(ProductInput input) {
    final name = _clean(input.name);
    if (name == null) {
      throw ArgumentError.value(input.name, 'name', 'must not be empty');
    }
    if (input.minStock < 0) {
      throw ArgumentError.value(input.minStock, 'minStock', 'negative');
    }
    if (input.units.isEmpty) throw ArgumentError('at least one unit required');

    final names = <String>{};
    final factors = <int>{};
    final units = <UnitInput>[];
    for (final u in input.units) {
      final unitName = _clean(u.name);
      if (unitName == null) throw ArgumentError('unit name must not be empty');
      if (u.factor <= 0) {
        throw ArgumentError.value(u.factor, 'factor', 'must be > 0');
      }
      if (u.salePrice != null && u.salePrice! < 0) {
        throw ArgumentError.value(u.salePrice, 'salePrice', 'negative');
      }
      if (!names.add(unitName)) {
        throw ArgumentError('duplicate unit name: $unitName');
      }
      if (!factors.add(u.factor)) {
        throw ArgumentError('duplicate unit factor: ${u.factor}');
      }
      units.add(UnitInput(
        id: u.id,
        name: unitName,
        factor: u.factor,
        salePrice: u.salePrice,
      ));
    }
    if (!factors.contains(1)) {
      throw ArgumentError('a base unit with factor 1 is required');
    }

    final barcodes = <String>[];
    for (final raw in input.barcodes) {
      final b = normalizeDigits(raw).trim();
      if (b.isEmpty) continue;
      if (barcodes.contains(b)) throw ArgumentError('duplicate barcode: $b');
      barcodes.add(b);
    }
    return (
      name: name,
      tradeName: _clean(input.tradeName),
      activeIngredient: _clean(input.activeIngredient),
      category: _clean(input.category),
      dosageForm: _clean(input.dosageForm),
      manufacturer: _clean(input.manufacturer),
      units: units,
      barcodes: barcodes,
    );
  }

  Future<Product> create(ProductInput input, {String? userId}) {
    final v = _validate(input);
    return _db.transaction(() async {
      final now = _clock().toUtc();
      final product = await _db.into(_db.products).insertReturning(
            ProductsCompanion.insert(
              name: v.name,
              tradeName: Value(v.tradeName),
              activeIngredient: Value(v.activeIngredient),
              category: Value(v.category),
              dosageForm: Value(v.dosageForm),
              manufacturer: Value(v.manufacturer),
              requiresPrescription: Value(input.requiresPrescription),
              isControlled: Value(input.isControlled),
              minStock: Value(input.minStock),
              isActive: Value(input.isActive),
              searchKey: Value(buildSearchKey(
                name: v.name,
                tradeName: v.tradeName,
                activeIngredient: v.activeIngredient,
              )),
            ),
          );
      for (final u in v.units) {
        await _db.into(_db.productUnits).insert(
              ProductUnitsCompanion.insert(
                productId: product.id,
                name: u.name,
                factorToBase: u.factor,
                isBase: Value(u.factor == 1),
                salePrice: Value(u.salePrice),
              ),
            );
      }
      for (final b in v.barcodes) {
        await _attachBarcode(product.id, b, now);
      }
      await writeAudit(
        _db,
        action: 'product.create',
        at: now,
        userId: userId,
        entityType: 'product',
        entityId: product.id,
        detailsJson: jsonEncode({'name': v.name}),
      );
      return product;
    });
  }

  /// Barcodes are globally unique (also among soft-deleted rows), so a
  /// soft-deleted barcode is revived instead of inserted again.
  Future<void> _attachBarcode(
    String productId,
    String barcode,
    DateTime now,
  ) async {
    final existing = await (_db.select(_db.productBarcodes)
          ..where((b) => b.barcode.equals(barcode)))
        .getSingleOrNull();
    if (existing == null) {
      await _db.into(_db.productBarcodes).insert(
            ProductBarcodesCompanion.insert(
              productId: productId,
              barcode: barcode,
            ),
          );
    } else if (existing.deletedAt != null) {
      await (_db.update(_db.productBarcodes)
            ..where((b) => b.id.equals(existing.id)))
          .write(ProductBarcodesCompanion(
        productId: Value(productId),
        deletedAt: const Value<DateTime?>(null),
        updatedAt: Value(now),
      ));
    } else if (existing.productId != productId) {
      throw DuplicateBarcodeException(barcode);
    }
  }

  Future<ProductDetails?> details(String productId) async {
    final product = await (_db.select(_db.products)
          ..where((p) => p.id.equals(productId) & p.deletedAt.isNull()))
        .getSingleOrNull();
    if (product == null) return null;
    final units = await (_db.select(_db.productUnits)
          ..where((u) => u.productId.equals(productId) & u.deletedAt.isNull())
          ..orderBy([(u) => OrderingTerm.desc(u.factorToBase)]))
        .get();
    final codes = await (_db.select(_db.productBarcodes)
          ..where((b) => b.productId.equals(productId) & b.deletedAt.isNull())
          ..orderBy([(b) => OrderingTerm.asc(b.createdAt)]))
        .get();
    return ProductDetails(
      product: product,
      units: units,
      barcodes: [for (final c in codes) c.barcode],
    );
  }

  /// Replaces the product's data with [input]. Units are matched by `id`
  /// (new ones inserted, missing ones soft-deleted); barcodes are matched by
  /// value. Stock and invoices are unaffected because they use base units and
  /// frozen unit snapshots (D-004, D-016).
  Future<Product> update(
    String productId,
    ProductInput input, {
    String? userId,
  }) {
    final v = _validate(input);
    return _db.transaction(() async {
      final existing = await (_db.select(_db.products)
            ..where((p) => p.id.equals(productId) & p.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing == null) throw StateError('product not found: $productId');
      final now = _clock().toUtc();

      await (_db.update(_db.products)..where((p) => p.id.equals(productId)))
          .write(ProductsCompanion(
        name: Value(v.name),
        tradeName: Value(v.tradeName),
        activeIngredient: Value(v.activeIngredient),
        category: Value(v.category),
        dosageForm: Value(v.dosageForm),
        manufacturer: Value(v.manufacturer),
        requiresPrescription: Value(input.requiresPrescription),
        isControlled: Value(input.isControlled),
        minStock: Value(input.minStock),
        isActive: Value(input.isActive),
        searchKey: Value(buildSearchKey(
          name: v.name,
          tradeName: v.tradeName,
          activeIngredient: v.activeIngredient,
        )),
        updatedAt: Value(now),
      ));

      final currentUnits = await (_db.select(_db.productUnits)
            ..where(
                (u) => u.productId.equals(productId) & u.deletedAt.isNull()))
          .get();
      final kept = <String>{};
      for (final u in v.units) {
        ProductUnit? match;
        for (final c in currentUnits) {
          if (u.id != null && c.id == u.id) match = c;
        }
        if (match != null) {
          final unitId = match.id;
          kept.add(unitId);
          await (_db.update(_db.productUnits)
                ..where((x) => x.id.equals(unitId)))
              .write(ProductUnitsCompanion(
            name: Value(u.name),
            factorToBase: Value(u.factor),
            isBase: Value(u.factor == 1),
            salePrice: Value(u.salePrice),
            updatedAt: Value(now),
          ));
        } else {
          await _db.into(_db.productUnits).insert(
                ProductUnitsCompanion.insert(
                  productId: productId,
                  name: u.name,
                  factorToBase: u.factor,
                  isBase: Value(u.factor == 1),
                  salePrice: Value(u.salePrice),
                ),
              );
        }
      }
      for (final c in currentUnits) {
        if (kept.contains(c.id)) continue;
        await (_db.update(_db.productUnits)..where((x) => x.id.equals(c.id)))
            .write(ProductUnitsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ));
      }

      final currentCodes = await (_db.select(_db.productBarcodes)
            ..where(
                (b) => b.productId.equals(productId) & b.deletedAt.isNull()))
          .get();
      final wanted = v.barcodes.toSet();
      for (final c in currentCodes) {
        if (wanted.contains(c.barcode)) continue;
        await (_db.update(_db.productBarcodes)
              ..where((x) => x.id.equals(c.id)))
            .write(ProductBarcodesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ));
      }
      final have = currentCodes.map((c) => c.barcode).toSet();
      for (final b in v.barcodes) {
        if (!have.contains(b)) await _attachBarcode(productId, b, now);
      }

      await writeAudit(
        _db,
        action: 'product.update',
        at: now,
        userId: userId,
        entityType: 'product',
        entityId: productId,
        detailsJson: jsonEncode({'name': v.name}),
      );
      return (_db.select(_db.products)..where((p) => p.id.equals(productId)))
          .getSingle();
    });
  }

  /// Searches products for the POS and the product list.
  ///
  /// - A query equal to a barcode returns that product first.
  /// - Otherwise every word must appear (any order) in the normalized
  ///   name / trade name / active ingredient (see `buildSearchKey`).
  /// - Stock counts only batches that are not expired (through their expiry
  ///   day, the same rule as FEFO).
  Future<List<ProductHit>> search(
    String query, {
    int limit = 30,
    bool includeInactive = false,
    bool allowEmpty = false,
    DateTime? today,
  }) async {
    final raw = normalizeDigits(query).trim();
    if (raw.isEmpty && !allowEmpty) return const [];

    final tokens = normalizeSearch(query)
        .split(' ')
        .map((t) => t.replaceAll(RegExp(r'[%_\\]'), ''))
        .where((t) => t.isNotEmpty)
        .toList();

    final exactIds = <String>[];
    if (raw.isNotEmpty) {
      final rows = await (_db.select(_db.productBarcodes)
            ..where((b) => b.barcode.equals(raw) & b.deletedAt.isNull()))
          .get();
      exactIds.addAll(rows.map((b) => b.productId));
    }
    final exactSet = exactIds.toSet();

    final textIds = <String>[];
    if (tokens.isNotEmpty || raw.isEmpty) {
      final where = <String>['deleted_at IS NULL'];
      final vars = <Variable>[];
      if (!includeInactive) where.add('is_active = 1');
      for (final t in tokens) {
        where.add('search_key LIKE ?');
        vars.add(Variable.withString('%$t%'));
      }
      vars.add(Variable.withString('${tokens.join(' ')}%'));
      vars.add(Variable.withInt(limit));
      final rows = await _db.customSelect(
        'SELECT id FROM products WHERE ${where.join(' AND ')} '
        'ORDER BY (CASE WHEN search_key LIKE ? THEN 0 ELSE 1 END), name '
        'LIMIT ?',
        variables: vars,
        readsFrom: {_db.products},
      ).get();
      textIds.addAll(rows.map((r) => r.read<String>('id')));
    }

    final ids = <String>[
      ...exactSet,
      ...textIds.where((id) => !exactSet.contains(id)),
    ].take(limit).toList();
    if (ids.isEmpty) return const [];

    return _hitsForIds(ids, exactSet, includeInactive, today);
  }

  /// Fresh search hits (current stock) for known product ids; inactive and
  /// deleted products are left out. Order follows [ids].
  Future<List<ProductHit>> hitsByIds(List<String> ids, {DateTime? today}) {
    if (ids.isEmpty) return Future.value(const []);
    return _hitsForIds(ids, const {}, false, today);
  }

  Future<List<ProductHit>> _hitsForIds(
    List<String> ids,
    Set<String> exactSet,
    bool includeInactive,
    DateTime? today,
  ) async {
    final products = {
      for (final p in await (_db.select(_db.products)
                ..where((p) => p.id.isIn(ids) & p.deletedAt.isNull()))
              .get())
        p.id: p,
    };
    final unitsBy = <String, List<ProductUnit>>{};
    final unitRows = await (_db.select(_db.productUnits)
          ..where((u) => u.productId.isIn(ids) & u.deletedAt.isNull())
          ..orderBy([(u) => OrderingTerm.desc(u.factorToBase)]))
        .get();
    for (final u in unitRows) {
      (unitsBy[u.productId] ??= []).add(u);
    }

    final t = today ?? _clock();
    final cutoff = DateTime.utc(t.year, t.month, t.day);
    final placeholders = List.filled(ids.length, '?').join(',');
    final stockRows = await _db.customSelect(
      '''
SELECT s.product_id AS pid, SUM(s.qty) AS qty, MIN(b.expiry_date) AS exp
FROM v_batch_stock s JOIN batches b ON b.id = s.batch_id
WHERE s.product_id IN ($placeholders) AND s.qty > 0
  AND b.deleted_at IS NULL AND b.expiry_date >= ?
GROUP BY s.product_id
''',
      variables: [
        for (final id in ids) Variable.withString(id),
        Variable.withDateTime(cutoff),
      ],
      readsFrom: {_db.stockMovements, _db.batches},
    ).get();
    final stock = <String, ({int qty, DateTime? expiry})>{
      for (final r in stockRows)
        r.read<String>('pid'): (
          qty: r.read<int>('qty'),
          expiry: r.readNullable<DateTime>('exp')?.toUtc(),
        ),
    };

    final hits = <ProductHit>[];
    for (final id in ids) {
      final p = products[id];
      if (p == null) continue;
      if (!includeInactive && !p.isActive) continue;
      final st = stock[id];
      hits.add(ProductHit(
        product: p,
        units: unitsBy[id] ?? const [],
        sellableStockBase: st?.qty ?? 0,
        nearestExpiry: st?.expiry,
        exactBarcode: exactSet.contains(id),
      ));
    }
    return hits;
  }

  /// Other active products with the same active ingredient as [productId]
  /// (compared after Arabic/Latin normalization). In-stock ones come first,
  /// then the cheapest per base unit, then by name.
  Future<List<ProductHit>> alternatives(
    String productId, {
    DateTime? today,
    int limit = 30,
  }) async {
    final source = await (_db.select(_db.products)
          ..where((p) => p.id.equals(productId) & p.deletedAt.isNull()))
        .getSingleOrNull();
    final key = normalizeSearch(source?.activeIngredient ?? '');
    if (source == null || key.isEmpty) return const [];

    final candidates = await (_db.select(_db.products)
          ..where((p) =>
              p.deletedAt.isNull() &
              p.isActive.equals(true) &
              p.id.equals(productId).not() &
              p.activeIngredient.isNotNull()))
        .get();
    final ids = [
      for (final c in candidates)
        if (normalizeSearch(c.activeIngredient!) == key) c.id,
    ];
    if (ids.isEmpty) return const [];

    final hits = await _hitsForIds(ids, const {}, false, today);
    double price(ProductHit h) {
      var best = double.infinity;
      for (final u in h.units) {
        final sp = u.salePrice;
        if (sp == null) continue;
        final perBase = sp / u.factorToBase;
        if (perBase < best) best = perBase;
      }
      return best;
    }

    hits.sort((a, b) {
      final stockA = a.sellableStockBase > 0 ? 0 : 1;
      final stockB = b.sellableStockBase > 0 ? 0 : 1;
      if (stockA != stockB) return stockA - stockB;
      final byPrice = price(a).compareTo(price(b));
      if (byPrice != 0) return byPrice;
      return a.product.name.compareTo(b.product.name);
    });
    return hits.take(limit).toList();
  }
}
