import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/repositories/product_repository.dart';
import '../../domain/invoice_math.dart';

/// Outcome of trying to put something into the cart.
enum CartResult { ok, outOfStock, stockLimit }

/// One cart line: a product, the unit it is sold in and a quantity counted
/// in that unit (D-004: stock is checked in base units).
class CartLine {
  const CartLine({
    required this.hit,
    required this.unitIndex,
    required this.quantity,
  });

  final ProductHit hit;

  /// Index into `hit.units` (biggest unit first).
  final int unitIndex;
  final int quantity;

  ProductUnit get unit => hit.units[unitIndex];
  String get productId => hit.product.id;

  /// Missing price counts as 0 and is flagged so payment can refuse it.
  bool get hasPrice => unit.salePrice != null;
  int get unitPrice => unit.salePrice ?? 0;
  int get baseQty => quantity * unit.factorToBase;
  int get lineTotal => unitPrice * quantity;

  CartLine copyWith({int? unitIndex, int? quantity}) => CartLine(
        hit: hit,
        unitIndex: unitIndex ?? this.unitIndex,
        quantity: quantity ?? this.quantity,
      );
}

class CartState {
  const CartState({this.lines = const [], this.selected = -1});

  final List<CartLine> lines;

  /// The line that unit toggling (Tab/F3) acts on; -1 when empty.
  final int selected;

  bool get isEmpty => lines.isEmpty;

  int get total => lines.isEmpty
      ? 0
      : computeInvoice(
          lines: [
            for (final l in lines)
              LineInput(unitPrice: l.unitPrice, quantityUnits: l.quantity),
          ],
        ).total;

  bool get hasUnpriced => lines.any((l) => !l.hasPrice);
}

class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() => const CartState();

  /// Base units of [productId] already in the cart, ignoring line [except].
  int _usedBase(String productId, {int except = -1}) {
    var used = 0;
    for (var i = 0; i < state.lines.length; i++) {
      if (i != except && state.lines[i].productId == productId) {
        used += state.lines[i].baseQty;
      }
    }
    return used;
  }

  void _set(List<CartLine> lines, int selected) =>
      state = CartState(lines: lines, selected: lines.isEmpty ? -1 : selected);

  /// Adds one unit of [hit]. The first add uses the biggest unit; adding the
  /// same product again raises the quantity of its existing line.
  CartResult add(ProductHit hit) {
    final available = hit.sellableStockBase;
    if (available <= 0) return CartResult.outOfStock;
    final existing =
        state.lines.indexWhere((l) => l.productId == hit.product.id);
    if (existing >= 0) return increment(existing);

    // biggest unit that still fits in stock, else the smallest
    var unitIndex = hit.units.length - 1;
    for (var i = 0; i < hit.units.length; i++) {
      if (hit.units[i].factorToBase <= available) {
        unitIndex = i;
        break;
      }
    }
    if (hit.units[unitIndex].factorToBase > available) {
      return CartResult.stockLimit;
    }
    final lines = [
      ...state.lines,
      CartLine(hit: hit, unitIndex: unitIndex, quantity: 1),
    ];
    _set(lines, lines.length - 1);
    return CartResult.ok;
  }

  /// Puts a line with a given unit and quantity into the cart (used when
  /// resuming a held invoice). The quantity is reduced to the current stock;
  /// [CartResult.outOfStock] means nothing could be added.
  CartResult loadLine(ProductHit hit, int unitIndex, int quantity) {
    if (unitIndex < 0 || unitIndex >= hit.units.length || quantity <= 0) {
      return CartResult.outOfStock;
    }
    final room = hit.sellableStockBase - _usedBase(hit.product.id);
    final max = room ~/ hit.units[unitIndex].factorToBase;
    if (max <= 0) return CartResult.outOfStock;
    final q = quantity > max ? max : quantity;
    final lines = [
      ...state.lines,
      CartLine(hit: hit, unitIndex: unitIndex, quantity: q),
    ];
    _set(lines, lines.length - 1);
    return q < quantity ? CartResult.stockLimit : CartResult.ok;
  }

  CartResult setQuantity(int index, int quantity) {
    final line = state.lines[index];
    if (quantity <= 0) {
      remove(index);
      return CartResult.ok;
    }
    final room =
        line.hit.sellableStockBase - _usedBase(line.productId, except: index);
    final max = room ~/ line.unit.factorToBase;
    final result = quantity > max ? CartResult.stockLimit : CartResult.ok;
    final q = quantity > max ? max : quantity;
    if (q <= 0) return CartResult.stockLimit;
    final lines = [...state.lines]..[index] = line.copyWith(quantity: q);
    _set(lines, index);
    return result;
  }

  CartResult increment(int index) =>
      setQuantity(index, state.lines[index].quantity + 1);

  void decrement(int index) =>
      setQuantity(index, state.lines[index].quantity - 1);

  void select(int index) {
    if (index >= 0 && index < state.lines.length) {
      state = CartState(lines: state.lines, selected: index);
    }
  }

  /// Switches the line to the next unit (box -> strip -> pill -> box). The
  /// quantity shrinks to what stock allows; a unit that does not fit at all
  /// is skipped.
  CartResult cycleUnit([int? index]) {
    final i = index ?? state.selected;
    if (i < 0 || i >= state.lines.length) return CartResult.ok;
    final line = state.lines[i];
    final n = line.hit.units.length;
    if (n < 2) return CartResult.ok;
    final room =
        line.hit.sellableStockBase - _usedBase(line.productId, except: i);
    for (var step = 1; step < n; step++) {
      final u = (line.unitIndex + step) % n;
      final factor = line.hit.units[u].factorToBase;
      final max = room ~/ factor;
      if (max <= 0) continue;
      var q = line.quantity;
      var result = CartResult.ok;
      if (q > max) {
        q = max;
        result = CartResult.stockLimit;
      }
      final lines = [...state.lines]
        ..[i] = line.copyWith(unitIndex: u, quantity: q);
      _set(lines, i);
      return result;
    }
    return CartResult.stockLimit;
  }

  void remove(int index) {
    final lines = [...state.lines]..removeAt(index);
    _set(lines, state.selected >= lines.length ? lines.length - 1 : state.selected);
  }

  void clear() => state = const CartState();
}

final cartProvider =
    NotifierProvider<CartNotifier, CartState>(CartNotifier.new);
