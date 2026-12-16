# Zorg Remote

Android companion of Zorg (`~/Dev/Zorg`), the macOS IDE driving Claude Code agents. Zorg owns the workspaces, the
terminals and the agents; Zorg Remote only shows and drives them, through Zorg.

Everything in the repository (code, UI strings, README, docs, commit messages) is in English.

Zorg does not serve Zorg Remote yet: `ZorgSession` holds the demo data of `demo.dart` and simulates the agents'
replies. The screens only go through `ZorgSession`, so that the connection to Zorg replaces the demo without touching
them.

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
- After every APK build, give its download link in the conversation: a Markdown link to its absolute path.

## Commands

See [DEVELOPMENT.md](DEVELOPMENT.md).
