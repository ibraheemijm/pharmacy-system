import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/settings_repository.dart';
import '../../domain/receipt.dart';
import '../../services/receipt_printer.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/sale_repository.dart';
import '../../data/repositories/shift_repository.dart';
import '../shift/shift_actions.dart' show clockOkOrWarn, showSnack;
import '../../domain/invoice_math.dart';
import '../../domain/money.dart';
import '../../domain/payment_plan.dart';
import 'alternatives_dialog.dart';
import 'cart.dart';
import 'catalog_dialog.dart';
import 'held_dialog.dart';
import 'payment_dialog.dart';
import '../products/products_providers.dart';
import 'pos_providers.dart';

/// Adds [hit] to the cart and explains refusals in Arabic.
void addHitToCart(BuildContext context, WidgetRef ref, ProductHit hit) {
  switch (ref.read(cartProvider.notifier).add(hit)) {
    case CartResult.ok:
      break;
    case CartResult.outOfStock:
      showSnack(context, '«${hit.product.name}» غير متوفر في المخزون');
    case CartResult.stockLimit:
      showSnack(context, 'لا يوجد مخزون كافٍ لـ«${hit.product.name}»');
  }
}

/// F1: open the catalog, add the chosen product, return focus to search.
Future<void> openCatalogFlow(BuildContext context, WidgetRef ref) async {
  final hit = await showDialog<ProductHit>(
    context: context,
    builder: (_) => const CatalogDialog(),
  );
  if (hit != null && context.mounted) addHitToCart(context, ref, hit);
  final node = ref.read(posSearchFocusNodeProvider);
  if (node.context != null) node.requestFocus();
}

/// F3 / Tab: next unit for the selected cart line.
void toggleSelectedUnit(BuildContext context, WidgetRef ref) {
  if (ref.read(cartProvider.notifier).cycleUnit() == CartResult.stockLimit) {
    showSnack(context, 'الكمية محدودة بالمخزون المتاح');
  }
}

/// F2: alternatives with the same active ingredient. The source is the top
/// match of what is typed in the search field, otherwise the selected cart
/// line.
Future<void> openAlternativesFlow(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(productRepositoryProvider);
  final query = ref.read(posQueryProvider).trim();
  ProductHit? source;
  if (query.isNotEmpty) {
    final found = await repo.search(query, limit: 1);
    if (found.isNotEmpty) source = found.first;
  } else {
    final cart = ref.read(cartProvider);
    if (cart.selected >= 0 && cart.selected < cart.lines.length) {
      source = cart.lines[cart.selected].hit;
    }
  }
  if (!context.mounted) return;
  if (source == null) {
    showSnack(context, 'اختر صنفاً (ابحث عنه أو حدّده في السلة) لعرض بدائله');
    return;
  }
  final alts = await repo.alternatives(source.product.id);
  if (!context.mounted) return;
  if (alts.isEmpty) {
    showSnack(context, 'لا توجد بدائل لـ«${source.product.name}»');
    return;
  }
  final hit = await showDialog<ProductHit>(
    context: context,
    builder: (_) =>
        AlternativesDialog(sourceName: source!.product.name, hits: alts),
  );
  if (hit != null && context.mounted) addHitToCart(context, ref, hit);
  final node = ref.read(posSearchFocusNodeProvider);
  if (node.context != null) node.requestFocus();
}

/// F4: a non-empty cart is parked as a held invoice; an empty cart opens the
/// list of held invoices to resume one.
Future<void> holdOrResumeFlow(BuildContext context, WidgetRef ref) async {
  final shift = await ref.read(currentShiftProvider.future);
  final session = ref.read(sessionProvider);
  if (!context.mounted) return;
  if (shift == null || session == null) {
    showSnack(context, 'افتح وردية أولاً');
    return;
  }
  final sales = ref.read(saleRepositoryProvider);
  final cart = ref.read(cartProvider);

  if (!cart.isEmpty) {
    await sales.hold(
      shiftId: shift.id,
      userId: session.user.id,
      estimatedTotal: cart.total,
      lines: [
        for (final l in cart.lines)
          HeldLine(
            productId: l.productId,
            unitId: l.unit.id,
            quantity: l.quantity,
          ),
      ],
    );
    ref.read(cartProvider.notifier).clear();
    if (context.mounted) showSnack(context, 'عُلّقت الفاتورة');
    return;
  }

  final held = await showDialog<HeldInvoice>(
    context: context,
    builder: (_) => HeldDialog(shiftId: shift.id),
  );
  if (held == null || !context.mounted) {
    final node = ref.read(posSearchFocusNodeProvider);
    if (node.context != null) node.requestFocus();
    return;
  }
  final hits = await ref
      .read(productRepositoryProvider)
      .hitsByIds(held.lines.map((l) => l.productId).toSet().toList());
  final byId = {for (final h in hits) h.product.id: h};
  var skipped = 0;
  var reduced = 0;
  final cartNotifier = ref.read(cartProvider.notifier);
  for (final l in held.lines) {
    final hit = byId[l.productId];
    if (hit == null) {
      skipped++;
      continue;
    }
    var unitIndex = hit.units.indexWhere((u) => u.id == l.unitId);
    if (unitIndex < 0) unitIndex = 0;
    switch (cartNotifier.loadLine(hit, unitIndex, l.quantity)) {
      case CartResult.ok:
        break;
      case CartResult.stockLimit:
        reduced++;
      case CartResult.outOfStock:
        skipped++;
    }
  }
  await sales.resume(held.id, userId: session.user.id);
  if (!context.mounted) return;
  if (skipped > 0 || reduced > 0) {
    showSnack(
      context,
      'استُدعيت الفاتورة: $skipped صنف تعذّر (لا مخزون) و$reduced خُفّضت كميته',
    );
  }
  final node = ref.read(posSearchFocusNodeProvider);
  if (node.context != null) node.requestFocus();
}

