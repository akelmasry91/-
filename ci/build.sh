#!/bin/bash
set -e
find . -name '*.b64' -print0 | while IFS= read -r -d '' f; do base64 -d "$f" > "${f%.b64}"; done
flutter create --org com.fajr --project-name fajr_alarm --platforms=android .
find . -name '*.b64' -print0 | while IFS= read -r -d '' f; do base64 -d "$f" > "${f%.b64}"; done
flutter pub get
flutter analyze
flutter test
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk fajr-alarm.apk
gh release create "fajr-alarm-build-${GITHUB_RUN_NUMBER}" fajr-alarm.apk --title "Fajr Alarm APK build ${GITHUB_RUN_NUMBER}" --notes "منبه الفجر APK" --target "${GITHUB_SHA}"
