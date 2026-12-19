import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'calls.dart';
import 'model.dart';
import 'session.dart';

enum InstallResult { started, needsPermission }

const uploadChunkSize = 256 * 1024;

class LocalFile {
  const LocalFile({required this.path, required this.name, required this.mime});

  final String path;
  final String name;
  final String mime;

  bool get isImage => mime.startsWith('image/');

  static List<LocalFile> listFrom(Object? files) => [
    for (final file in (files as List? ?? const []).cast<Map>())
      LocalFile(
        path: file['path'] as String,
        name: file['name'] as String,
        mime: file['mime'] as String,
      ),
  ];
}

abstract interface class FilePlatform {
  Future<List<LocalFile>> pickImages();

  Future<List<LocalFile>> pickFiles();

  Stream<List<LocalFile>> get shared;

  Future<InstallResult> install(String path);

  Future<String> saveToDownloads(
    String path, {
    required String name,
    required String mime,
  });

  Future<bool> open(String uri, {required String mime});

  Future<bool> openLink(String url);
}

class AndroidFilePlatform implements FilePlatform {
  static const _channel = MethodChannel('app.zorg_remote/files');

  @override
  Future<List<LocalFile>> pickImages() async =>
      LocalFile.listFrom(await _channel.invokeMethod<List>('pickImages'));

  @override
  Future<List<LocalFile>> pickFiles() async =>
      LocalFile.listFrom(await _channel.invokeMethod<List>('pickFiles'));

  @override
  late final Stream<List<LocalFile>> shared = _receiveShared();

  Stream<List<LocalFile>> _receiveShared() {
    final files = StreamController<List<LocalFile>>();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') {
        files.add(LocalFile.listFrom(call.arguments));
      }
    });
    _channel.invokeMethod<List>('takeShared').then((shared) {
      final local = LocalFile.listFrom(shared);
      if (local.isNotEmpty) files.add(local);
    });
    return files.stream;
  }

  @override
  Future<InstallResult> install(String path) async =>
      await _channel.invokeMethod<bool>('install', {'path': path}) == true
      ? InstallResult.started
      : InstallResult.needsPermission;

  @override
  Future<String> saveToDownloads(
    String path, {
    required String name,
    required String mime,
  }) async => (await _channel.invokeMethod<String>('saveToDownloads', {
    'path': path,
    'name': name,
    'mime': mime,
  }))!;

  @override
  Future<bool> open(String uri, {required String mime}) async =>
      await _channel.invokeMethod<bool>('open', {'uri': uri, 'mime': mime}) ==
      true;

  @override
  Future<bool> openLink(String url) async =>
      await _channel.invokeMethod<bool>('openLink', {'url': url}) == true;
}

enum FileOutcome { installing, needsInstallPermission, opened, saved }

class RemoteFiles implements Uploader {
  RemoteFiles({
    required this.session,
    required this.directory,
    required this.platform,
  });

  static Future<RemoteFiles> create(ZorgSession session) async => RemoteFiles(
    session: session,
    directory: Directory(
      '${(await getApplicationCacheDirectory()).path}/remote_files',
    ),
    platform: AndroidFilePlatform(),
  );

  final ZorgSession session;
  final Directory directory;
  final FilePlatform platform;
  final Map<String, Future<File>> _fetching = {};

  Future<File> fetch(RemoteFile file, {ValueChanged<double>? onProgress}) {
    final target = _cached(file);
    return _fetching[target.path] ??= _download(file, target, onProgress)
        .whenComplete(() {
          _fetching.remove(target.path);
        });
  }

  Future<FileOutcome> open(
    RemoteFile file, {
    ValueChanged<double>? onProgress,
  }) async {
    final local = await fetch(file, onProgress: onProgress);
    if (file.isApk) {
      return switch (await platform.install(local.path)) {
        InstallResult.started => FileOutcome.installing,
        InstallResult.needsPermission => FileOutcome.needsInstallPermission,
      };
    }
    final uri = await platform.saveToDownloads(
      local.path,
      name: file.name,
      mime: file.mime,
    );
    return await platform.open(uri, mime: file.mime)
        ? FileOutcome.opened
        : FileOutcome.saved;
  }

  Future<File> _download(
    RemoteFile file,
    File target,
    ValueChanged<double>? onProgress,
  ) async {
    if (await target.exists() && await target.length() == file.size) {
      return target;
    }
    await target.parent.create(recursive: true);
    final part = File('${target.path}.part');
    final sink = part.openWrite();
    try {
      await session.fetchFile(
        file.path,
        onData: sink.add,
        onProgress: onProgress == null
            ? null
            : (received, size) => onProgress(size == 0 ? 1 : received / size),
      );
      await sink.close();
    } catch (_) {
      await sink.close();
      if (await part.exists()) await part.delete();
      rethrow;
    }
    return part.rename(target.path);
  }

  @override
  Future<CallReply> upload(LocalFile file, {required String call}) async {
    final local = File(file.path);
    if (!await local.exists()) {
      return Refused('${file.name} is no longer on the phone.');
    }
    final size = await local.length();
    final reader = await local.open();
    try {
      String? upload;
      CallReply reply;
      var sent = 0;
      var index = 0;
      do {
        final chunk = await reader.read(uploadChunkSize);
        reply = await session.uploadChunk(
          file.name,
          chunk,
          upload: upload,
          call: '$call/${index++}',
        );
        if (reply is! Answered) return reply;
        upload = reply.result['upload'] as String;
        sent += chunk.length;
      } while (sent < size);
      return reply;
    } finally {
      await reader.close();
    }
  }

  @override
  Future<void> discard(LocalFile file) async {
    final folder = File(file.path).parent;
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  File _cached(RemoteFile file) => File(
    '${directory.path}/${_fingerprint('${file.path}\n${file.size}')}/${file.name}',
  );

  static String _fingerprint(String text) {
    var hash = 0xcbf29ce484222325;
    for (final byte in utf8.encode(text)) {
      hash = (hash ^ byte) * 0x100000001b3;
    }
    return hash.toUnsigned(64).toRadixString(16);
  }
}

class FilesScope extends InheritedWidget {
  const FilesScope({super.key, required this.files, required super.child});

  final RemoteFiles files;

  static RemoteFiles of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FilesScope>()!.files;

  @override
  bool updateShouldNotify(FilesScope oldWidget) => files != oldWidget.files;
}
