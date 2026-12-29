import '../theme/empty_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../data/repositories/sale_repository.dart';
import '../../domain/money.dart';

String _time(DateTime d) {
  final l = d.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// F4 with an empty cart: pick a held invoice to resume (or discard it).
/// Pops the chosen [HeldInvoice] (not yet resumed: the caller does that).
class HeldDialog extends ConsumerStatefulWidget {
  const HeldDialog({super.key, required this.shiftId});

  final String shiftId;

  @override
  ConsumerState<HeldDialog> createState() => _HeldDialogState();
}

class _HeldDialogState extends ConsumerState<HeldDialog> {
  late Future<List<HeldInvoice>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = ref.read(saleRepositoryProvider).listHeld(widget.shiftId);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('الفواتير المعلّقة'),
      content: SizedBox(
        width: 480,
        height: 340,
        child: FutureBuilder<List<HeldInvoice>>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: Text('جارٍ التحميل...'));
            }
            final list = snap.data!;
            if (list.isEmpty) {
              return const EmptyState('لا توجد فواتير معلّقة', icon: Icons.pause_circle_outline);
            }
            return ListView(
              children: [
                for (var i = 0; i < list.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            key: Key('held_row_$i'),
                            onTap: () => Navigator.of(context).pop(list[i]),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(list[i].number),
                                  Text(
                                    '${_time(list[i].heldAt)} · '
                                    '${list[i].lines.length} صنف · '
                                    '${formatAmount(list[i].estimatedTotal)}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        TextButton(
                          key: Key('held_discard_$i'),
                          onPressed: () async {
                            await ref.read(saleRepositoryProvider).discard(
                                  list[i].id,
                                  userId: ref.read(sessionProvider)?.user.id,
                                );
                            if (mounted) setState(_reload);
                          },
                          child: const Text('إلغاء'),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}
