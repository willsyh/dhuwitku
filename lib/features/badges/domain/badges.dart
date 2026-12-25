import '../../budgets/domain/budget.dart';
import '../../budgets/domain/budget_calculator.dart';
import '../../transactions/domain/finance_transaction.dart';

/// How much of the usual monthly amount has been spent this month. A rough
/// picture, not a goal: lower means thriftier.
enum SpendingLevel {
  irit(0.5),
  santai(0.8),
  royal(1.0),
  sultan(double.infinity);

  const SpendingLevel(this.upTo);

  /// Share of the baseline this level reaches up to (inclusive for royal).
  final double upTo;

  static SpendingLevel of(double ratio) {
    if (ratio < irit.upTo) return irit;
    if (ratio < santai.upTo) return santai;
    if (ratio <= royal.upTo) return royal;
    return sultan;
  }

  SpendingLevel? get next => index + 1 < values.length ? values[index + 1] : null;
}

/// What this month's spending is compared with.
enum BaselineKind { budget, average }

class SpendingLevelInfo {
  const SpendingLevelInfo({
    required this.spent,
    required this.baseline,
    required this.baselineKind,
  });

  final int spent;

  /// Overall monthly budget, or the average of recent months.
  final int baseline;
  final BaselineKind baselineKind;

  double get ratio => spent / baseline;
  SpendingLevel get level => SpendingLevel.of(ratio);
  int get percent => (ratio * 100).round();

  /// Spending left before the next level starts; null at the top level.
  int? get untilNext {
    final next = level.next;
    if (next == null) return null;
    final limit = level == SpendingLevel.royal ? baseline + 1 : (baseline * level.upTo).ceil();
    return (limit - spent).clamp(1, baseline);
  }
}

enum BadgeKind { diligent, streak, thrifty, budgetKeeper, saver }

enum BadgeTier { none, bronze, silver, gold }

/// One habit badge: how far the user got and which tier that earns.
class BadgeProgress {
  const BadgeProgress(this.kind, this.value);
  final BadgeKind kind;
  final int value;

  /// Values needed for bronze, silver and gold.
  List<int> get thresholds => switch (kind) {
        BadgeKind.diligent => const [5, 12, 20], // days with records this month
        BadgeKind.streak => const [3, 7, 30], // days in a row
        BadgeKind.thrifty => const [5, 15, 30], // % less than last month so far
        BadgeKind.budgetKeeper => const [1, 3, 6], // months in a row within budget
        BadgeKind.saver => const [1, 3, 6], // months in a row with income > expense
      };

  BadgeTier get tier {
    var t = BadgeTier.none;
    for (final (i, need) in thresholds.indexed) {
      if (value >= need) t = BadgeTier.values[i + 1];
    }
    return t;
  }

  bool get earned => tier != BadgeTier.none;

  /// The next tier and what it needs; null once gold.
  (BadgeTier, int)? get next =>
      tier == BadgeTier.gold ? null : (BadgeTier.values[tier.index + 1], thresholds[tier.index]);

  /// 0..1 progress towards the next tier (1 at gold).
  double get progress {
    final n = next;
    if (n == null) return 1;
    final from = tier == BadgeTier.none ? 0 : thresholds[tier.index - 1];
    return ((value - from) / (n.$2 - from)).clamp(0, 1).toDouble();
  }
}

class BadgeReport {
  const BadgeReport({required this.level, required this.badges});

  /// Null until there is something to compare with (a budget or a past month).
  final SpendingLevelInfo? level;
  final List<BadgeProgress> badges;

  BadgeProgress badge(BadgeKind kind) => badges.firstWhere((b) => b.kind == kind);

  static BadgeReport compute({
    required List<FinanceTransaction> transactions,
    required List<Budget> budgets,
    required DateTime now,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    int monthKey(DateTime d) => d.year * 12 + d.month - 1;
    final thisMonth = monthKey(today);

    final expense = <int, int>{};
    final income = <int, int>{};
    final days = <DateTime>{};
    var spentToDate = 0, lastMonthToDate = 0;
    for (final t in transactions) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isAfter(today)) continue;
      days.add(d);
      final m = monthKey(d);
      if (t.isExpense) {
        expense[m] = (expense[m] ?? 0) + t.amount;
        if (m == thisMonth) spentToDate += t.amount;
        if (m == thisMonth - 1 && d.day <= today.day) lastMonthToDate += t.amount;
      } else {
        income[m] = (income[m] ?? 0) + t.amount;
      }
    }

    // ---- Level ----
    SpendingLevelInfo? level;
    final budget = BudgetCalculator.effectiveBudgets(budgets, today.year, today.month)[null];
    if (budget != null) {
      level = SpendingLevelInfo(
          spent: spentToDate, baseline: budget.amount, baselineKind: BaselineKind.budget);
    } else {
      final recent = [
        for (var m = thisMonth - 3; m < thisMonth; m++)
          if ((expense[m] ?? 0) > 0) expense[m]!,
      ];
      if (recent.isNotEmpty) {
        level = SpendingLevelInfo(
          spent: spentToDate,
          baseline: (recent.reduce((a, b) => a + b) / recent.length).round(),
          baselineKind: BaselineKind.average,
        );
      }
    }

    // ---- Badges ----
    final daysThisMonth = days.where((d) => monthKey(d) == thisMonth).length;

    var streak = 0;
    var day = days.contains(today) ? today : today.subtract(const Duration(days: 1));
    while (days.contains(day)) {
      streak++;
      day = DateTime(day.year, day.month, day.day - 1);
    }

    final thrifty = lastMonthToDate > 0 && spentToDate < lastMonthToDate
        ? ((lastMonthToDate - spentToDate) * 100 / lastMonthToDate).floor()
        : 0;

    // Completed months in a row, counting back from last month.
    int monthsInARow(bool Function(int month) ok) {
      var n = 0;
      for (var m = thisMonth - 1; ok(m); m--) {
        n++;
      }
      return n;
    }

    final budgetKept = monthsInARow((m) {
      final b = BudgetCalculator.effectiveBudgets(budgets, m ~/ 12, m % 12 + 1)[null];
      return b != null && (expense[m] ?? 0) > 0 && expense[m]! <= b.amount;
    });
    final saved = monthsInARow((m) => (income[m] ?? 0) > (expense[m] ?? 0));

    return BadgeReport(level: level, badges: [
      BadgeProgress(BadgeKind.diligent, daysThisMonth),
      BadgeProgress(BadgeKind.streak, streak),
      BadgeProgress(BadgeKind.thrifty, thrifty),
      BadgeProgress(BadgeKind.budgetKeeper, budgetKept),
      BadgeProgress(BadgeKind.saver, saved),
    ]);
  }
}
