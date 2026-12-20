import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/dates.dart';
import '../../ui/widgets.dart';
import 'note_body.dart';

/// Case-insensitive match on title, body text and tags.
bool noteMatches(Note n, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return n.title.toLowerCase().contains(q) ||
      n.plainText.toLowerCase().contains(q) ||
      n.tags.any((t) => t.toLowerCase().contains(q));
}

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = ref.watch(notesProvider).value ?? const <Note>[];
    final notes = all.where((n) => noteMatches(n, _search.text)).toList();
    final pinned = notes.where((n) => n.pinned).toList();
    final others = notes.where((n) => !n.pinned).toList();
    final now = ref.watch(clockProvider)();
    final bottom = Space.navClearance(MediaQuery.paddingOf(context).bottom);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: TabHeader(
                title: 'Notes',
                subtitle: all.isEmpty ? null : '${all.length} ${all.length == 1 ? 'note' : 'notes'}',
                trailing: IconButton(
                  tooltip: _searching ? 'Close search' : 'Search notes',
                  icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
                  onPressed: () => setState(() {
                    _searching = !_searching;
                    if (!_searching) _search.clear();
                  }),
                ),
              ),
            ),
            if (_searching)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 8),
                sliver: SliverToBoxAdapter(
                  child: TextField(
                    controller: _search,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Search titles and text',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ),
              ),
            if (notes.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.all(Space.screen),
                sliver: SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.sticky_note_2_outlined,
                    tile: c.tileBlue,
                    message: all.isEmpty ? 'No notes yet. Capture lecture notes, ideas and photos of the board.' : 'No notes match "${_search.text.trim()}".',
                    action: all.isEmpty ? 'New note' : null,
                    onAction: () => context.push(Routes.newNote),
                  ),
                ),
              ),
            if (pinned.isNotEmpty) ...[
              _label('Pinned'),
              _grid(pinned, now),
            ],
            if (others.isNotEmpty) ...[
              if (pinned.isNotEmpty) _label('All notes'),
              _grid(others, now),
            ],
            SliverToBoxAdapter(child: SizedBox(height: bottom)),
          ],
        ),
      ),
    );
  }

  Widget _label(String t) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(Space.screen, 8, Space.screen, 4),
        sliver: SliverToBoxAdapter(child: SectionHeader(title: t)),
      );

  /// Two-column masonry: each card goes into the currently shorter column.
  Widget _grid(List<Note> notes, DateTime now) {
    final cols = [<Note>[], <Note>[]];
    final heights = [0.0, 0.0];
    for (final n in notes) {
      final i = heights[0] <= heights[1] ? 0 : 1;
      cols[i].add(n);
      heights[i] += 90 + (n.plainText.length.clamp(0, 220) / 3) + (n.attachments.isEmpty ? 0 : 80);
    }
    Widget col(List<Note> ns) => Expanded(
          child: Column(
            children: [
              for (final n in ns)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: NoteCard(note: n, now: now),
                ),
            ],
          ),
        );
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screen),
      sliver: SliverToBoxAdapter(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [col(cols[0]), const SizedBox(width: 10), col(cols[1])],
        ),
      ),
    );
  }
}

class NoteCard extends ConsumerWidget {
  const NoteCard({super.key, required this.note, required this.now});
  final Note note;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final files = ref.watch(fileStoreProvider);
    final cover = note.attachments.isEmpty ? null : note.attachments.first;
    final updated = relativeDay(note.updatedAt, now);
    final time = daysBetween(note.updatedAt, now) == 0 ? ' · ${DateFormat.jm().format(note.updatedAt)}' : '';

    final pastel = c.pastels[note.id.codeUnits.fold(0, (a, b) => a + b) % c.pastels.length];
    return AppCard(
      color: pastel,
      bordered: false,
      radius: Radii.tile,
      padding: const EdgeInsets.all(14),
      onTap: () => context.push(Routes.note(note.id)),
      onLongPress: () => showNoteActions(context, ref, note),
      semanticLabel: [
        if (note.pinned) 'Pinned',
        note.displayTitle,
        if (note.plainText.isNotEmpty) note.plainText.split('\n').first,
        'updated $updated',
      ].join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (cover != null) ...[
              AttachmentImage(files: files, relativePath: cover.relativePath, size: double.infinity, radius: 12)
                  .withHeight(72),
              const SizedBox(height: 10),
            ],
            Text(note.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: PlannerText.titleSmall.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
            if (note.plainText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(note.plainText,
                  maxLines: 6, overflow: TextOverflow.ellipsis, style: PlannerText.body.copyWith(color: c.ink.withValues(alpha: 0.72), fontSize: 14, height: 20 / 14)),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (note.pinned) ...[Icon(Icons.push_pin_rounded, size: 14, color: c.ink), const SizedBox(width: 4)],
                Expanded(
                  child: Text('$updated$time', style: PlannerText.caption.copyWith(color: c.ink.withValues(alpha: 0.6), fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension on Widget {
  Widget withHeight(double h) => SizedBox(height: h, width: double.infinity, child: this);
}

Future<void> showNoteActions(BuildContext context, WidgetRef ref, Note note) async {
  HapticFeedback.mediumImpact();
  final c = context.colors;
  final action = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 8),
            child: Text(note.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: PlannerText.title.copyWith(color: c.ink)),
          ),
          ListTile(
            leading: Icon(note.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded, color: c.ink),
            title: Text(note.pinned ? 'Unpin' : 'Pin to top'),
            onTap: () => Navigator.pop(ctx, 'pin'),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: c.danger),
            title: Text('Delete', style: TextStyle(color: c.danger)),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  final repo = ref.read(noteRepositoryProvider);
  if (action == 'pin') await repo.setPinned(note.id, !note.pinned);
  if (action == 'delete' && context.mounted) await deleteNoteWithConfirm(context, ref, note);
}

/// Confirms, then deletes. Image files are kept until the snackbar closes so Undo can restore them.
Future<bool> deleteNoteWithConfirm(BuildContext context, WidgetRef ref, Note note) async {
  final ok = await confirmSimple(context,
      title: 'Delete note?', message: '"${note.displayTitle}" will be deleted.');
  if (!ok || !context.mounted) return false;
  final repo = ref.read(noteRepositoryProvider);
  await repo.delete(note.id, keepFiles: true);
  if (!context.mounted) return true;
  var undone = false;
  showAppSnackBar(context, 'Note deleted', actionLabel: 'Undo', onAction: () async {
    undone = true;
    await repo.save(note);
  });
  // Image files are kept until the undo window has passed.
  Future.delayed(const Duration(seconds: 8), () async {
    if (!undone) await repo.deleteFiles(note);
  });
  return true;
}
