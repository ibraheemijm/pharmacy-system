import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/product_repository.dart';

/// Product list for the management tab (includes inactive products).
final productsListProvider =
    FutureProvider.autoDispose.family<List<ProductHit>, String>(
  (ref, query) => ref.watch(productRepositoryProvider).search(
        query,
        allowEmpty: true,
        includeInactive: true,
        limit: 200,
      ),
);
