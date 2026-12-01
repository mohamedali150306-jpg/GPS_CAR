# GitHub + CodeMagic setup guide

## 1. Upload the updated files

Upload the replacement files from this package to the matching paths in the root of your existing GitHub repository. Do not create an extra nested `GPS_CAR-main` directory in the repository.

The replacement list is in `UPLOAD_NOTES.txt`.

## 2. CodeMagic workflow

The workflow ID is `android-workflow`. It is configured to use `mac_mini_m2`, Flutter 3.24.5, and Java 17. Linux is intentionally not selected because it is disabled in the current CodeMagic account's machine selector.

For automatic builds on pushes to `main`, ensure the GitHub webhook is enabled in CodeMagic: Application settings → Webhooks → Create webhook.

You can also start a build manually from CodeMagic by selecting branch `main` and workflow `android-workflow`.

## 3. Gradle wrapper

The repository does not include `gradle-wrapper.jar`. Before building, `scripts/setup.sh` downloads the Gradle 8.1.1 wrapper JAR from the Gradle GitHub repository, validates that it is a readable JAR, and makes `android/gradlew` executable. The script does not run `flutter create` and does not regenerate or overwrite Android project files.

## 4. Build artifact

After a successful build, download:

`build/app/outputs/flutter-apk/app-release.apk`

The release build currently uses Gradle's debug signing configuration for testing. Do not use that APK as a Play Store production release; configure a private release keystore in CodeMagic first.

## 5. If the build remains on Waiting

`Waiting` occurs before the YAML scripts run. Changing Gradle, Flutter, or Dart files cannot fix machine allocation. Keep the build on the available macOS M2 instance and contact CodeMagic support if it remains queued for an extended period.
