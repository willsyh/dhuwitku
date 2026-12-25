import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/async_utils.dart';
import '../../budgets/presentation/budget_providers.dart';
import '../../settings/presentation/settings_providers.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../domain/badges.dart';

final badgeReportProvider = Provider<AsyncValue<BadgeReport>>((ref) {
  final txs = ref.watch(transactionsProvider);
  final budgets = ref.watch(budgetsProvider);
  return combineAsync(
    [txs, budgets],
    () => BadgeReport.compute(
      transactions: txs.requireValue,
      budgets: budgets.requireValue,
      now: DateTime.now(),
    ),
  );
});

/// The tier of each badge the user has already seen on the badges page, so
/// newly reached tiers can be marked "new" until then.
class SeenBadgesNotifier extends Notifier<Map<BadgeKind, BadgeTier>> {
  static const _key = 'badges_seen';

  @override
  Map<BadgeKind, BadgeTier> build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(_key) ?? '';
    final result = <BadgeKind, BadgeTier>{};
    for (final part in raw.split(',')) {
      final kv = part.split(':');
      if (kv.length != 2) continue;
      final kind = BadgeKind.values.where((k) => k.name == kv[0]).firstOrNull;
      final tier = BadgeTier.values.where((t) => t.name == kv[1]).firstOrNull;
      if (kind != null && tier != null) result[kind] = tier;
    }
    return result;
  }

  /// Remembers the current tiers (also lower ones, e.g. after a new month).
  Future<void> markSeen(BadgeReport report) async {
    final next = {for (final b in report.badges) b.kind: b.tier};
    if (next.length == state.length && next.entries.every((e) => state[e.key] == e.value)) return;
    state = next;
    await ref
        .read(sharedPreferencesProvider)
        .setString(_key, next.entries.map((e) => '${e.key.name}:${e.value.name}').join(','));
  }
}

final seenBadgesProvider =
    NotifierProvider<SeenBadgesNotifier, Map<BadgeKind, BadgeTier>>(SeenBadgesNotifier.new);

/// Badges whose tier went up since the user last opened the badges page.
final newBadgesProvider = Provider<Set<BadgeKind>>((ref) {
  final report = ref.watch(badgeReportProvider).value;
  if (report == null) return const {};
  final seen = ref.watch(seenBadgesProvider);
  return {
    for (final b in report.badges)
      if (b.earned && b.tier.index > (seen[b.kind] ?? BadgeTier.none).index) b.kind,
  };
});
