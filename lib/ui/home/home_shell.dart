import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../domain/permissions.dart';
import '../accounts/accounts_screen.dart';
import '../theme/app_colors.dart';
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

    void select(HomeTab t) => ref.read(homeTabProvider.notifier).select(t);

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
                Container(
                  key: const Key('home_nav'),
                  width: 190,
                  color: AppColors.surface,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      if (canSell || canReturn) const _NavHeader('العمل اليومي'),
                      if (canSell)
                        _NavItem(
                          itemKey: 'nav_pos',
                          icon: Icons.point_of_sale,
                          label: 'البيع',
                          selected: tab == HomeTab.pos,
                          onTap: () => select(HomeTab.pos),
                        ),
                      _NavItem(
                        itemKey: 'nav_shift',
                        icon: Icons.schedule,
                        label: 'الوردية',
                        selected: tab == HomeTab.shift,
                        onTap: () => select(HomeTab.shift),
                      ),
                      if (canReturn)
                        _NavItem(
                          itemKey: 'nav_returns',
                          icon: Icons.assignment_return_outlined,
                          label: 'المرتجعات',
                          selected: tab == HomeTab.returns,
                          onTap: () => select(HomeTab.returns),
                        ),
                      if (canManage || canBuy || canCount || canExpire)
                        const _NavHeader('المخزون'),
                      if (canManage)
                        _NavItem(
                          itemKey: 'nav_products',
                          icon: Icons.medication_outlined,
                          label: 'الأصناف',
                          selected: tab == HomeTab.products,
                          onTap: () => select(HomeTab.products),
                        ),
                      if (canBuy)
                        _NavItem(
                          itemKey: 'nav_purchases',
                          icon: Icons.local_shipping_outlined,
                          label: 'المشتريات',
                          selected: tab == HomeTab.purchases,
                          onTap: () => select(HomeTab.purchases),
                        ),
                      if (canCount)
                        _NavItem(
                          itemKey: 'nav_count',
                          icon: Icons.fact_check_outlined,
                          label: 'الجرد',
                          selected: tab == HomeTab.stockCount,
                          onTap: () => select(HomeTab.stockCount),
                        ),
                      if (canExpire)
                        _NavItem(
                          itemKey: 'nav_expired',
                          icon: Icons.event_busy_outlined,
                          label: 'المنتهية',
                          selected: tab == HomeTab.expired,
                          onTap: () => select(HomeTab.expired),
                        ),
                      if (canBuy)
                        _NavItem(
                          itemKey: 'nav_shortages',
                          icon: Icons.warning_amber_rounded,
                          label: 'النواقص',
                          selected: tab == HomeTab.shortages,
                          onTap: () => select(HomeTab.shortages),
                        ),
                      if (canAccounts || canReports || canSettings)
                        const _NavHeader('الإدارة'),
                      if (canAccounts)
                        _NavItem(
                          itemKey: 'nav_accounts',
                          icon: Icons.groups_outlined,
                          label: 'الحسابات',
                          selected: tab == HomeTab.accounts,
                          onTap: () => select(HomeTab.accounts),
                        ),
                      if (canReports)
                        _NavItem(
                          itemKey: 'nav_reports',
                          icon: Icons.insights_outlined,
                          label: 'لوحة المالك',
                          selected: tab == HomeTab.reports,
                          onTap: () => select(HomeTab.reports),
                        ),
                      if (canSettings)
                        _NavItem(
                          itemKey: 'nav_settings',
                          icon: Icons.settings_outlined,
                          label: 'الإعدادات',
                          selected: tab == HomeTab.settings,
                          onTap: () => select(HomeTab.settings),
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

class _NavHeader extends StatelessWidget {
  const _NavHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

/// One side-nav entry: icon + label, with a coloured bar and light fill when
/// selected. [itemKey] keeps the old `nav_*` keys the tests rely on.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.itemKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String itemKey;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : const Color(0xFF475569);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: selected
            ? AppColors.primary.withValues(alpha: 0.10)
            : const Color(0x00000000),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key(itemKey),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 22,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : const Color(0x00000000),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                    ),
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
