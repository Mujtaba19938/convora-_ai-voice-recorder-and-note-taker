"""Lets people start a Convora recording in one tap from outside the app.

CI generates the Android project with `flutter create`, so this adds:
- a home-screen widget (RecordWidgetProvider) that records by itself:
  WidgetRecorderService records to filesDir/widget_recordings while the app
  stays closed, and the app imports the file when it next opens;
- a Quick Settings tile (RecordTileService);
- a long-press app shortcut, "New recording".

The tile and the shortcut open MainActivity with convora://app/record. Flutter's deep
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

    /** Opens Convora where it was, without recording. */
    fun open(context: Context, requestCode: Int): PendingIntent =
        PendingIntent.getActivity(
            context,
            requestCode,
            Intent(context, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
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

write(os.path.join(kotlin_dir, 'RecordWidgets.kt'), f'''package {package}

import android.Manifest
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import java.io.File

/**
 * What the home-screen widget shows, kept in SharedPreferences so every
 * widget and the recorder agree: idle, recording (since a time) or saved.
 */
internal object RecordWidgets {{
    const val IDLE = "idle"
    const val RECORDING = "recording"
    const val SAVED = "saved"

    private const val PREFS = "convora_widget"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun state(context: Context): String =
        prefs(context).getString("state", IDLE) ?: IDLE

    fun startedAt(context: Context): Long = prefs(context).getLong("startedAt", 0L)

    fun setState(context: Context, state: String, startedAt: Long = 0L) {{
        prefs(context).edit()
            .putString("state", state)
            .putLong("startedAt", startedAt)
            .apply()
    }}

    /** Where the recorder writes; the app imports the finished files. */
    fun folder(context: Context): File =
        File(context.filesDir, "widget_recordings").apply {{ mkdirs() }}

    fun hasMic(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    /** Redraws every Convora widget on the home screen. */
    fun refresh(context: Context) {{
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(
            ComponentName(context, RecordWidgetProvider::class.java),
        )
        for (id in ids) manager.updateAppWidget(id, views(context))
    }}

    fun views(context: Context): RemoteViews {{
        val small = build(context, R.layout.record_widget)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return small
        val wide = build(context, R.layout.record_widget_wide)
        return RemoteViews(
            mapOf(
                SizeF(100f, 100f) to small,
                SizeF(240f, 40f) to wide,
            ),
        )
    }}

    private fun service(context: Context, action: String, code: Int): PendingIntent {{
        val intent = Intent(context, WidgetRecorderService::class.java).setAction(action)
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        return if (action == WidgetRecorderService.ACTION_START &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
        ) {{
            PendingIntent.getForegroundService(context, code, intent, flags)
        }} else {{
            PendingIntent.getService(context, code, intent, flags)
        }}
    }}

    private fun build(context: Context, layout: Int): RemoteViews {{
        val views = RemoteViews(context.packageName, layout)
        val state = state(context)
        val recording = state == RECORDING
        val saved = state == SAVED
        fun show(id: Int, visible: Boolean) =
            views.setViewVisibility(id, if (visible) View.VISIBLE else View.GONE)

        show(R.id.widget_record_button, !recording && !saved)
        show(R.id.widget_stop_button, recording)
        show(R.id.widget_saved_icon, saved)
        show(R.id.widget_status, !recording)
        show(R.id.widget_timer_row, recording)

        views.setTextViewText(
            R.id.widget_status,
            context.getString(if (saved) R.string.widget_saved else R.string.widget_tap_to_record),
        )
        if (recording) {{
            val elapsed = System.currentTimeMillis() - startedAt(context)
            views.setChronometer(
                R.id.widget_timer,
                SystemClock.elapsedRealtime() - elapsed.coerceAtLeast(0L),
                null,
                true,
            )
        }} else {{
            views.setChronometer(R.id.widget_timer, SystemClock.elapsedRealtime(), null, false)
        }}

        // The card opens the app; the button records right here when the
        // microphone is allowed, and opens the recorder in the app when not.
        views.setOnClickPendingIntent(R.id.widget_root, QuickRecord.open(context, 2))
        views.setOnClickPendingIntent(
            R.id.widget_record_button,
            if (hasMic(context)) {{
                service(context, WidgetRecorderService.ACTION_START, 3)
            }} else {{
                QuickRecord.pending(context, 1)
            }},
        )
        views.setOnClickPendingIntent(
            R.id.widget_stop_button,
            service(context, WidgetRecorderService.ACTION_STOP, 4),
        )
        return views
    }}
}}
''')

write(os.path.join(kotlin_dir, 'RecordWidgetProvider.kt'), f'''package {package}

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/** The home-screen widget: records without opening the app. */
class RecordWidgetProvider : AppWidgetProvider() {{
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
    ) {{
        // A recording cut short (the phone restarted, the app was force
        // stopped) leaves nothing playable: start over.
        if (!WidgetRecorderService.running &&
            RecordWidgets.state(context) != RecordWidgets.IDLE
        ) {{
            RecordWidgets.setState(context, RecordWidgets.IDLE)
            RecordWidgets.folder(context)
                .listFiles {{ f -> f.name.endsWith(".part") }}
                ?.forEach {{ it.delete() }}
        }}
        val views = RecordWidgets.views(context)
        for (id in ids) manager.updateAppWidget(id, views)
    }}
}}
''')

write(os.path.join(kotlin_dir, 'WidgetRecorderService.kt'), f'''package {package}

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.io.File

/**
 * Records from the home-screen widget while the app stays closed. The
 * finished file, named after the millisecond it started, waits in
 * filesDir/widget_recordings until the app next opens and imports it.
 */
class WidgetRecorderService : Service() {{
    companion object {{
        const val ACTION_START = "{package}.widget.START"
        const val ACTION_STOP = "{package}.widget.STOP"
        private const val CHANNEL = "widget_recording"
        private const val NOTIFICATION = 7301

        /** Whether a recording is going on in this process. */
        @Volatile
        var running = false
            private set
    }}

    private var recorder: MediaRecorder? = null
    private var part: File? = null
    private var startedAt = 0L
    private val main = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {{
        when (intent?.action) {{
            ACTION_START -> start()
            ACTION_STOP -> stop()
            else -> if (recorder == null) stopSelf()
        }}
        return START_NOT_STICKY
    }}

    private fun start() {{
        if (recorder != null) {{
            RecordWidgets.refresh(this)
            return
        }}
        main.removeCallbacksAndMessages(null)
        startedAt = System.currentTimeMillis()
        try {{
            goForeground()
        }} catch (e: Exception) {{
            // No microphone permission, or Android refused the start.
            finish(RecordWidgets.IDLE)
            return
        }}
        val file = File(RecordWidgets.folder(this), "$startedAt.m4a.part")
        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {{
            MediaRecorder(this)
        }} else {{
            @Suppress("DEPRECATION")
            MediaRecorder()
        }}
        try {{
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setAudioChannels(1)
            r.setAudioSamplingRate(44100)
            r.setAudioEncodingBitRate(64000)
            r.setOutputFile(file.absolutePath)
            r.prepare()
            r.start()
        }} catch (e: Exception) {{
            // The microphone is busy, for example the app is recording.
            r.release()
            file.delete()
            finish(RecordWidgets.IDLE)
            return
        }}
        recorder = r
        part = file
        running = true
        RecordWidgets.setState(this, RecordWidgets.RECORDING, startedAt)
        RecordWidgets.refresh(this)
    }}

    private fun stop() {{
        val r = recorder
        val file = part
        if (r == null || file == null) {{
            finish(RecordWidgets.IDLE)
            return
        }}
        recorder = null
        part = null
        running = false
        var ok = System.currentTimeMillis() - startedAt >= 1000
        try {{
            r.stop()
        }} catch (e: RuntimeException) {{
            // Stopped before any audio was written.
            ok = false
        }}
        r.release()
        if (ok) {{
            ok = file.renameTo(File(file.parentFile, "$startedAt.m4a"))
        }}
        if (!ok) file.delete()
        finish(if (ok) RecordWidgets.SAVED else RecordWidgets.IDLE)
    }}

    /** Leaves the foreground and shows [state]; "saved" turns back to idle. */
    private fun finish(state: String) {{
        running = false
        RecordWidgets.setState(this, state)
        RecordWidgets.refresh(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {{
            stopForeground(STOP_FOREGROUND_REMOVE)
        }} else {{
            @Suppress("DEPRECATION")
            stopForeground(true)
        }}
        if (state == RecordWidgets.SAVED) {{
            main.postDelayed({{
                if (recorder == null) {{
                    RecordWidgets.setState(this, RecordWidgets.IDLE)
                    RecordWidgets.refresh(this)
                    stopSelf()
                }}
            }}, 4000)
        }} else {{
            stopSelf()
        }}
    }}

    private fun goForeground() {{
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    getString(R.string.widget_channel),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }}
        val stop = PendingIntent.getService(
            this,
            4,
            Intent(this, WidgetRecorderService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            Notification.Builder(this, CHANNEL)
        }} else {{
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }}
        val notification = builder
            .setSmallIcon(R.drawable.ic_quick_record)
            .setContentTitle(getString(R.string.widget_recording))
            .setContentText(getString(R.string.widget_recording_body))
            .setWhen(startedAt)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setOngoing(true)
            .setContentIntent(QuickRecord.open(this, 5))
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, R.drawable.ic_widget_stop),
                    getString(R.string.widget_stop),
                    stop,
                ).build(),
            )
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {{
            startForeground(
                NOTIFICATION,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
            )
        }} else {{
            startForeground(NOTIFICATION, notification)
        }}
    }}

    override fun onDestroy() {{
        main.removeCallbacksAndMessages(null)
        recorder?.let {{
            try {{
                it.stop()
            }} catch (e: RuntimeException) {{
            }}
            it.release()
            part?.renameTo(File(part?.parentFile, "$startedAt.m4a"))
        }}
        recorder = null
        if (running) {{
            running = false
            RecordWidgets.setState(this, RecordWidgets.IDLE)
            RecordWidgets.refresh(this)
        }}
        super.onDestroy()
    }}
}}
''')

# --- Resources --------------------------------------------------------------

# The widget looks like an iOS widget: a white (dark: #1C1C1E) rounded card,
# a big red record button, a live timer and a round stop button.
write(os.path.join(res, 'values', 'widget_colors.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#FFFFFFFF</color>
    <color name="widget_text">#FF000000</color>
    <color name="widget_secondary">#FF8E8E93</color>
    <color name="widget_stop_bg">#FFE5E5EA</color>
    <color name="widget_stop_fg">#FF1C1C1E</color>
    <color name="widget_red">#FFFF3B30</color>
    <color name="widget_green">#FF34C759</color>
</resources>
''')
write(os.path.join(res, 'values-night', 'widget_colors.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#FF1C1C1E</color>
    <color name="widget_text">#FFFFFFFF</color>
    <color name="widget_secondary">#FF8E8E93</color>
    <color name="widget_stop_bg">#FF3A3A3C</color>
    <color name="widget_stop_fg">#FFFFFFFF</color>
    <color name="widget_red">#FFFF453A</color>
    <color name="widget_green">#FF30D158</color>
</resources>
''')

card = '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/widget_card"/>
    <corners android:radius="{radius}"/>
</shape>
'''
write(os.path.join(res, 'drawable', 'widget_card_bg.xml'), card.format(radius='22dp'))
# Android 12+: the launcher's own corner radius, so it matches other widgets.
write(os.path.join(res, 'drawable-v31', 'widget_card_bg.xml'),
      card.format(radius='@android:dimen/system_app_widget_background_radius'))


def circle(name, color):
    write(os.path.join(res, 'drawable', f'{name}.xml'), f'''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="oval">
    <solid android:color="{color}"/>
</shape>
''')


circle('widget_red_circle', '@color/widget_red')
circle('widget_stop_circle', '@color/widget_stop_bg')
circle('widget_green_circle', '@color/widget_green')

write(os.path.join(res, 'drawable', 'widget_stop_square.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/widget_stop_fg"/>
    <corners android:radius="5dp"/>
</shape>
''')

write(os.path.join(res, 'drawable', 'ic_widget_stop.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M8,6h8a2,2 0,0 1,2 2v8a2,2 0,0 1,-2 2h-8a2,2 0,0 1,-2 -2v-8a2,2 0,0 1,2 -2z"/>
</vector>
''')

write(os.path.join(res, 'drawable', 'ic_widget_check.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M9,16.17L4.83,12l-1.42,1.41L9,19 21,7l-1.41,-1.41z"/>
</vector>
''')

# Convora's mark for the card's caption: a green rounded square with a mic.
write(os.path.join(res, 'drawable', 'ic_widget_glyph.xml'), f'''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path android:fillColor="{BRAND}" android:pathData="M6,0h12a6,6 0,0 1,6 6v12a6,6 0,0 1,-6 6h-12a6,6 0,0 1,-6 -6v-12a6,6 0,0 1,6 -6z"/>
    <group android:scaleX="0.7" android:scaleY="0.7" android:pivotX="12" android:pivotY="12">
        <path android:fillColor="#FFFFFFFF" android:pathData="{MIC}"/>
    </group>
</vector>
''')

# Pieces shared by both sizes: the round button (record, stop or saved).
BUTTONS = '''
        <FrameLayout
            android:id="@+id/widget_record_button"
            android:layout_width="{size}"
            android:layout_height="{size}"
            android:background="@drawable/widget_red_circle"
            android:contentDescription="@string/quick_record_long">
            <ImageView
                android:layout_width="{icon}"
                android:layout_height="{icon}"
                android:layout_gravity="center"
                android:importantForAccessibility="no"
                android:src="@drawable/ic_quick_record"/>
        </FrameLayout>
        <FrameLayout
            android:id="@+id/widget_stop_button"
            android:layout_width="{size}"
            android:layout_height="{size}"
            android:background="@drawable/widget_stop_circle"
            android:contentDescription="@string/widget_stop"
            android:visibility="gone">
            <ImageView
                android:layout_width="{square}"
                android:layout_height="{square}"
                android:layout_gravity="center"
                android:importantForAccessibility="no"
                android:src="@drawable/widget_stop_square"/>
        </FrameLayout>
        <FrameLayout
            android:id="@+id/widget_saved_icon"
            android:layout_width="{size}"
            android:layout_height="{size}"
            android:background="@drawable/widget_green_circle"
            android:contentDescription="@string/widget_saved"
            android:visibility="gone">
            <ImageView
                android:layout_width="{icon}"
                android:layout_height="{icon}"
                android:layout_gravity="center"
                android:importantForAccessibility="no"
                android:src="@drawable/ic_widget_check"/>
        </FrameLayout>'''

CAPTION = '''
    <LinearLayout
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:gravity="center_vertical"
        android:orientation="horizontal">
        <ImageView
            android:layout_width="18dp"
            android:layout_height="18dp"
            android:importantForAccessibility="no"
            android:src="@drawable/ic_widget_glyph"/>
        <TextView
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginStart="6dp"
            android:fontFamily="sans-serif-medium"
            android:maxLines="1"
            android:text="Convora"
            android:textColor="@color/widget_secondary"
            android:textSize="13sp"/>
    </LinearLayout>'''

STATUS = '''
    <TextView
        android:id="@+id/widget_status"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:fontFamily="sans-serif-medium"
        android:maxLines="1"
        android:text="@string/widget_tap_to_record"
        android:textColor="@color/widget_text"
        android:textSize="{status_size}"/>
    <LinearLayout
        android:id="@+id/widget_timer_row"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:gravity="center_vertical"
        android:orientation="horizontal"
        android:visibility="gone">
        <ImageView
            android:layout_width="8dp"
            android:layout_height="8dp"
            android:importantForAccessibility="no"
            android:src="@drawable/widget_red_circle"/>
        <Chronometer
            android:id="@+id/widget_timer"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginStart="6dp"
            android:fontFamily="sans-serif-medium"
            android:fontFeatureSettings="tnum"
            android:textColor="@color/widget_text"
            android:textSize="{timer_size}"/>
    </LinearLayout>'''

# Small (2x2, the default): caption, button in the middle, status below.
write(os.path.join(res, 'layout', 'record_widget.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_card_bg"
    android:clipToOutline="true"
    android:orientation="vertical"
    android:padding="14dp">''' + CAPTION + '''
    <FrameLayout
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1">
        <FrameLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_gravity="center">''' + BUTTONS.format(size='64dp', icon='30dp', square='22dp') + '''
        </FrameLayout>
    </FrameLayout>''' + STATUS.format(status_size='15sp', timer_size='22sp') + '''
</LinearLayout>
''')

# Wide (4x1 and up): caption and status on the left, the button on the right.
write(os.path.join(res, 'layout', 'record_widget_wide.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_card_bg"
    android:clipToOutline="true"
    android:gravity="center_vertical"
    android:orientation="horizontal"
    android:paddingStart="16dp"
    android:paddingEnd="12dp">
    <LinearLayout
        android:layout_width="0dp"
        android:layout_height="wrap_content"
        android:layout_weight="1"
        android:orientation="vertical">''' + CAPTION + STATUS.format(status_size='17sp', timer_size='24sp') + '''
    </LinearLayout>
    <FrameLayout
        android:layout_width="wrap_content"
        android:layout_height="wrap_content">''' + BUTTONS.format(size='52dp', icon='26dp', square='18dp') + '''
    </FrameLayout>
</LinearLayout>
''')

write(os.path.join(res, 'xml', 'record_widget_info.xml'), '''<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/quick_record_widget_desc"
    android:initialLayout="@layout/record_widget"
    android:minWidth="110dp"
    android:minHeight="110dp"
    android:minResizeWidth="110dp"
    android:minResizeHeight="50dp"
    android:previewLayout="@layout/record_widget"
    android:resizeMode="horizontal|vertical"
    android:targetCellWidth="2"
    android:targetCellHeight="2"
    android:updatePeriodMillis="1800000"
    android:widgetCategory="home_screen"/>
''')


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
    'values': {
        'quick_record': 'Record',
        'quick_record_long': 'New recording',
        'quick_record_widget_desc': 'Record in one tap, right from the home screen',
        'widget_tap_to_record': 'Tap to record',
        'widget_recording': 'Recording',
        'widget_recording_body': 'Tap Stop to save it to Convora',
        'widget_saved': 'Saved to Convora',
        'widget_stop': 'Stop',
        'widget_channel': 'Widget recording',
    },
    'values-ur': {
        'quick_record': 'ریکارڈ کریں',
        'quick_record_long': 'نئی ریکارڈنگ',
        'quick_record_widget_desc': 'ہوم اسکرین سے ایک ٹیپ میں ریکارڈ کریں',
        'widget_tap_to_record': 'ریکارڈ کرنے کے لیے ٹیپ کریں',
        'widget_recording': 'ریکارڈنگ جاری ہے',
        'widget_recording_body': 'Convora میں محفوظ کرنے کے لیے روکیں دبائیں',
        'widget_saved': 'Convora میں محفوظ ہو گئی',
        'widget_stop': 'روکیں',
        'widget_channel': 'ویجیٹ ریکارڈنگ',
    },
    'values-ar': {
        'quick_record': 'تسجيل',
        'quick_record_long': 'تسجيل جديد',
        'quick_record_widget_desc': 'سجّل بنقرة واحدة من الشاشة الرئيسية',
        'widget_tap_to_record': 'انقر للتسجيل',
        'widget_recording': 'جارٍ التسجيل',
        'widget_recording_body': 'انقر على إيقاف لحفظه في Convora',
        'widget_saved': 'تم الحفظ في Convora',
        'widget_stop': 'إيقاف',
        'widget_channel': 'التسجيل من الأداة',
    },
}


def xml_text(text):
    return (text.replace('&', '&amp;').replace('<', '&lt;')
            .replace("'", "\\'").replace('"', '\\"'))


for folder, values in strings.items():
    body = ''.join(
        f'    <string name="{name}">{xml_text(text)}</string>\n'
        for name, text in values.items()
    )
    write(os.path.join(res, folder, 'quick_record_strings.xml'),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n' + body + '</resources>\n')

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
        <service
            android:name="{package}.WidgetRecorderService"
            android:exported="false"
            android:foregroundServiceType="microphone"
            android:stopWithTask="false"/>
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
