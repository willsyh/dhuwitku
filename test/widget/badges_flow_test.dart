import 'package:dhuwitku/app/app.dart';
import 'package:dhuwitku/core/constants/transaction_type.dart';
import 'package:dhuwitku/core/database/app_database.dart';
import 'package:dhuwitku/core/database/database_provider.dart';
import 'package:dhuwitku/core/utils/formatters.dart';
import 'package:dhuwitku/features/categories/data/category_repository.dart';
import 'package:dhuwitku/features/badges/presentation/badges_screen.dart';
import 'package:dhuwitku/features/settings/presentation/settings_providers.dart';
import 'package:dhuwitku/features/transactions/data/transaction_repository.dart';
import 'package:dhuwitku/features/transactions/domain/finance_transaction.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    Intl.defaultLocale = appLocale;
    await initializeDateFormatting(appLocale);
  });

  testWidgets('a newly earned badge is marked new on Beranda until the badges page is opened',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3; // 360dp wide
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    // Coffee today and the two days before: a 3-day streak (bronze).
    await tester.runAsync(() async {
      final kopi = (await CategoryRepository(db).getAll()).firstWhere((c) => c.name == 'Kopi');
      final now = DateTime.now();
      for (var i = 0; i < 3; i++) {
        await TransactionRepository(db).add(TransactionDraft(
          type: TransactionType.expense,
          amount: 20000,
          categoryId: kopi.id,
          date: DateTime(now.year, now.month, now.day - i, 9),
        ));
      }
    });

    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
      child: const DhuwitkuApp(),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10));

    final card = find.byType(BadgesSummaryCard);
    await tester.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('1 baru'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Bring it near the top, clear of the floating nav bar, before tapping.
    Scrollable.ensureVisible(tester.element(card), alignment: 0.2);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Badge & Level'), findsOneWidget);
    expect(find.text('Beruntun'), findsOneWidget);
    expect(find.text('Baru'), findsOneWidget);
    expect(find.text('3 hari dari 7 hari menuju Perak'), findsOneWidget);
    // No budget and no earlier month: the level explains how to unlock it.
    expect(find.textContaining('Pasang anggaran bulanan'), findsOneWidget);
    expect(tester.takeException(), isNull);

    Navigator.of(tester.element(find.text('Badge & Level'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('1 baru'), findsNothing);
    expect(prefs.getString('badges_seen'), contains('streak:bronze'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
