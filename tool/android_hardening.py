"""Hardens the generated Android manifest.

- android:allowBackup="false": recordings and transcripts stay out of
  Android's device backups and `adb backup`; Convora has its own signed-in
  cloud backup.
- android:usesCleartextTraffic="false": every connection is HTTPS, even on
  Android 7-8, where plain HTTP is otherwise allowed.

Usage: python3 tool/android_hardening.py android/app/src/main/AndroidManifest.xml
"""
import sys

path = sys.argv[1]
s = open(path).read()
assert s.count('<application') == 1, 'expected one <application>'
for attr in ('android:allowBackup', 'android:usesCleartextTraffic'):
    assert attr not in s, f'{attr} already set'
s = s.replace(
    '<application',
    '<application\n        android:allowBackup="false"\n        android:usesCleartextTraffic="false"',
    1,
)
open(path, 'w').write(s)
