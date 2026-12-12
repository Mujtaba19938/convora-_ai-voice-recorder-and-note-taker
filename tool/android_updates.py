"""Lets the sideloaded Convora APK update itself from GitHub Releases.

The app checks the repo's latest release, downloads convora.apk into its
cache, and hands it to Android's installer, which asks the user and only
accepts an APK signed with the same key as the installed app.

Google Play doesn't allow apps to update themselves, so CI runs this only
for the APK, after building the Play bundle (AAB) without it. It adds:
- Updates.kt: the method channel com.convora.convora/updates;
- a MainActivity patch that attaches the channel;
- REQUEST_INSTALL_PACKAGES and a FileProvider for the downloaded APK.

Run after tool/android_phone_audio.py.

Usage: python3 tool/android_updates.py android/app
"""
import glob
import os
import re
import sys

app = sys.argv[1]
main = os.path.join(app, 'src', 'main')
res = os.path.join(main, 'res')

activities = glob.glob(os.path.join(main, 'kotlin', '**', 'MainActivity.kt'), recursive=True)
assert len(activities) == 1, f'expected one MainActivity.kt, found {activities}'
activity_path = activities[0]
kotlin_dir = os.path.dirname(activity_path)
package = re.search(r'^package ([\w.]+)', open(activity_path).read(), re.M).group(1)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(text)


write(os.path.join(kotlin_dir, 'Updates.kt'), f'''package {package}

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.lang.ref.WeakReference

/** Installs a downloaded update through Android's own installer screen. */
object UpdatesChannel {{
    private const val NAME = "{package}/updates"
    private var activity: WeakReference<Activity>? = null

    fun attach(activity: Activity, messenger: BinaryMessenger) {{
        this.activity = WeakReference(activity)
        MethodChannel(messenger, NAME).setMethodCallHandler {{ call, result ->
            val host = this.activity?.get()
            if (host == null) {{
                result.error("no_activity", "Convora isn't open", null)
                return@setMethodCallHandler
            }}
            when (call.method) {{
                "canInstall" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                        host.packageManager.canRequestPackageInstalls(),
                )
                "openInstallSettings" -> {{
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                        host.startActivity(
                            Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:${{host.packageName}}"),
                            ),
                        )
                    }}
                    result.success(null)
                }}
                "install" -> {{
                    val file = File(call.argument<String>("path")!!)
                    if (!file.exists()) {{
                        result.error("missing", "The update wasn't downloaded", null)
                        return@setMethodCallHandler
                    }}
                    val uri = FileProvider.getUriForFile(
                        host,
                        "${{host.packageName}}.updates",
                        file,
                    )
                    val intent = Intent(Intent.ACTION_VIEW)
                        .setDataAndType(uri, "application/vnd.android.package-archive")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try {{
                        host.startActivity(intent)
                        result.success(null)
                    }} catch (e: ActivityNotFoundException) {{
                        result.error("no_installer", e.toString(), null)
                    }}
                }}
                else -> result.notImplemented()
            }}
        }}
    }}
}}
''')

write(os.path.join(res, 'xml', 'update_paths.xml'),
      '<?xml version="1.0" encoding="utf-8"?>\n'
      '<paths>\n'
      '    <cache-path name="updates" path="updates/"/>\n'
      '</paths>\n')

# --- MainActivity -------------------------------------------------------------

s = open(activity_path).read()
anchor = '        PhoneAudioChannel.attach(this, flutterEngine.dartExecutor.binaryMessenger)\n'
assert s.count(anchor) == 1, 'run after tool/android_phone_audio.py'
s = s.replace(anchor, anchor +
              '        UpdatesChannel.attach(this, flutterEngine.dartExecutor.binaryMessenger)\n')
open(activity_path, 'w').write(s)

# --- Manifest -------------------------------------------------------------------

manifest = os.path.join(main, 'AndroidManifest.xml')
m = open(manifest).read()
permission = 'android.permission.REQUEST_INSTALL_PACKAGES'
assert f'"{permission}"' not in m, 'already patched'
assert m.count('<application') == 1, 'expected one <application>'
m = m.replace('<application',
              f'<uses-permission android:name="{permission}"/>\n    <application', 1)
provider = '''<provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.updates"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/update_paths"/>
        </provider>
    '''
assert m.count('</application>') == 1, 'expected one </application>'
m = m.replace('</application>', provider + '</application>', 1)
open(manifest, 'w').write(m)
