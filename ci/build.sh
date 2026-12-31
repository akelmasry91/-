#!/bin/bash
set -e
find . -name '*.b64' -print0 | while IFS= read -r -d '' f; do base64 -d "$f" > "${f%.b64}"; done
flutter create --org com.fajr --project-name fajr_alarm --platforms=android .
find . -name '*.b64' -print0 | while IFS= read -r -d '' f; do base64 -d "$f" > "${f%.b64}"; done
flutter pub get
flutter analyze
flutter test
# permission_handler_android 14.x needs compileSdk 37; make sure the
# android-37 platform exists on the runner before building.
if [ -n "$ANDROID_HOME" ] && [ -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
  yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "platforms;android-37" >/dev/null || true
elif command -v sdkmanager >/dev/null 2>&1; then
  yes | sdkmanager "platforms;android-37" >/dev/null || true
fi
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk fajr-alarm.apk
# تحديث صفحة الهبوط مع كل نسخة: رقم البناء وتاريخه
python3 - <<'PY'
import os, re, datetime
p = 'docs/index.html'
s = open(p, encoding='utf-8').read()
v = f"بناء {os.environ.get('GITHUB_RUN_NUMBER','?')} — {datetime.date.today().isoformat()}"
s = re.sub(r'<!--VERSION-->.*?<!--/VERSION-->', f'<!--VERSION-->{v}<!--/VERSION-->', s, flags=re.S)
open(p, 'w', encoding='utf-8').write(s)
PY
git config user.name "github-actions"
git config user.email "actions@github.com"
git add docs/index.html
git commit -m "Update landing page for build ${GITHUB_RUN_NUMBER}" || true
git push origin HEAD:main || true
gh release create "fajr-alarm-build-${GITHUB_RUN_NUMBER}" fajr-alarm.apk --title "Fajr Alarm APK build ${GITHUB_RUN_NUMBER}" --notes "منبه الفجر APK" --target "${GITHUB_SHA}"
