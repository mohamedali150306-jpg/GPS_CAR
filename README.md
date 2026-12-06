# RoboCar GPS Controller — Flutter app

Connection architecture: **Android phone ⇄ Wi-Fi ⇄ ESP32** using the supplied firmware's HTTP API on port 80. The app polls `/status` and sends `/drive`, `/stop`, `/manual`, `/go`, and `/cal` requests. This firmware does not run a WebSocket server.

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

The Flutter transport now matches the uploaded `gps_robot_car` firmware. Four DC motors are grouped as left/right pairs and controlled as two skid-steer channels by the dual-channel L298N. The app reads the four ultrasonic distances, NEO-6M GPS, GY-271 heading, and battery voltage from `/status`. Battery percentage is estimated for the 3S LiPo from 10.5 V (low threshold) to 12.6 V (full). The firmware currently supports one GPS destination at a time; waypoint lists and stored-home commands are not part of its HTTP API. The Return-to-Phone action is implemented by repeatedly updating the GPS target with the phone's current coordinates.


## Car Wi-Fi setup

The firmware first attempts to join the configured phone hotspot. In `gps_robot_car/connection.cpp`, replace `your_hotspot` and `your_password` with the actual 2.4 GHz hotspot credentials before flashing. If it cannot join, it creates the `GPSCar` Wi-Fi network with password `12345678`; connect the phone to that network and use `http://192.168.4.1` (or enter `192.168.4.1` in the app).