/// F8 (dialog) and F12 (quick cash): collects a [PaymentPlan] for the cart.
/// Saving the sale is P4-07 ([finishSale]).
Future<void> payFlow(
  BuildContext context,
  WidgetRef ref, {
  bool quick = false,
}) async {
  if (!await clockOkOrWarn(context, ref)) return;
  if (!context.mounted) return;
  final shift = await ref.read(currentShiftProvider.future);
  if (!context.mounted) return;
  if (shift == null) {
    showSnack(context, 'افتح وردية أولاً');
    return;
  }
  final cart = ref.read(cartProvider);
  if (cart.isEmpty) {
    showSnack(context, 'السلة فارغة');
    return;
  }
  if (cart.hasUnpriced) {
    showSnack(context, 'في السلة صنف بلا سعر: احذفه أو سعّره من الأصناف');
    return;
  }
  PaymentPlan? plan;
  if (quick) {
    final check = checkPayment(
      lines: [
        for (final l in cart.lines)
          LineInput(unitPrice: l.unitPrice, quantityUnits: l.quantity),
      ],
      cashTendered: cart.total,
    );
    plan = check.plan;
    if (plan == null) {
      showSnack(context, check.error ?? 'تعذّر الدفع');
      return;
    }
  } else {
    plan = await showDialog<PaymentPlan>(
      context: context,
      builder: (_) => PaymentDialog(cart: cart),
    );
  }
  if (plan != null && context.mounted) await finishSale(context, ref, plan);
  final node = ref.read(posSearchFocusNodeProvider);
  if (node.context != null) node.requestFocus();
}

/// Saves the sale (one transaction), clears the cart and reports the result.
Future<void> finishSale(
  BuildContext context,
  WidgetRef ref,
  PaymentPlan plan,
) async {
  final shift = await ref.read(currentShiftProvider.future);
  final session = ref.read(sessionProvider);
  if (shift == null || session == null) return;
  final cart = ref.read(cartProvider);
  try {
    final invoice = await ref.read(saleRepositoryProvider).complete(
          shiftId: shift.id,
          userId: session.user.id,
          plan: plan,
          lines: [
            for (final l in cart.lines)
              HeldLine(
                productId: l.productId,
                unitId: l.unit.id,
                quantity: l.quantity,
              ),
          ],
        );
    ref.read(cartProvider.notifier).clear();
    ref.invalidate(posSearchProvider);
    ref.invalidate(productsListProvider);
    ref.invalidate(shiftFiguresProvider);
    if (!context.mounted) return;
    final change = plan.change > 0 ? ' — الباقي للزبون ${formatAmount(plan.change)}' : '';
    final settings = ref.read(settingsRepositoryProvider);
    final auto = await settings.get(SettingKeys.autoPrint) == '1';
    if (!context.mounted) return;
    if (auto) {
      showSnack(context, 'تم البيع ${invoice.invoiceNumber}$change');
      await printInvoice(context, ref, invoice.id, change: plan.change);
    } else {
      showSnack(
        context,
        'تم البيع ${invoice.invoiceNumber}$change',
        actionLabel: 'طباعة',
        onAction: () => printInvoice(context, ref, invoice.id, change: plan.change),
      );
    }
  } on InsufficientStockException {
    ref.invalidate(posSearchProvider);
    if (context.mounted) {
      showSnack(context, 'المخزون تغيّر ولا يكفي أحد الأصناف: راجع السلة');
    }
  } on PriceChangedException {
    if (context.mounted) {
      showSnack(context, 'تغيّر سعر أحد الأصناف: أعد بناء السلة');
    }
  } on ShiftNotOpenException {
    ref.invalidate(currentShiftProvider);
    if (context.mounted) showSnack(context, 'الوردية مغلقة');
  }
}

/// Prints the receipt of [invoiceId] with the configured paper width.
Future<void> printInvoice(
  BuildContext context,
  WidgetRef ref,
  String invoiceId, {
  int? change,
}) async {
  final data =
      await ref.read(saleRepositoryProvider).receiptFor(invoiceId, change: change);
  final paper = ReceiptPaper.fromSetting(
      await ref.read(settingsRepositoryProvider).get(SettingKeys.receiptPaper));
  if (data == null) return;
  final ok = await printReceipt(data, paper);
  if (!ok && context.mounted) {
    showSnack(context, 'لم تتم الطباعة (تحقق من الطابعة)');
  }
}
