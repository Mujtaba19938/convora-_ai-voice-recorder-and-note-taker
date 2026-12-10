"""Lets Convora lock itself with the phone's fingerprint, face or screen lock.

CI generates the Android project with `flutter create`, so this patches it
for local_auth:
- MainActivity.kt: extends FlutterFragmentActivity, which the biometric
  prompt needs;
- the launch theme: an AppCompat theme, without which the prompt crashes
  on Android 8 and older (the app supports Android 7 and up);
- app/build.gradle.kts: the AppCompat library that theme comes from;
- the manifest: USE_BIOMETRIC (the plugin merges it too; this keeps it
  explicit).

Usage: python3 tool/android_app_lock.py android/app
"""
import glob
import os
import sys

app = sys.argv[1]
main = os.path.join(app, 'src', 'main')

activities = glob.glob(os.path.join(main, 'kotlin', '**', 'MainActivity.kt'), recursive=True)
assert len(activities) == 1, f'expected one MainActivity.kt, found {activities}'
path = activities[0]
s = open(path).read()
old_import = 'import io.flutter.embedding.android.FlutterActivity\n'
old_class = 'class MainActivity : FlutterActivity()'
assert old_import in s and old_class in s, 'MainActivity template changed'
s = s.replace(old_import, 'import io.flutter.embedding.android.FlutterFragmentActivity\n')
s = s.replace(old_class, 'class MainActivity : FlutterFragmentActivity()')
open(path, 'w').write(s)

appcompat = 'Theme.AppCompat.DayNight.NoActionBar'
for folder, parent in (
    ('values', '@android:style/Theme.Light.NoTitleBar'),
    ('values-night', '@android:style/Theme.Black.NoTitleBar'),
):
    styles = os.path.join(main, 'res', folder, 'styles.xml')
    t = open(styles).read()
    old = f'<style name="LaunchTheme" parent="{parent}">'
    assert t.count(old) == 1, f'LaunchTheme not found in {styles}'
    t = t.replace(old, f'<style name="LaunchTheme" parent="{appcompat}">')
    open(styles, 'w').write(t)

gradle = os.path.join(app, 'build.gradle.kts')
g = open(gradle).read()
g += (
    '\ndependencies {\n'
    '    implementation("androidx.appcompat:appcompat:1.7.1")\n'
    '}\n'
)
open(gradle, 'w').write(g)

manifest = os.path.join(main, 'AndroidManifest.xml')
m = open(manifest).read()
if 'android.permission.USE_BIOMETRIC"' not in m:
    assert m.count('<application') == 1, 'expected one <application>'
    m = m.replace(
        '<application',
        '<uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n    <application',
        1,
    )
open(manifest, 'w').write(m)
