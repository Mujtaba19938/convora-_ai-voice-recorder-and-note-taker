"""Lets a Convora recording include the sound playing on the phone.

The recorder can record what the phone plays (videos, music, browser tabs,
most apps) either mixed with the microphone ("Phone + mic") or alone
("Phone only", like a screen recording), into one .m4a file. It
uses Android's playback capture (Android 10+): the user agrees on Android's
own "Start now" screen each time, and the capture runs in a foreground
service of type mediaProjection.

Android never lets other apps capture call audio (phone calls, WhatsApp,
Meet, Zoom, Teams use the "voice communication" stream), and apps can opt out
of capture; those parts come through the microphone only.

CI generates the Android project with `flutter create`, so this adds:
- PhoneAudio.kt: the method channel com.convora.convora/phone_audio, the
  consent request, and PhoneAudioService, which mixes the two sources and
  encodes AAC with MediaCodec + MediaMuxer;
- NoiseGate.kt (from tool/android/), which keeps the mic silent between
  words in Phone + mic when "Reduce room noise" is on;
- SilenceSkipper.kt (from tool/android/), which leaves long silences out
  of Phone only recordings, so speech recognition doesn't make words up
  in them; the "gaps" method tells the app what was left out;
- a MainActivity patch that attaches the channel and forwards the consent
  result;
- the service and FOREGROUND_SERVICE_MEDIA_PROJECTION in the manifest;
- notification strings in English, Urdu and Arabic.

Run after tool/android_app_lock.py (MainActivity is a FlutterFragmentActivity)
and tool/android_quick_record.py (its notification icon).

Usage: python3 tool/android_phone_audio.py android/app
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
assert os.path.exists(os.path.join(res, 'drawable', 'ic_quick_record.xml')), \
    'run tool/android_quick_record.py first (notification icon)'


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(text)


# --- Kotlin -----------------------------------------------------------------

# The noise gate is plain Kotlin, kept in its own file so
# tool/android/NoiseGateTest.kt can test it on a desktop JVM.
gate_source = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                'android', 'NoiseGate.kt')).read()
write(os.path.join(kotlin_dir, 'NoiseGate.kt'), f'package {package}\n\n' + gate_source)
skipper_source = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                   'android', 'SilenceSkipper.kt')).read()
write(os.path.join(kotlin_dir, 'SilenceSkipper.kt'),
      f'package {package}\n\n' + skipper_source)

write(os.path.join(kotlin_dir, 'PhoneAudio.kt'), f'''package {package}

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AudioEffect
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.lang.ref.WeakReference

/**
 * The Dart side of phone-audio recording: asks for consent, then hands the
 * grant to [PhoneAudioService], which does the recording.
 */
object PhoneAudioChannel {{
    const val REQUEST = 7401
    private const val NAME = "{package}/phone_audio"

    private var activity: WeakReference<Activity>? = null
    private var pending: MethodChannel.Result? = null
    private var pendingArgs: Map<*, *>? = null
    private val main = Handler(Looper.getMainLooper())

    fun attach(activity: Activity, messenger: BinaryMessenger) {{
        this.activity = WeakReference(activity)
        MethodChannel(messenger, NAME).setMethodCallHandler {{ call, result ->
            when (call.method) {{
                "supported" -> result.success(supported())
                "start" -> start(call.arguments as? Map<*, *>, result)
                "pause" -> {{
                    PhoneAudioService.capture?.paused = true
                    result.success(null)
                }}
                "resume" -> {{
                    PhoneAudioService.capture?.paused = false
                    result.success(null)
                }}
                "level" -> result.success(PhoneAudioService.capture?.level?.toDouble() ?: 0.0)
                "setMicMuted" -> {{
                    PhoneAudioService.capture?.micMuted = call.arguments == true
                    result.success(null)
                }}
                "callActive" -> {{
                    // Android gives other apps silence during a call or meeting.
                    val mode = activity.applicationContext
                        .getSystemService(AudioManager::class.java)?.mode
                    result.success(
                        mode == AudioManager.MODE_IN_CALL ||
                            mode == AudioManager.MODE_IN_COMMUNICATION,
                    )
                }}
                "stop" -> PhoneAudioService.finish(keep = true) {{ path, error ->
                    main.post {{
                        if (error == null) result.success(path)
                        else result.error("stop_failed", error, null)
                    }}
                }}
                // What the last Phone only recording left out, in ms:
                // [start, length, start, length, ...].
                "gaps" -> result.success(PhoneAudioService.lastGapsMs.toList())
                "cancel" -> PhoneAudioService.finish(keep = false) {{ _, _ ->
                    main.post {{ result.success(null) }}
                }}
                else -> result.notImplemented()
            }}
        }}
    }}

    private fun supported() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

    private fun start(args: Map<*, *>?, result: MethodChannel.Result) {{
        val host = activity?.get()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || host == null || args == null) {{
            result.error("unsupported", "Phone audio needs Android 10 or newer", null)
            return
        }}
        if (pending != null || PhoneAudioService.capture != null) {{
            result.error("busy", "Already recording phone audio", null)
            return
        }}
        val manager = host.getSystemService(MediaProjectionManager::class.java)
        val intent = if (Build.VERSION.SDK_INT >= 34) {{
            // The whole screen: a single-app grant would hear only that app.
            manager.createScreenCaptureIntent(
                MediaProjectionConfig.createConfigForDefaultDisplay(),
            )
        }} else {{
            manager.createScreenCaptureIntent()
        }}
        pending = result
        pendingArgs = args
        @Suppress("DEPRECATION")
        host.startActivityForResult(intent, REQUEST)
    }}

    /** Called from MainActivity.onActivityResult; true if it was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {{
        if (requestCode != REQUEST) return false
        val result = pending ?: return true
        val args = pendingArgs
        pending = null
        pendingArgs = null
        val host = activity?.get()
        if (resultCode != Activity.RESULT_OK || data == null || host == null || args == null) {{
            result.error("declined", "The user did not allow phone audio", null)
            return true
        }}
        PhoneAudioService.onStarted = {{ error ->
            main.post {{
                if (error == null) result.success(null)
                else result.error("start_failed", error, null)
            }}
        }}
        val service = Intent(host, PhoneAudioService::class.java)
            .putExtra(PhoneAudioService.EXTRA_RESULT, resultCode)
            .putExtra(PhoneAudioService.EXTRA_DATA, data)
            .putExtra(PhoneAudioService.EXTRA_PATH, args["path"] as String)
            .putExtra(PhoneAudioService.EXTRA_BIT_RATE, (args["bitRate"] as Number).toInt())
            .putExtra(PhoneAudioService.EXTRA_SAMPLE_RATE, (args["sampleRate"] as Number).toInt())
            .putExtra(PhoneAudioService.EXTRA_MIC, args["mic"] as? Boolean ?: true)
            .putExtra(PhoneAudioService.EXTRA_GATE, args["gate"] as? Boolean ?: false)
        try {{
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                host.startForegroundService(service)
            }} else {{
                host.startService(service)
            }}
        }} catch (e: Exception) {{
            PhoneAudioService.onStarted = null
            result.error("start_failed", e.toString(), null)
        }}
        return true
    }}
}}

/**
 * Holds the media projection while phone audio is recorded. Android requires
 * a foreground service of type mediaProjection for this.
 */
class PhoneAudioService : Service() {{
    companion object {{
        const val EXTRA_RESULT = "result"
        const val EXTRA_DATA = "data"
        const val EXTRA_PATH = "path"
        const val EXTRA_BIT_RATE = "bitRate"
        const val EXTRA_SAMPLE_RATE = "sampleRate"
        const val EXTRA_MIC = "mic"
        const val EXTRA_GATE = "gate"
        private const val CHANNEL = "phone_audio"
        private const val NOTIFICATION = 7402

        @Volatile
        var capture: PhoneAudioCapture? = null
            private set

        /** Told once whether the capture started (null) or why not. */
        var onStarted: ((String?) -> Unit)? = null

        private var instance: PhoneAudioService? = null

        /** The silences the last recording left out, in ms (see "gaps"). */
        @Volatile var lastGapsMs: LongArray = LongArray(0)

        /** Ends the recording; [done] gets the file's path or an error. */
        fun finish(keep: Boolean, done: (String?, String?) -> Unit) {{
            val c = capture
            if (c == null) {{
                done(null, if (keep) "Not recording" else null)
                return
            }}
            capture = null
            Thread {{
                val error = c.finish()
                lastGapsMs = c.gapsMs()
                val file = File(c.path)
                if (!keep || error != null) file.delete()
                Handler(Looper.getMainLooper()).post {{ instance?.shutDown() }}
                done(if (keep && error == null) c.path else null, if (keep) error else null)
            }}.start()
        }}
    }}

    private var projection: MediaProjection? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {{
        instance = this
        val report = onStarted
        onStarted = null
        if (intent == null || capture != null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {{
            report?.invoke("Phone audio could not start")
            if (capture == null) shutDown()
            return START_NOT_STICKY
        }}
        try {{
            begin(intent)
            report?.invoke(null)
        }} catch (e: Exception) {{
            report?.invoke(e.toString())
            shutDown()
        }}
        return START_NOT_STICKY
    }}

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun begin(intent: Intent) {{
        val withMic = intent.getBooleanExtra(EXTRA_MIC, true)
        goForeground(withMic)
        val manager = getSystemService(MediaProjectionManager::class.java)
        @Suppress("DEPRECATION")
        val data = intent.getParcelableExtra<Intent>(EXTRA_DATA)!!
        val p = manager.getMediaProjection(
            intent.getIntExtra(EXTRA_RESULT, Activity.RESULT_CANCELED),
            data,
        ) ?: throw IllegalStateException("No media projection")
        // Android 14 wants a callback before the projection is used.
        p.registerCallback(object : MediaProjection.Callback() {{
            override fun onStop() {{
                // Stopped from the status bar: the mic keeps recording.
                capture?.projectionStopped = true
            }}
        }}, Handler(Looper.getMainLooper()))
        projection = p
        val c = PhoneAudioCapture(
            p,
            intent.getStringExtra(EXTRA_PATH)!!,
            intent.getIntExtra(EXTRA_BIT_RATE, 64000),
            intent.getIntExtra(EXTRA_SAMPLE_RATE, 44100),
            withMic,
            withMic && intent.getBooleanExtra(EXTRA_GATE, false),
        )
        c.begin()
        capture = c
    }}

    private fun goForeground(withMic: Boolean) {{
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    getString(R.string.phone_audio_channel),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }}
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            Notification.Builder(this, CHANNEL)
        }} else {{
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }}
        val notification = builder
            .setSmallIcon(R.drawable.ic_quick_record)
            .setContentTitle(getString(R.string.phone_audio_title))
            .setContentText(
                getString(
                    if (withMic) R.string.phone_audio_body else R.string.phone_audio_body_only,
                ),
            )
            .setOngoing(true)
            .setContentIntent(QuickRecord.open(this, 8))
            .build()
        when {{
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R -> startForeground(
                NOTIFICATION,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
            )
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> startForeground(
                NOTIFICATION,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION,
            )
            else -> startForeground(NOTIFICATION, notification)
        }}
    }}

    fun shutDown() {{
        projection?.stop()
        projection = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {{
            stopForeground(STOP_FOREGROUND_REMOVE)
        }} else {{
            @Suppress("DEPRECATION")
            stopForeground(true)
        }}
        stopSelf()
    }}

    override fun onDestroy() {{
        // Killed mid-recording: close the file so what was said is kept.
        capture?.let {{
            capture = null
            it.finish()
        }}
        projection?.stop()
        projection = null
        if (instance === this) instance = null
        super.onDestroy()
    }}
}}

/**
 * Reads the phone's playback, mixed with the microphone when [withMic], and
 * encodes AAC into an .m4a file, on its own thread. Without the mic it is
 * like a screen recording: only what the phone plays, nothing from the room.
 */
@SuppressLint("MissingPermission") // The app asks for the mic before this.
@RequiresApi(Build.VERSION_CODES.Q)
class PhoneAudioCapture(
    projection: MediaProjection,
    val path: String,
    bitRate: Int,
    private val rate: Int,
    withMic: Boolean,
    reduceNoise: Boolean,
) {{
    @Volatile var paused = false
    @Volatile var level = 0f
    @Volatile var projectionStopped = false

    /** Leaves long silences out of Phone only (see SilenceSkipper.kt). */
    private val skipper: SilenceSkipper? = if (withMic) null else SilenceSkipper(rate)

    /** Keeps the mic silent between words (see NoiseGate.kt). */
    private val gate: NoiseGate? = if (reduceNoise) NoiseGate(rate) else null

    /** Leaves the mic out of the mix; its reads still keep time. */
    @Volatile var micMuted = false
    @Volatile private var running = false

    private val format = AudioFormat.Builder()
        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
        .setSampleRate(rate)
        .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
        .build()
    private val bufferBytes = maxOf(
        AudioRecord.getMinBufferSize(
            rate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        ) * 4,
        FRAMES * 8,
    )
    // The voice-call source: echo cancelling keeps the phone's own speaker
    // out (it is already captured digitally) and noise suppression the room.
    private val mic: AudioRecord? = if (withMic) {{
        AudioRecord.Builder()
            .setAudioSource(MediaRecorder.AudioSource.VOICE_COMMUNICATION)
            .setAudioFormat(format)
            .setBufferSizeInBytes(bufferBytes)
            .build()
    }} else {{
        null
    }}
    private val playback = AudioRecord.Builder()
        .setAudioFormat(format)
        .setBufferSizeInBytes(bufferBytes)
        .setAudioPlaybackCaptureConfig(
            AudioPlaybackCaptureConfiguration.Builder(projection)
                .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                .addMatchingUsage(AudioAttributes.USAGE_GAME)
                .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                .build(),
        )
        .build()
    private val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
    private val muxer = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    private val info = MediaCodec.BufferInfo()
    private var track = -1
    private var muxing = false
    private var frames = 0L
    private var thread: Thread? = null
    private var failure: String? = null
    private val effects = mutableListOf<AudioEffect>()

    init {{
        val f = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, 1)
        f.setInteger(
            MediaFormat.KEY_AAC_PROFILE,
            MediaCodecInfo.CodecProfileLevel.AACObjectLC,
        )
        f.setInteger(MediaFormat.KEY_BIT_RATE, bitRate)
        f.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, FRAMES * 2)
        codec.configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
    }}

    fun begin() {{
        if ((mic != null && mic.state != AudioRecord.STATE_INITIALIZED) ||
            playback.state != AudioRecord.STATE_INITIALIZED
        ) {{
            release()
            File(path).delete()
            throw IllegalStateException("Audio capture is not available")
        }}
        mic?.let {{ enableVoiceEffects(it.audioSessionId) }}
        codec.start()
        mic?.startRecording()
        playback.startRecording()
        running = true
        thread = Thread({{ loop() }}, "phone-audio").also {{ it.start() }}
    }}

    /** Turns on the device's voice clean-up where it has it. */
    private fun enableVoiceEffects(session: Int) {{
        val makers = listOf<() -> AudioEffect?>(
            {{ if (NoiseSuppressor.isAvailable()) NoiseSuppressor.create(session) else null }},
            {{ if (AcousticEchoCanceler.isAvailable()) AcousticEchoCanceler.create(session) else null }},
            {{ if (AutomaticGainControl.isAvailable()) AutomaticGainControl.create(session) else null }},
        )
        for (make in makers) {{
            quietly {{
                make()?.let {{
                    it.enabled = true
                    effects.add(it)
                }}
            }}
        }}
    }}

    private val micPcm = ShortArray(FRAMES)
    private val playPcm = ShortArray(FRAMES)
    private val mixed = ByteArray(FRAMES * 2)
    private val silence = ByteArray(FRAMES * 2)

    /** What [skipper] left out, in ms: [start, length, ...]. */
    fun gapsMs(): LongArray {{
        val gaps = skipper?.gaps() ?: return LongArray(0)
        val out = LongArray(gaps.size * 2)
        for ((i, g) in gaps.withIndex()) {{
            out[2 * i] = g[0] * 1000 / rate
            out[2 * i + 1] = g[1] * 1000 / rate
        }}
        return out
    }}

    private fun loop() {{
        try {{
            if (mic != null) withMicLoop(mic) else phoneOnlyLoop()
            skipper?.finish()
            endOfStream()
        }} catch (e: Exception) {{
            failure = e.toString()
        }}
    }}

    /** The mic's blocking reads set the pace. */
    private fun withMicLoop(mic: AudioRecord) {{
        while (running) {{
            val n = mic.read(micPcm, 0, FRAMES)
            if (n < 0) throw IllegalStateException("Microphone read failed: $n")
            if (n == 0) continue
            mixAndEncode(n, withMic = !micMuted)
        }}
    }}

    /**
     * The clock sets the pace: when the phone plays nothing, playback
     * capture may deliver nothing either, and the gap reads as silence,
     * which [skipper] then leaves out of the file beyond a second.
     */
    private fun phoneOnlyLoop() {{
        val started = System.nanoTime()
        var done = 0L
        while (running) {{
            val due = (System.nanoTime() - started) * rate / 1_000_000_000L - done
            if (due < FRAMES) {{
                Thread.sleep(5)
                continue
            }}
            mixAndEncode(FRAMES, withMic = false)
            done += FRAMES
        }}
    }}

    /** Mixes [n] frames of mic (if any) and playback, then encodes them. */
    private fun mixAndEncode(n: Int, withMic: Boolean) {{
        // What the phone played since the last read; silence if none.
        val p = if (projectionStopped) 0 else
            playback.read(playPcm, 0, n, AudioRecord.READ_NON_BLOCKING)
        if (withMic && gate != null) {{
            gate.process(micPcm, n, if (p > 0) NoiseGate.rms(playPcm, p) else 0.0)
        }}
        var peak = 0
        for (i in 0 until n) {{
            var s = (if (withMic) micPcm[i].toInt() else 0) +
                (if (i < p) playPcm[i].toInt() else 0)
            if (s > 32767) s = 32767 else if (s < -32768) s = -32768
            if (s < 0) {{ if (-s > peak) peak = -s }} else if (s > peak) peak = s
            mixed[2 * i] = (s and 0xff).toByte()
            mixed[2 * i + 1] = (s shr 8).toByte()
        }}
        level = peak / 32768f
        if (paused) return
        if (skipper != null) {{
            val before = skipper.next(peak, n)
            if (before == SilenceSkipper.SKIP) return
            var left = before
            while (left > 0) {{
                val count = minOf(left, FRAMES)
                feed(silence, count * 2)
                left -= count
            }}
        }}
        feed(mixed, n * 2)
        drain(false)
    }}

    private fun feed(pcm: ByteArray, length: Int) {{
        var offset = 0
        while (offset < length) {{
            val index = codec.dequeueInputBuffer(10_000)
            if (index < 0) {{
                drain(false)
                continue
            }}
            val buffer = codec.getInputBuffer(index)!!
            buffer.clear()
            val count = minOf(buffer.remaining(), length - offset)
            buffer.put(pcm, offset, count)
            codec.queueInputBuffer(index, 0, count, frames * 1_000_000L / rate, 0)
            frames += count / 2
            offset += count
        }}
    }}

    private fun endOfStream() {{
        var index = codec.dequeueInputBuffer(10_000)
        var tries = 0
        while (index < 0 && tries++ < 50) {{
            drain(false)
            index = codec.dequeueInputBuffer(10_000)
        }}
        if (index >= 0) {{
            codec.queueInputBuffer(
                index,
                0,
                0,
                frames * 1_000_000L / rate,
                MediaCodec.BUFFER_FLAG_END_OF_STREAM,
            )
        }}
        drain(true)
    }}

    private fun drain(last: Boolean) {{
        var idle = 0
        while (true) {{
            val index = codec.dequeueOutputBuffer(info, if (last) 10_000 else 0)
            when {{
                index == MediaCodec.INFO_TRY_AGAIN_LATER -> {{
                    if (!last || ++idle > 100) return
                }}
                index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {{
                    track = muxer.addTrack(codec.outputFormat)
                    muxer.start()
                    muxing = true
                }}
                index >= 0 -> {{
                    val out = codec.getOutputBuffer(index)!!
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                    if (info.size > 0 && muxing) {{
                        out.position(info.offset)
                        out.limit(info.offset + info.size)
                        muxer.writeSampleData(track, out, info)
                    }}
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }}
            }}
        }}
    }}

    /** Stops, closes the file and returns an error, or null when it's fine. */
    fun finish(): String? {{
        running = false
        thread?.join(5_000)
        val wrote = muxing && frames > 0
        release()
        return failure ?: if (wrote) null else "Nothing was recorded"
    }}

    private fun release() {{
        for (effect in effects) quietly {{ effect.release() }}
        effects.clear()
        quietly {{ mic?.stop() }}
        quietly {{ mic?.release() }}
        quietly {{ playback.stop() }}
        quietly {{ playback.release() }}
        quietly {{ codec.stop() }}
        quietly {{ codec.release() }}
        if (muxing) quietly {{ muxer.stop() }}
        quietly {{ muxer.release() }}
        muxing = false
    }}

    /** Runs [step], ignoring errors from parts already stopped or never started. */
    private inline fun quietly(step: () -> Unit) {{
        try {{
            step()
        }} catch (e: Exception) {{
            // Keep closing the rest.
        }}
    }}

    private companion object {{
        const val FRAMES = 1024
    }}
}}
''')

# --- MainActivity -------------------------------------------------------------

s = open(activity_path).read()
old_class = 'class MainActivity : FlutterFragmentActivity()'
assert old_class in s and old_class + ' {' not in s, \
    'MainActivity changed; run after tool/android_app_lock.py on a fresh project'
assert s.rstrip().endswith(old_class), 'MainActivity already has a body'
s = s.replace(
    'import io.flutter.embedding.android.FlutterFragmentActivity\n',
    'import android.content.Intent\n'
    'import io.flutter.embedding.android.FlutterFragmentActivity\n'
    'import io.flutter.embedding.engine.FlutterEngine\n',
)
s = s.replace(old_class, old_class + ''' {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PhoneAudioChannel.attach(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    @Deprecated("Needed for MediaProjection's consent screen")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!PhoneAudioChannel.onActivityResult(requestCode, resultCode, data)) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }
}''')
open(activity_path, 'w').write(s)

# --- Strings --------------------------------------------------------------------

strings = {
    'values': {
        'phone_audio_channel': 'Phone audio',
        'phone_audio_title': 'Recording phone audio',
        'phone_audio_body': 'Convora is recording what your phone plays and your mic',
        'phone_audio_body_only': 'Convora is recording only what your phone plays',
    },
    'values-ur': {
        'phone_audio_channel': 'فون کی آواز',
        'phone_audio_title': 'فون کی آواز ریکارڈ ہو رہی ہے',
        'phone_audio_body': 'Convora آپ کے فون پر چلنے والی آواز اور مائیک ریکارڈ کر رہا ہے',
        'phone_audio_body_only': 'Convora صرف آپ کے فون پر چلنے والی آواز ریکارڈ کر رہا ہے',
    },
    'values-ar': {
        'phone_audio_channel': 'صوت الهاتف',
        'phone_audio_title': 'جارٍ تسجيل صوت الهاتف',
        'phone_audio_body': 'يسجّل Convora ما يشغّله هاتفك والميكروفون',
        'phone_audio_body_only': 'يسجّل Convora ما يشغّله هاتفك فقط',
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
    write(os.path.join(res, folder, 'phone_audio_strings.xml'),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n' + body + '</resources>\n')

# --- Manifest -------------------------------------------------------------------

manifest = os.path.join(main, 'AndroidManifest.xml')
m = open(manifest).read()
permission = 'android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION'
if f'"{permission}"' not in m:
    assert m.count('<application') == 1, 'expected one <application>'
    m = m.replace('<application',
                  f'<uses-permission android:name="{permission}"/>\n    <application', 1)
service = f'''<service
            android:name="{package}.PhoneAudioService"
            android:exported="false"
            android:foregroundServiceType="mediaProjection|microphone"/>
    '''
assert m.count('</application>') == 1, 'expected one </application>'
m = m.replace('</application>', service + '</application>', 1)
open(manifest, 'w').write(m)
