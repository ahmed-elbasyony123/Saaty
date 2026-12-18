#!/usr/bin/env bash
# Generates the Android project folder, applies the Saaty Android config,
# and fetches dependencies. Use this before `flutter run` or `flutter build`.
set -euo pipefail

cd "$(dirname "$0")/.."

echo "==> Creating Android project files"
flutter create . --platforms=android --org com.saaty.app
# flutter create adds a default widget_test.dart that does not match this app.
rm -f test/widget_test.dart

echo "==> Applying Saaty Android config (manifest, widgets, Gradle rules)"
if command -v python3 >/dev/null 2>&1; then
  python3 scripts/setup_android.py
else
  python scripts/setup_android.py
fi

echo "==> Fetching Flutter dependencies"
flutter pub get

echo "==> Generating app icons from assets/icon/app_icon.jpeg"
dart run flutter_launcher_icons

echo "Android is ready. Next: flutter run   or   flutter build apk --release --split-per-abi"
