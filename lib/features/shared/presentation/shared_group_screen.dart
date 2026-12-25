import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/messenger.dart';
import '../../../core/widgets/amount_input_formatter.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../l10n/l10n.dart';
import '../../settings/presentation/settings_providers.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import 'shared_exchange.dart';
import 'shared_providers.dart';

void openSharedGroup(BuildContext context, String uid) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => SharedGroupScreen(groupUid: uid)),
    );

/// One group: who owes whom, what each member paid, and every record.
class SharedGroupScreen extends ConsumerWidget {
  const SharedGroupScreen({super.key, required this.groupUid});
  final String groupUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final async = ref.watch(sharedGroupProvider(groupUid));
    final money = ref.watch(moneyFormatterProvider).format;
    final group = async.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(group?.name ?? l.sharedTitle),
        actions: [
          if (group != null) ...[
            Builder(
              builder: (context) => IconButton(
                tooltip: l.sharedSendFile,
                onPressed: () => shareSharedGroup(context, group),
                icon: const Icon(Icons.share_rounded),
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'import' => importSharedGroup(context, ref),
                'save' => exportSharedGroup(group),
                'member' => _addMember(context, ref, group),
                _ => _deleteGroup(context, ref, group),
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'import', child: Text(l.sharedImportFile)),
                PopupMenuItem(value: 'save', child: Text(l.sharedSaveFile)),
                PopupMenuItem(value: 'member', child: Text(l.sharedAddMember)),
                PopupMenuItem(value: 'delete', child: Text(l.sharedDeleteGroup)),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: group == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showSharedExpenseSheet(context, group),
              icon: const Icon(Icons.add_rounded),
              label: Text(l.sharedAddExpense),
            ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (group) {
          if (group == null) return const SizedBox.shrink(); // deleted; popping
          final entries = group.activeEntries;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              _DebtsCard(group: group, money: money),
              const SizedBox(height: 12),
              _SyncHint(group: group),
              const SizedBox(height: 20),
              SectionHeader(title: l.sharedMembers),
              _MembersCard(group: group, money: money),
              const SizedBox(height: 20),
              SectionHeader(title: l.sharedHistory),
              if (entries.isEmpty)
                AppCard(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: l.sharedNoEntries,
                    message: l.sharedNoEntriesHint,
                  ),
                )
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      for (final e in entries)
                        _EntryTile(group: group, entry: e, money: money),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addMember(BuildContext context, WidgetRef ref, SharedGroup group) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _TextDialog(
        title: context.l10n.sharedAddMember,
        label: context.l10n.sharedMemberName,
        maxLength: 30,
      ),
    );
    if (name == null) return;
    try {
      await ref.read(sharedRepositoryProvider).addMember(group.uid, name);
    } catch (e) {
      showAppSnack(errorMessage(e), kind: SnackKind.error);
    }
  }

  Future<void> _deleteGroup(BuildContext context, WidgetRef ref, SharedGroup group) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.sharedDeleteGroupQ(group.name)),
        content: Text(context.l10n.sharedDeleteGroupBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Navigator.pop(context);
    await ref.read(sharedRepositoryProvider).deleteGroup(group.uid);
  }
}

class _DebtsCard extends StatelessWidget {
  const _DebtsCard({required this.group, required this.money});
  final SharedGroup group;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final debts = group.debts;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.sharedWhoPaysWhom, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (debts.isEmpty)
            Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: AppColors.income),
                const SizedBox(width: 8),
                Expanded(child: Text(l.sharedAllSettled)),
              ],
            )
          else
            for (final d in debts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      d.from == group.myMemberUid
                          ? Icons.north_east_rounded
                          : d.to == group.myMemberUid
                          ? Icons.south_west_rounded
                          : Icons.swap_horiz_rounded,
                      size: 20,
                      color: d.from == group.myMemberUid
                          ? AppColors.expense
                          : d.to == group.myMemberUid
                          ? AppColors.income
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(group.debtLine(l, d, money),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () => showSettleDialog(context, group, d),
                      child: Text(l.sharedSettle),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Reminds that the others only see changes once they get the file.
class _SyncHint extends StatelessWidget {
  const _SyncHint({required this.group});
  final SharedGroup group;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return AppCard(
      color: theme.colorScheme.primary.withValues(alpha: 0.08),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: [
          Icon(Icons.sync_rounded, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(l.sharedSyncHint, style: theme.textTheme.bodySmall)),
          TextButton(
            onPressed: () => shareSharedGroup(context, group),
            child: Text(l.sharedSend),
          ),
        ],
      ),
    );
  }
}

