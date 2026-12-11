"""Lets Convora schedule to-do reminders with flutter_local_notifications.

CI generates the Android project with `flutter create`, so this patches it:
- the manifest: the plugin's receivers, which show scheduled reminders and
  put them back after a reboot or an app update, and the exact-alarm
  permission;
- app/build.gradle.kts: core library desugaring, which the plugin needs;
- res/raw/keep.xml: keeps the notification icon, which the plugin looks up
  by name, through resource shrinking.

Usage: python3 tool/android_reminders.py android/app
"""
import os
import sys

app = sys.argv[1]
manifest_path = os.path.join(app, 'src', 'main', 'AndroidManifest.xml')
gradle_path = os.path.join(app, 'build.gradle.kts')

s = open(manifest_path).read()
# SCHEDULE_EXACT_ALARM lets reminders come on the minute once the user
# allows "Alarms & reminders" (asked in the app); without it they're inexact.
for permission in ('RECEIVE_BOOT_COMPLETED', 'SCHEDULE_EXACT_ALARM'):
    if f'android.permission.{permission}"' not in s:
        assert s.count('<application') == 1, 'expected one <application>'
        s = s.replace(
            '<application',
            f'<uses-permission android:name="android.permission.{permission}"/>\n    <application',
            1,
        )
pkg = 'com.dexterous.flutterlocalnotifications'
receivers = (
    f'<receiver android:exported="false" android:name="{pkg}.ScheduledNotificationReceiver"/>\n'
    f'        <receiver android:exported="false" android:name="{pkg}.ScheduledNotificationBootReceiver">\n'
    '            <intent-filter>\n'
    '                <action android:name="android.intent.action.BOOT_COMPLETED"/>\n'
    '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>\n'
    '                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>\n'
    '                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>\n'
    '            </intent-filter>\n'
    '        </receiver>\n    '
)
assert s.count('</application>') == 1, 'expected one </application>'
s = s.replace('</application>', receivers + '</application>', 1)
open(manifest_path, 'w').write(s)

g = open(gradle_path).read()
anchor = '    compileOptions {\n'
assert g.count(anchor) == 1, 'compileOptions not found'
g = g.replace(anchor, anchor + '        isCoreLibraryDesugaringEnabled = true\n', 1)
g += (
    '\ndependencies {\n'
    '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
    '}\n'
)
open(gradle_path, 'w').write(g)

raw = os.path.join(app, 'src', 'main', 'res', 'raw')
os.makedirs(raw, exist_ok=True)
keep = os.path.join(raw, 'keep.xml')
assert not os.path.exists(keep), 'keep.xml already exists'
with open(keep, 'w') as f:
    f.write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources xmlns:tools="http://schemas.android.com/tools"\n'
        '    tools:keep="@drawable/ic_stat_convora"/>\n'
    )
