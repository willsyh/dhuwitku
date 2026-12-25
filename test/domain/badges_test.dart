import 'package:dhuwitku/features/badges/domain/badges.dart';
import 'package:dhuwitku/features/budgets/domain/budget.dart';
import 'package:dhuwitku/features/transactions/domain/finance_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  final now = DateTime(2026, 12, 20, 18);

  BadgeReport report(List<FinanceTransaction> txs, {List<Budget> budgets = const []}) =>
      BadgeReport.compute(transactions: txs, budgets: budgets, now: now);

  Budget overall(int amount, {int month = 1, int year = 2026}) =>
      Budget(id: 1, categoryId: null, amount: amount, month: month, year: year);

  group('spending level', () {
    test('no budget and no past months: no level yet', () {
      expect(report([tx(50000, DateTime(2026, 12, 3))]).level, isNull);
    });

    test('compared with the monthly budget, and rises as spending grows', () {
      final budgets = [overall(2000000)];
      SpendingLevel levelAt(int spent) =>
          report([tx(spent, DateTime(2026, 12, 5))], budgets: budgets).level!.level;
      expect(levelAt(500000), SpendingLevel.irit); // 25%
      expect(levelAt(1200000), SpendingLevel.santai); // 60%
      expect(levelAt(2000000), SpendingLevel.royal); // 100%
      expect(levelAt(2000001), SpendingLevel.sultan);

      final info = report([tx(1200000, DateTime(2026, 12, 5))], budgets: budgets).level!;
      expect(info.baselineKind, BaselineKind.budget);
      expect(info.percent, 60);
      expect(info.untilNext, 400000); // royal starts at 80%
    });

    test('without a budget: average of the last 3 months that have spending', () {
      final info = report([
        tx(1000000, DateTime(2026, 9, 10)),
        tx(3000000, DateTime(2026, 11, 10)), // October has nothing: skipped
        tx(500000, DateTime(2026, 12, 1)),
        tx(9000000, DateTime(2026, 6, 1)), // too old
        tx(800000, DateTime(2026, 12, 25)), // future: ignored
      ]).level!;
      expect(info.baselineKind, BaselineKind.average);
      expect(info.baseline, 2000000);
      expect(info.spent, 500000);
      expect(info.level, SpendingLevel.irit);
    });

    test('income does not count as spending', () {
      final info = report([
        tx(1000000, DateTime(2026, 12, 2), category: salary),
        tx(100000, DateTime(2026, 12, 2)),
      ], budgets: [overall(1000000)]).level!;
      expect(info.spent, 100000);
    });
  });

  group('habit badges', () {
    test('days recorded this month and streak', () {
      final r = report([
        for (final d in [1, 2, 3, 10, 17, 18, 19, 20]) tx(10000, DateTime(2026, 12, d)),
        tx(10000, DateTime(2026, 11, 30)),
      ]);
      expect(r.badge(BadgeKind.diligent).value, 8);
      expect(r.badge(BadgeKind.diligent).tier, BadgeTier.bronze); // 5+
      expect(r.badge(BadgeKind.streak).value, 4); // 17..20
      expect(r.badge(BadgeKind.streak).tier, BadgeTier.bronze); // 3+
    });

    test('a streak still counts when today has no record yet', () {
      final r = report([for (final d in [12, 13, 14, 15, 16, 17, 18, 19]) tx(1, DateTime(2026, 12, d))]);
      expect(r.badge(BadgeKind.streak).value, 8);
      expect(r.badge(BadgeKind.streak).tier, BadgeTier.silver); // 7+
    });

    test('thriftier than last month up to the same date', () {
      final r = report([
        tx(1000000, DateTime(2026, 11, 15)),
        tx(500000, DateTime(2026, 11, 28)), // after the 20th: not compared
        tx(600000, DateTime(2026, 12, 15)),
      ]);
      expect(r.badge(BadgeKind.thrifty).value, 40);
      expect(r.badge(BadgeKind.thrifty).tier, BadgeTier.gold);
      expect(r.badge(BadgeKind.thrifty).next, isNull);
      expect(r.badge(BadgeKind.thrifty).progress, 1);
    });

    test('months in a row within budget and with savings', () {
      final r = report([
        for (final m in [8, 9, 10, 11]) ...[
          tx(3000000, DateTime(2026, m, 1), category: salary),
          tx(m == 8 ? 2500000 : 1500000, DateTime(2026, m, 2)),
        ],
      ], budgets: [overall(2000000)]);
      expect(r.badge(BadgeKind.budgetKeeper).value, 3); // Sep–Nov; Aug went over
      expect(r.badge(BadgeKind.budgetKeeper).tier, BadgeTier.silver);
      expect(r.badge(BadgeKind.saver).value, 4);
      expect(r.badge(BadgeKind.saver).tier, BadgeTier.silver);
    });

    test('progress towards the next tier', () {
      const b = BadgeProgress(BadgeKind.diligent, 8); // bronze at 5, silver at 12
      expect(b.next, (BadgeTier.silver, 12));
      expect(b.progress, closeTo(3 / 7, 1e-9));
      expect(const BadgeProgress(BadgeKind.diligent, 0).tier, BadgeTier.none);
    });
  });
}
