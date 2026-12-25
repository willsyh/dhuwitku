import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme/festive_theme.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/utils/messenger.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../l10n/l10n.dart';
import '../../categories/presentation/category_providers.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../data/backup_service.dart';
import '../data/settings_repository.dart';
import '../data/demo_data.dart';
import '../domain/csv_builder.dart';
import '../domain/currency.dart';
import 'settings_providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      showAppSnack(errorMessage(e), kind: SnackKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _stamp => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

  // ---- Theme & currency ----------------------------------------------------

  Future<void> _chooseTheme() async {
    final current = ref.read(themeModeProvider);
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.theme),
        children: [
          RadioGroup<ThemeMode>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              children: [
                RadioListTile(value: ThemeMode.system, title: Text(context.l10n.themeSystem)),
                RadioListTile(value: ThemeMode.light, title: Text(context.l10n.themeLight)),
                RadioListTile(value: ThemeMode.dark, title: Text(context.l10n.themeDark)),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked != null) await ref.read(themeModeProvider.notifier).set(picked);
  }

  Future<void> _chooseFestive() async {
    final current = ref.read(festiveThemeProvider);
    final picked = await showDialog<FestiveTheme>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.festiveTheme),
        children: [
          RadioGroup<FestiveTheme>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              children: [
                for (final t in FestiveTheme.values)
                  RadioListTile(
                    value: t,
                    title: Text(t.label),
                    secondary: CircleAvatar(
                      radius: 16,
                      backgroundColor: t.primary,
                      child: Icon(t.icon, size: 18, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked != null) await ref.read(festiveThemeProvider.notifier).set(picked);
  }

  Future<void> _chooseLanguage() async {
    final current = ref.read(languageProvider);
    final picked = await showDialog<AppLanguage>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.language),
        children: [
          RadioGroup<AppLanguage>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              children: [
                for (final lang in AppLanguage.values)
                  RadioListTile(value: lang, title: Text(lang.nativeName)),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked != null) await ref.read(languageProvider.notifier).set(picked);
  }

  Future<void> _chooseNavLabel() async {
    final current = ref.read(navLabelStyleProvider);
    final picked = await showDialog<NavLabelStyle>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.navLabel),
        children: [
          RadioGroup<NavLabelStyle>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              children: [
                for (final style in NavLabelStyle.values)
                  RadioListTile(value: style, title: Text(_navLabelName(context, style))),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked != null) await ref.read(navLabelStyleProvider.notifier).set(picked);
  }

  static String _navLabelName(BuildContext context, NavLabelStyle style) => switch (style) {
        NavLabelStyle.beside => context.l10n.navLabelBeside,
        NavLabelStyle.below => context.l10n.navLabelBelow,
      };

  Future<void> _chooseCurrency(CurrencyOption current) async {
    final picked = await showDialog<CurrencyOption>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.currency),
        children: [
          RadioGroup<String>(
            groupValue: current.code,
            onChanged: (code) => Navigator.pop(context, currencyFor(code)),
            child: Column(
              children: [
                for (final c in currencyOptions)
                  RadioListTile(value: c.code, title: Text('${c.name} (${c.symbol})')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Text(context.l10n.currencyNote, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
    if (picked == null) return;
    await _run(() => ref
        .read(settingsRepositoryProvider)
        .set(SettingsRepository.currencyKey, picked.code));
  }

  // ---- Data ---------------------------------------------------------------

  Future<void> _exportCsv() => _run(() async {
        final txs = await ref.read(transactionRepositoryProvider).getAll();
        if (txs.isEmpty) {
          showAppSnack(l10n.nothingToExport, kind: SnackKind.info);
          return;
        }
        // BOM so Excel opens the file as UTF-8.
        final bytes = utf8.encode('﻿${CsvBuilder.build(txs)}');
        final uri = await FilePicker.saveFile(
          dialogTitle: l10n.saveCsv,
          fileName: 'dhuwitku_transaksi_$_stamp.csv',
          bytes: bytes,
          mimeType: 'text/csv',
        );
        if (uri != null) showAppSnack(l10n.csvExported(txs.length));
      });

  Future<void> _backup() => _run(() async {
        final bytes = await const BackupService().createBackup(ref.read(databaseProvider));
        final uri = await FilePicker.saveFile(
          dialogTitle: l10n.saveBackup,
          fileName: 'dhuwitku_cadangan_$_stamp.sqlite',
          bytes: bytes,
          mimeType: 'application/octet-stream',
        );
        if (uri != null) showAppSnack(l10n.backupSaved);
      });

  Future<void> _restore() async {
    final ok = await _confirm(
      title: context.l10n.restoreQ,
      message: context.l10n.restoreBody,
      action: context.l10n.pickFile,
    );
    if (!ok) return;
    await _run(() async {
      final file = await FilePicker.pickFile(dialogTitle: l10n.pickBackupFile);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      try {
        await const BackupService().restore(bytes, ref.read(databaseProvider));
      } finally {
        // Reopen the database (restored or untouched); every screen reloads.
        ref.invalidate(databaseProvider);
      }
      showAppSnack(l10n.restoreDone);
    });
  }

  Future<void> _loadDemo() async {
    final ok = await _confirm(
      title: context.l10n.loadDemoQ,
      message: context.l10n.loadDemoBody,
      action: context.l10n.loadDemoAction,
      destructive: false,
    );
    if (!ok) return;
    await _run(() async {
      final categories = await ref.read(categoryRepositoryProvider).getAll();
      final drafts = DemoData.build(categories);
      await ref.read(transactionRepositoryProvider).addAll(drafts, isDemo: true);
      showAppSnack(l10n.demoAdded(drafts.length));
    });
  }

  Future<void> _removeDemo() => _run(() async {
        final n = await ref.read(transactionRepositoryProvider).deleteDemoData();
        showAppSnack(l10n.demoRemoved(n));
      });

  Future<void> _clearAll() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(context.l10n.clearAllQ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.clearAllBody(context.l10n.confirmWord)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: context.l10n.confirmWord),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                minimumSize: const Size(64, 40),
              ),
              onPressed: controller.text.trim().toUpperCase() ==
                      context.l10n.confirmWord.toUpperCase()
                  ? () => Navigator.pop(context, true)
                  : null,
              child: Text(context.l10n.deleteAll),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (ok != true) return;
    await _run(() async {
      await ref.read(databaseProvider).resetAllData();
      showAppSnack(l10n.allDataCleared);
    });
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
    bool destructive = true,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: destructive ? Theme.of(context).colorScheme.error : null,
              minimumSize: const Size(64, 40),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  // ---- UI -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final festive = ref.watch(festiveThemeProvider);
    final currency = ref.watch(currencyProvider).value ?? currencyOptions.first;
    final hasDemo = ref.watch(hasDemoDataProvider);
    final language = ref.watch(languageProvider);
    final navLabel = ref.watch(navLabelStyleProvider);
    final l = context.l10n;

    final themeLabel = switch (themeMode) {
      ThemeMode.system => l.themeSystem,
      ThemeMode.light => l.themeLight,
      ThemeMode.dark => l.themeDark,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(l.navSettings),
        bottom: _busy
            ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator())
            : null,
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          children: [
            _Group(title: l.appearance, children: [
              _Item(Icons.translate_rounded, l.language,
                  subtitle: language.nativeName, onTap: _chooseLanguage),
              _Item(Icons.palette_outlined, l.theme, subtitle: themeLabel, onTap: _chooseTheme),
              _Item(Icons.celebration_outlined, l.festiveTheme,
                  subtitle: festive.label, onTap: _chooseFestive),
              _Item(Icons.short_text_rounded, l.navLabel,
                  subtitle: _navLabelName(context, navLabel), onTap: _chooseNavLabel),
              _Item(Icons.dashboard_customize_outlined, l.dashLayout,
                  subtitle: l.dashLayoutSubtitle,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.dashboardLayout)),
              _Item(Icons.payments_outlined, l.currency,
                  subtitle: '${currency.code} (${currency.symbol})', onTap: () => _chooseCurrency(currency)),
            ]),
            _Group(title: l.manage, children: [
              _Item(Icons.groups_outlined, l.sharedTitle,
                  subtitle: l.sharedSubtitle,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.shared)),
              _Item(Icons.category_outlined, l.category,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.categories)),
              _Item(Icons.flag_outlined, l.budgets,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.budgets)),
            ]),
            _Group(title: l.data, children: [
              _Item(Icons.table_view_outlined, l.exportCsv, onTap: _exportCsv),
              _Item(Icons.backup_outlined, l.backupDatabase, onTap: _backup),
              _Item(Icons.settings_backup_restore_rounded, l.restoreFromBackup, onTap: _restore),
            ]),
            _Group(title: l.demoMode, children: [
              if (hasDemo)
                _Item(Icons.science_outlined, l.removeDemo,
                    subtitle: l.removeDemoHint, onTap: _removeDemo)
              else
                _Item(Icons.science_outlined, l.loadDemo,
                    subtitle: l.loadDemoHint, onTap: _loadDemo),
            ]),
            _Group(title: l.dangerZone, children: [
              _Item(Icons.delete_forever_outlined, l.clearAllData,
                  destructive: true, onTap: _clearAll),
            ]),
            _Group(title: l.about, children: [
              _Item(Icons.account_balance_wallet_outlined, l.aboutApp,
                  subtitle: l.appTagline,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.about)),
              _Item(Icons.info_outline_rounded, l.appVersion, subtitle: AppInfo.version),
              _Item(Icons.cloud_off_outlined, l.storage, subtitle: l.storageHint),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text(title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    )),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.title, {this.subtitle, this.onTap, this.destructive = false});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? Theme.of(context).colorScheme.error : null;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
