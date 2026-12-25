import 'dart:math';

enum SharedEntryKind { expense, settlement }

class SharedMember {
  const SharedMember({required this.uid, required this.name, required this.updatedAt});
  final String uid;
  final String name;
  final DateTime updatedAt;
}

/// A shared expense ("Budi paid Rp 90.000 for wifi, split three ways") or a
/// settlement ("Andi paid Budi back Rp 30.000").
class SharedEntry {
  const SharedEntry({
    required this.uid,
    required this.kind,
    required this.amount,
    required this.paidBy,
    required this.splits,
    required this.date,
    required this.createdBy,
    required this.updatedAt,
    this.title,
    this.deleted = false,
  });

  final String uid;
  final SharedEntryKind kind;
  final String? title;
  final int amount;

  /// Member who paid. For a settlement: the one paying back.
  final String paidBy;

  /// Member uid -> share of [amount]. For a settlement: the one receiving.
  final Map<String, int> splits;
  final DateTime date;

  /// Member who recorded it, shown so both sides see who entered what.
  final String createdBy;
  final DateTime updatedAt;
  final bool deleted;

  bool get isSettlement => kind == SharedEntryKind.settlement;

  /// For a settlement: who received the money.
  String get receiver => splits.keys.first;

  SharedEntry copyWith({DateTime? updatedAt, bool? deleted}) => SharedEntry(
        uid: uid,
        kind: kind,
        title: title,
        amount: amount,
        paidBy: paidBy,
        splits: splits,
        date: date,
        createdBy: createdBy,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
      );
}

/// A group with everything recorded in it (deleted entries included, so they
/// can be passed on to the other phone).
class SharedGroup {
  const SharedGroup({
    required this.uid,
    required this.name,
    required this.myMemberUid,
    required this.updatedAt,
    required this.members,
    required this.entries,
  });

  final String uid;
  final String name;
  final String myMemberUid;
  final DateTime updatedAt;
  final List<SharedMember> members;
  final List<SharedEntry> entries;

  /// Entries still in effect, newest first.
  List<SharedEntry> get activeEntries =>
      [for (final e in entries) if (!e.deleted) e]..sort((a, b) => b.date.compareTo(a.date));

  SharedMember? member(String uid) {
    for (final m in members) {
      if (m.uid == uid) return m;
    }
    return null;
  }

  String nameOf(String uid) => member(uid)?.name ?? '?';

  Map<String, int> get balances => SharedLedger.balances(members.map((m) => m.uid), activeEntries);

  List<Debt> get debts => SharedLedger.simplify(balances);

  /// What this phone's user is owed (positive) or owes (negative).
  int get myBalance => balances[myMemberUid] ?? 0;
}

/// [from] still has to pay [to] [amount].
class Debt {
  const Debt(this.from, this.to, this.amount);
  final String from;
  final String to;
  final int amount;

  @override
  bool operator ==(Object other) =>
      other is Debt && other.from == from && other.to == to && other.amount == amount;

  @override
  int get hashCode => Object.hash(from, to, amount);

  @override
  String toString() => 'Debt($from -> $to: $amount)';
}

abstract final class SharedLedger {
  /// Per member: what they paid minus what they owe. Positive means the others
  /// owe them; all balances add up to zero.
  static Map<String, int> balances(Iterable<String> members, Iterable<SharedEntry> entries) {
    final result = {for (final m in members) m: 0};
    for (final e in entries) {
      if (e.deleted) continue;
      result[e.paidBy] = (result[e.paidBy] ?? 0) + e.amount;
      e.splits.forEach((m, share) => result[m] = (result[m] ?? 0) - share);
    }
    return result;
  }

  /// The fewest payments that settle [balances]: the biggest debtor pays the
  /// biggest creditor, and so on.
  static List<Debt> simplify(Map<String, int> balances) {
    final owing = [for (final e in balances.entries) if (e.value < 0) MapEntry(e.key, -e.value)];
    final owed = [for (final e in balances.entries) if (e.value > 0) MapEntry(e.key, e.value)];
    int byAmount(MapEntry<String, int> a, MapEntry<String, int> b) {
      final c = b.value.compareTo(a.value);
      return c != 0 ? c : a.key.compareTo(b.key);
    }

    owing.sort(byAmount);
    owed.sort(byAmount);
    final debts = <Debt>[];
    var i = 0, j = 0;
    var left = owing.isEmpty ? 0 : owing[0].value;
    var right = owed.isEmpty ? 0 : owed[0].value;
    while (i < owing.length && j < owed.length) {
      final pay = min(left, right);
      debts.add(Debt(owing[i].key, owed[j].key, pay));
      left -= pay;
      right -= pay;
      if (left == 0 && ++i < owing.length) left = owing[i].value;
      if (right == 0 && ++j < owed.length) right = owed[j].value;
    }
    return debts;
  }

  /// Splits [amount] over [members] as evenly as whole units allow; the first
  /// members take the leftover units.
  static Map<String, int> splitEqually(int amount, List<String> members) {
    if (members.isEmpty) return const {};
    final base = amount ~/ members.length;
    final extra = amount % members.length;
    return {
      for (final (i, m) in members.indexed) m: base + (i < extra ? 1 : 0),
    };
  }

  /// What [member] has paid in total and what their share was (expenses only).
  static ({int paid, int share}) totals(String member, Iterable<SharedEntry> entries) {
    var paid = 0, share = 0;
    for (final e in entries) {
      if (e.deleted || e.isSettlement) continue;
      if (e.paidBy == member) paid += e.amount;
      share += e.splits[member] ?? 0;
    }
    return (paid: paid, share: share);
  }
}

final _random = Random.secure();

/// A random id that stays unique across phones.
String newSharedUid() =>
    List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
