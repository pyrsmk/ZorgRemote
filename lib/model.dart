enum AgentState {
  asleep,
  idle,
  working,
  waitingForPermission,
  waitingForAnswer,
}

class Workspace {
  Workspace({
    required this.id,
    required this.name,
    this.running = true,
    this.projects = const [],
  });

  final String id;
  final String name;
  final bool running;
  final List<Project> projects;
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

class Project {
  const Project({required this.name, required this.folder, this.branch});

  final String name;
  final String folder;
  final String? branch;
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

  Iterable<Task> get done => tasks.where((task) => task.done);
}

class Task {
  Task(this.text, {required this.id, this.done = false, this.reference});

  final int id;
  final String text;
  final bool done;
  final String? reference;
}

class Agent {
  Agent({
    required this.id,
    required this.workspaceId,
    required this.name,
    this.state = AgentState.idle,
    this.unread = false,
    this.error,
    this.request,
    this.last,
  });

  final String id;
  final String workspaceId;
  final String name;
  final AgentState state;
  final bool unread;
  final String? error;
  final AgentRequest? request;
  final String? last;

  bool get isWaiting =>
      state == AgentState.waitingForPermission ||
      state == AgentState.waitingForAnswer;

  bool get isBusy => state == AgentState.working || isWaiting;

  bool get isAsleep => state == AgentState.asleep;

  bool get isFinishedUnread => state == AgentState.idle && unread;

  bool get isFailed => isFinishedUnread && error != null;

  bool get acceptsMessages => state == AgentState.idle || isAsleep;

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
