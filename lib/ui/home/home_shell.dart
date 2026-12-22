import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../domain/permissions.dart';
import '../accounts/accounts_screen.dart';
import '../pos/cart.dart';
import '../pos/pos_actions.dart';
import '../pos/pos_providers.dart';
import '../pos/pos_screen.dart';
import '../products/products_screen.dart';
import '../purchases/purchase_screen.dart';
import '../returns/returns_screen.dart';
import '../settings/settings_screen.dart';
import '../shift/shift_actions.dart';
import '../shift/shift_panel.dart';
import '../shortcuts/app_shortcuts.dart';
import 'clock_banner.dart';
import '../stock/expired_screen.dart';
import '../reports/reports_screen.dart';
import '../stock/shortages_screen.dart';
import '../stock/stock_count_screen.dart';
import 'home_tab.dart';

/// Signed-in shell: side navigation, the active tab, and the global keyboard
/// layer (D-022).
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final canSell = session?.can(Perm.saleCreate) ?? false;
    final selected = ref.watch(homeTabProvider);
    // Users who cannot sell never land on the POS tab.
    final canManage = session?.can(Perm.productManage) ?? false;
    // Users never land on a tab they are not allowed to use.
    var tab = selected;
    if (tab == HomeTab.pos && !canSell) tab = HomeTab.shift;
    if (tab == HomeTab.products && !canManage) tab = HomeTab.shift;
    final canBuy = session?.can(Perm.purchaseManage) ?? false;
    if (tab == HomeTab.purchases && !canBuy) tab = HomeTab.shift;
    if (tab == HomeTab.shortages && !canBuy) tab = HomeTab.shift;
    final canReturn = session?.can(Perm.saleReturn) ?? false;
    if (tab == HomeTab.returns && !canReturn) tab = HomeTab.shift;
    final canAccounts = (session?.can(Perm.customerManage) ?? false) ||
        (session?.can(Perm.supplierManage) ?? false);
    if (tab == HomeTab.accounts && !canAccounts) tab = HomeTab.shift;
    final canCount = session?.can(Perm.stockCount) ?? false;
    if (tab == HomeTab.stockCount && !canCount) tab = HomeTab.shift;
    final canExpire = session?.can(Perm.stockAdjust) ?? false;
    if (tab == HomeTab.expired && !canExpire) tab = HomeTab.shift;
    final canReports = session?.can(Perm.reportView) ?? false;
    if (tab == HomeTab.reports && !canReports) tab = HomeTab.shift;
    final canSettings = session?.can(Perm.settingsManage) ?? false;
    if (tab == HomeTab.settings && !canSettings) tab = HomeTab.shift;

    return Shortcuts(
      shortcuts: appShortcutMap,
      child: Actions(
        actions: <Type, Action<Intent>>{
          CloseShiftIntent: CallbackAction<CloseShiftIntent>(
            onInvoke: (_) {
              closeCurrentShiftFlow(context, ref);
              return null;
            },
          ),
          // F1 / F3 only act while the POS search field is on screen.
          CatalogIntent: CallbackAction<CatalogIntent>(
            onInvoke: (_) {
              if (ref.read(posSearchFocusNodeProvider).context != null) {
                openCatalogFlow(context, ref);
              }
              return null;
            },
          ),
          AlternativesIntent: CallbackAction<AlternativesIntent>(
            onInvoke: (_) {
              if (ref.read(posSearchFocusNodeProvider).context != null) {
                openAlternativesFlow(context, ref);
              }
              return null;
            },
          ),
          HoldInvoiceIntent: CallbackAction<HoldInvoiceIntent>(
            onInvoke: (_) {
              if (ref.read(posSearchFocusNodeProvider).context != null) {
                holdOrResumeFlow(context, ref);
              }
              return null;
            },
          ),
          PayIntent: CallbackAction<PayIntent>(
            onInvoke: (_) {
              if (ref.read(posSearchFocusNodeProvider).context != null) {
                payFlow(context, ref);
              }
              return null;
            },
          ),
          QuickCashIntent: CallbackAction<QuickCashIntent>(
            onInvoke: (_) {
              if (ref.read(posSearchFocusNodeProvider).context != null) {
                payFlow(context, ref, quick: true);
              }
              return null;
            },
          ),
          ToggleUnitIntent: CallbackAction<ToggleUnitIntent>(
            onInvoke: (_) {
              if (ref.read(posSearchFocusNodeProvider).context != null) {
                toggleSelectedUnit(context, ref);
              }
              return null;
            },
          ),
          FocusSearchIntent: CallbackAction<FocusSearchIntent>(
            onInvoke: (_) {
              final node = ref.read(posSearchFocusNodeProvider);
              if (node.context != null) node.requestFocus();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: AppBar(
              title: Text('مرحباً، ${session?.user.displayName ?? ''}'),
              actions: [
                TextButton(
                  onPressed: () {
                    // the next user must not inherit this cart
                    ref.read(cartProvider.notifier).clear();
                    ref.read(sessionProvider.notifier).signOut();
                  },
                  child: const Text(
                    'تسجيل الخروج',
                    style: TextStyle(color: Color(0xFFFFFFFF)),
                  ),
                ),
              ],
            ),
            body: Column(
              children: [
                const ClockBanner(),
                Expanded(
                  child: Row(
              children: [
                SizedBox(
                  key: const Key('home_nav'),
                  width: 170,
                  child: ListView(
                    children: [
                      if (canSell)
                        ListTile(
                          key: const Key('nav_pos'),
                          selected: tab == HomeTab.pos,
                          title: const Text('البيع'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.pos),
                        ),
                      ListTile(
                        key: const Key('nav_shift'),
                        selected: tab == HomeTab.shift,
                        title: const Text('الوردية'),
                        onTap: () => ref
                            .read(homeTabProvider.notifier)
                            .select(HomeTab.shift),
                      ),
                      if (canManage)
                        ListTile(
                          key: const Key('nav_products'),
                          selected: tab == HomeTab.products,
                          title: const Text('الأصناف'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.products),
                        ),
                      if (canAccounts)
                        ListTile(
                          key: const Key('nav_accounts'),
                          selected: tab == HomeTab.accounts,
                          title: const Text('الحسابات'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.accounts),
                        ),
                      if (canReports)
                        ListTile(
                          key: const Key('nav_reports'),
                          selected: tab == HomeTab.reports,
                          title: const Text('لوحة المالك'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.reports),
                        ),
                      if (canSettings)
                        ListTile(
                          key: const Key('nav_settings'),
                          selected: tab == HomeTab.settings,
                          title: const Text('الإعدادات'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.settings),
                        ),
                      if (canReturn)
                        ListTile(
                          key: const Key('nav_returns'),
                          selected: tab == HomeTab.returns,
                          title: const Text('المرتجعات'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.returns),
                        ),
                      if (canBuy)
                        ListTile(
                          key: const Key('nav_purchases'),
                          selected: tab == HomeTab.purchases,
                          title: const Text('المشتريات'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.purchases),
                        ),
                      if (canCount)
                        ListTile(
                          key: const Key('nav_count'),
                          selected: tab == HomeTab.stockCount,
                          title: const Text('الجرد'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.stockCount),
                        ),
                      if (canExpire)
                        ListTile(
                          key: const Key('nav_expired'),
                          selected: tab == HomeTab.expired,
                          title: const Text('المنتهية'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.expired),
                        ),
                      if (canBuy)
                        ListTile(
                          key: const Key('nav_shortages'),
                          selected: tab == HomeTab.shortages,
                          title: const Text('النواقص'),
                          onTap: () => ref
                              .read(homeTabProvider.notifier)
                              .select(HomeTab.shortages),
                        ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: switch (tab) {
                    HomeTab.pos => const PosScreen(),
                    HomeTab.shift => const ShiftPanel(),
                    HomeTab.products => const ProductsScreen(),
                    HomeTab.purchases => const PurchaseScreen(),
                    HomeTab.returns => const ReturnsScreen(),
                    HomeTab.accounts => const AccountsScreen(),
                    HomeTab.stockCount => const StockCountScreen(),
                    HomeTab.expired => const ExpiredScreen(),
                    HomeTab.shortages => const ShortagesScreen(),
                    HomeTab.reports => const ReportsScreen(),
                    HomeTab.settings => const SettingsScreen(),
                  },
                ),
              ],
            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
