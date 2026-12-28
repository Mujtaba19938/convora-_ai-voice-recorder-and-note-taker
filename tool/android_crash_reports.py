"""Adds Firebase Crashlytics to the generated Android project.

- The Google services and Crashlytics Gradle plugins. Without the second
  one the app stops at launch ("The Crashlytics build ID is missing").
- app/google-services.json, written from lib/firebase_options.dart, so the
  project's public ids are kept in one place.
- Collection off in the manifest: nothing is sent until the app has read
  the user's setting and turned it on (lib/core/crash_reports.dart).
- The file that makes shrunk Android code readable in reports is uploaded
  only when CRASHLYTICS_UPLOAD=true, so trial builds send nothing.

Usage: python3 tool/android_crash_reports.py android
"""
import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
app = root / 'app'

options = pathlib.Path('lib/firebase_options.dart').read_text()
android = options.split('FirebaseOptions android = FirebaseOptions(', 1)[1]
android = android.split(');', 1)[0]
value = dict(re.findall(r"(\w+): '([^']+)'", android))


def replace_once(path, old, new):
    s = path.read_text()
    assert s.count(old) == 1, f'{path}: expected one {old!r}'
    path.write_text(s.replace(old, new))


(app / 'google-services.json').write_text(json.dumps({
    'project_info': {
        'project_number': value['messagingSenderId'],
        'project_id': value['projectId'],
        'storage_bucket': value['storageBucket'],
    },
    'client': [{
        'client_info': {
            'mobilesdk_app_id': value['appId'],
            'android_client_info': {'package_name': 'com.convora.convora'},
        },
        'oauth_client': [],
        'api_key': [{'current_key': value['apiKey']}],
        'services': {
            'appinvite_service': {'other_platform_oauth_client': []},
        },
    }],
    'configuration_version': '1',
}, indent=2))

s = (root / 'settings.gradle.kts').read_text()
s, n = re.subn(
    r'(    id\("com\.android\.application"\) version "[^"]+" apply false\n)',
    r'\1'
    '    id("com.google.gms.google-services") version "4.6.0" apply false\n'
    '    id("com.google.firebase.crashlytics") version "3.0.8" apply false\n',
    s,
)
assert n == 1, 'settings.gradle.kts: no Android plugin line'
(root / 'settings.gradle.kts').write_text(s)

gradle = app / 'build.gradle.kts'
replace_once(
    gradle,
    '    id("com.android.application")\n',
    '    id("com.android.application")\n'
    '    id("com.google.gms.google-services")\n'
    '    id("com.google.firebase.crashlytics")\n',
)
s = gradle.read_text()
s, n = re.subn(
    r'(\n        release \{\n)',
    r'\1'
    '            configure<com.google.firebase.crashlytics.buildtools.gradle'
    '.CrashlyticsExtension> {\n'
    '                mappingFileUploadEnabled =\n'
    '                    System.getenv("CRASHLYTICS_UPLOAD") == "true"\n'
    '            }\n',
    s,
)
assert n == 1, 'build.gradle.kts: expected one release build type'
gradle.write_text(s)

replace_once(
    app / 'src/main/AndroidManifest.xml',
    '</application>',
    '    <meta-data\n'
    '            android:name="firebase_crashlytics_collection_enabled"\n'
    '            android:value="false" />\n'
    '    </application>',
)
