import 'dart:convert';

import 'package:dhuwitku/features/shared/domain/shared_file.dart';
import 'package:dhuwitku/features/shared/domain/shared_models.dart';
import 'package:flutter_test/flutter_test.dart';

SharedEntry expense(String paidBy, int amount, Map<String, int> splits, {bool deleted = false}) =>
    SharedEntry(
      uid: newSharedUid(),
      kind: SharedEntryKind.expense,
      amount: amount,
      paidBy: paidBy,
      splits: splits,
      date: DateTime(2026, 12, 1),
      createdBy: paidBy,
      updatedAt: DateTime(2026, 12, 1),
      deleted: deleted,
    );

SharedEntry settle(String from, String to, int amount) => SharedEntry(
      uid: newSharedUid(),
      kind: SharedEntryKind.settlement,
      amount: amount,
      paidBy: from,
      splits: {to: amount},
      date: DateTime(2026, 12, 2),
      createdBy: from,
      updatedAt: DateTime(2026, 12, 2),
    );

void main() {
  group('ledger', () {
    test('equal split hands out the leftover units first', () {
      expect(SharedLedger.splitEqually(100000, ['a', 'b']), {'a': 50000, 'b': 50000});
      expect(SharedLedger.splitEqually(100, ['a', 'b', 'c']), {'a': 34, 'b': 33, 'c': 33});
      expect(SharedLedger.splitEqually(100, []), isEmpty);
    });

    test('two roommates: who paid more is owed the difference', () {
      final entries = [
        expense('andi', 300000, {'andi': 150000, 'budi': 150000}), // listrik
        expense('budi', 100000, {'andi': 50000, 'budi': 50000}), // wifi
      ];
      final b = SharedLedger.balances(['andi', 'budi'], entries);
      expect(b, {'andi': 100000, 'budi': -100000});
      expect(SharedLedger.simplify(b), [const Debt('budi', 'andi', 100000)]);
    });

    test('settlements and deleted entries', () {
      final entries = [
        expense('andi', 300000, {'andi': 150000, 'budi': 150000}),
        expense('budi', 999000, {'andi': 999000}, deleted: true), // ignored
        settle('budi', 'andi', 100000), // partial payback
      ];
      final b = SharedLedger.balances(['andi', 'budi'], entries);
      expect(b, {'andi': 50000, 'budi': -50000});
      settleAll() => SharedLedger.balances(
          ['andi', 'budi'], [...entries, settle('budi', 'andi', 50000)]);
      expect(SharedLedger.simplify(settleAll()), isEmpty);
    });

    test('three people: few payments, balances sum to zero', () {
      final entries = [
        expense('a', 90000, SharedLedger.splitEqually(90000, ['a', 'b', 'c'])),
        expense('b', 30000, SharedLedger.splitEqually(30000, ['a', 'b', 'c'])),
      ];
      final b = SharedLedger.balances(['a', 'b', 'c'], entries);
      expect(b.values.reduce((x, y) => x + y), 0);
      expect(b, {'a': 50000, 'b': -10000, 'c': -40000});
      expect(SharedLedger.simplify(b), [const Debt('c', 'a', 40000), const Debt('b', 'a', 10000)]);
    });

    test('totals: paid vs share, settlements excluded', () {
      final entries = [
        expense('a', 90000, {'a': 45000, 'b': 45000}),
        settle('b', 'a', 45000),
      ];
      expect(SharedLedger.totals('a', entries), (paid: 90000, share: 45000));
      expect(SharedLedger.totals('b', entries), (paid: 0, share: 45000));
    });
  });

  group('group file', () {
    SharedGroup sample() => SharedGroup(
          uid: 'g1',
          name: 'Kos Melati',
          myMemberUid: 'andi',
          updatedAt: DateTime.utc(2026, 12, 1),
          members: [
            SharedMember(uid: 'andi', name: 'Andi', updatedAt: DateTime.utc(2026, 12, 1)),
            SharedMember(uid: 'budi', name: 'Budi', updatedAt: DateTime.utc(2026, 12, 1)),
          ],
          entries: [
            expense('andi', 300000, {'andi': 150000, 'budi': 150000}),
            settle('budi', 'andi', 50000),
          ],
        );

    test('round-trips everything except who "me" is', () {
      final g = sample();
      final f = SharedFileCodec.decode(utf8.encode(SharedFileCodec.encode(g)));
      expect(f.uid, 'g1');
      expect(f.name, 'Kos Melati');
      expect(f.members.map((m) => m.name), ['Andi', 'Budi']);
      expect(f.entries.length, 2);
      expect(f.entries.first.splits, {'andi': 150000, 'budi': 150000});
      expect(f.entries.last.isSettlement, isTrue);
      expect(f.entries.first.updatedAt, g.entries.first.updatedAt);
      expect(SharedFileCodec.encode(g), isNot(contains('myMemberUid')));
    });

    test('rejects other files and broken data', () {
      Matcher fails = throwsA(isA<SharedFileException>());
      expect(() => SharedFileCodec.decode(utf8.encode('hello')), fails);
      expect(() => SharedFileCodec.decode(utf8.encode('{"format":"other"}')), fails);
      expect(
        () => SharedFileCodec.decode(
            utf8.encode('{"format":"dhuwitku-patungan","version":99}')),
        fails,
      );

      Map<String, dynamic> json() =>
          jsonDecode(SharedFileCodec.encode(sample())) as Map<String, dynamic>;
      List<int> bytes(Map<String, dynamic> j) => utf8.encode(jsonEncode(j));

      final badSplit = json();
      (badSplit['entries'] as List).first['splits'] = {'andi': 1, 'budi': 1};
      expect(() => SharedFileCodec.decode(bytes(badSplit)), fails);

      final stranger = json();
      (stranger['entries'] as List).first['paidBy'] = 'someone-else';
      expect(() => SharedFileCodec.decode(bytes(stranger)), fails);

      final alone = json();
      (alone['members'] as List).removeLast();
      expect(() => SharedFileCodec.decode(bytes(alone)), fails);
    });
  });
}
