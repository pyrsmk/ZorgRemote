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
    List<ThreadEntry>? thread,
  }) : thread = thread ?? [];

  final String id;
  final String workspaceId;
  final String name;
  final AgentState state;
  final bool unread;
  final List<ThreadEntry> thread;

  bool get isWaiting =>
      state == AgentState.waitingForPermission ||
      state == AgentState.waitingForAnswer;

  bool get isBusy => state == AgentState.working || isWaiting;

  bool get isAsleep => state == AgentState.asleep;

  bool get isFinishedUnread => state == AgentState.idle && unread;

  bool get acceptsMessages => state == AgentState.idle || isAsleep;

  String get summary {
    for (final entry in thread.reversed) {
      final text = entry.summary;
      if (text != null) return text;
    }
    return '';
  }
}

sealed class ThreadEntry {
  String? get summary;
}

class UserMessage extends ThreadEntry {
  UserMessage(this.text);

  final String text;

  @override
  String get summary => text;
}

class AgentMessage extends ThreadEntry {
  AgentMessage(this.text);

  final String text;

  @override
  String get summary => text;
}

class ToolAction extends ThreadEntry {
  ToolAction(this.title, {this.detail});

  final String title;
  final ActionDetail? detail;

  @override
  String get summary => title;
}

sealed class ActionDetail {}

class DiffDetail extends ActionDetail {
  DiffDetail(this.lines);

  final List<String> lines;

  int get added => lines.where((line) => line.startsWith('+')).length;

  int get removed => lines.where((line) => line.startsWith('-')).length;
}

class OutputDetail extends ActionDetail {
  OutputDetail(this.text);

  final String text;
}

class PermissionRequest extends ThreadEntry {
  PermissionRequest(this.prompt, {required this.detail, required this.options});

  final String prompt;
  final String detail;
  final List<String> options;
  String? answer;

  @override
  String get summary => answer == null ? prompt : '$prompt $answer';
}

class Question extends ThreadEntry {
  Question(this.question, {required this.options});

  final String question;
  final List<String> options;
  String? answer;

  @override
  String get summary => question;
}

class Notice extends ThreadEntry {
  Notice(this.text);

  final String text;

  @override
  String? get summary => null;
}
