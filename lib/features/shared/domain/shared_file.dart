import 'dart:convert';

import '../../../core/constants/app_constants.dart';
import '../../../l10n/l10n.dart';
import 'shared_models.dart';

class SharedFileException implements Exception {
  const SharedFileException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What a group file carries: the whole group except who "me" is, which each
/// phone keeps for itself.
class SharedGroupFile {
  const SharedGroupFile({
    required this.uid,
    required this.name,
    required this.updatedAt,
    required this.members,
    required this.entries,
  });

  final String uid;
  final String name;
  final DateTime updatedAt;
  final List<SharedMember> members;
  final List<SharedEntry> entries;
}

/// The file two phones exchange to keep a group in step (JSON, UTF-8).
abstract final class SharedFileCodec {
  static const _format = 'dhuwitku-patungan';
  static const _version = 1;
  static const maxMembers = 20;
  static const maxEntries = 20000;

  static String encode(SharedGroup g) => const JsonEncoder.withIndent(' ').convert({
        'format': _format,
        'version': _version,
        'group': {'uid': g.uid, 'name': g.name, 'updatedAt': _time(g.updatedAt)},
        'members': [
          for (final m in g.members) {'uid': m.uid, 'name': m.name, 'updatedAt': _time(m.updatedAt)},
        ],
        'entries': [
          for (final e in g.entries)
            {
              'uid': e.uid,
              'kind': e.kind.name,
              'title': e.title,
              'amount': e.amount,
              'paidBy': e.paidBy,
              'splits': e.splits,
              'date': _time(e.date),
              'createdBy': e.createdBy,
              'updatedAt': _time(e.updatedAt),
              'deleted': e.deleted,
            },
        ],
      });

  /// Reads and checks a group file; throws [SharedFileException] with a
  /// message for the user when it isn't a usable one.
  static SharedGroupFile decode(List<int> bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw SharedFileException(l10n.errSharedFileInvalid);
    }
    if (json is! Map || json['format'] != _format) {
      throw SharedFileException(l10n.errSharedFileInvalid);
    }
    final version = json['version'];
    if (version is! int || version > _version) throw SharedFileException(l10n.errSharedFileNewer);

    try {
      final group = json['group'] as Map;
      final members = [
        for (final m in json['members'] as List)
          SharedMember(
            uid: _uid(m['uid']),
            name: _name(m['name'], 30),
            updatedAt: _readTime(m['updatedAt']),
          ),
      ];
      final memberUids = members.map((m) => m.uid).toSet();
      if (members.length < 2 ||
          members.length > maxMembers ||
          memberUids.length != members.length) {
        throw const FormatException('members');
      }

      final entries = <SharedEntry>[];
      final entryUids = <String>{};
      for (final e in json['entries'] as List) {
        final kind = SharedEntryKind.values.byName(e['kind'] as String);
        final amount = e['amount'] as int;
        final splits = {
          for (final s in (e['splits'] as Map).entries) _uid(s.key): s.value as int,
        };
        final paidBy = _uid(e['paidBy']);
        final title = e['title'] as String?;
        final ok = amount > 0 &&
            amount <= AppLimits.maxAmount &&
            splits.isNotEmpty &&
            splits.values.every((v) => v >= 0) &&
            splits.values.fold(0, (a, b) => a + b) == amount &&
            memberUids.contains(paidBy) &&
            memberUids.containsAll(splits.keys) &&
            (kind == SharedEntryKind.expense ||
                (splits.length == 1 && splits.keys.first != paidBy)) &&
            (title == null || title.length <= 60);
        final uid = _uid(e['uid']);
        if (!ok || !entryUids.add(uid)) throw const FormatException('entry');
        entries.add(SharedEntry(
          uid: uid,
          kind: kind,
          title: title,
          amount: amount,
          paidBy: paidBy,
          splits: splits,
          date: _readTime(e['date']),
          createdBy: _uid(e['createdBy']),
          updatedAt: _readTime(e['updatedAt']),
          deleted: e['deleted'] == true,
        ));
      }
      if (entries.length > maxEntries) throw const FormatException('entries');

      return SharedGroupFile(
        uid: _uid(group['uid']),
        name: _name(group['name'], 40),
        updatedAt: _readTime(group['updatedAt']),
        members: members,
        entries: entries,
      );
    } on SharedFileException {
      rethrow;
    } catch (_) {
      // Missing fields, wrong types or values that break the rules above.
      throw SharedFileException(l10n.errSharedFileDamaged);
    }
  }

  static String _time(DateTime t) => t.toUtc().toIso8601String();

  static DateTime _readTime(Object? v) => DateTime.parse(v as String).toLocal();

  static String _uid(Object? v) {
    final s = v as String;
    if (s.isEmpty || s.length > 64) throw const FormatException('uid');
    return s;
  }

  static String _name(Object? v, int max) {
    final s = (v as String).trim();
    if (s.isEmpty || s.length > max) throw const FormatException('name');
    return s;
  }
}
