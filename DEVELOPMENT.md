# Development

## Stack

- [Flutter](https://flutter.dev) and Dart, targeting Android only for now.
- Android SDK, with the JDK bundled in Android Studio.

## Tools

1. Install Flutter: `brew install --cask flutter`.
2. Install [Android Studio](https://developer.android.com/studio), then in its SDK Manager the Android SDK Platform,
   the Build-Tools and the Command-line Tools.
3. Accept the Android SDK licenses: `flutter doctor --android-licenses`.
4. Check the setup: `flutter doctor`.

## Commands

- `flutter pub get`: installs the dependencies.
- `flutter run`: runs the app on the connected device or the running emulator.
- `flutter analyze`: checks the code.
- `flutter test`: runs the tests.
- `dart format .`: formats the code.
- `flutter build apk`: builds the release APK, for arm64 phones only, in `build/app/outputs/flutter-apk/`.
