import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../ui/widgets.dart';
import 'note_body.dart';

class NoteEditorScreen extends ConsumerStatefulWidget {
  const NoteEditorScreen({super.key, this.noteId});
  final String? noteId;

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> {
  final _title = TextEditingController();
  final _editorFocus = FocusNode();
  final _titleFocus = FocusNode();
  final _scroll = ScrollController();
  QuillController? _controller;
  Note? _note;
  String _initialDelta = '';
  String _initialTitle = '';
  List<Attachment> _attachments = [];
  final List<Attachment> _added = [];
  bool _missing = false;
  bool _saving = false;
  bool _picking = false;

  bool get _isNew => widget.noteId == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(noteRepositoryProvider);
    if (_isNew) {
      _apply(repo.newDraft());
      focusAfterRouteTransition(this, _titleFocus);
      return;
    }
    final n = await repo.get(widget.noteId!);
    if (!mounted) return;
    if (n == null) {
      setState(() => _missing = true);
      return;
    }
    setState(() => _apply(n));
  }

  void _apply(Note n) {
    final doc = documentFromDelta(n.bodyDelta);
    {
      _note = n;
      _title.text = n.title;
      _initialTitle = n.title;
      _attachments = [...n.attachments];
      _controller = QuillController(document: doc, selection: const TextSelection.collapsed(offset: 0));
      _initialDelta = documentToDelta(doc);
    }
  }

  bool get _dirty {
    final c = _controller;
    if (c == null) return false;
    return _title.text != _initialTitle ||
        documentToDelta(c.document) != _initialDelta ||
        _attachments.length != (_note?.attachments.length ?? 0);
  }

  bool get _isEmpty =>
      _title.text.trim().isEmpty && documentPlainText(_controller!.document).isEmpty && _attachments.isEmpty;

  Future<void> _save() async {
    final c = _controller;
    final n = _note;
    if (c == null || n == null || _saving) return;
    if (_isNew && _isEmpty) {
      _leave();
      return;
    }
    setState(() => _saving = true);
    final saved = await ref.read(noteRepositoryProvider).save(n.copyWith(
          title: _title.text.trim(),
          bodyDelta: documentToDelta(c.document),
          plainText: documentPlainText(c.document),
          attachments: _attachments,
        ));
    if (!mounted) return;
    if (_isNew) {
      context.pushReplacement(Routes.note(saved.id));
    } else {
      context.pop();
    }
  }

  /// Leaves without saving and removes images picked during this session.
  Future<void> _leave() async {
    setState(() => _saving = true);
    final files = ref.read(fileStoreProvider);
    for (final a in _added) {
      await files.deleteQuietly(a.relativePath);
    }
    if (mounted) context.pop();
  }

