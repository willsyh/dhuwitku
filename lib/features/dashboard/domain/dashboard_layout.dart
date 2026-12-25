/// A movable block on the home screen. The greeting header stays on top.
enum DashboardSection {
  assistant,
  balance,
  quickActions,
  badges,
  budgetAlerts,
  shared,
  monthlySummary,
  recent;

  static DashboardSection? fromName(String name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

/// The user's order of home sections and which of them are hidden.
class DashboardLayout {
  DashboardLayout({required List<DashboardSection> order, Set<DashboardSection> hidden = const {}})
      : order = List.unmodifiable(order),
        hidden = Set.unmodifiable(hidden);

  static final standard = DashboardLayout(order: DashboardSection.values);

  final List<DashboardSection> order;
  final Set<DashboardSection> hidden;

  /// Sections to show, in order.
  List<DashboardSection> get visible => [for (final s in order) if (!hidden.contains(s)) s];

  bool isHidden(DashboardSection s) => hidden.contains(s);

  bool get isStandard =>
      hidden.isEmpty && _sameOrder(order, DashboardSection.values);

  /// Moves the section at [from] so it ends up at index [to] of the new order.
  DashboardLayout move(int from, int to) {
    final list = [...order];
    final item = list.removeAt(from);
    list.insert(to.clamp(0, list.length), item);
    return DashboardLayout(order: list, hidden: hidden);
  }

  DashboardLayout toggle(DashboardSection s, {required bool visible}) => DashboardLayout(
        order: order,
        hidden: visible ? ({...hidden}..remove(s)) : {...hidden, s},
      );

  /// e.g. `balance,quickActions,-assistant,recent`; a leading `-` marks a hidden section.
  String encode() => [for (final s in order) hidden.contains(s) ? '-${s.name}' : s.name].join(',');

  /// Reads [encode]'s output. Unknown names are skipped and sections the stored
  /// value doesn't mention (added in a later version) are appended, visible.
  static DashboardLayout decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return standard;
    final order = <DashboardSection>[];
    final hidden = <DashboardSection>{};
    for (final part in raw.split(',')) {
      final token = part.trim();
      final isHidden = token.startsWith('-');
      final s = DashboardSection.fromName(isHidden ? token.substring(1) : token);
      if (s == null || order.contains(s)) continue;
      order.add(s);
      if (isHidden) hidden.add(s);
    }
    for (final s in DashboardSection.values) {
      if (!order.contains(s)) order.add(s);
    }
    return DashboardLayout(order: order, hidden: hidden);
  }

  @override
  bool operator ==(Object other) =>
      other is DashboardLayout &&
      _sameOrder(order, other.order) &&
      hidden.length == other.hidden.length &&
      hidden.containsAll(other.hidden);

  @override
  int get hashCode => Object.hash(Object.hashAll(order), Object.hashAllUnordered(hidden));

  static bool _sameOrder(List<DashboardSection> a, List<DashboardSection> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
