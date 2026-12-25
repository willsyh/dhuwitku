import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../domain/badges.dart';

extension SpendingLevelText on SpendingLevel {
  String label(AppLocalizations l) => switch (this) {
        SpendingLevel.irit => l.levelIrit,
        SpendingLevel.santai => l.levelSantai,
        SpendingLevel.royal => l.levelRoyal,
        SpendingLevel.sultan => l.levelSultan,
      };

  String description(AppLocalizations l) => switch (this) {
        SpendingLevel.irit => l.levelIritDesc,
        SpendingLevel.santai => l.levelSantaiDesc,
        SpendingLevel.royal => l.levelRoyalDesc,
        SpendingLevel.sultan => l.levelSultanDesc,
      };

  IconData get icon => switch (this) {
        SpendingLevel.irit => Icons.eco_rounded,
        SpendingLevel.santai => Icons.local_cafe_rounded,
        SpendingLevel.royal => Icons.shopping_bag_rounded,
        SpendingLevel.sultan => Icons.diamond_rounded,
      };

  Color get color => switch (this) {
        SpendingLevel.irit => const Color(0xFF16A34A),
        SpendingLevel.santai => const Color(0xFF2563EB),
        SpendingLevel.royal => const Color(0xFFD97706),
        SpendingLevel.sultan => const Color(0xFF9333EA),
      };
}

extension BadgeKindText on BadgeKind {
  String label(AppLocalizations l) => switch (this) {
        BadgeKind.diligent => l.badgeDiligent,
        BadgeKind.streak => l.badgeStreak,
        BadgeKind.thrifty => l.badgeThrifty,
        BadgeKind.budgetKeeper => l.badgeBudgetKeeper,
        BadgeKind.saver => l.badgeSaver,
      };

  String description(AppLocalizations l) => switch (this) {
        BadgeKind.diligent => l.badgeDiligentDesc,
        BadgeKind.streak => l.badgeStreakDesc,
        BadgeKind.thrifty => l.badgeThriftyDesc,
        BadgeKind.budgetKeeper => l.badgeBudgetKeeperDesc,
        BadgeKind.saver => l.badgeSaverDesc,
      };

  /// [value] in this badge's unit: days, months or percent.
  String amount(AppLocalizations l, int value) => switch (this) {
        BadgeKind.diligent || BadgeKind.streak => l.badgeDays(value),
        BadgeKind.thrifty => l.badgePercent(value),
        BadgeKind.budgetKeeper || BadgeKind.saver => l.badgeMonths(value),
      };

  IconData get icon => switch (this) {
        BadgeKind.diligent => Icons.edit_note_rounded,
        BadgeKind.streak => Icons.local_fire_department_rounded,
        BadgeKind.thrifty => Icons.savings_rounded,
        BadgeKind.budgetKeeper => Icons.verified_rounded,
        BadgeKind.saver => Icons.trending_up_rounded,
      };
}

extension BadgeTierText on BadgeTier {
  String label(AppLocalizations l) => switch (this) {
        BadgeTier.none => l.tierNone,
        BadgeTier.bronze => l.tierBronze,
        BadgeTier.silver => l.tierSilver,
        BadgeTier.gold => l.tierGold,
      };

  Color get color => switch (this) {
        BadgeTier.none => const Color(0xFF94A3B8),
        BadgeTier.bronze => const Color(0xFFB45309),
        BadgeTier.silver => const Color(0xFF64748B),
        BadgeTier.gold => const Color(0xFFEAB308),
      };
}

/// A round medal: a colored disc with a white icon and a light rim. [faded]
/// draws a not-yet-earned badge.
class Medallion extends StatelessWidget {
  const Medallion({
    super.key,
    required this.icon,
    required this.color,
    this.size = 52,
    this.faded = false,
  });

  final IconData icon;
  final Color color;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (faded) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.surfaceContainerHighest,
          border: Border.all(color: scheme.outlineVariant, width: size * 0.05),
        ),
        child: Icon(icon, size: size * 0.5, color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
      );
    }
    final light = Color.lerp(color, Colors.white, 0.35)!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, color],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: size * 0.05),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: size * 0.2, offset: Offset(0, size * 0.06)),
        ],
      ),
      child: Icon(icon, size: size * 0.5, color: Colors.white),
    );
  }
}

/// Bar from 0 to past the baseline with ticks where each level starts.
class LevelMeter extends StatelessWidget {
  const LevelMeter({super.key, required this.info, this.height = 8});
  final SpendingLevelInfo info;
  final double height;

  /// The bar runs to 125% of the baseline so "sultan" has room.
  static const _max = 1.25;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = (info.ratio / _max).clamp(0.0, 1.0);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              width: w * fill,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  for (final l in SpendingLevel.values)
                    if (l.index <= info.level.index) l.color,
                  if (info.level == SpendingLevel.irit) SpendingLevel.irit.color,
                ]),
                borderRadius: BorderRadius.circular(height),
              ),
            ),
            for (final l in SpendingLevel.values.take(3))
              Positioned(
                left: w * (l.upTo / _max) - 1,
                top: -2,
                bottom: -2,
                child: Container(width: 2, color: scheme.surface),
              ),
          ],
        ),
      );
    });
  }
}
