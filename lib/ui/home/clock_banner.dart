import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_providers.dart';
import '../../domain/clock_guard.dart';
import '../../domain/permissions.dart';

/// Red warning shown while the device clock is behind the last activity
/// (D-042). Only the owner can confirm the clock and lift the block.
class ClockBanner extends ConsumerWidget {
  const ClockBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final check = ref.watch(clockStatusProvider).asData?.value;
    if (check == null || !check.suspicious) return const SizedBox.shrink();
    final session = ref.watch(sessionProvider);
    final isOwner = session?.can(Perm.settingsManage) ?? false;
    return Material(
      color: const Color(0xFFB91C1C),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'تحذير: ساعة الجهاز متأخرة ${describeBehind(check.behind)} عن آخر نشاط مسجّل. '
                'البيع وفتح الوردية متوقفان حتى تُصحَّح الساعة'
                '${isOwner ? ' أو تؤكد أنها صحيحة.' : ' أو يؤكد المالك الوقت.'}',
                key: const Key('clock_banner_text'),
                style: const TextStyle(color: Color(0xFFFFFFFF)),
              ),
            ),
            if (isOwner)
              TextButton(
                key: const Key('clock_ack'),
                onPressed: () async {
                  await ref
                      .read(clockGuardRepositoryProvider)
                      .acknowledge(userId: session?.user.id);
                  ref.invalidate(clockStatusProvider);
                },
                child: const Text(
                  'الساعة صحيحة',
                  style: TextStyle(color: Color(0xFFFFFFFF)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
