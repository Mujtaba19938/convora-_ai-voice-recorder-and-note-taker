"""Lets Android share audio (e.g. WhatsApp voice notes) and videos into Convora.

CI generates the Android project with `flutter create`, so this patches the
generated manifest: a SEND filter for audio and video, and singleTask so a share opens
the running app instead of a second copy.

Usage: python3 tool/android_share_filter.py android/app/src/main/AndroidManifest.xml
"""
import sys

path = sys.argv[1]
s = open(path).read()
assert 'android:launchMode="singleTop"' in s, 'MainActivity launchMode changed'
s = s.replace('android:launchMode="singleTop"', 'android:launchMode="singleTask"', 1)
share = (
    '<intent-filter>\n'
    '                <action android:name="android.intent.action.SEND"/>\n'
    '                <category android:name="android.intent.category.DEFAULT"/>\n'
    '                <data android:mimeType="audio/*"/>\n'
    '                <data android:mimeType="application/ogg"/>\n'
    '                <data android:mimeType="video/*"/>\n'
    '            </intent-filter>\n            '
)
# The first filter is MainActivity's launcher filter; add ours before it.
i = s.index('<intent-filter>')
s = s[:i] + share + s[i:]
open(path, 'w').write(s)
