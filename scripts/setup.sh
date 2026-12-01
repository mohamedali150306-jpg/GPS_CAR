
#!/bin/bash
set -euxo pipefail

echo "========== ROBOCAR SETUP =========="

WRAPPER_DIR="android/gradle/wrapper"
WRAPPER_JAR="$WRAPPER_DIR/gradle-wrapper.jar"

mkdir -p "$WRAPPER_DIR"

if [ ! -s "$WRAPPER_JAR" ]; then
    echo "Downloading Gradle 8.4 wrapper..."

    curl --fail --location \
        --connect-timeout 20 \
        --max-time 120 \
        --retry 3 \
        --show-error \
        "https://raw.githubusercontent.com/gradle/gradle/v8.4.0/gradle/wrapper/gradle-wrapper.jar" \
        --output "$WRAPPER_JAR"
fi

if [ ! -s "$WRAPPER_JAR" ]; then
    echo "ERROR: Gradle wrapper download failed."
    exit 1
fi

chmod +x android/gradlew

echo "Gradle wrapper successfully prepared."
echo "========== SETUP COMPLETED =========="
