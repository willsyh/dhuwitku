import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../l10n/l10n.dart';
import '../../settings/presentation/settings_providers.dart';
import '../domain/badges.dart';
import 'badge_providers.dart';
import 'badge_widgets.dart';

/// This month's spending level and every habit badge with its progress.
class BadgesScreen extends ConsumerStatefulWidget {
  const BadgesScreen({super.key});

  @override
  ConsumerState<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends ConsumerState<BadgesScreen> {
  /// Badges that were new when the page opened keep their "new" mark here.
  Set<BadgeKind>? _newOnOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(badgeReportProvider);
    final money = ref.watch(moneyFormatterProvider).format;

    if (async.value case final report? when _newOnOpen == null) {
      _newOnOpen = ref.read(newBadgesProvider);
      // Seen now: the dashboard drops its "new" count.
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => ref.read(seenBadgesProvider.notifier).markSeen(report));
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.badgesTitle)),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (report) {
          final earned = report.badges.where((b) => b.earned).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _LevelCard(info: report.level, money: money),
              const SizedBox(height: 20),
              SectionHeader(title: l.habitBadges),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(
                  l.badgesEarnedCount(earned, report.badges.length),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              for (final b in report.badges)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _BadgeCard(
                    badge: b,
                    isNew: _newOnOpen?.contains(b.kind) ?? false,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.info, required this.money});
  final SpendingLevelInfo? info;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final info = this.info;

    if (info == null) {
      return AppCard(
        child: Column(
          children: [
            const Medallion(icon: Icons.flag_rounded, color: Colors.grey, size: 72, faded: true),
            const SizedBox(height: 12),
            Text(l.levelThisMonth, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(l.levelNoBaseline, textAlign: TextAlign.center, style: muted),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.budgets),
              child: Text(l.setMonthlyBudget),
            ),
          ],
        ),
      );
    }

    final level = info.level;
    final until = info.untilNext;
    return AppCard(
      child: Column(
        children: [
          Medallion(icon: level.icon, color: level.color, size: 80),
          const SizedBox(height: 12),
          Text(l.levelThisMonth, style: muted),
          Text(
            level.label(l),
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800, color: level.color),
          ),
          const SizedBox(height: 4),
          Text(level.description(l), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          LevelMeter(info: info, height: 10),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final lv in SpendingLevel.values)
                Expanded(
                  child: Text(
                    lv.label(l),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: lv == level ? FontWeight.w800 : FontWeight.w500,
                      color: lv == level ? lv.color : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            info.baselineKind == BaselineKind.budget
                ? l.levelVsBudget(info.percent, money(info.baseline))
                : l.levelVsAverage(info.percent, money(info.baseline)),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            until == null ? l.levelTop : l.levelUntilNext(money(until), level.next!.label(l)),
            textAlign: TextAlign.center,
            style: muted,
          ),
          const Divider(height: 24),
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(child: Text(l.levelNote, style: muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  const _BadgeCard({required this.badge, required this.isNew});
  final BadgeProgress badge;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final kind = badge.kind;
    final tier = badge.tier;
    final next = badge.next;
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return AppCard(
      child: Row(
        children: [
          // "New" sits on the medal so the name keeps the row to itself.
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Medallion(icon: kind.icon, color: tier.color, size: 56, faded: !badge.earned),
              if (isNew)
                Positioned(
                  bottom: -8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.error,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: theme.colorScheme.surface, width: 1.5),
                    ),
                    child: Text(
                      l.badgeNewLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onError,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(kind.label(l),
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    _Pill(text: tier.label(l), color: tier.color, outlined: !badge.earned),
                  ],
                ),
                const SizedBox(height: 2),
                Text(kind.description(l), style: muted),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: badge.progress,
                    minHeight: 6,
                    color: next == null ? tier.color : next.$1.color,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  next == null
                      ? l.badgeMaxed(kind.amount(l, badge.value))
                      : l.badgeProgress(
                          kind.amount(l, badge.value), kind.amount(l, next.$2), next.$1.label(l)),
                  style: muted,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color, this.outlined = false});
  final String text;
  final Color color;
  final bool outlined;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: outlined ? null : color.withValues(alpha: 0.15),
          border: outlined ? Border.all(color: color.withValues(alpha: 0.6)) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
        ),
      );
}

/// Home card: the level at a glance plus the row of badges.
class BadgesSummaryCard extends ConsumerWidget {
  const BadgesSummaryCard({super.key, required this.report});
  final BadgeReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider).format;
    final fresh = ref.watch(newBadgesProvider);
    final info = report.level;
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return AppCard(
      onTap: () => Navigator.pushNamed(context, AppRoutes.badges),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              info == null
                  ? const Medallion(
                      icon: Icons.flag_rounded, color: Colors.grey, size: 52, faded: true)
                  : Medallion(icon: info.level.icon, color: info.level.color, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.levelThisMonth, style: muted),
                    Text(
                      info?.level.label(l) ?? '-',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: info?.level.color,
                      ),
                    ),
                    if (info != null) ...[
                      const SizedBox(height: 6),
                      LevelMeter(info: info),
                      const SizedBox(height: 4),
                      Text(
                        info.baselineKind == BaselineKind.budget
                            ? l.levelVsBudget(info.percent, money(info.baseline))
                            : l.levelVsAverage(info.percent, money(info.baseline)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                    ] else
                      Text(l.levelNoBaselineShort, style: muted),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              for (final b in report.badges)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Tooltip(
                    message: '${b.kind.label(l)} · ${b.tier.label(l)}',
                    child: Medallion(
                      icon: b.kind.icon,
                      color: b.tier.color,
                      size: 32,
                      faded: !b.earned,
                    ),
                  ),
                ),
              const Spacer(),
              if (fresh.isNotEmpty)
                _Pill(text: l.badgesNew(fresh.length), color: theme.colorScheme.error)
              else
                Icon(Icons.chevron_right_rounded, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ],
      ),
    );
  }
}
