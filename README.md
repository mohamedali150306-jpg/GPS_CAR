# RoboCar GPS Controller — Flutter app

Connection architecture: **Android phone hotspot ⇄ Wi-Fi ⇄ car ESP32** (WebSocket server on port 81, JSON messages, firmware F10 `comms.cpp`, protocol v1). The phone does not need a cable or a bridge ESP32.

## Build configuration

The CodeMagic workflow builds a release APK using:

- Flutter 3.24.5
- Java 17
- Android Gradle Plugin 8.1.0
- Gradle 8.1.1
- Kotlin Gradle plugin 1.9.22
- CodeMagic build machine: `mac_mini_m2`

The versions are kept together deliberately: Kotlin Gradle Plugin 1.9.22 is within its documented fully-supported Gradle 8.1.1 / AGP 8.1.0 range. The Flutter Android Gradle files use Flutter's declarative Plugin DSL.

## Build output

CodeMagic produces:

`build/app/outputs/flutter-apk/app-release.apk`

The current release build uses the debug signing key for testing. Configure a private release keystore in CodeMagic before publishing through Google Play.

## App source

The existing app source in `lib/`, manifest, permissions, UI, GPS, WebSocket control, and assets are retained. This build configuration update does not change the car communication protocol or user interface.
