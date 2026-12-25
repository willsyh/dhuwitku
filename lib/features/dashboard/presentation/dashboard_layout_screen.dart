import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/common_widgets.dart';
import '../../../l10n/l10n.dart';
import '../domain/dashboard_layout.dart';
import 'dashboard_layout_providers.dart';

extension DashboardSectionText on DashboardSection {
  String label(AppLocalizations l) => switch (this) {
        DashboardSection.assistant => l.sectionAssistant,
        DashboardSection.balance => l.sectionBalance,
        DashboardSection.quickActions => l.sectionQuickActions,
        DashboardSection.badges => l.badgesTitle,
        DashboardSection.budgetAlerts => l.dashBudgetAlerts,
        DashboardSection.shared => l.sharedTitle,
        DashboardSection.monthlySummary => l.dashMonthlySummary,
        DashboardSection.recent => l.dashRecent,
      };

  /// Extra line for sections that aren't always on screen.
  String? hint(AppLocalizations l) => switch (this) {
        DashboardSection.budgetAlerts => l.sectionBudgetAlertsHint,
        DashboardSection.shared => l.sectionSharedHint,
        _ => null,
      };

  IconData get icon => switch (this) {
        DashboardSection.assistant => Icons.chat_bubble_outline_rounded,
        DashboardSection.balance => Icons.account_balance_wallet_outlined,
        DashboardSection.quickActions => Icons.touch_app_outlined,
        DashboardSection.badges => Icons.military_tech_outlined,
        DashboardSection.budgetAlerts => Icons.notifications_active_outlined,
        DashboardSection.shared => Icons.groups_outlined,
        DashboardSection.monthlySummary => Icons.bar_chart_rounded,
        DashboardSection.recent => Icons.receipt_long_outlined,
      };
}

/// Lets the user reorder the home sections and hide the ones they don't use.
class DashboardLayoutScreen extends ConsumerWidget {
  const DashboardLayoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final layout = ref.watch(dashboardLayoutProvider);
    final notifier = ref.read(dashboardLayoutProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.dashLayout),
        actions: [
          TextButton(
            onPressed: layout.isStandard ? null : notifier.reset,
            child: Text(l.reset),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
            child: Text(
              l.dashLayoutHint,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: notifier.move,
              proxyDecorator: (child, _, _) => Material(
                elevation: 6,
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
                child: child,
              ),
              children: [
                for (final (i, s) in layout.order.indexed)
                  _SectionTile(
                    key: ValueKey(s),
                    index: i,
                    section: s,
                    visible: !layout.isHidden(s),
                    onChanged: (v) => notifier.toggle(s, visible: v),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({
    super.key,
    required this.index,
    required this.section,
    required this.visible,
    required this.onChanged,
  });

  final int index;
  final DashboardSection section;
  final bool visible;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final hint = section.hint(l);
    final muted = theme.colorScheme.onSurfaceVariant;

    // Long-press anywhere on the row, or drag the handle right away.
    return ReorderableDelayedDragStartListener(
      index: index,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 16, right: 4),
        leading: Icon(section.icon, color: visible ? theme.colorScheme.primary : muted),
        title: Text(
          section.label(l),
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: visible ? null : muted,
          ),
        ),
        subtitle: hint == null ? null : Text(hint),
        onTap: () => onChanged(!visible),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(value: visible, onChanged: onChanged),
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(Icons.drag_indicator_rounded, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
