"""Lets Convora read videos shared into it or picked from Files.

The app sends a video's speech to the transcriber and a few stills to the
AI. Android does both without extra libraries:
- the sound is decoded with MediaCodec and encoded again as mono AAC at
  48 kbps (speech stays clear, and about 70 minutes fit under the
  transcriber's 25 MB limit);
- stills come from MediaMetadataRetriever, shrunk and saved as JPEG.

It adds Video.kt, with the method channel com.convora.convora/video, and
attaches it in MainActivity.

Run after tool/android_phone_audio.py.

Usage: python3 tool/android_video.py android/app
"""
import glob
import os
import re
import sys

app = sys.argv[1]
main = os.path.join(app, 'src', 'main')

activities = glob.glob(os.path.join(main, 'kotlin', '**', 'MainActivity.kt'), recursive=True)
assert len(activities) == 1, f'expected one MainActivity.kt, found {activities}'
activity_path = activities[0]
kotlin_dir = os.path.dirname(activity_path)
package = re.search(r'^package ([\w.]+)', open(activity_path).read(), re.M).group(1)

video_kt = '''package PACKAGE

import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/**
 * Reads videos for the AI: how long they are, their sound as a small
 * mono .m4a, and stills as JPEG. Work runs off the main thread.
 */
object VideoChannel {
    private const val NAME = "PACKAGE/video"
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            val source = call.argument<String>("source")
            if (source == null) {
                result.error("bad_args", "No video given", null)
                return@setMethodCallHandler
            }
            worker.execute {
                try {
                    val value: Any? = when (call.method) {
                        "probe" -> probe(source)
                        "audio" -> audio(source, call.argument<String>("out")!!)
                        "frames" -> frames(
                            source,
                            call.argument<List<Number>>("timesMs")!!.map { it.toLong() },
                            call.argument<Int>("maxSide") ?: 768,
                        )
                        else -> {
                            main.post { result.notImplemented() }
                            return@execute
                        }
                    }
                    main.post { result.success(value) }
                } catch (e: Throwable) {
                    main.post { result.error("video_failed", e.toString(), null) }
                }
            }
        }
    }

    /** { durationMs, hasVideo, hasAudio } */
    private fun probe(source: String): Map<String, Any> {
        val r = MediaMetadataRetriever()
        try {
            r.setDataSource(source)
            val ms = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val video = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO) == "yes"
            val audio = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) == "yes"
            return mapOf("durationMs" to ms, "hasVideo" to video, "hasAudio" to audio)
        } finally {
            r.release()
        }
    }

    /** Stills at [timesMs], each at most [maxSide] pixels across. */
    private fun frames(source: String, timesMs: List<Long>, maxSide: Int): List<Map<String, Any>> {
        val r = MediaMetadataRetriever()
        val out = mutableListOf<Map<String, Any>>()
        try {
            r.setDataSource(source)
            for (ms in timesMs) {
                val us = ms * 1000
                val raw: Bitmap = (
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                        r.getScaledFrameAtTime(us, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, maxSide, maxSide)
                    } else {
                        r.getFrameAtTime(us, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    }
                ) ?: continue
                val scale = minOf(1f, maxSide.toFloat() / maxOf(raw.width, raw.height))
                val bitmap = if (scale < 1f) {
                    Bitmap.createScaledBitmap(raw, (raw.width * scale).toInt(), (raw.height * scale).toInt(), true)
                } else raw
                val bytes = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.JPEG, 72, bytes)
                if (bitmap !== raw) bitmap.recycle()
                raw.recycle()
                out.add(mapOf("atMs" to ms, "jpeg" to bytes.toByteArray()))
            }
        } finally {
            r.release()
        }
        return out
    }

    /**
     * Writes the first audio track of [source] to [out] as mono AAC,
     * 48 kbps, in an MPEG-4 file. Returns [out].
     */
    private fun audio(source: String, out: String): String {
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        try {
            extractor.setDataSource(source)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: throw IllegalStateException("no audio track")
            extractor.selectTrack(track)
            val inFormat = extractor.getTrackFormat(track)
            decoder = MediaCodec.createDecoderByType(inFormat.getString(MediaFormat.KEY_MIME)!!)
            decoder.configure(inFormat, null, null, 0)
            decoder.start()
            File(out).delete()
            muxer = MediaMuxer(out, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

            var sampleRate = inFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = inFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var outTrack = -1
            var inputDone = false
            var decodeDone = false
            var encodeDone = false
            var pending: ShortArray = ShortArray(0)
            var pendingAt = 0
            var monoSamples = 0L
            var eosQueued = false
            val info = MediaCodec.BufferInfo()

            fun makeEncoder(): MediaCodec {
                val f = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, 1)
                f.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                f.setInteger(MediaFormat.KEY_BIT_RATE, 48_000)
                f.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 64 * 1024)
                val e = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
                e.configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                e.start()
                return e
            }

            while (!encodeDone) {
                // 1. Compressed audio into the decoder.
                if (!inputDone) {
                    val i = decoder.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val buf = decoder.getInputBuffer(i)!!
                        val size = extractor.readSampleData(buf, 0)
                        if (size < 0) {
                            decoder.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            decoder.queueInputBuffer(i, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                // 2. PCM out of the decoder, mixed down to mono.
                if (!decodeDone && pendingAt >= pending.size) {
                    val o = decoder.dequeueOutputBuffer(info, 10_000)
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val f = decoder.outputFormat
                        sampleRate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    } else if (o >= 0) {
                        if (info.size > 0) {
                            val buf = decoder.getOutputBuffer(o)!!
                            buf.position(info.offset)
                            buf.limit(info.offset + info.size)
                            val shorts = buf.order(ByteOrder.nativeOrder()).asShortBuffer()
                            val frames = shorts.remaining() / channels
                            val mono = ShortArray(frames)
                            for (n in 0 until frames) {
                                var sum = 0
                                for (c in 0 until channels) sum += shorts.get(n * channels + c)
                                mono[n] = (sum / channels).toShort()
                            }
                            pending = mono
                            pendingAt = 0
                        }
                        decoder.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) decodeDone = true
                    }
                }
                if (encoder == null && (pending.isNotEmpty() || decodeDone)) encoder = makeEncoder()
                val enc = encoder ?: continue
                // 3. Mono PCM into the encoder.
                if (pendingAt < pending.size || (decodeDone && !eosQueued)) {
                    val i = enc.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val buf: ByteBuffer = enc.getInputBuffer(i)!!
                        buf.clear()
                        val pts = monoSamples * 1_000_000L / sampleRate
                        if (pendingAt < pending.size) {
                            val n = minOf(pending.size - pendingAt, buf.capacity() / 2)
                            buf.order(ByteOrder.nativeOrder()).asShortBuffer().put(pending, pendingAt, n)
                            pendingAt += n
                            monoSamples += n
                            enc.queueInputBuffer(i, 0, n * 2, pts, 0)
                        } else {
                            enc.queueInputBuffer(i, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            eosQueued = true
                        }
                    }
                }
                // 4. AAC out of the encoder, into the file.
                var o = enc.dequeueOutputBuffer(info, 0)
                while (o != MediaCodec.INFO_TRY_AGAIN_LATER) {
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        outTrack = muxer.addTrack(enc.outputFormat)
                        muxer.start()
                        muxerStarted = true
                    } else if (o >= 0) {
                        val buf = enc.getOutputBuffer(o)!!
                        val config = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                        if (info.size > 0 && !config && muxerStarted) {
                            buf.position(info.offset)
                            buf.limit(info.offset + info.size)
                            muxer.writeSampleData(outTrack, buf, info)
                        }
                        enc.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                            encodeDone = true
                            break
                        }
                    }
                    o = enc.dequeueOutputBuffer(info, 0)
                }
            }
            if (!muxerStarted) throw IllegalStateException("no audio was encoded")
            return out
        } finally {
            try { decoder?.stop() } catch (ignored: Throwable) {}
            decoder?.release()
            try { encoder?.stop() } catch (ignored: Throwable) {}
            encoder?.release()
            try { if (muxerStarted) muxer?.stop() } catch (ignored: Throwable) {}
            muxer?.release()
            extractor.release()
        }
    }
}
'''.replace('PACKAGE', package)

with open(os.path.join(kotlin_dir, 'Video.kt'), 'w') as f:
    f.write(video_kt)

s = open(activity_path).read()
anchor = '        PhoneAudioChannel.attach(this, flutterEngine.dartExecutor.binaryMessenger)\n'
assert s.count(anchor) == 1, 'run after tool/android_phone_audio.py'
assert 'VideoChannel.attach' not in s, 'already patched'
s = s.replace(anchor, anchor + '        VideoChannel.attach(flutterEngine.dartExecutor.binaryMessenger)\n')
open(activity_path, 'w').write(s)
