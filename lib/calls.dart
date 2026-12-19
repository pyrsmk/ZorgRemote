import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'files.dart';
import 'protocol.dart';

const confirmationGrace = Duration(seconds: 5);

sealed class CallReply {
  const CallReply();
}

class Answered extends CallReply {
  const Answered(this.result);

  final Frame result;
}

class Refused extends CallReply {
  const Refused(this.error);

  final String error;
}

class Lost extends CallReply {
  const Lost();
}

class Call {
  Call({
    required this.id,
    required this.command,
    required this.arguments,
    this.local = const {},
    this.files = const [],
    List<String>? uploaded,
    DateTime? queuedAt,
  }) : uploaded = uploaded ?? [],
       queuedAt = queuedAt ?? DateTime.now();

  factory Call.fromJson(Map json) => Call(
    id: json['id'] as String,
    command: json['command'] as String,
    arguments: Map<String, Object?>.from(json['arguments'] as Map),
    local: Map<String, Object?>.from(json['local'] as Map? ?? const {}),
    files: LocalFile.listFrom(json['files']),
    uploaded: [...(json['uploaded'] as List? ?? const []).cast<String>()],
    queuedAt: DateTime.fromMillisecondsSinceEpoch(json['queued_at'] as int),
  );

  final String id;
  final String command;
  final Map<String, Object?> arguments;
  final Map<String, Object?> local;
  final List<LocalFile> files;
  final List<String> uploaded;
  final DateTime queuedAt;
  Frame? result;
  DateTime? answeredAt;

  bool get answered => result != null;

  Map<String, Object?> toJson() => {
    'id': id,
    'command': command,
    'arguments': arguments,
    'local': local,
    'files': [
      for (final file in files)
        {'path': file.path, 'name': file.name, 'mime': file.mime},
    ],
    'uploaded': uploaded,
    'queued_at': queuedAt.millisecondsSinceEpoch,
  };
}

class QueuedCalls {
  const QueuedCalls({this.calls = const [], this.nextLocalId = -1});

  static QueuedCalls fromJson(Object? json) => switch (json) {
    {'calls': final List calls, 'next_local_id': final int next} => QueuedCalls(
      calls: [for (final call in calls.cast<Map>()) Call.fromJson(call)],
      nextLocalId: next,
    ),
    _ => const QueuedCalls(),
  };

  final List<Call> calls;
  final int nextLocalId;

  Map<String, Object?> toJson() => {
    'calls': [for (final call in calls) call.toJson()],
    'next_local_id': nextLocalId,
  };
}

const _callsKey = 'calls';

Future<QueuedCalls> loadCalls() async {
  final saved = (await SharedPreferences.getInstance()).getString(_callsKey);
  return saved == null
      ? const QueuedCalls()
      : QueuedCalls.fromJson(jsonDecode(saved));
}

Future<void> saveCalls(QueuedCalls queued) async =>
    (await SharedPreferences.getInstance()).setString(
      _callsKey,
      jsonEncode(queued.toJson()),
    );

class CallQueue extends ChangeNotifier {
  CallQueue({
    required this.run,
    required this.onAnswered,
    required this.onRefused,
    this.store = saveCalls,
    QueuedCalls restored = const QueuedCalls(),
  }) : _calls = [...restored.calls],
       _nextLocalId = restored.nextLocalId;

  final Future<CallReply> Function(Call call) run;
  final void Function(Call call) onAnswered;
  final void Function(Call call, String error) onRefused;
  final Future<void> Function(QueuedCalls queued) store;
  final List<Call> _calls;
  final _random = Random();
  int _nextLocalId;
  bool _online = false;
  bool _running = false;
  Timer? _expiry;
  bool _disposed = false;

  List<Call> get calls => List.unmodifiable(_calls);

  bool get isEmpty => _calls.isEmpty;

  bool get online => _online;

  set online(bool online) {
    if (_online == online) return;
    _online = online;
    if (online) _pump();
  }

  int takeLocalId() {
    final id = _nextLocalId--;
    save();
    return id;
  }

  String newCallId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '-${_random.nextInt(1 << 32).toRadixString(36)}';

  Call add(
    String command,
    Map<String, Object?> arguments, {
    Map<String, Object?> local = const {},
    List<LocalFile> files = const [],
  }) {
    final call = Call(
      id: newCallId(),
      command: command,
      arguments: {...arguments},
      local: local,
      files: files,
    );
    _calls.add(call);
    save();
    notifyListeners();
    _pump();
    return call;
  }

  void settle(bool Function(Call call) confirmed) {
    final now = DateTime.now();
    final settled = _calls.where(
      (call) =>
          call.answered &&
          (confirmed(call) ||
              now.difference(call.answeredAt!) >= confirmationGrace),
    );
    if (settled.isEmpty) return;
    _calls.removeWhere(settled.toList().contains);
    notifyListeners();
  }

  void clear() {
    _calls.clear();
    _nextLocalId = -1;
    save();
    notifyListeners();
  }

  void save() => store(
    QueuedCalls(
      calls: _calls.where((call) => !call.answered).toList(),
      nextLocalId: _nextLocalId,
    ),
  );

  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    super.dispose();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (_online && !_disposed) {
        final call = _calls.where((call) => !call.answered).firstOrNull;
        if (call == null) return;
        final reply = await run(call);
        if (_disposed || !_calls.contains(call)) continue;
        switch (reply) {
          case Answered(:final result):
            call
              ..result = result
              ..answeredAt = DateTime.now();
            onAnswered(call);
            _expireLater();
          case Refused(:final error):
            _calls.remove(call);
            onRefused(call, error);
          case Lost():
            if (_online) continue;
            return;
        }
        save();
        notifyListeners();
      }
    } finally {
      _running = false;
    }
  }

  void _expireLater() {
    _expiry?.cancel();
    _expiry = Timer(confirmationGrace, () => settle((_) => false));
  }
}
