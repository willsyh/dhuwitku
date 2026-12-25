import 'package:dhuwitku/app/app.dart';
import 'package:dhuwitku/core/database/app_database.dart';
import 'package:dhuwitku/core/database/database_provider.dart';
import 'package:dhuwitku/core/utils/formatters.dart';
import 'package:dhuwitku/features/settings/presentation/settings_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:dhuwitku/features/shared/domain/shared_file.dart';

/// Records what the app hands to the system share sheet.
class _FakeShare extends SharePlatform {
  final shared = <ShareParams>[];
  @override
  Future<ShareResult> share(ShareParams params) async {
    shared.add(params);
    return const ShareResult('com.whatsapp', ShareResultStatus.success);
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    Intl.defaultLocale = appLocale;
    await initializeDateFormatting(appLocale);
  });

  testWidgets('create a group, record a shared bill, see who owes whom', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3; // 360dp wide phone
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
      child: const DhuwitkuApp(),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10));

    // Settings > Patungan
    await tester.tap(find.byTooltip('Pengaturan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Patungan'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada grup patungan'), findsOneWidget);

    // New group
    await tester.tap(find.text('Grup baru'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nama grup'), 'Kos Melati');
    await tester.enterText(find.widgetWithText(TextField, 'Nama kamu'), 'Andi');
    await tester.enterText(find.widgetWithText(TextField, 'Nama teman 1'), 'Budi');
    await tester.tap(find.text('Buat grup'));
    await tester.pumpAndSettle();
    expect(find.text('Kos Melati'), findsOneWidget); // group page opened
    expect(find.text('Semua sudah lunas. Tidak ada yang perlu dibayar.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Andi paid Rp 300.000 for electricity, split equally.
    await tester.tap(find.text('Catat patungan'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Untuk apa'), 'Listrik');
    await tester.enterText(find.widgetWithText(TextField, 'Jumlah'), '300000');
    await tester.pumpAndSettle();
    expect(find.text('Rp 150.000 per orang'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('Budi perlu bayar Rp 150.000 ke kamu'), findsOneWidget);
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Listrik'), 200, scrollable: list);
    expect(find.text('Listrik'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Lunasi'), -200, scrollable: list);

    // "Kirim" opens the share sheet with the group file (e.g. to WhatsApp).
    final share = _FakeShare();
    final original = SharePlatform.instance;
    SharePlatform.instance = share;
    addTearDown(() => SharePlatform.instance = original);
    await tester.tap(find.byTooltip('Kirim ke teman'));
    await tester.pumpAndSettle();
    final params = share.shared.single;
    expect(params.text, contains('Kos Melati'));
    expect(params.fileNameOverrides!.single, startsWith('patungan_kos_melati_'));
    final file = SharedFileCodec.decode(await params.files!.single.readAsBytes());
    expect(file.name, 'Kos Melati');
    expect(file.entries.single.title, 'Listrik');

    // Budi pays it back.
    await tester.tap(find.text('Lunasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Semua sudah lunas. Tidak ada yang perlu dibayar.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Budi membayar Kamu'), 200, scrollable: list);
    expect(find.text('Budi membayar Kamu'), findsOneWidget);

    // The group shows up on Beranda.
    Navigator.of(tester.element(find.text('Kos Melati').first)).popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Beranda'));
    await tester.pumpAndSettle();
    final card = find.text('Kos Melati');
    await tester.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
    expect(card, findsOneWidget);
    expect(find.text('Semua lunas'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
