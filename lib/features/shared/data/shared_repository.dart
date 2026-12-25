import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../l10n/l10n.dart';
import '../domain/shared_file.dart';
import '../domain/shared_models.dart';

class SharedException implements Exception {
  const SharedException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What an import changed.
class SharedImportResult {
  const SharedImportResult({required this.isNewGroup, required this.changed});
  final bool isNewGroup;

  /// Entries and members added or replaced by a newer version.
  final int changed;
}

class SharedRepository {
  SharedRepository(this._db, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;
  final AppDatabase _db;
  final DateTime Function() _now;

  static const maxMembers = SharedFileCodec.maxMembers;

  // ---- Reading --------------------------------------------------------------

  /// Fires whenever anything in the shared tables changes.
  Stream<void> get _changes => _db
      .customSelect('SELECT 1',
          readsFrom: {_db.sharedGroups, _db.sharedMembers, _db.sharedEntries})
      .watch();

  Stream<List<SharedGroup>> watchGroups() => _changes.asyncMap((_) => getGroups());

  Stream<SharedGroup?> watchGroup(String uid) => _changes.asyncMap((_) => getGroup(uid));

  Future<List<SharedGroup>> getGroups() async {
    final groups = await (_db.select(_db.sharedGroups)
          ..orderBy([(g) => OrderingTerm.asc(g.id)]))
        .get();
    return [for (final g in groups) await _load(g)];
  }

  Future<SharedGroup?> getGroup(String uid) async {
    final row = await (_db.select(_db.sharedGroups)..where((g) => g.uid.equals(uid)))
        .getSingleOrNull();
    return row == null ? null : _load(row);
  }

  Future<SharedGroup> _load(SharedGroupRow g) async {
    final members = await (_db.select(_db.sharedMembers)
          ..where((m) => m.groupUid.equals(g.uid))
          ..orderBy([(m) => OrderingTerm.asc(m.id)]))
        .get();
    final entries = await (_db.select(_db.sharedEntries)
          ..where((e) => e.groupUid.equals(g.uid))
          ..orderBy([(e) => OrderingTerm.desc(e.entryDate)]))
        .get();
    return SharedGroup(
      uid: g.uid,
      name: g.name,
      myMemberUid: g.myMemberUid,
      updatedAt: g.updatedAt,
      members: [
        for (final m in members) SharedMember(uid: m.uid, name: m.name, updatedAt: m.updatedAt),
      ],
      entries: entries.map(_entry).toList(),
    );
  }

  static SharedEntry _entry(SharedEntryRow r) => SharedEntry(
        uid: r.uid,
        kind: SharedEntryKind.values.byName(r.kind),
        title: r.title,
        amount: r.amount,
        paidBy: r.paidByUid,
        splits: (jsonDecode(r.splits) as Map).map((k, v) => MapEntry(k as String, v as int)),
        date: r.entryDate,
        createdBy: r.createdByUid,
        updatedAt: r.updatedAt,
        deleted: r.deleted,
      );

  // ---- Groups and members ---------------------------------------------------

  /// Creates a group where [myName] is this phone's user. Returns its uid.
  Future<String> createGroup({
    required String name,
    required String myName,
    required List<String> otherNames,
  }) {
    final groupName = _checkName(name, 40, l10n.errSharedGroupName);
    final names = [
      _checkName(myName, 30, l10n.errSharedMemberName),
      for (final n in otherNames)
        if (n.trim().isNotEmpty) _checkName(n, 30, l10n.errSharedMemberName),
    ];
    if (names.length < 2) throw SharedException(l10n.errSharedNeedMembers);
    if (names.length > maxMembers) throw SharedException(l10n.errSharedTooManyMembers);
    if (names.map((n) => n.toLowerCase()).toSet().length != names.length) {
      throw SharedException(l10n.errSharedDuplicateName);
    }

    final now = _now();
    final groupUid = newSharedUid();
    final uids = [for (final _ in names) newSharedUid()];
    return _db.transaction(() async {
      await _db.into(_db.sharedGroups).insert(SharedGroupsCompanion.insert(
            uid: groupUid,
            name: groupName,
            myMemberUid: uids.first,
            updatedAt: now,
          ));
      for (final (i, n) in names.indexed) {
        await _db.into(_db.sharedMembers).insert(SharedMembersCompanion.insert(
              uid: uids[i],
              groupUid: groupUid,
              name: n,
              updatedAt: now,
            ));
      }
      return groupUid;
    });
  }

  Future<void> addMember(String groupUid, String name) async {
    final clean = _checkName(name, 30, l10n.errSharedMemberName);
    final group = await getGroup(groupUid);
    if (group == null) return;
    if (group.members.length >= maxMembers) throw SharedException(l10n.errSharedTooManyMembers);
    if (group.members.any((m) => m.name.toLowerCase() == clean.toLowerCase())) {
      throw SharedException(l10n.errSharedDuplicateName);
    }
    await _db.into(_db.sharedMembers).insert(SharedMembersCompanion.insert(
          uid: newSharedUid(),
          groupUid: groupUid,
          name: clean,
          updatedAt: _now(),
        ));
  }

  /// Removes the group from this phone only.
  Future<void> deleteGroup(String uid) =>
      (_db.delete(_db.sharedGroups)..where((g) => g.uid.equals(uid))).go();

  // ---- Entries ----------------------------------------------------------------

  /// Adds or replaces (same uid) an entry after checking it.
  Future<void> saveEntry(SharedGroup group, SharedEntry entry) async {
    final members = group.members.map((m) => m.uid).toSet();
    if (entry.amount <= 0) throw SharedException(l10n.errAmountZero);
    if (entry.amount > AppLimits.maxAmount) throw SharedException(l10n.errAmountTooLarge);
    if (entry.splits.isEmpty) throw SharedException(l10n.errSharedPickMembers);
    if (entry.splits.values.any((v) => v < 0) ||
        entry.splits.values.fold(0, (a, b) => a + b) != entry.amount) {
      throw SharedException(l10n.errSharedSplitMismatch);
    }
    if (!members.contains(entry.paidBy) || !members.containsAll(entry.splits.keys)) {
      throw SharedException(l10n.errSharedPickMembers);
    }
    if (entry.isSettlement && (entry.splits.length != 1 || entry.receiver == entry.paidBy)) {
      throw SharedException(l10n.errSharedSettleSelf);
    }
    await _upsertEntry(group.uid, entry.copyWith(updatedAt: _now()));
  }

  /// Marks the entry deleted; the deletion travels with the next file.
  Future<void> deleteEntry(String groupUid, SharedEntry entry) =>
      _upsertEntry(groupUid, entry.copyWith(updatedAt: _now(), deleted: true));

  Future<void> _upsertEntry(String groupUid, SharedEntry e) {
    final row = SharedEntriesCompanion.insert(
      uid: e.uid,
      groupUid: groupUid,
      kind: e.kind.name,
      title: Value(e.title?.trim().isEmpty ?? true ? null : e.title!.trim()),
      amount: e.amount,
      paidByUid: e.paidBy,
      splits: jsonEncode(e.splits),
      entryDate: e.date,
      createdByUid: e.createdBy,
      updatedAt: e.updatedAt,
      deleted: Value(e.deleted),
    );
    return _db.into(_db.sharedEntries).insert(
          row,
          onConflict: DoUpdate((_) => row, target: [_db.sharedEntries.uid]),
        );
  }

  // ---- Exchange ---------------------------------------------------------------

  Future<bool> hasGroup(String uid) async => await getGroup(uid) != null;

  /// Merges a friend's group file: anything missing is added and anything the
  /// file has a newer version of is replaced. [myMemberUid] says who this
  /// phone's user is and is needed only when the group is new here.
  Future<SharedImportResult> importFile(SharedGroupFile file, {String? myMemberUid}) =>
      _db.transaction(() async {
        final existing = await getGroup(file.uid);
        var changed = 0;

        if (existing == null) {
          if (myMemberUid == null || !file.members.any((m) => m.uid == myMemberUid)) {
            throw SharedException(l10n.errSharedPickYourself);
          }
          await _db.into(_db.sharedGroups).insert(SharedGroupsCompanion.insert(
                uid: file.uid,
                name: file.name,
                myMemberUid: myMemberUid,
                updatedAt: file.updatedAt,
              ));
        } else if (file.updatedAt.isAfter(existing.updatedAt)) {
          await (_db.update(_db.sharedGroups)..where((g) => g.uid.equals(file.uid))).write(
              SharedGroupsCompanion(name: Value(file.name), updatedAt: Value(file.updatedAt)));
        }

        final members = {for (final m in existing?.members ?? <SharedMember>[]) m.uid: m};
        if (members.length + file.members.where((m) => !members.containsKey(m.uid)).length >
            maxMembers) {
          throw SharedException(l10n.errSharedTooManyMembers);
        }
        for (final m in file.members) {
          final mine = members[m.uid];
          if (mine != null && !m.updatedAt.isAfter(mine.updatedAt)) continue;
          final row = SharedMembersCompanion.insert(
            uid: m.uid,
            groupUid: file.uid,
            name: m.name,
            updatedAt: m.updatedAt,
          );
          await _db.into(_db.sharedMembers).insert(
                row,
                onConflict: DoUpdate((_) => row, target: [_db.sharedMembers.uid]),
              );
          changed++;
        }

        final entries = {for (final e in existing?.entries ?? <SharedEntry>[]) e.uid: e};
        for (final e in file.entries) {
          final mine = entries[e.uid];
          if (mine != null && !e.updatedAt.isAfter(mine.updatedAt)) continue;
          await _upsertEntry(file.uid, e);
          changed++;
        }
        return SharedImportResult(isNewGroup: existing == null, changed: changed);
      });

  static String _checkName(String name, int max, String error) {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > max) throw SharedException(error);
    return clean;
  }
}
