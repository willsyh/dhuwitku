// Drift column checks reference their own getter by design.
// ignore_for_file: recursive_getters

import 'package:drift/drift.dart';

// Monetary amounts are whole Rupiah stored as INTEGER to avoid floating-point
// rounding. Types are stored as 'expense' / 'income'.

@DataClassName('CategoryRow')
@TableIndex(name: 'idx_categories_type', columns: {#type})
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  TextColumn get icon => text()();
  IntColumn get color => integer()();
  TextColumn get type => text().check(type.isIn(const ['expense', 'income']))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {name, type},
      ];
}

@DataClassName('TransactionRow')
@TableIndex(name: 'idx_transactions_date', columns: {#transactionDate})
@TableIndex(name: 'idx_transactions_category', columns: {#categoryId})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => text().check(type.isIn(const ['expense', 'income']))();
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();

  /// RESTRICT: a category can only be removed after its transactions have been
  /// moved elsewhere (handled in CategoryRepository.delete).
  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.restrict)();
  TextColumn get description => text().nullable().withLength(max: 200)();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get paymentMethod => text().nullable().withLength(max: 40)();

  /// Rows created by the optional demo mode, so they can be removed in one go.
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// A budget applies from its month onward until a later row for the same
/// category replaces it. `category_id` NULL means the overall monthly budget.
/// An amount of 0 switches the budget off from that month on.
@DataClassName('BudgetRow')
class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.cascade)();
  IntColumn get amount => integer().check(amount.isBiggerOrEqualValue(0))();
  IntColumn get month => integer().check(month.isBetweenValues(1, 12))();
  IntColumn get year => integer().check(year.isBetweenValues(2000, 2100))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {categoryId, month, year},
      ];
}

@DataClassName('AppSettingRow')
class AppSettings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get settingKey => text().unique()();
  TextColumn get settingValue => text()();
}

// ---- Patungan (shared expenses between people, e.g. roommates) -------------
// Rows carry a random `uid` so two phones can exchange a group file and merge
// it: the newest `updatedAt` wins, and deletions are kept as `deleted` rows so
// they reach the other phone too.

@DataClassName('SharedGroupRow')
class SharedGroups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get uid => text().unique()();
  TextColumn get name => text().withLength(min: 1, max: 40)();

  /// Which member is the person using this phone.
  TextColumn get myMemberUid => text()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DataClassName('SharedMemberRow')
@TableIndex(name: 'idx_shared_members_group', columns: {#groupUid})
class SharedMembers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get uid => text().unique()();
  TextColumn get groupUid =>
      text().references(SharedGroups, #uid, onDelete: KeyAction.cascade)();
  TextColumn get name => text().withLength(min: 1, max: 30)();
  DateTimeColumn get updatedAt => dateTime()();
}

@DataClassName('SharedEntryRow')
@TableIndex(name: 'idx_shared_entries_group', columns: {#groupUid})
class SharedEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get uid => text().unique()();
  TextColumn get groupUid =>
      text().references(SharedGroups, #uid, onDelete: KeyAction.cascade)();

  /// 'expense' (someone paid for several people) or 'settlement' (one person
  /// paid another back).
  TextColumn get kind => text().check(kind.isIn(const ['expense', 'settlement']))();
  TextColumn get title => text().nullable().withLength(max: 60)();
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();
  TextColumn get paidByUid => text()();

  /// JSON object: member uid -> that member's share, summing to [amount].
  TextColumn get splits => text()();
  DateTimeColumn get entryDate => dateTime()();
  TextColumn get createdByUid => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
}
