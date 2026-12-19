import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'model.dart';
import 'session.dart';

abstract interface class Notifier {
  Future<void> start(ValueChanged<String> onOpen);

  Future<void> requestPermission();

  Future<void> show(
    int id, {
    required String title,
    required String body,
    required String agentId,
  });

  Future<void> cancel(int id);
}

enum Attention { permission, question, failed, finished }

int notificationId(String agentId) {
  var hash = 0x811c9dc5;
  for (final unit in agentId.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

Attention? attentionOf(Agent agent) => switch (agent.state) {
  AgentState.waitingForPermission => Attention.permission,
  AgentState.waitingForAnswer => Attention.question,
  _ when agent.isFailed => Attention.failed,
  _ when agent.isFinishedUnread => Attention.finished,
  _ => null,
};

class AgentNotifications {
  AgentNotifications(this._session, this._notifier) {
    for (final agent in _session.agents) {
      _attention[agent.id] = attentionOf(agent);
    }
    _session.addListener(_update);
    _update();
  }

  final ZorgSession _session;
  final Notifier _notifier;
  final Map<String, Attention?> _attention = {};
  final Set<String> _shown = {};
  bool _permissionRequested = false;

  void dispose() => _session.removeListener(_update);

  void _update() {
    if (!_session.syncing) {
      for (final agentId in _shown.toList()) {
        _cancel(agentId);
      }
      return;
    }
    if (!_permissionRequested) {
      _permissionRequested = true;
      _notifier.requestPermission();
    }
    final agents = {for (final agent in _session.agents) agent.id: agent};
    for (final agentId in _attention.keys.toList()) {
      if (!agents.containsKey(agentId)) {
        _attention.remove(agentId);
        _cancel(agentId);
      }
    }
    for (final agent in agents.values) {
      final attention = attentionOf(agent);
      if (_attention.containsKey(agent.id) &&
          _attention[agent.id] == attention) {
        continue;
      }
      _attention[agent.id] = attention;
      if (attention != null && !_inForeground) {
        _show(agent, attention);
      } else {
        _cancel(agent.id);
      }
    }
  }

  bool get _inForeground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void _show(Agent agent, Attention attention) {
    final workspace = _session.workspace(agent.workspaceId);
    final who = [?workspace?.name, agent.name].join(' · ');
    _shown.add(agent.id);
    _notifier.show(
      notificationId(agent.id),
      title: switch (attention) {
        Attention.permission => '$who asks for a permission',
        Attention.question => '$who asks a question',
        Attention.failed => '$who stopped on an error',
        Attention.finished => '$who finished',
      },
      body: agent.summary,
      agentId: agent.id,
    );
  }

  void _cancel(String agentId) {
    _shown.remove(agentId);
    _notifier.cancel(notificationId(agentId));
  }
}

class LocalNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'agents',
      'Agents',
      channelDescription: 'Agents that need you or finished',
      importance: Importance.high,
      priority: Priority.high,
      onlyAlertOnce: true,
    ),
  );

  Future<void> initialize({ValueChanged<String>? onOpen}) => _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
    ),
    onDidReceiveNotificationResponse: (response) {
      if (response.payload case final agentId?) onOpen?.call(agentId);
    },
  );

  @override
  Future<void> start(ValueChanged<String> onOpen) async {
    await initialize(onOpen: onOpen);
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch != null && launch.didNotificationLaunchApp) {
      if (launch.notificationResponse?.payload case final agentId?) {
        onOpen(agentId);
      }
    }
  }

  @override
  Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  @override
  Future<void> show(
    int id, {
    required String title,
    required String body,
    required String agentId,
  }) => _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: _details,
    payload: agentId,
  );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}