class _MembersCard extends StatelessWidget {
  const _MembersCard({required this.group, required this.money});
  final SharedGroup group;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final balances = group.balances;
    final entries = group.activeEntries;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final m in group.members)
            Builder(builder: (context) {
              final t = SharedLedger.totals(m.uid, entries);
              final b = balances[m.uid] ?? 0;
              final isMe = m.uid == group.myMemberUid;
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primary.withValues(alpha: isMe ? 0.2 : 0.1),
                  child: Text(m.name.characters.first.toUpperCase()),
                ),
                title: Text(isMe ? l.sharedMemberMe(m.name) : m.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(l.sharedPaidShare(money(t.paid), money(t.share))),
                trailing: Text(
                  b == 0 ? l.sharedSettledShort : (b > 0 ? '+' : '-') + money(b.abs()),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabularFigures,
                    color: b > 0
                        ? AppColors.income
                        : b < 0
                        ? AppColors.expense
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.group, required this.entry, required this.money});
  final SharedGroup group;
  final SharedEntry entry;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final e = entry;
    final myShare = e.splits[group.myMemberUid];
    final title = e.isSettlement
        ? l.sharedSettlementTitle(group.who(l, e.paidBy), group.who(l, e.receiver))
        : (e.title ?? l.sharedUntitled);
    final date = DateFormats.date.format(e.date);
    final showShare = !e.isSettlement && myShare != null && myShare > 0;
    final subtitle = [
      if (e.isSettlement) date else '${l.sharedPaidBy(group.who(l, e.paidBy))} · $date',
      if (showShare) l.sharedYourShare(money(myShare)),
    ].join('\n');
    return ListTile(
      onTap: () => _showEntryDetail(context, group, e),
      isThreeLine: showShare,
      leading: CategoryAvatar(
        icon: e.isSettlement ? Icons.handshake_outlined : Icons.receipt_long_rounded,
        color: e.isSettlement ? AppColors.income : theme.colorScheme.primary,
        size: 40,
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Text(money(e.amount),
          style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabularFigures)),
    );
  }
}

Future<void> _showEntryDetail(BuildContext context, SharedGroup group, SharedEntry e) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => Consumer(builder: (context, ref, _) {
        final l = context.l10n;
        final theme = Theme.of(context);
        final money = ref.watch(moneyFormatterProvider).format;
        Widget row(String label, String value) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label,
                        style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                  ),
                  Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            );
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                e.isSettlement
                    ? l.sharedSettlementTitle(group.who(l, e.paidBy), group.who(l, e.receiver))
                    : (e.title ?? l.sharedUntitled),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(money(e.amount),
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              row(l.transactionDate, DateFormats.date.format(e.date)),
              if (!e.isSettlement) ...[
                row(l.sharedPaidByLabel, group.who(l, e.paidBy)),
                const Divider(height: 24),
                Text(l.sharedSplit, style: theme.textTheme.labelLarge),
                for (final s in e.splits.entries) row(group.who(l, s.key), money(s.value)),
              ],
              const Divider(height: 24),
              Text(
                l.sharedRecordedBy(group.who(l, e.createdBy)),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: Text(context.l10n.sharedDeleteEntryQ),
                            content: Text(context.l10n.sharedDeleteEntryBody),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(context, false),
                                  child: Text(context.l10n.cancel)),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: Theme.of(context).colorScheme.error),
                                onPressed: () => Navigator.pop(context, true),
                                child: Text(context.l10n.delete),
                              ),
                            ],
                          ),
                        );
                        if (ok != true || !context.mounted) return;
                        Navigator.pop(context);
                        await ref.read(sharedRepositoryProvider).deleteEntry(group.uid, e);
                        showAppSnack(l10n.sharedEntryDeleted);
                      },
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(l.delete),
                    ),
                  ),
                  if (!e.isSettlement) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          showSharedExpenseSheet(context, group, initial: e);
                        },
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(l.edit),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      }),
    );

