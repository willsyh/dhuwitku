import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/messenger.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../l10n/l10n.dart';
import '../../settings/presentation/settings_providers.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import 'shared_exchange.dart';
import 'shared_group_screen.dart';
import 'shared_providers.dart';

/// All Patungan groups on this phone.
class SharedGroupsScreen extends ConsumerWidget {
  const SharedGroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final async = ref.watch(sharedGroupsProvider);
    final money = ref.watch(moneyFormatterProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.sharedTitle),
        actions: [
          IconButton(
            tooltip: l.sharedImportFile,
            onPressed: () => importSharedGroup(context, ref),
            icon: const Icon(Icons.file_open_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCreateGroupSheet(context),
        icon: const Icon(Icons.group_add_outlined),
        label: Text(l.sharedNewGroup),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (groups) => groups.isEmpty
            ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 100),
                children: [
                  EmptyState(
                    icon: Icons.groups_outlined,
                    title: l.sharedEmptyTitle,
                    message: l.sharedEmptyMessage,
                  ),
                  const SizedBox(height: 8),
                  _HowItWorks(),
                  const SizedBox(height: 16),
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: () => importSharedGroup(context, ref),
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(l.sharedJoinFromFile),
                    ),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  for (final g in groups)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SharedGroupCard(group: g, money: money.format),
                    ),
                ],
              ),
      ),
    );
  }
}

/// One group with this phone's user's standing; opens the group.
class SharedGroupCard extends StatelessWidget {
  const SharedGroupCard({super.key, required this.group, required this.money});
  final SharedGroup group;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final balance = group.myBalance;
    final color = balance > 0
        ? AppColors.income
        : balance < 0
        ? AppColors.expense
        : theme.colorScheme.onSurfaceVariant;
    return AppCard(
      onTap: () => openSharedGroup(context, group.uid),
      child: Row(
        children: [
          CategoryAvatar(icon: Icons.groups_rounded, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(group.name,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  group.members.map((m) => m.name).join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  group.myStatus(l, money),
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.14),
                child: Text('$n',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(text)),
            ],
          ),
        );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.sharedHowTitle, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          step(1, l.sharedHow1),
          step(2, l.sharedHow2),
          step(3, l.sharedHow3),
        ],
      ),
    );
  }
}

Future<void> showCreateGroupSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CreateGroupSheet(),
    );

class _CreateGroupSheet extends ConsumerStatefulWidget {
  const _CreateGroupSheet();

  @override
  ConsumerState<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends ConsumerState<_CreateGroupSheet> {
  final _name = TextEditingController();
  final _me = TextEditingController();
  final _others = [TextEditingController()];
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _me, ..._others]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final uid = await ref.read(sharedRepositoryProvider).createGroup(
            name: _name.text,
            myName: _me.text,
            otherNames: [for (final c in _others) c.text],
          );
      if (!mounted) return;
      Navigator.pop(context);
      showAppSnack(l10n.sharedGroupCreated);
      openSharedGroup(context, uid);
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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.sharedNewGroup, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: l.sharedGroupName,
                hintText: l.sharedGroupNameHint,
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _me,
              maxLength: 30,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: l.sharedYourName, counterText: ''),
            ),
            const SizedBox(height: 12),
            for (final (i, c) in _others.indexed) ...[
              TextField(
                controller: c,
                maxLength: 30,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: l.sharedFriendName(i + 1),
                  counterText: '',
                  suffixIcon: _others.length > 1
                      ? IconButton(
                          tooltip: l.delete,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() => _others.removeAt(i).dispose()),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_others.length + 1 < SharedRepository.maxMembers)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _others.add(TextEditingController())),
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: Text(l.sharedAddMember),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(l.sharedCreate),
            ),
          ],
        ),
      ),
    );
  }
}
