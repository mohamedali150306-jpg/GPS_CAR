#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

WRAPPER_DIR="android/gradle/wrapper"
WRAPPER_JAR="$WRAPPER_DIR/gradle-wrapper.jar"
WRAPPER_URL="https://raw.githubusercontent.com/gradle/gradle/v8.1.1/gradle/wrapper/gradle-wrapper.jar"

mkdir -p "$WRAPPER_DIR"

if [ ! -s "$WRAPPER_JAR" ]; then
    echo "Gradle wrapper JAR is missing; downloading the Gradle 8.1.1 wrapper..."
    curl --fail --location --show-error \
        --connect-timeout 20 \
        --max-time 120 \
        --retry 3 \
        "$WRAPPER_URL" \
        --output "$WRAPPER_JAR"
fi

if [ ! -s "$WRAPPER_JAR" ]; then
    echo "ERROR: Gradle wrapper JAR is missing or empty."
    exit 1
fi

jar tf "$WRAPPER_JAR" >/dev/null
chmod +x android/gradlew

echo "Gradle wrapper is ready."
echo "Configured versions: Gradle 8.1.1, Android Gradle Plugin 8.1.0, Kotlin 1.9.22, Java 17."
