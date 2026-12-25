import 'package:dhuwitku/app/app.dart';
import 'package:dhuwitku/core/database/app_database.dart';
import 'package:dhuwitku/core/database/database_provider.dart';
import 'package:dhuwitku/core/utils/formatters.dart';
import 'package:dhuwitku/features/dashboard/presentation/dashboard_layout_screen.dart';
import 'package:dhuwitku/features/settings/presentation/settings_providers.dart';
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

  Future<(AppDatabase, SharedPreferences)> pumpApp(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        databaseProvider.overrideWithValue(db),
      ],
      child: const DhuwitkuApp(),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10));
    return (db, sp);
  }

  /// The layout button is the last thing on Beranda, above the floating nav bar.
  Future<void> scrollToEnd(WidgetTester tester) async {
    await tester.fling(find.byType(Scrollable).first, const Offset(0, -3000), 4000);
    await tester.pumpAndSettle();
  }

  Future<void> goBack(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(DashboardLayoutScreen))).pop();
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('stored layout decides the order of home sections', (tester) async {
    await pumpApp(tester, prefs: {'dashboard_layout': 'recent,balance,-assistant'});
    final recent = tester.getTopLeft(find.text('Transaksi Terakhir')).dy;
    final balance = tester.getTopLeft(find.text('Total Saldo')).dy;
    expect(recent, lessThan(balance));
    expect(find.text('Tanya atau catat lewat chat'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('hiding a section on the layout screen removes it from home and is saved',
      (tester) async {
    final (_, sp) = await pumpApp(tester);
    expect(find.text('Total Saldo'), findsOneWidget);

    final open = find.text('Atur Tata Letak Beranda');
    await scrollToEnd(tester);
    await tester.tap(open);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kartu Saldo'));
    await tester.pumpAndSettle();
    expect(sp.getString('dashboard_layout'), contains('-balance'));

    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('Total Saldo'), findsNothing);

    // Reset brings it back and clears the stored value.
    await scrollToEnd(tester);
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(sp.getString('dashboard_layout'), isNull);
    await goBack(tester);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Total Saldo'), -300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Total Saldo'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('hiding everything leaves a way back to the layout screen', (tester) async {
    await pumpApp(tester, prefs: {
      'dashboard_layout':
          '-assistant,-balance,-quickActions,-badges,-budgetAlerts,-shared,-monthlySummary,-recent',
    });
    expect(find.text('Semua bagian Beranda disembunyikan'), findsOneWidget);
    await tester.tap(find.text('Atur Tata Letak Beranda'));
    await tester.pumpAndSettle();
    expect(find.text('Kartu Saldo'), findsOneWidget);
    await disposeApp(tester);
  });
}
