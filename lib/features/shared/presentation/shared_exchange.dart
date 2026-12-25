import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/messenger.dart';
import '../../../l10n/l10n.dart';
import '../domain/shared_file.dart';
import '../domain/shared_models.dart';
import 'shared_group_screen.dart';
import 'shared_providers.dart';

String _fileName(SharedGroup group) {
  final safeName = group.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').toLowerCase();
  final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
  return 'patungan_${safeName.isEmpty ? 'grup' : safeName}_$stamp.json';
}

/// Opens the system share sheet (WhatsApp, Telegram, email...) with the group
/// file attached, so the others can open it in their Dhuwitku.
Future<void> shareSharedGroup(BuildContext context, SharedGroup group) async {
  // Where the share popover points on tablets; ignored on phones.
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
  try {
    final name = _fileName(group);
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(utf8.encode(SharedFileCodec.encode(group)), mimeType: 'application/json'),
      ],
      fileNameOverrides: [name],
      text: l10n.sharedShareText(group.name),
      subject: group.name,
      sharePositionOrigin: origin,
    ));
  } catch (e) {
    showAppSnack(errorMessage(e), kind: SnackKind.error);
  }
}

/// Saves the group file on the phone instead (to send later or keep a copy).
Future<void> exportSharedGroup(SharedGroup group) async {
  try {
    final bytes = utf8.encode(SharedFileCodec.encode(group));
    final uri = await FilePicker.saveFile(
      dialogTitle: l10n.sharedSaveFile,
      fileName: _fileName(group),
      bytes: bytes,
      mimeType: 'application/json',
    );
    if (uri != null) showAppSnack(l10n.sharedFileSaved);
  } catch (e) {
    showAppSnack(errorMessage(e), kind: SnackKind.error);
  }
}

/// Picks a group file from a friend and merges it. A group new to this phone
/// asks who the user is first, then opens.
Future<void> importSharedGroup(BuildContext context, WidgetRef ref) async {
  try {
    final file = await FilePicker.pickFile(dialogTitle: l10n.sharedImportFile);
    if (file == null) return;
    final data = SharedFileCodec.decode(await file.readAsBytes());
    final repo = ref.read(sharedRepositoryProvider);

    String? me;
    if (!await repo.hasGroup(data.uid)) {
      if (!context.mounted) return;
      me = await _pickYourself(context, data);
      if (me == null) return;
    }
    final result = await repo.importFile(data, myMemberUid: me);
    if (result.isNewGroup) {
      showAppSnack(l10n.sharedJoined(data.name));
      if (context.mounted) openSharedGroup(context, data.uid);
    } else {
      showAppSnack(
        result.changed == 0 ? l10n.sharedUpToDate : l10n.sharedImported(result.changed),
        kind: result.changed == 0 ? SnackKind.info : SnackKind.success,
      );
    }
  } catch (e) {
    showAppSnack(errorMessage(e), kind: SnackKind.error);
  }
}

Future<String?> _pickYourself(BuildContext context, SharedGroupFile data) =>
    showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.sharedWhoAreYou),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(context.l10n.sharedWhoAreYouHint(data.name)),
          ),
          for (final m in data.members)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, m.uid),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: [
                  CircleAvatar(radius: 16, child: Text(m.name.characters.first.toUpperCase())),
                  const SizedBox(width: 12),
                  Expanded(child: Text(m.name, style: const TextStyle(fontSize: 16))),
                ],
              ),
            ),
        ],
      ),
    );
