import 'dart:async';
import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'calls_view.dart';
import 'files.dart';
import 'model.dart';
import 'theme.dart';

Future<void> openLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  if (await FilesScope.of(context).platform.openLink(url)) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('No app opens $url')));
}

Future<void> openRemoteFile(
  BuildContext context,
  RemoteFile file, {
  ValueChanged<double>? onProgress,
}) async {
  if (file.isImage) {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ImageViewerScreen(file)));
    return;
  }
  final files = FilesScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  try {
    var outcome = await files.open(file, onProgress: onProgress);
    if (outcome == FileOutcome.needsInstallPermission) {
      say('Allow Zorg Remote to install apps, then come back');
      await _nextResume();
      outcome = await files.open(file);
    }
    switch (outcome) {
      case FileOutcome.needsInstallPermission:
        say('Zorg Remote is not allowed to install apps');
      case FileOutcome.saved:
        say('${file.name} saved to Downloads');
      case FileOutcome.installing || FileOutcome.opened:
        break;
    }
  } on Exception catch (error) {
    say('${file.name}: $error');
  }
}

Future<void> _nextResume() {
  final resumed = Completer<void>();
  late final AppLifecycleListener listener;
  listener = AppLifecycleListener(
    onResume: () {
      listener.dispose();
      resumed.complete();
    },
  );
  return resumed.future;
}

String fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

IconData fileIcon(RemoteFile file) {
  if (file.isApk) return LucideIcons.package;
  if (file.isImage) return LucideIcons.image;
  if (file.mime.startsWith('text/')) return LucideIcons.fileText;
  return LucideIcons.file;
}

class FileChip extends StatefulWidget {
  const FileChip(this.file, {super.key});

  final RemoteFile file;

  @override
  State<FileChip> createState() => _FileChipState();
}

class _FileChipState extends State<FileChip> {
  double? _progress;

  Future<void> _open() async {
    setState(() => _progress = 0);
    await openRemoteFile(
      context,
      widget.file,
      onProgress: (progress) {
        if (mounted) setState(() => _progress = progress);
      },
    );
    if (mounted) setState(() => _progress = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final file = widget.file;
    final progress = _progress;
    return ActionChip(
      tooltip: file.path,
      avatar: progress == null
          ? Icon(fileIcon(file), size: 18)
          : SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(value: progress, strokeWidth: 2),
            ),
      label: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: file.name),
            TextSpan(
              text: '  ${fileSize(file.size)}',
              style: TextStyle(color: colors.subtext0, fontSize: 12),
            ),
          ],
        ),
      ),
      onPressed: progress == null ? _open : null,
    );
  }
}

class ImageThumbnail extends StatefulWidget {
  const ImageThumbnail(this.file, {super.key});

  final RemoteFile file;

  @override
  State<ImageThumbnail> createState() => _ImageThumbnailState();
}

class _ImageThumbnailState extends State<ImageThumbnail> {
  late final Future<File> _local = FilesScope.of(context).fetch(widget.file);

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    return GestureDetector(
      onTap: () => openRemoteFile(context, widget.file),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200, maxWidth: 280),
          child: FutureBuilder<File>(
            future: _local,
            builder: (context, snapshot) => switch (snapshot) {
              AsyncSnapshot(:final data?) => Image.file(
                data,
                fit: BoxFit.cover,
                semanticLabel: widget.file.name,
              ),
              _ => Container(
                width: 160,
                height: 100,
                color: colors.mantle,
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      snapshot.hasError
                          ? LucideIcons.imageOff
                          : LucideIcons.image,
                      color: colors.overlay0,
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        widget.file.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: colors.subtext0),
                      ),
                    ),
                  ],
                ),
              ),
            },
          ),
        ),
      ),
    );
  }
}

class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen(this.file, {super.key});

  final RemoteFile file;

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  final _progress = ValueNotifier<double>(0);
  late final Future<File> _local = FilesScope.of(context)
      .fetch(widget.file, onProgress: (value) => _progress.value = value);

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.file.name, overflow: TextOverflow.ellipsis),
        actions: const [CallsIndicator()],
      ),
      body: FutureBuilder<File>(
        future: _local,
        builder: (context, snapshot) => switch (snapshot) {
          AsyncSnapshot(:final data?) => InteractiveViewer(
            maxScale: 8,
            child: Center(
              child: Image.file(data, semanticLabel: widget.file.name),
            ),
          ),
          AsyncSnapshot(:final error?) => Center(
            child: Text(
              '$error',
              style: const TextStyle(color: Colors.white70),
            ),
          ),
          _ => Center(
            child: ValueListenableBuilder(
              valueListenable: _progress,
              builder: (context, value, _) =>
                  CircularProgressIndicator(value: value == 0 ? null : value),
            ),
          ),
        },
      ),
    );
  }
}
