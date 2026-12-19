enum AgentState {
  asleep,
  idle,
  working,
  waitingForPermission,
  waitingForAnswer,
}

class Workspace {
  Workspace({required this.id, required this.name, this.running = true});

  final String id;
  final String name;
  final bool running;
}

class CatalogEntry {
  const CatalogEntry({
    required this.id,
    required this.name,
    this.folders = const [],
  });

  final String id;
  final String name;
  final List<String> folders;
}

class PlanUsage {
  PlanUsage({this.fiveHour, this.sevenDay, required this.updatedAt});

  final UsageWindow? fiveHour;
  final UsageWindow? sevenDay;
  final DateTime updatedAt;
}

class UsageWindow {
  UsageWindow({required this.usedPercentage, required this.resetsAt});

  final int usedPercentage;
  final DateTime resetsAt;
}

class TaskList {
  TaskList({
    required this.id,
    required this.workspaceId,
    required this.name,
    List<Task>? tasks,
  }) : tasks = tasks ?? [];

  final int id;
  final String workspaceId;
  final String name;
  final List<Task> tasks;

  Iterable<Task> get open => tasks.where((task) => !task.done);

  TaskList copyWith({String? name, List<Task>? tasks}) => TaskList(
    id: id,
    workspaceId: workspaceId,
    name: name ?? this.name,
    tasks: tasks ?? [...this.tasks],
  );

  Iterable<Task> get done => tasks.where((task) => task.done);
}

class Task {
  Task(this.text, {required this.id, this.done = false, this.reference});

  final int id;
  final String text;
  final bool done;
  final String? reference;

  Task copyWith({int? id, String? text, bool? done}) => Task(
    text ?? this.text,
    id: id ?? this.id,
    done: done ?? this.done,
    reference: reference,
  );
}

class Agent {
  Agent({
    required this.id,
    required this.workspaceId,
    required this.name,
    String? label,
    this.state = AgentState.idle,
    this.unread = false,
    this.error,
    this.request,
    this.last,
    this.model,
    this.effort,
    this.ultracode = false,
    this.pending = false,
  }) : label = label ?? name;

  final String id;
  final String workspaceId;
  final String name;
  final String label;
  final AgentState state;
  final bool unread;
  final String? error;
  final AgentRequest? request;
  final String? last;
  final String? model;
  final String? effort;
  final bool ultracode;
  final bool pending;

  Agent copyWith({
    AgentState? state,
    bool? unread,
    bool withoutRequest = false,
    String? effort,
    bool? ultracode,
    bool? pending,
  }) => Agent(
    id: id,
    workspaceId: workspaceId,
    name: name,
    label: label,
    state: state ?? this.state,
    unread: unread ?? this.unread,
    error: error,
    request: withoutRequest ? null : request,
    last: last,
    model: model,
    effort: effort ?? this.effort,
    ultracode: ultracode ?? this.ultracode,
    pending: pending ?? this.pending,
  );

  String get modelLine => [model, effort].nonNulls.join(' · ');

  bool get isWaiting =>
      state == AgentState.waitingForPermission ||
      state == AgentState.waitingForAnswer;

  bool get isBusy => state == AgentState.working || isWaiting;

  bool get isAsleep => state == AgentState.asleep;

  bool get isFinishedUnread => state == AgentState.idle && unread;

  bool get isFailed => isFinishedUnread && error != null;

  bool get acceptsMessages => !isWaiting;

  String get summary =>
      request?.description ?? (isFailed ? error : null) ?? last ?? '';
}

sealed class AgentRequest {
  AgentRequest(this.key, {this.id});

  final String key;
  final String? id;

  String get description;
}

class PermissionRequest extends AgentRequest {
  PermissionRequest(
    super.key, {
    super.id,
    required this.tool,
    required this.summary,
    required this.options,
  });

  final String tool;
  final String summary;
  final List<String> options;

  @override
  String get description => summary.isEmpty ? tool : '$tool: $summary';
}

class QuestionRequest extends AgentRequest {
  QuestionRequest(super.key, {super.id, required this.questions});

  final List<RequestQuestion> questions;

  @override
  String get description => questions.map((q) => q.question).join(' · ');
}

class RequestQuestion {
  const RequestQuestion({
    required this.question,
    required this.options,
    this.header,
    this.multi = false,
  });

  final String question;
  final String? header;
  final List<QuestionOption> options;
  final bool multi;
}

class QuestionOption {
  const QuestionOption({required this.label, this.description});

  final String label;
  final String? description;
}

enum EntryRole { user, assistant, tool }

class ThreadEntry {
  const ThreadEntry({
    required this.id,
    required this.role,
    this.text = '',
    this.time,
    this.tool,
    this.summary,
    this.error = false,
    this.files = const [],
  });

  final String id;
  final EntryRole role;
  final String text;
  final DateTime? time;
  final String? tool;
  final String? summary;
  final bool error;
  final List<RemoteFile> files;
}

class AgentThread {
  AgentThread(this.agentId);

  final String agentId;
  final List<ThreadEntry> entries = [];
  bool truncated = false;
  bool received = false;
}

class RemoteFile {
  const RemoteFile({
    required this.path,
    required this.name,
    required this.size,
    required this.mime,
  });

  final String path;
  final String name;
  final int size;
  final String mime;

  bool get isImage => mime.startsWith('image/');

  bool get isApk =>
      mime == 'application/vnd.android.package-archive' ||
      name.toLowerCase().endsWith('.apk');
}

class OutgoingMessage {
  OutgoingMessage(this.text, this.before, {this.call});

  String text;
  final Set<String>? before;
  final String? call;

  bool predates(ThreadEntry entry) => before?.contains(entry.id) ?? false;
}

class Outbox {
  final List<OutgoingMessage> messages = [];
  final Set<String> _handled = {};

  OutgoingMessage add(String text, AgentThread? thread, {String? call}) {
    final message = OutgoingMessage(
      text.trim(),
      thread != null && thread.received
          ? {
              for (final entry in thread.entries)
                if (entry.role == EntryRole.user) entry.id,
            }
          : null,
      call: call,
    );
    messages.add(message);
    return message;
  }

  void drop(OutgoingMessage message) {
    messages.remove(message);
    if (messages.isEmpty) _handled.clear();
  }

  void settle(Iterable<ThreadEntry> entries) {
    for (final entry in entries) {
      if (entry.role != EntryRole.user || _handled.contains(entry.id)) continue;
      final fresh = messages.where((message) => !message.predates(entry));
      final handled =
          fresh
              .where((message) => message.text == entry.text.trim())
              .firstOrNull ??
          fresh.where((message) => message.before != null).firstOrNull;
      if (handled == null) continue;
      _handled.add(entry.id);
      messages.remove(handled);
    }
    if (messages.isEmpty) _handled.clear();
  }
}

const effortLevels = ['low', 'medium', 'high', 'xhigh', 'max'];
