"""Gives the Android app Convora's own icon, name and notification icon.

CI generates the Android project with `flutter create`, which uses Flutter's
icon and the lowercase project name. This patches the generated project:
- an adaptive launcher icon (Android 8+) drawn from the in-app logo glyph,
  with a monochrome layer for Android 13 themed icons;
- the legacy PNGs from tool/android_icons for older phones;
- the label "Convora";
- a white status-bar icon for the recording notification.

Usage: python3 tool/android_branding.py android/app/src/main
"""
import os
import re
import shutil
import sys

sys.path.insert(0, os.path.dirname(__file__))
import convora_glyph as g  # noqa: E402

main = sys.argv[1]
res = os.path.join(main, 'res')
manifest_path = os.path.join(main, 'AndroidManifest.xml')
here = os.path.dirname(__file__)

NS = 'xmlns:android="http://schemas.android.com/apk/res/android"'


def write(relative, text):
    path = os.path.join(res, relative)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(text)


def vector(size, viewport, group):
    return (
        f'<vector {NS}\n'
        f'    android:width="{size}dp" android:height="{size}dp"\n'
        f'    android:viewportWidth="{viewport}" android:viewportHeight="{viewport}">\n'
        f'    {group}\n'
        '</vector>\n'
    )


# Status-bar icon: white glyph in 24dp (Android tints it).
write('drawable/ic_stat_convora.xml', vector(
    24, 24, g.vector_group(2.2, '#FFFFFFFF', (2, 3), 1)))

# Adaptive icon foreground: the glyph in the 66dp safe zone of 108dp.
scale = 56 / g.WIDTH
write('drawable/ic_launcher_foreground.xml', vector(
    108, 108, g.vector_group(
        2.2, '#FFFFFFFF',
        ((108 - g.WIDTH * scale) / 2, (108 - g.HEIGHT * scale) / 2), scale)))
write('values/ic_launcher_background.xml',
      '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
      f'    <color name="ic_launcher_background">{g.SAGE}</color>\n'
      '</resources>\n')
write('mipmap-anydpi-v26/ic_launcher.xml',
      f'<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon {NS}>\n'
      '    <background android:drawable="@color/ic_launcher_background"/>\n'
      '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
      '    <monochrome android:drawable="@drawable/ic_launcher_foreground"/>\n'
      '</adaptive-icon>\n')

# Legacy PNGs over Flutter's.
icons = os.path.join(here, 'android_icons')
for folder in sorted(os.listdir(icons)):
    target = os.path.join(res, folder)
    assert os.path.isdir(target), f'missing {folder} in the generated project'
    shutil.copyfile(os.path.join(icons, folder, 'ic_launcher.png'),
                    os.path.join(target, 'ic_launcher.png'))

s = open(manifest_path).read()
assert s.count('<application') == 1, 'expected one <application>'
s, n = re.subn(r'(<application[^>]*?android:label=")[^"]*(")',
               r'\1Convora\2', s, count=1)
assert n == 1, 'application label not found'
meta = (
    '<meta-data\n'
    '            android:name="com.convora.notification_icon"\n'
    '            android:resource="@drawable/ic_stat_convora"/>\n    '
)
assert s.count('</application>') == 1, 'expected one </application>'
s = s.replace('</application>', meta + '</application>', 1)
open(manifest_path, 'w').write(s)
