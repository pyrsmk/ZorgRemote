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
