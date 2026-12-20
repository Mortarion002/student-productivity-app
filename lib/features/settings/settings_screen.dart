import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/routes.dart';
import '../../core/backup/backup_service.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../ui/widgets.dart';
import '../info/info_screens.dart';

final backupServiceProvider = Provider((ref) => BackupService(
    ref.watch(databaseProvider), ref.watch(fileStoreProvider),
    clock: ref.watch(clockProvider)));

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  void _toast(String m) => showAppSnackBar(context, m, aboveNav: false);

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } on BackupException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backup() => _run(() async {
        final box = context.findRenderObject() as RenderBox?;
        final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
        final dir = await getTemporaryDirectory();
        final file = await ref.read(backupServiceProvider).export(dir);
        await SharePlus.instance.share(ShareParams(
          files: [XFile(file.path, mimeType: 'application/zip')],
          subject: 'Student Planner backup',
          sharePositionOrigin: origin,
        ));
      });

  Future<void> _restore() => _run(() async {
        final picked = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
        final f = picked?.files.single;
        if (f == null) return;
        final bytes = f.bytes ?? (f.path == null ? null : await File(f.path!).readAsBytes());
        if (bytes == null) return;
        final svc = ref.read(backupServiceProvider);
        final contents = svc.read(bytes);
        if (!mounted) return;
        final s = contents.summary;
        final when = s.exportedAt == null ? '' : ' from ${DateFormat('d MMM y, h:mm a').format(s.exportedAt!)}';
        final ok = await confirmSimple(context,
            title: 'Restore backup?',
            message: 'This backup$when has ${s.tasks} tasks, ${s.notes} notes, ${s.expenses} expenses and ${s.images} images.\n\n'
                'Restoring replaces everything currently in the app.',
            confirm: 'Restore');
        if (!ok) return;
        await svc.restore(contents);
        _toast('Backup restored');
      });

  Future<void> _importExpenses() => _run(() async {
        final text = await _askForJson();
        if (text == null || text.trim().isEmpty) return;
        final svc = ref.read(backupServiceProvider);
        final parsed = svc.parseExpenseJson(text);
        if (!mounted) return;
        final choice = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Import ${parsed.items.length} expenses?'),
            content: Text([
              if (parsed.skipped > 0) '${parsed.skipped} entries couldn\'t be read and will be skipped.',
              'Append adds them to your current expenses (duplicates are skipped). Replace deletes your current expenses first.',
            ].join('\n\n')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, 'cancel'),
                  style: TextButton.styleFrom(foregroundColor: ctx.colors.ink),
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, 'replace'),
                  style: TextButton.styleFrom(foregroundColor: ctx.colors.danger),
                  child: const Text('Replace')),
              TextButton(onPressed: () => Navigator.pop(ctx, 'append'), child: const Text('Append')),
            ],
          ),
        );
        if (choice == 'append') {
          final n = await svc.appendExpenses(parsed.items);
          _toast('Added $n expenses');
        } else if (choice == 'replace') {
          await svc.replaceExpenses(parsed.items);
          _toast('Replaced with ${parsed.items.length} expenses');
        }
      });

  /// Lets the user pick a .json file or paste JSON text.
  Future<String?> _askForJson() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import expenses JSON'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Choose an exported file, or paste the JSON below.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Choose file'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
              onPressed: () async {
                final picked = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
                final f = picked?.files.single;
                if (f == null) return;
                final bytes = f.bytes ?? (f.path == null ? null : await File(f.path!).readAsBytes());
                if (bytes != null && ctx.mounted) Navigator.pop(ctx, utf8.decode(bytes, allowMalformed: true));
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(hintText: '[{"amount": 120, "category": "Food", ...}]'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(foregroundColor: ctx.colors.ink),
              child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Continue')),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _clear(String what) async {
    final ok = await confirmTyped(context,
        title: 'Clear all $what?', message: 'This permanently deletes every $what item. It can\'t be undone.');
    if (!ok) return;
    await _run(() async {
      switch (what) {
        case 'expense':
          await ref.read(expenseRepositoryProvider).clear();
        case 'task':
          await ref.read(taskRepositoryProvider).clear();
        case 'note':
          await ref.read(noteRepositoryProvider).clear();
      }
      _toast('Cleared');
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mode = ref.watch(themeModeProvider);
    final version = ref.watch(appVersionProvider);

    Widget group(String label, List<Widget> rows) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 8), child: Overline(label)),
            AppCard(
              radius: Radii.tile,
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(indent: 16, endIndent: 16, height: 1, color: c.border),
                  rows[i],
                ],
              ]),
            ),
          ],
        );

    Widget row(String label, IconData icon, VoidCallback onTap, {bool danger = false}) => ListTile(
          minTileHeight: 56,
          enabled: !_busy,
          leading: Icon(icon, color: danger ? c.danger : c.ink),
          title: Text(label, style: PlannerText.titleSmall.copyWith(color: danger ? c.danger : c.ink, fontSize: 15)),
          trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
          onTap: onTap,
        );

    return Scaffold(
      appBar: pushedAppBar(context, 'Settings'),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 32),
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 8), child: const Overline('Appearance')),
              AppCard(
                radius: Radii.tile,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Theme', style: PlannerText.titleSmall.copyWith(color: c.ink)),
                    const SizedBox(height: 10),
                    SegmentedControl<ThemeMode>(
                      semanticLabel: 'Theme',
                      options: const [ThemeMode.system, ThemeMode.light, ThemeMode.dark],
                      selected: mode,
                      background: c.bg,
                      label: (m) => switch (m) {
                        ThemeMode.system => 'System',
                        ThemeMode.light => 'Light',
                        ThemeMode.dark => 'Dark',
                      },
                      onChanged: ref.read(themeModeProvider.notifier).set,
                    ),
                  ],
                ),
              ),
              group('Data', [
                row('Back up all data', Icons.upload_outlined, _backup),
                row('Restore from backup', Icons.download_outlined, _restore),
                row('Import expenses JSON', Icons.data_object_rounded, _importExpenses),
                row('Clear expenses', Icons.delete_outline_rounded, () => _clear('expense'), danger: true),
                row('Clear tasks', Icons.delete_outline_rounded, () => _clear('task'), danger: true),
                row('Clear notes', Icons.delete_outline_rounded, () => _clear('note'), danger: true),
              ]),
              group('Support', [
                row('Help and feedback', Icons.help_outline_rounded, () => context.push(Routes.help)),
                row('About', Icons.info_outline_rounded, () => context.push(Routes.about)),
              ]),
              const SizedBox(height: 20),
              Center(
                child: Text('Version $version · Data stays on this device.',
                    style: PlannerText.caption.copyWith(color: c.muted, fontSize: 12)),
              ),
            ],
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 3),
        ],
      ),
    );
  }
}