  Future<void> _addImage() async {
    final n = _note;
    final c = _controller;
    if (n == null || c == null || _picking) return;
    setState(() => _picking = true);
    try {
      final a = await pickAndStoreImage(ref.read(fileStoreProvider), n.id);
      if (a == null || !mounted) return;
      final index = c.selection.baseOffset < 0 ? c.document.length - 1 : c.selection.baseOffset;
      c.replaceText(index, c.selection.extentOffset - index, BlockEmbed.image(a.relativePath), null);
      c.replaceText(index + 1, 0, '\n', TextSelection.collapsed(offset: index + 2));
      setState(() {
        _attachments.add(a);
        _added.add(a);
      });
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Couldn\'t add that image.', aboveNav: false);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _removeAttachment(Attachment a) {
    final c = _controller!;
    // Remove inline occurrences, last first so offsets stay valid.
    final offsets = <int>[];
    var offset = 0;
    for (final op in c.document.toDelta().toList()) {
      final data = op.data;
      if (data is Map && data[BlockEmbed.imageType] == a.relativePath) offsets.add(offset);
      offset += op.length!;
    }
    for (final o in offsets.reversed) {
      c.replaceText(o, 1, '', null);
    }
    setState(() => _attachments.removeWhere((x) => x.id == a.id));
  }

  @override
  void dispose() {
    _title.dispose();
    _controller?.dispose();
    _editorFocus.dispose();
    _titleFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (_missing) {
      return Scaffold(appBar: pushedAppBar(context, 'Note'), body: const Center(child: Text('This note no longer exists.')));
    }
    final controller = _controller;
    if (controller == null) return Scaffold(appBar: pushedAppBar(context, ''));
    final files = ref.watch(fileStoreProvider);

    return PopScope(
      canPop: _saving || !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          // Images picked but never saved.
          if (!_saving) for (final a in _added) { files.deleteQuietly(a.relativePath); }
          return;
        }
        final discard = await confirmSimple(context,
            title: 'Discard changes?', message: 'Your edits to this note will be lost.', confirm: 'Discard');
        if (discard && context.mounted) await _leave();
      },
      child: Scaffold(
        appBar: pushedAppBar(context, _isNew ? 'New note' : 'Edit note', actions: [
          TextButton(onPressed: _saving ? null : _save, child: const Text('Save')),
        ]),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 24),
                children: [
                  TextField(
                    controller: _title,
                    focusNode: _titleFocus,
                    textCapitalization: TextCapitalization.sentences,
                    style: PlannerText.title.copyWith(color: c.ink, fontSize: 24, height: 30 / 24),
                    maxLines: null,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _editorFocus.requestFocus(),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Title',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                  QuillEditor(
                    controller: controller,
                    focusNode: _editorFocus,
                    scrollController: _scroll,
                    config: QuillEditorConfig(
                      scrollable: false,
                      placeholder: 'Start writing…',
                      minHeight: 240,
                      customStyles: noteStyles(context),
                      embedBuilders: [LocalImageEmbedBuilder(files)],
                    ),
                  ),
                  if (_attachments.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Overline('Images'),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 72,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _attachments.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final a = _attachments[i];
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AttachmentImage(files: files, relativePath: a.relativePath, size: 72),
                              Positioned(
                                top: -12,
                                right: -12,
                                child: IconButton(
                                  tooltip: 'Remove image',
                                  onPressed: () => _removeAttachment(a),
                                  icon: Container(
                                    decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle),
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(Icons.close_rounded, size: 16, color: c.bg),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _Toolbar(controller: controller, onImage: _addImage, picking: _picking),
          ],
        ),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.controller, required this.onImage, required this.picking});
  final QuillController controller;
  final VoidCallback onImage;
  final bool picking;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: QuillSimpleToolbar(
            controller: controller,
            config: QuillSimpleToolbarConfig(
              multiRowsDisplay: false,
              showDividers: false,
              showFontFamily: false,
              showFontSize: false,
              showSmallButton: false,
              showInlineCode: false,
              showColorButton: false,
              showBackgroundColorButton: false,
              showClearFormat: false,
              showAlignmentButtons: false,
              showLeftAlignment: false,
              showCenterAlignment: false,
              showRightAlignment: false,
              showJustifyAlignment: false,
              showHeaderStyle: true,
              showCodeBlock: false,
              showQuote: false,
              showIndent: false,
              showDirection: false,
              showSearchButton: false,
              showSubscript: false,
              showSuperscript: false,
              showLineHeightButton: false,
              buttonOptions: QuillSimpleToolbarButtonOptions(
                base: QuillToolbarBaseButtonOptions(
                  iconSize: 20,
                  iconTheme: QuillIconTheme(
                    iconButtonSelectedData: IconButtonData(
                      color: c.navIndicatorInk,
                      style: IconButton.styleFrom(backgroundColor: c.navIndicator, minimumSize: const Size(44, 44)),
                    ),
                    iconButtonUnselectedData: IconButtonData(
                      color: c.ink,
                      style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
                    ),
                  ),
                ),
              ),
              customButtons: [
                QuillToolbarCustomButtonOptions(
                  tooltip: 'Insert image',
                  icon: picking
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.image_outlined, color: c.ink, size: 20),
                  onPressed: picking ? null : onImage,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
