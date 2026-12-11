"""Lets people start a Convora recording in one tap from outside the app.

CI generates the Android project with `flutter create`, so this adds:
- a home-screen widget (RecordWidgetProvider) with a Record button;
- a Quick Settings tile (RecordTileService);
- a long-press app shortcut, "New recording".

All three open MainActivity with convora://app/record. Flutter's deep
linking hands "/record" to the router, and the recording screen starts
recording as it opens. MainActivity is singleTask (see
tool/android_share_filter.py), so a running app is reused.

Usage: python3 tool/android_quick_record.py android/app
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
kotlin_dir = os.path.dirname(activities[0])
package = re.search(r'^package ([\w.]+)', open(activities[0]).read(), re.M).group(1)

RECORD_URI = 'convora://app/record'
BRAND = '#FF2F5D4E'
MIST = '#FFDCE7E2'
MIC = (
    'M12,14c1.66,0 2.99,-1.34 2.99,-3L15,5c0,-1.66 -1.34,-3 -3,-3S9,3.34 9,5v6'
    'c0,1.66 1.34,3 3,3zM17.3,11c0,3 -2.54,5.1 -5.3,5.1S6.7,14 6.7,11L5,11'
    'c0,3.41 2.72,6.23 6,6.72L11,21h2v-3.28c3.28,-0.48 6,-3.3 6,-6.72h-1.7z'
)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(text)


# --- Kotlin -----------------------------------------------------------------

write(os.path.join(kotlin_dir, 'QuickRecord.kt'), f'''package {package}

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri

/** Opens Convora on its recording screen, which starts recording. */
internal object QuickRecord {{
    private val uri: Uri = Uri.parse("{RECORD_URI}")

    fun intent(context: Context): Intent =
        Intent(Intent.ACTION_VIEW, uri, context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    fun pending(context: Context, requestCode: Int): PendingIntent =
        PendingIntent.getActivity(
            context,
            requestCode,
            intent(context),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
}}
''')

write(os.path.join(kotlin_dir, 'RecordTileService.kt'), f'''package {package}

import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** A Quick Settings tile that starts a recording. */
class RecordTileService : TileService() {{
    override fun onStartListening() {{
        super.onStartListening()
        qsTile?.let {{
            it.state = Tile.STATE_INACTIVE
            it.updateTile()
        }}
    }}

    override fun onClick() {{
        super.onClick()
        // With the phone locked, ask for the unlock first: the app opens
        // over the lock screen otherwise.
        if (isLocked) unlockAndRun {{ open() }} else open()
    }}

    private fun open() {{
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {{
            startActivityAndCollapse(QuickRecord.pending(this, 0))
        }} else {{
            @Suppress("DEPRECATION")
            startActivityAndCollapse(QuickRecord.intent(this))
        }}
    }}
}}
''')

write(os.path.join(kotlin_dir, 'RecordWidgetProvider.kt'), f'''package {package}

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/** A home-screen widget: one Record button. */
class RecordWidgetProvider : AppWidgetProvider() {{
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
    ) {{
        val views = RemoteViews(context.packageName, R.layout.record_widget)
        views.setOnClickPendingIntent(
            R.id.record_widget_root,
            QuickRecord.pending(context, 1),
        )
        for (id in ids) manager.updateAppWidget(id, views)
    }}
}}
''')

# --- Resources --------------------------------------------------------------

write(os.path.join(res, 'drawable', 'ic_quick_record.xml'), f'''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="{MIC}"/>
</vector>
''')

write(os.path.join(res, 'drawable', 'ic_shortcut_record.xml'), f'''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="48dp"
    android:height="48dp"
    android:viewportWidth="48"
    android:viewportHeight="48">
    <path android:fillColor="{MIST}" android:pathData="M24,0a24,24 0,1 0,0.01 0z"/>
    <group android:translateX="12" android:translateY="12">
        <path android:fillColor="{BRAND}" android:pathData="{MIC}"/>
    </group>
</vector>
''')

write(os.path.join(res, 'drawable', 'record_widget_bg.xml'), f'''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="{BRAND}"/>
    <corners android:radius="28dp"/>
</shape>
''')

write(os.path.join(res, 'layout', 'record_widget.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/record_widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/record_widget_bg"
    android:gravity="center"
    android:orientation="horizontal"
    android:paddingStart="16dp"
    android:paddingEnd="16dp"
    android:contentDescription="@string/quick_record_long">
    <ImageView
        android:layout_width="24dp"
        android:layout_height="24dp"
        android:importantForAccessibility="no"
        android:src="@drawable/ic_quick_record"/>
    <TextView
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginStart="8dp"
        android:maxLines="1"
        android:text="@string/quick_record"
        android:textColor="#FFFFFFFF"
        android:textSize="16sp"
        android:textStyle="bold"/>
</LinearLayout>
''')

write(os.path.join(res, 'xml', 'record_widget_info.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/quick_record_widget_desc"
    android:initialLayout="@layout/record_widget"
    android:minWidth="110dp"
    android:minHeight="40dp"
    android:previewLayout="@layout/record_widget"
    android:resizeMode="horizontal|vertical"
    android:targetCellWidth="2"
    android:targetCellHeight="1"
    android:updatePeriodMillis="0"
    android:widgetCategory="home_screen"/>
''')

write(os.path.join(res, 'xml', 'shortcuts.xml'), f'''<?xml version="1.0" encoding="utf-8"?>
<shortcuts xmlns:android="http://schemas.android.com/apk/res/android">
    <shortcut
        android:enabled="true"
        android:icon="@drawable/ic_shortcut_record"
        android:shortcutId="record"
        android:shortcutLongLabel="@string/quick_record_long"
        android:shortcutShortLabel="@string/quick_record">
        <intent
            android:action="android.intent.action.VIEW"
            android:data="{RECORD_URI}"
            android:targetClass="{package}.MainActivity"
            android:targetPackage="{package}"/>
    </shortcut>
</shortcuts>
''')

strings = {
    'values': ('Record', 'New recording', 'Start a recording in one tap'),
    'values-ur': ('ریکارڈ کریں', 'نئی ریکارڈنگ', 'ایک ٹیپ میں ریکارڈنگ شروع کریں'),
    'values-ar': ('تسجيل', 'تسجيل جديد', 'ابدأ تسجيلًا بنقرة واحدة'),
}
for folder, (short, long_, desc) in strings.items():
    write(os.path.join(res, folder, 'quick_record_strings.xml'), f'''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="quick_record">{short}</string>
    <string name="quick_record_long">{long_}</string>
    <string name="quick_record_widget_desc">{desc}</string>
</resources>
''')

# --- Manifest ---------------------------------------------------------------

manifest = os.path.join(main, 'AndroidManifest.xml')
m = open(manifest).read()
assert m.count('</activity>') == 1, 'expected one </activity> (MainActivity)'
m = m.replace(
    '</activity>',
    '    <meta-data\n'
    '                android:name="android.app.shortcuts"\n'
    '                android:resource="@xml/shortcuts"/>\n'
    '            <meta-data\n'
    '                android:name="flutter_deeplinking_enabled"\n'
    '                android:value="true"/>\n'
    '        </activity>',
    1,
)
components = f'''<service
            android:name="{package}.RecordTileService"
            android:exported="true"
            android:icon="@drawable/ic_quick_record"
            android:label="@string/quick_record"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">
            <intent-filter>
                <action android:name="android.service.quicksettings.action.QS_TILE"/>
            </intent-filter>
        </service>
        <receiver
            android:name="{package}.RecordWidgetProvider"
            android:exported="false"
            android:label="@string/quick_record">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/record_widget_info"/>
        </receiver>
    '''
assert m.count('</application>') == 1, 'expected one </application>'
m = m.replace('</application>', components + '</application>', 1)
open(manifest, 'w').write(m)
