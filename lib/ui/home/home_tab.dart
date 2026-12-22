import 'package:flutter_riverpod/flutter_riverpod.dart';

enum HomeTab { pos, shift, products, purchases, returns, accounts, stockCount, expired, shortages, reports, settings }

class HomeTabNotifier extends Notifier<HomeTab> {
  @override
  HomeTab build() => HomeTab.pos;

  void select(HomeTab tab) => state = tab;
}

final homeTabProvider =
    NotifierProvider<HomeTabNotifier, HomeTab>(HomeTabNotifier.new);
