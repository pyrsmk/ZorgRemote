import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zorg_remote/calls.dart';
import 'package:zorg_remote/files.dart';
import 'package:zorg_remote/model.dart';
import 'package:zorg_remote/protocol.dart';
import 'package:zorg_remote/session.dart';

import 'fake_zorg.dart';

const apk = RemoteFile(
  path: '/Users/me/build/ZorgRemote-0.3.0.apk',
  name: 'ZorgRemote-0.3.0.apk',
  size: 5,
  mime: 'application/vnd.android.package-archive',
);

const report = RemoteFile(
  path: '/Users/me/report.pdf',
  name: 'report.pdf',
  size: 3,
  mime: 'application/pdf',
);

void main() {
  late FakeZorg zorg;
  late ZorgSession session;
  late FakeFilePlatform platform;
  late RemoteFiles files;
  late Directory directory;

  setUp(() async {
    zorg = FakeZorg();
    session = ZorgSession(
      connect: zorg.connect,
      pairing: testPairing,
      storePairing: (_) async {},
      storeOpenWorkspaces: (_) async {},
      storeAgentCommand: (_) async {},
    );
    await pumpEventQueue();
    zorg.last.receive(DemoState().frame());
    directory = Directory.systemTemp.createTempSync('zorg_remote_files');
    platform = FakeFilePlatform();
    files = RemoteFiles(
      session: session,
      directory: directory,
      platform: platform,
    );
  });

  tearDown(() {
    session.dispose();
    directory.deleteSync(recursive: true);
  });

  Future<Frame> requested() async {
    await pumpEventQueue();
    return zorg.last.lastCommand;
  }

  void sendChunks(Frame command, List<String> parts, {int? size}) {
    zorg.last.answer(
      command,
      extra: {
        'size': size ?? parts.join().length,
        'mime': 'application/octet-stream',
      },
    );
    for (final (index, part) in parts.indexed) {
      zorg.last.receive({
        'type': 'file_chunk',
        'request': command['id'],
        'data': base64Encode(utf8.encode(part)),
        'last': index == parts.length - 1,
      });
    }
  }

  test(
    'an apk is fetched in chunks, kept, and handed to the installer',
    () async {
      final progress = <double>[];
      final outcome = files.open(apk, onProgress: progress.add);
      final command = await requested();
      expect(command, {...command, 'command': 'fetch_file', 'path': apk.path});
      sendChunks(command, ['ab', 'cd', 'e']);

      expect(await outcome, FileOutcome.installing);
      expect(progress, [0.4, 0.8, 1.0]);
      expect(File(platform.installed.single).readAsStringSync(), 'abcde');
      expect(platform.saved, isEmpty);

      final commands = zorg.last.commands.length;
      expect(await files.open(apk), FileOutcome.installing);
      expect(zorg.last.commands, hasLength(commands));
      expect(platform.installed, hasLength(2));
    },
  );

  test('an apk waits for the right to install apps', () async {
    platform.installAllowed = false;
    final outcome = files.open(apk);
    sendChunks(await requested(), ['abcde']);
    expect(await outcome, FileOutcome.needsInstallPermission);
    expect(platform.installed, isEmpty);
  });

  test('another file is saved to Downloads, then opened', () async {
    final outcome = files.open(report);
    sendChunks(await requested(), ['pdf']);
    expect(await outcome, FileOutcome.opened);
    expect(platform.saved.single.name, 'report.pdf');
    expect(platform.saved.single.mime, 'application/pdf');
    expect(File(platform.saved.single.path).readAsStringSync(), 'pdf');
    expect(platform.opened, ['content://downloads/report.pdf']);

    platform.canOpen = false;
    expect(await files.open(report), FileOutcome.saved);
  });

  test('a file Zorg refuses fails without leaving anything behind', () async {
    final outcome = files.fetch(report);
    zorg.last.answer(await requested(), error: 'File not shared');
    await expectLater(outcome, throwsA(isA<FileFetchError>()));
    expect(directory.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('a download cut by a lost connection fails and is dropped', () async {
    final outcome = files.fetch(apk);
    final command = await requested();
    zorg.last
      ..answer(command, extra: {'size': 5})
      ..receive({
        'type': 'file_chunk',
        'request': command['id'],
        'data': base64Encode(utf8.encode('ab')),
        'last': false,
      })
      ..drop();
    await expectLater(outcome, throwsA(isA<FileFetchError>()));
    expect(directory.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('an empty file needs no chunk', () async {
    const empty = RemoteFile(
      path: '/Users/me/empty.txt',
      name: 'empty.txt',
      size: 0,
      mime: 'text/plain',
    );
    final outcome = files.fetch(empty);
    zorg.last.answer(await requested(), extra: {'size': 0});
    expect((await outcome).lengthSync(), 0);
  });

  group('a local file sent to Zorg', () {
    late File local;
    late LocalFile shot;

    setUp(() {
      local = File('${directory.path}/outgoing/1/shot one.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(
          List.generate(uploadChunkSize * 2 + 5, (index) => index % 251),
        );
      shot = LocalFile(
        path: local.path,
        name: 'shot one.png',
        mime: 'image/png',
      );
    });

    Future<Frame> nextUpload(int count) async {
      while (zorg.last.commands.length < count) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      return zorg.last.commands[count - 1];
    }

    test('goes in chunks continuing one upload, then is discarded', () async {
      final reply = files.upload(shot, call: 'c1');
      final received = <int>[];
      for (var index = 0; index < 3; index++) {
        final command = await nextUpload(index + 1);
        expect(
          (command['command'], command['name'], command['upload']),
          ('upload_file', 'shot one.png', index == 0 ? null : 'u1'),
        );
        expect(zorg.last.calls[index], 'c1/$index');
        received.addAll(base64Decode(command['data'] as String));
        zorg.last.answer(
          command,
          extra: {'upload': 'u1', 'path': '/zorg/tmp/u1/shot_one.png'},
        );
      }

      final answered = await reply as Answered;
      expect(answered.result['path'], '/zorg/tmp/u1/shot_one.png');
      expect(received, local.readAsBytesSync());

      await files.discard(shot);
      expect(local.parent.existsSync(), isFalse);
    });

    test('stops at the first chunk Zorg refuses', () async {
      final reply = files.upload(shot, call: 'c1');
      zorg.last.answer(
        await nextUpload(1),
        error: 'This file is too large to send to Zorg.',
      );
      expect(
        (await reply as Refused).error,
        'This file is too large to send to Zorg.',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(zorg.last.commands, hasLength(1));
    });

    test('is refused once the file is gone from the phone', () async {
      local.parent.deleteSync(recursive: true);
      final reply = await files.upload(shot, call: 'c1');
      expect(
        (reply as Refused).error,
        'shot one.png is no longer on the phone.',
      );
    });
  });
}
