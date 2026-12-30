import pathlib, shutil
main = pathlib.Path('android/app/src/main')
for d in ('layout', 'drawable', 'xml'):
    shutil.copytree(f'android_res/{d}', main / 'res' / d, dirs_exist_ok=True)
kt = main / 'kotlin/com/fajr/fajr_alarm'
shutil.copy('android_res/kotlin/Widgets.kt', kt / 'Widgets.kt')

m = main / 'AndroidManifest.xml'
s = m.read_text()
perms = ''.join(f'<uses-permission android:name="android.permission.{p}"/>\n' for p in
    ['CAMERA', 'INTERNET', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION',
     'USE_FULL_SCREEN_INTENT', 'USE_EXACT_ALARM', 'POST_NOTIFICATIONS'])
receivers = ''.join(f'''<receiver android:name=".{c}Widget" android:exported="true" android:label="{label}">
<intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE"/></intent-filter>
<meta-data android:name="android.appwidget.provider" android:resource="@xml/info_{c.lower()}"/>
</receiver>
''' for c, label in [('Next', 'الصلاة القادمة'), ('List', 'مواقيت اليوم'), ('Mini', 'مصغر')])
s = s.replace('<application', perms + '<application', 1)
s = s.replace('</application>', receivers + '</application>')
s = s.replace('<activity', '<activity android:showWhenLocked="true" android:turnScreenOn="true"', 1)
s = s.replace('android:label="fajr_alarm"', 'android:label="منبه الفجر"')
m.write_text(s)