// ---- Settle up ------------------------------------------------------------------

/// Records that [debt]'s payer paid it back (the amount can be lowered for a
/// partial payment).
Future<void> showSettleDialog(BuildContext context, SharedGroup group, Debt debt) =>
    showDialog<void>(
      context: context,
      builder: (_) => _SettleDialog(group: group, debt: debt),
    );

class _SettleDialog extends ConsumerStatefulWidget {
  const _SettleDialog({required this.group, required this.debt});
  final SharedGroup group;
  final Debt debt;

  @override
  ConsumerState<_SettleDialog> createState() => _SettleDialogState();
}

class _SettleDialogState extends ConsumerState<_SettleDialog> {
  late final _amount = TextEditingController(text: groupDigits(widget.debt.amount));
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = parseGroupedDigits(_amount.text);
    final g = widget.group;
    try {
      await ref.read(sharedRepositoryProvider).saveEntry(
            g,
            SharedEntry(
              uid: newSharedUid(),
              kind: SharedEntryKind.settlement,
              amount: value,
              paidBy: widget.debt.from,
              splits: {widget.debt.to: value},
              date: DateTime.now(),
              createdBy: g.myMemberUid,
              updatedAt: DateTime.now(),
            ),
          );
      if (!mounted) return;
      Navigator.pop(context);
      showAppSnack(l10n.sharedSettled);
    } on SharedException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final g = widget.group;
    return AlertDialog(
      title: Text(l.sharedSettleTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.sharedSettlementTitle(g.who(l, widget.debt.from), g.who(l, widget.debt.to))),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [GroupedDigitsFormatter()],
            decoration: InputDecoration(
              prefixText: '${ref.watch(moneyFormatterProvider).symbol} ',
              errorText: _error,
              helperText: l.sharedSettlePartialHint,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: _save, child: Text(l.save)),
      ],
    );
  }
}

// ---- Expense form ---------------------------------------------------------------

