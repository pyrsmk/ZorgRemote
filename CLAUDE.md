# Zorg Remote

Android companion of Zorg (`~/Dev/Zorg`), the macOS IDE driving Claude Code agents. Zorg owns the workspaces, the
terminals and the agents; Zorg Remote only shows and drives them, through Zorg.

Everything in the repository (code, UI strings, README, docs, commit messages) is in English.

## Connection to Zorg

- The protocol is shared with Zorg, which serves it: a WebSocket on the Mac's Tailscale address, JSON frames, versioned
  by `protocolVersion`. Its frames and their parsing live in `protocol.dart`, the WebSocket and the stored pairing in
  `connection.dart`. A change of the protocol is made on both sides at once.
- The screens only go through `ZorgSession`: it applies each `state` frame Zorg pushes as the base of the model, and
  every action the user takes is a call of its `CallQueue` (`calls.dart`), never a direct command. The screen shows the
  change at once: the model is Zorg's state with the change of each call still in the queue laid over it
  (`ZorgSession._rebuild`, by command). Nothing ever waits for Zorg on screen.
- The queue sends its calls one at a time, in order, while connected, and keeps them on the phone (`saveCalls`) so they
  survive a lost connection and the app being killed. Each call has an id of its own, sent as `call` with every try:
  Zorg answers a call it already ran without running it twice. Only a lost connection tries a call again; one Zorg
  refuses leaves the queue, its change undone and its error shown. An answered call stays laid over the state until the
  state shows its change (`ZorgSession._confirmed`), or `confirmationGrace` after its answer.
- What a call creates (an agent, a task list, a task) has a local id until Zorg answers its own (`local:` agent ids,
  negative list and task ids): the calls after it are given the real one, and screens opened on the local id keep
  finding it.
- A sent message waits greyed in the agent's `Outbox`, apart from its thread, until a user entry of the thread takes it
  (the same text, or else the first one the message did not predate, since Claude Code may rewrite what it receives),
  or Zorg refuses its call.
- Every title bar ends with `CallsIndicator`: the connection and the number of calls waiting, which it lists. An agent
  with a call waiting shows `WaitingSpinner` in place of its state.
- An agent's thread comes from Zorg, which reads Claude Code's transcript: the open agent screen watches its agent
  (`watch_agent`, again after a reconnection) and `ZorgSession` keeps only that one thread, reset or extended by
  `thread` frames. The phone never adds to it. A pending permission or question is the agent's `request` in the state,
  answered with `answer`.
- Files come in `file_chunk` frames after the `fetch_file` result; `RemoteFiles` (`files.dart`) caches them in the
  app's cache folder and hands them to `FilePlatform`, whose Android side is the `app.zorg_remote/files` channel of
  `MainActivity` (installer, Downloads, chooser, pickers, files shared to the app) with its `FileProvider`. Keep
  platform code behind that interface.
- Files go to an agent the other way: `MainActivity` copies what is picked or shared into the cache's `outgoing`
  folder; the `send` call uploads each with `RemoteFiles.upload` in `upload_file` commands (the first starts an upload,
  the next ones name it), each chunk a call of its own, and the message sent to the agent ends with the paths Zorg
  answers. The copies are deleted once the message is sent or refused.
- The phone keeps its own list of open workspaces (`connection.dart`, sent in `hello` and with `set_open`); Zorg serves
  its `catalog` of every workspace and the state of the open ones, whether loaded in its windows or not. Closing a
  workspace on the phone only removes it from that list. The agent command of the settings is also stored on the phone.
- Notifications have two sources sharing one id per agent (`notificationId`), so either replaces the other: while
  connected, `AgentNotifications` (`notifications.dart`) raises them from `state` frames; while no connection is open,
  Zorg sends Firebase data messages that `push.dart` turns into the same notifications, in the foreground and in the
  background isolate (`handleBackgroundPush`). The phone registers with its Firebase installation id (FID, the
  `register()` API, enabled by `firebase_messaging_installation_id_enabled` in the manifest), sent with
  `register_push` after each hello and when it changes. `android/app/google-services.json` holds no secret.
- A paired session always syncs: it connects as soon as it has a pairing and only stops when unpaired, by the phone or
  by Zorg's refusal. Pushes that come while unpaired are dropped, since Zorg still knows the phone.
- A notification tapped before Zorg lists its agent opens it once Zorg does.
- The plan usage of the Usage screen is the `usage` of the `state` frame: the last one an agent's status line gave Zorg,
  in Unix seconds, each window kept until Claude Code gives it again; a window past its reset is shown as reset.
- An agent's model and effort are its `model` and `effort` in the `state` frame, from its own status line, absent until it
  gave them. Its `ultracode` comes from its transcript, which Zorg reads since the status line does not tell it: absent
  while off.
- Task lists and tasks are identified by their workspace and integer ids, as in Zorg.
- Tests drive the app through `test/fake_zorg.dart`, a fake connection fed with `state` and `thread` frames, a fake
  `FilePlatform` and a fake `PushTarget`.
- The spinner of a working agent (`ZorgSpinner`, Zorg's neon ring) turns forever, which `pumpAndSettle` never sees the
  end of: the app tests run with animations disabled (set by `launch`), under which it stands still.
- On the emulator, Zorg's server is reachable at the Mac's Tailscale address, the only one it listens on; a pairing
  can be written into the debug app's `shared_prefs/FlutterSharedPreferences.xml` (key `flutter.pairing`) with
  `adb shell run-as app.zorg_remote`, since the emulator has no camera to scan the QR code.

## Conventions

- No code comments: names and structure carry the meaning.
- Defensive code only where a real case requires it. No speculative abstractions.
- `flutter analyze` clean, `dart format` formatted.
- Android only for now, but nothing Android-specific outside `android/` unless a feature requires it: iOS comes later
  from the same code.

## Builds

- Every build targets arm64 only, the processor of the developer's phone: `abiFilters` in
  `android/app/build.gradle.kts`, kept by `disable-abi-filtering=true` in `android/gradle.properties`, without which the
  Flutter Gradle plugin puts every ABI back. Add no other ABI.
- The release lint of the Flutter plugins (`lintVital*` tasks of every Gradle subproject but `app`) is turned off in
  `android/build.gradle.kts`: Android lint crashes while analyzing firebase_core and fails the release build. The
  app's own release lint still runs.
- After every APK build, send the APK itself in the conversation as an attached file (`SendUserFile`), not a link to
  its path: the developer installs it from their phone.
- The APK sent is always named `ZorgRemote-<version>.apk`, `<version>` being the `version` of `pubspec.yaml` without
  its build number: build the release APK, then copy `build/app/outputs/flutter-apk/app-release.apk` to
  `build/app/outputs/flutter-apk/ZorgRemote-<version>.apk` and send that copy.
- Before building an APK whose app changed since the last one sent, bump the version in `pubspec.yaml`: the patch for
  fixes only (0.1.0 → 0.1.1), the minor for a new feature (0.1.1 → 0.2.0), and the build number by one each time. An
  APK without changes keeps its version.

## Commands

See [DEVELOPMENT.md](DEVELOPMENT.md).
