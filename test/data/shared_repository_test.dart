import 'dart:convert';
import 'dart:io';

import 'package:dhuwitku/core/database/app_database.dart';
import 'package:dhuwitku/features/shared/data/shared_repository.dart';
import 'package:dhuwitku/features/shared/domain/shared_file.dart';
import 'package:dhuwitku/features/shared/domain/shared_models.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // Two phones, each with its own database and a clock we move by hand.
  late AppDatabase dbA, dbB;
  late SharedRepository andiPhone, budiPhone;
  var now = DateTime(2026, 12, 1, 10);

  setUp(() {
    now = DateTime(2026, 12, 1, 10);
    dbA = AppDatabase(NativeDatabase.memory());
    dbB = AppDatabase(NativeDatabase.memory());
    andiPhone = SharedRepository(dbA, clock: () => now);
    budiPhone = SharedRepository(dbB, clock: () => now);
  });
  tearDown(() async {
    await dbA.close();
    await dbB.close();
  });

  SharedGroupFile send(SharedGroup g) => SharedFileCodec.decode(utf8.encode(SharedFileCodec.encode(g)));

  SharedEntry expense(SharedGroup g, String paidBy, int amount, {String? title}) => SharedEntry(
        uid: newSharedUid(),
        kind: SharedEntryKind.expense,
        title: title,
        amount: amount,
        paidBy: paidBy,
        splits: SharedLedger.splitEqually(amount, g.members.map((m) => m.uid).toList()),
        date: now,
        createdBy: g.myMemberUid,
        updatedAt: now,
      );

  test('create group checks names', () async {
    expect(
      () => andiPhone.createGroup(name: 'Kos', myName: 'Andi', otherNames: ['']),
      throwsA(isA<SharedException>()),
    );
    expect(
      () => andiPhone.createGroup(name: 'Kos', myName: 'Andi', otherNames: ['andi']),
      throwsA(isA<SharedException>()),
    );
    expect(
      () => andiPhone.createGroup(name: ' ', myName: 'Andi', otherNames: ['Budi']),
      throwsA(isA<SharedException>()),
    );
    final uid = await andiPhone.createGroup(name: 'Kos Melati', myName: 'Andi', otherNames: ['Budi', ' ']);
    final g = (await andiPhone.getGroup(uid))!;
    expect(g.members.map((m) => m.name), ['Andi', 'Budi']);
    expect(g.nameOf(g.myMemberUid), 'Andi');
  });

  test('entries are checked before saving', () async {
    final uid = await andiPhone.createGroup(name: 'Kos', myName: 'Andi', otherNames: ['Budi']);
    final g = (await andiPhone.getGroup(uid))!;
    final bad = SharedEntry(
      uid: newSharedUid(),
      kind: SharedEntryKind.expense,
      amount: 100,
      paidBy: g.myMemberUid,
      splits: {g.myMemberUid: 10},
      date: now,
      createdBy: g.myMemberUid,
      updatedAt: now,
    );
    expect(() => andiPhone.saveEntry(g, bad), throwsA(isA<SharedException>()));
    expect((await andiPhone.getGroup(uid))!.entries, isEmpty);
  });

  test('two phones stay in step by exchanging the group file', () async {
    // Andi creates the group and records the electricity bill.
    final uid = await andiPhone.createGroup(name: 'Kos Melati', myName: 'Andi', otherNames: ['Budi']);
    var a = (await andiPhone.getGroup(uid))!;
    final andi = a.myMemberUid;
    final budi = a.members.last.uid;
    final listrik = expense(a, andi, 300000, title: 'Listrik');
    await andiPhone.saveEntry(a, listrik);
    a = (await andiPhone.getGroup(uid))!;
    expect(a.debts, [Debt(budi, andi, 150000)]);

    // Budi opens Andi's file: new group here, so Budi says who he is.
    expect(await budiPhone.hasGroup(uid), isFalse);
    expect(() => budiPhone.importFile(send(a)), throwsA(isA<SharedException>()));
    final joined = await budiPhone.importFile(send(a), myMemberUid: budi);
    expect(joined.isNewGroup, isTrue);
    var b = (await budiPhone.getGroup(uid))!;
    expect(b.myMemberUid, budi);
    expect(b.myBalance, -150000);
    expect(b.activeEntries.single.title, 'Listrik');

    // Budi pays for wifi and pays part of what he owes, then sends it back.
    now = now.add(const Duration(hours: 1));
    await budiPhone.saveEntry(b, expense(b, budi, 100000, title: 'Wifi'));
    await budiPhone.saveEntry(
      b,
      SharedEntry(
        uid: newSharedUid(),
        kind: SharedEntryKind.settlement,
        amount: 60000,
        paidBy: budi,
        splits: {andi: 60000},
        date: now,
        createdBy: budi,
        updatedAt: now,
      ),
    );
    b = (await budiPhone.getGroup(uid))!;

    final merged = await andiPhone.importFile(send(b));
    expect(merged.isNewGroup, isFalse);
    expect(merged.changed, 2);
    a = (await andiPhone.getGroup(uid))!;
    expect(a.myMemberUid, andi); // each phone keeps its own "me"
    expect(a.debts, [Debt(budi, andi, 40000)]);
    expect(a.balances, b.balances);

    // Importing the same file again changes nothing.
    expect((await andiPhone.importFile(send(b))).changed, 0);

    // Andi corrects the bill and Budi deletes the wifi entry at the same time;
    // after swapping files both phones agree.
    now = now.add(const Duration(hours: 1));
    final fixed = a.entries.firstWhere((e) => e.uid == listrik.uid);
    await andiPhone.saveEntry(
      a,
      SharedEntry(
        uid: fixed.uid,
        kind: fixed.kind,
        title: 'Listrik Desember',
        amount: 280000,
        paidBy: andi,
        splits: {andi: 140000, budi: 140000},
        date: fixed.date,
        createdBy: fixed.createdBy,
        updatedAt: now,
      ),
    );
    await budiPhone.deleteEntry(uid, b.activeEntries.firstWhere((e) => e.title == 'Wifi'));

    a = (await andiPhone.getGroup(uid))!;
    b = (await budiPhone.getGroup(uid))!;
    await andiPhone.importFile(send(b));
    await budiPhone.importFile(send(a));
    a = (await andiPhone.getGroup(uid))!;
    b = (await budiPhone.getGroup(uid))!;

    expect(a.activeEntries.map((e) => e.title), isNot(contains('Wifi')));
    expect(b.activeEntries.map((e) => e.title), contains('Listrik Desember'));
    expect(a.balances, b.balances);
    expect(a.debts, [Debt(budi, andi, 80000)]); // 140.000 share - 60.000 paid back
  });

  test('an older copy of an entry does not overwrite a newer edit', () async {
    final uid = await andiPhone.createGroup(name: 'Kos', myName: 'Andi', otherNames: ['Budi']);
    var a = (await andiPhone.getGroup(uid))!;
    await andiPhone.saveEntry(a, expense(a, a.myMemberUid, 100000, title: 'Galon'));
    a = (await andiPhone.getGroup(uid))!;
    final oldFile = send(a);

    now = now.add(const Duration(minutes: 5));
    final e = a.activeEntries.single;
    await andiPhone.deleteEntry(uid, e);

    expect((await andiPhone.importFile(oldFile)).changed, 0);
    expect((await andiPhone.getGroup(uid))!.activeEntries, isEmpty);
  });

  test('a database from before Patungan gets the new tables on upgrade', () async {
    final dir = await Directory.systemTemp.createTemp('dhuwitku_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/old.sqlite');

    // Build a version-1 database: today's schema minus the shared tables.
    final fresh = AppDatabase(NativeDatabase(file));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sql.sqlite3.open(file.path);
    for (final t in ['shared_entries', 'shared_members', 'shared_groups']) {
      raw.execute('DROP TABLE $t');
    }
    raw.userVersion = 1;
    raw.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final repo = SharedRepository(upgraded);
    final uid = await repo.createGroup(name: 'Kos', myName: 'Andi', otherNames: ['Budi']);
    expect((await repo.getGroup(uid))!.members.length, 2);
    expect((await upgraded.select(upgraded.categories).get()), isNotEmpty); // old data kept
  });
}
