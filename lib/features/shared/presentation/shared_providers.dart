import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_provider.dart';
import '../../../l10n/l10n.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';

final sharedRepositoryProvider = Provider((ref) => SharedRepository(ref.watch(databaseProvider)));

final sharedGroupsProvider = StreamProvider<List<SharedGroup>>(
    (ref) => ref.watch(sharedRepositoryProvider).watchGroups());

final sharedGroupProvider = StreamProvider.family<SharedGroup?, String>(
    (ref, uid) => ref.watch(sharedRepositoryProvider).watchGroup(uid));

extension SharedGroupText on SharedGroup {
  /// "Kamu" for this phone's user, otherwise the member's name.
  String who(AppLocalizations l, String uid) => uid == myMemberUid ? l.sharedYou : nameOf(uid);

  /// One line about a debt from this phone's user's point of view.
  String debtLine(AppLocalizations l, Debt d, String Function(int) money) {
    if (d.from == myMemberUid) return l.sharedYouOwe(money(d.amount), nameOf(d.to));
    if (d.to == myMemberUid) return l.sharedOwesYou(nameOf(d.from), money(d.amount));
    return l.sharedOwes(nameOf(d.from), money(d.amount), nameOf(d.to));
  }

  /// Short status of this phone's user in the group.
  String myStatus(AppLocalizations l, String Function(int) money) {
    final b = myBalance;
    if (b > 0) return l.sharedStatusOwed(money(b));
    if (b < 0) return l.sharedStatusOwe(money(-b));
    return l.sharedStatusSettled;
  }
}