Future<void> showSharedExpenseSheet(
  BuildContext context,
  SharedGroup group, {
  SharedEntry? initial,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ExpenseSheet(group: group, initial: initial),
    );

enum _SplitMode { equal, custom }

class _ExpenseSheet extends ConsumerStatefulWidget {
  const _ExpenseSheet({required this.group, this.initial});
  final SharedGroup group;
  final SharedEntry? initial;

  @override
  ConsumerState<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<_ExpenseSheet> {
  SharedGroup get g => widget.group;
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _amount = TextEditingController(
      text: widget.initial == null ? '' : groupDigits(widget.initial!.amount));
  late String _paidBy = widget.initial?.paidBy ?? g.myMemberUid;
  late DateTime _date = widget.initial?.date ?? DateTime.now();
  late Set<String> _included = widget.initial?.splits.keys.toSet() ??
      g.members.map((m) => m.uid).toSet();
  late _SplitMode _mode = _initialMode();
  late final Map<String, TextEditingController> _custom = {
    for (final m in g.members)
      m.uid: TextEditingController(
          text: _mode == _SplitMode.custom && (widget.initial?.splits[m.uid] ?? 0) > 0
              ? groupDigits(widget.initial!.splits[m.uid]!)
              : ''),
  };
  String? _error;
  bool _saving = false;

  _SplitMode _initialMode() {
    final e = widget.initial;
    if (e == null) return _SplitMode.equal;
    final equal = SharedLedger.splitEqually(e.amount, [
      for (final m in g.members)
        if (e.splits.containsKey(m.uid)) m.uid,
    ]);
    final same = equal.length == e.splits.length &&
        equal.entries.every((x) => e.splits[x.key] == x.value);
    return same ? _SplitMode.equal : _SplitMode.custom;
  }

  @override
  void dispose() {
    for (final c in [_title, _amount, ..._custom.values]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _total => parseGroupedDigits(_amount.text);

  Map<String, int> get _splits => switch (_mode) {
        _SplitMode.equal => SharedLedger.splitEqually(
            _total, [for (final m in g.members) if (_included.contains(m.uid)) m.uid]),
        _SplitMode.custom => {
            for (final e in _custom.entries)
              if (parseGroupedDigits(e.value.text) > 0) e.key: parseGroupedDigits(e.value.text),
          },
      };

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = DateTime(picked.year, picked.month, picked.day, 12));
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final now = DateTime.now();
      await ref.read(sharedRepositoryProvider).saveEntry(
            g,
            SharedEntry(
              uid: widget.initial?.uid ?? newSharedUid(),
              kind: SharedEntryKind.expense,
              title: _title.text.trim().isEmpty ? null : _title.text.trim(),
              amount: _total,
              paidBy: _paidBy,
              splits: _splits,
              date: _date,
              createdBy: widget.initial?.createdBy ?? g.myMemberUid,
              updatedAt: now,
            ),
          );
      if (!mounted) return;
      Navigator.pop(context);
      showAppSnack(l10n.sharedEntrySaved);
    } on SharedException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      showAppSnack(errorMessage(e), kind: SnackKind.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final total = _total;
    final splits = _splits;
    final assigned = splits.values.fold(0, (a, b) => a + b);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.initial == null ? l.sharedAddExpense : l.sharedEditExpense,
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.sharedExpenseTitle,
                hintText: l.sharedExpenseTitleHint,
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              autofocus: widget.initial == null,
              keyboardType: TextInputType.number,
              inputFormatters: [GroupedDigitsFormatter()],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l.amount,
                prefixText: '${money.symbol} ',
                hintText: '0',
              ),
            ),
            const SizedBox(height: 16),
            Text(l.sharedPaidByLabel, style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final m in g.members)
                  ChoiceChip(
                    label: Text(g.who(l, m.uid)),
                    selected: _paidBy == m.uid,
                    onSelected: (_) => setState(() => _paidBy = m.uid),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Text(l.sharedSplit, style: theme.textTheme.labelLarge)),
                SegmentedButton<_SplitMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: _SplitMode.equal, label: Text(l.sharedSplitEqual)),
                    ButtonSegment(value: _SplitMode.custom, label: Text(l.sharedSplitCustom)),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_mode == _SplitMode.equal) ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final m in g.members)
                    FilterChip(
                      label: Text(g.who(l, m.uid)),
                      selected: _included.contains(m.uid),
                      onSelected: (v) => setState(() {
                        _included = v ? {..._included, m.uid} : ({..._included}..remove(m.uid));
                      }),
                    ),
                ],
              ),
              if (_included.isNotEmpty && total > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l.sharedPerPerson(money.format(total ~/ _included.length)),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ] else ...[
              for (final m in g.members)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: _custom[m.uid],
                    keyboardType: TextInputType.number,
                    inputFormatters: [GroupedDigitsFormatter()],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: g.who(l, m.uid),
                      prefixText: '${money.symbol} ',
                      hintText: '0',
                      isDense: true,
                    ),
                  ),
                ),
              Text(
                total - assigned == 0
                    ? l.sharedSplitBalanced
                    : l.sharedSplitLeft(money.format(total - assigned)),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: total - assigned == 0 ? AppColors.income : theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(DateFormats.date.format(_date)),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving || total <= 0 || total > AppLimits.maxAmount ? null : _save,
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.label, required this.maxLength});
  final String title;
  final String label;
  final int maxLength;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: widget.maxLength,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: widget.label, counterText: ''),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text),
            child: Text(context.l10n.save),
          ),
        ],
      );
}
