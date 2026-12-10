"""Lets Convora keep recording and transcribing with the phone locked.

CI generates the Android project with `flutter create`, so this patches the
generated manifest: the permissions a foreground service needs, and the
service from flutter_foreground_task, typed for the microphone and uploads.

Usage: python3 tool/android_background.py android/app/src/main/AndroidManifest.xml
"""
import sys

path = sys.argv[1]
s = open(path).read()
permissions = [
    'FOREGROUND_SERVICE',
    'FOREGROUND_SERVICE_MICROPHONE',
    'FOREGROUND_SERVICE_DATA_SYNC',
    'POST_NOTIFICATIONS',
    'WAKE_LOCK',
    'REQUEST_IGNORE_BATTERY_OPTIMIZATIONS',
]
uses = ''.join(
    f'<uses-permission android:name="android.permission.{p}"/>\n    '
    for p in permissions
    if f'android.permission.{p}"' not in s
)
assert s.count('<application') == 1, 'expected one <application>'
s = s.replace('<application', uses + '<application', 1)
service = (
    '<service\n'
    '            android:name="com.pravera.flutter_foreground_task.service.ForegroundService"\n'
    '            android:foregroundServiceType="microphone|dataSync"\n'
    '            android:exported="false"\n'
    # Stop when the app is swiped away from Recents, not when the screen locks.
    '            android:stopWithTask="true"/>\n    '
)
assert s.count('</application>') == 1, 'expected one </application>'
s = s.replace('</application>', service + '</application>', 1)
open(path, 'w').write(s)
