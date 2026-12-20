import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/routes.dart';
import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../ui/widgets.dart';
import 'note_body.dart';
import 'notes_screen.dart';

class NoteDetailScreen extends ConsumerWidget {
  const NoteDetailScreen({super.key, required this.noteId});
  final String noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final async = ref.watch(noteProvider(noteId));
    final note = async.value;
    if (async.isLoading && note == null) return Scaffold(appBar: pushedAppBar(context, ''));
    if (note == null) {
      return Scaffold(
        appBar: pushedAppBar(context, 'Note'),
        body: const Center(child: Text('This note no longer exists.')),
      );
    }
    final repo = ref.read(noteRepositoryProvider);

    return Scaffold(
      appBar: pushedAppBar(context, '', actions: [
        IconButton(
          tooltip: 'Edit note',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => context.push(Routes.editNote(note.id)),
        ),
        PopupMenuButton<String>(
          tooltip: 'More',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) async {
            if (v == 'pin') await repo.setPinned(note.id, !note.pinned);
            if (v == 'delete' && context.mounted) {
              final deleted = await deleteNoteWithConfirm(context, ref, note);
              if (deleted && context.mounted) context.pop();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'pin', child: Text(note.pinned ? 'Unpin' : 'Pin to top')),
            PopupMenuItem(value: 'delete', child: Text('Delete note', style: TextStyle(color: c.danger))),
          ],
        ),
      ]),
      body: _NoteBodyView(key: ValueKey(note.updatedAt), note: note),
    );
  }
}

class _NoteBodyView extends ConsumerStatefulWidget {
  const _NoteBodyView({super.key, required this.note});
  final Note note;

  @override
  ConsumerState<_NoteBodyView> createState() => _NoteBodyViewState();
}

class _NoteBodyViewState extends ConsumerState<_NoteBodyView> {
  late final QuillController _controller = QuillController(
    document: documentFromDelta(widget.note.bodyDelta),
    selection: const TextSelection.collapsed(offset: 0),
    readOnly: true,
  );
  final _focus = FocusNode(canRequestFocus: false);
  final _scroll = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _removeImage(String path) async {
    final n = widget.note;
    final doc = documentFromDelta(n.bodyDelta);
    final ops = doc.toDelta().toJson()
      ..removeWhere((op) => op['insert'] is Map && (op['insert'] as Map)[BlockEmbed.imageType] == path);
    final newDoc = documentFromDelta(jsonEncode(ops));
    await ref.read(noteRepositoryProvider).save(n.copyWith(
          bodyDelta: documentToDelta(newDoc),
          plainText: documentPlainText(newDoc),
          attachments: n.attachments.where((a) => a.relativePath != path).toList(),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final files = ref.watch(fileStoreProvider);
    final n = widget.note;
    final inline = inlineImages(_controller.document).toSet();
    final gallery = n.attachments.where((a) => !inline.contains(a.relativePath)).toList();
    void open(String path) => ImageViewer.open(context, files, path, onRemove: () => _removeImage(path));

    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 40),
      children: [
        SelectableText(n.displayTitle, style: PlannerText.headline.copyWith(color: c.ink)),
        const SizedBox(height: 4),
        Text('Edited ${DateFormat('d MMM y, h:mm a').format(n.updatedAt)}',
            style: PlannerText.caption.copyWith(color: c.muted)),
        if (n.tags.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final t in n.tags)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: c.tileBlue, borderRadius: BorderRadius.circular(8)),
                child: Text('#$t', style: PlannerText.label.copyWith(color: c.ink)),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        QuillEditor(
          controller: _controller,
          focusNode: _focus,
          scrollController: _scroll,
          config: QuillEditorConfig(
            scrollable: false,
            showCursor: false,
            customStyles: noteStyles(context),
            embedBuilders: [LocalImageEmbedBuilder(files, onTap: open)],
            onLaunchUrl: (url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
          ),
        ),
        if (n.plainText.isEmpty && inline.isEmpty && gallery.isEmpty)
          Text('This note is empty.', style: PlannerText.body.copyWith(color: c.muted)),
        if (gallery.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Overline('Attachments'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in gallery)
                AttachmentImage(files: files, relativePath: a.relativePath, size: 96, onTap: () => open(a.relativePath)),
            ],
          ),
        ],
      ],
    );
  }
}
