import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/data/note_repository.dart';
import '../../core/model/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/ids.dart';

Document documentFromDelta(String json) {
  try {
    final ops = jsonDecode(json) as List;
    if (ops.isEmpty) return Document();
    return Document.fromJson(ops);
  } catch (_) {
    return Document();
  }
}

String documentToDelta(Document d) => jsonEncode(d.toDelta().toJson());

/// Plain text with embeds removed and whitespace tidied, for previews and search.
String documentPlainText(Document d) => d
    .toPlainText()
    .replaceAll(Embed.kObjectReplacementCharacter, '')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

/// Relative image paths embedded inline in [d], in document order.
List<String> inlineImages(Document d) => [
      for (final op in d.toDelta().toList())
        if (op.data is Map && (op.data as Map)[BlockEmbed.imageType] is String)
          (op.data as Map)[BlockEmbed.imageType] as String,
    ];

/// Renders `image` embeds whose source is a path relative to the [FileStore].
class LocalImageEmbedBuilder extends EmbedBuilder {
  LocalImageEmbedBuilder(this.files, {this.onTap});

  final FileStore files;
  final void Function(String relativePath)? onTap;

  @override
  String get key => BlockEmbed.imageType;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final src = embedContext.node.value.data as String;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: AttachmentImage(
        files: files,
        relativePath: src,
        onTap: onTap == null ? null : () => onTap!(src),
        maxHeight: 360,
      ),
    );
  }
}

class AttachmentImage extends StatelessWidget {
  const AttachmentImage({
    super.key,
    required this.files,
    required this.relativePath,
    this.onTap,
    this.maxHeight,
    this.size,
    this.radius = Radii.thumb,
  });

  final FileStore files;
  final String relativePath;
  final VoidCallback? onTap;
  final double? maxHeight;
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final file = files.resolve(relativePath);
    Widget img = Image.file(
      file,
      fit: size != null ? BoxFit.cover : BoxFit.contain,
      width: size,
      height: size,
      cacheWidth: size != null ? (size! * 3).round() : 1200,
      errorBuilder: (_, _, _) => Container(
        width: size,
        height: size ?? 120,
        color: c.track,
        alignment: Alignment.center,
        child: Icon(Icons.broken_image_outlined, color: c.muted),
      ),
    );
    if (maxHeight != null) img = ConstrainedBox(constraints: BoxConstraints(maxHeight: maxHeight!), child: img);
    return Semantics(
      image: true,
      button: onTap != null,
      label: 'Image',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: onTap == null
            ? img
            : Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap, child: img),
              ),
      ),
    );
  }
}

/// Picks an image with the system photo picker, downsizes it to about 1200 px
/// as JPEG q70 and stores it in the attachments folder. Null if cancelled.
Future<Attachment?> pickAndStoreImage(FileStore files, String noteId) async {
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (picked == null) return null;
  final dir = await files.attachmentsDirectory();
  final id = newId();
  final target = p.join(dir.path, '$id.jpg');
  final out = await FlutterImageCompress.compressAndGetFile(
    picked.path,
    target,
    minWidth: 1200,
    minHeight: 1200,
    quality: 70,
    format: CompressFormat.jpeg,
  );
  if (out == null) {
    await File(picked.path).copy(target);
  }
  return Attachment(
    id: id,
    noteId: noteId,
    relativePath: '${FileStore.attachmentsDir}/$id.jpg',
    createdAt: DateTime.now(),
  );
}

/// Full-screen, pinch-to-zoom image viewer. Swipe down to close.
class ImageViewer extends StatelessWidget {
  const ImageViewer({super.key, required this.files, required this.relativePath, this.onRemove});

  final FileStore files;
  final String relativePath;
  final VoidCallback? onRemove;

  static Future<void> open(BuildContext context, FileStore files, String path, {VoidCallback? onRemove}) {
    return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      pageBuilder: (_, _, _) => ImageViewer(files: files, relativePath: path, onRemove: onRemove),
      transitionsBuilder: (context, a, _, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (onRemove != null)
            PopupMenuButton<String>(
              tooltip: 'More',
              iconColor: Colors.white,
              onSelected: (_) {
                Navigator.of(context).pop();
                onRemove!();
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove image'))],
            ),
        ],
      ),
      body: GestureDetector(
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 600) Navigator.of(context).pop();
        },
        child: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.file(files.resolve(relativePath),
                errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48)),
          ),
        ),
      ),
    );
  }
}

DefaultStyles noteStyles(BuildContext context) {
  final c = context.colors;
  final base = PlannerText.body.copyWith(color: c.ink, fontSize: 16, height: 1.5);
  const zero = HorizontalSpacing(0, 0);
  const v = VerticalSpacing(4, 4);
  return DefaultStyles(
    paragraph: DefaultTextBlockStyle(base, zero, v, const VerticalSpacing(0, 0), null),
    placeHolder: DefaultTextBlockStyle(base.copyWith(color: c.muted), zero, v, const VerticalSpacing(0, 0), null),
    link: base.copyWith(color: c.accentInk, decoration: TextDecoration.underline, decorationColor: c.accentInk),
  );
}

/// Cropped cover image for a note card: fills the card width at a fixed
/// aspect, decoded at the size it's shown, with a tidy fallback.
class NoteThumbnail extends StatelessWidget {
  const NoteThumbnail({super.key, required this.files, required this.relativePath, this.aspectRatio = 4 / 3});

  final FileStore files;
  final String relativePath;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: LayoutBuilder(
          builder: (context, box) => Image.file(
            files.resolve(relativePath),
            fit: BoxFit.cover,
            width: box.maxWidth,
            height: box.maxHeight,
            cacheWidth: (box.maxWidth * dpr).round().clamp(1, 1600),
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => ColoredBox(
              color: c.surface.withValues(alpha: 0.5),
              child: Center(child: Icon(Icons.image_outlined, color: c.ink.withValues(alpha: 0.5))),
            ),
          ),
        ),
      ),
    );
  }
}
