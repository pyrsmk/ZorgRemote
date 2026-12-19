import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'connection.dart';
import 'notifications.dart';

abstract interface class PushTarget {
  String? get current;

  Stream<String> get changes;
}

enum PushKind { needsYou, finished, clear }

class PushMessage {
  const PushMessage({
    required this.kind,
    required this.agentId,
    required this.title,
    required this.body,
  });

  final PushKind kind;
  final String agentId;
  final String title;
  final String body;

  static PushMessage? fromData(Map<String, Object?> data) {
    final kind = switch (data['kind']) {
      'needs_you' => PushKind.needsYou,
      'finished' => PushKind.finished,
      'clear' => PushKind.clear,
      _ => null,
    };
    final agentId = data['agent'];
    if (kind == null || agentId is! String) return null;
    return PushMessage(
      kind: kind,
      agentId: agentId,
      title: data['title'] as String? ?? '',
      body: data['body'] as String? ?? '',
    );
  }
}

Future<void> deliverPush(Notifier notifier, PushMessage message) {
  final id = notificationId(message.agentId);
  return switch (message.kind) {
    PushKind.clear => notifier.cancel(id),
    _ => notifier.show(
      id,
      title: message.title,
      body: message.body,
      agentId: message.agentId,
    ),
  };
}

class FirebasePush implements PushTarget {
  FirebasePush._();

  final _changes = StreamController<String>.broadcast();

  @override
  String? current;

  @override
  Stream<String> get changes => _changes.stream;

  static Future<FirebasePush> start(Notifier notifier) async {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(handleBackgroundPush);
    FirebaseMessaging.onMessage.listen((message) async {
      if (PushMessage.fromData(message.data) case final push?) {
        if (await loadPairing() == null) return;
        await deliverPush(notifier, push);
      }
    });
    final push = FirebasePush._();
    final messaging = FirebaseMessaging.instance;
    messaging.onRegistered.listen((id) {
      push.current = id;
      push._changes.add(id);
    });
    unawaited(messaging.register().catchError((Object _) {}));
    return push;
  }
}

@pragma('vm:entry-point')
Future<void> handleBackgroundPush(RemoteMessage message) async {
  final push = PushMessage.fromData(message.data);
  if (push == null || await loadPairing() == null) return;
  final notifier = LocalNotifier();
  await notifier.initialize();
  await deliverPush(notifier, push);
}
