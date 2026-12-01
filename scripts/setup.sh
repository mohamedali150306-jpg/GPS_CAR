#!/bin/bash
set -e

if [ ! -f "android/gradle/wrapper/gradle-wrapper.jar" ]; then
  echo "Regenerating Android wrapper files via Flutter..."
  flutter create --platforms android --project-name robocar_controller --org com.example .
fi

chmod +x android/gradlew || true
echo "Setup complete."
