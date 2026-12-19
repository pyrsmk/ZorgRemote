import 'package:flutter_test/flutter_test.dart';
import 'package:zorg_remote/model.dart';

ThreadEntry user(String id, String text) =>
    ThreadEntry(id: id, role: EntryRole.user, text: text);

AgentThread threadOf(List<ThreadEntry> entries) => AgentThread('agent')
  ..entries.addAll(entries)
  ..received = true;

void main() {
  test('a message leaves the outbox when the agent takes it', () {
    final before = [user('u1', 'Continue')];
    final outbox = Outbox()
      ..add('Continue', threadOf(before))
      ..add('Then the docs', threadOf(before));

    outbox.settle(before);
    expect(outbox.messages.map((message) => message.text), [
      'Continue',
      'Then the docs',
    ]);

    outbox.settle([...before, user('u2', 'Continue')]);
    expect(outbox.messages.map((message) => message.text), ['Then the docs']);
  });

  test('an entry Claude Code rewrote takes the oldest message, once', () {
    final outbox = Outbox()
      ..add('Look at /tmp/shot.png', threadOf([]))
      ..add('And this one', threadOf([]));
    final entries = [user('u1', 'Look at [Image #1]')];

    outbox
      ..settle(entries)
      ..settle(entries);

    expect(outbox.messages.map((message) => message.text), ['And this one']);
  });

  test('without a thread, only the same text takes a message', () {
    final outbox = Outbox()..add('Sort the notes', null);

    outbox.settle([user('u1', 'Something else')]);
    expect(outbox.messages, hasLength(1));

    outbox.settle([user('u1', 'Something else'), user('u2', 'Sort the notes')]);
    expect(outbox.messages, isEmpty);
  });
}
