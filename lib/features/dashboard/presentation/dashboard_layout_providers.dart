import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/presentation/settings_providers.dart';
import '../domain/dashboard_layout.dart';

/// Home screen layout, stored on the device like the theme.
class DashboardLayoutNotifier extends Notifier<DashboardLayout> {
  static const _key = 'dashboard_layout';

  @override
  DashboardLayout build() =>
      DashboardLayout.decode(ref.watch(sharedPreferencesProvider).getString(_key));

  Future<void> set(DashboardLayout layout) async {
    state = layout;
    final prefs = ref.read(sharedPreferencesProvider);
    if (layout.isStandard) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, layout.encode());
    }
  }

  Future<void> move(int from, int to) => set(state.move(from, to));

  Future<void> toggle(DashboardSection s, {required bool visible}) =>
      set(state.toggle(s, visible: visible));

  Future<void> reset() => set(DashboardLayout.standard);
}

final dashboardLayoutProvider =
    NotifierProvider<DashboardLayoutNotifier, DashboardLayout>(DashboardLayoutNotifier.new);
