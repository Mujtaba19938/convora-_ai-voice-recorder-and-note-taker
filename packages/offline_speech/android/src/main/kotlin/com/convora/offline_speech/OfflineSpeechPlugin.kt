package com.convora.offline_speech

import android.app.ActivityManager
import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.ConnectivityManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.OutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * What the speech model needs from Android: what the phone can take, and a
 * recording's sound as plain samples. The model itself runs in C++, called
 * from Dart.
 */
class OfflineSpeechPlugin : FlutterPlugin {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var worker: ExecutorService
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        worker = Executors.newSingleThreadExecutor()
        channel = MethodChannel(binding.binaryMessenger, "com.convora.offline_speech")
        channel.setMethodCallHandler { call, result ->
            worker.execute {
                try {
                    val value: Any? = when (call.method) {
                        "phone" -> phone(call.argument<String>("dir")!!)
                        "decode" -> {
                            decode(call.argument<String>("source")!!, call.argument<String>("out")!!)
                            null
                        }
                        else -> {
                            main.post { result.notImplemented() }
                            return@execute
                        }
                    }
                    main.post { result.success(value) }
                } catch (e: Throwable) {
                    main.post { result.error("offline_speech", e.toString(), null) }
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }

    /** What this phone has: memory, room for files in [dir], and its connection. */
    private fun phone(dir: String): Map<String, Any> {
        val memory = ActivityManager.MemoryInfo()
        (context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(memory)
        val network = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return mapOf(
            "arm64" to Build.SUPPORTED_64_BIT_ABIS.contains("arm64-v8a"),
            "totalMemory" to memory.totalMem,
            "freeMemory" to memory.availMem,
            "freeSpace" to StatFs(dir).availableBytes,
            "metered" to network.isActiveNetworkMetered,
        )
    }

    /** Writes [source]'s sound to [out] as 16 kHz mono 16-bit samples. */
    private fun decode(source: String, out: String) {
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var file: OutputStream? = null
        var done = false
        try {
            extractor.setDataSource(source)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: throw IllegalStateException("no audio track")
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            decoder.configure(format, null, null, 0)
            decoder.start()
            file = BufferedOutputStream(FileOutputStream(out), 1 shl 16)

            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var isFloat = false
            var resampler: Resampler? = null
            var inputDone = false
            var outputDone = false
            val info = MediaCodec.BufferInfo()
            while (!outputDone) {
                if (!inputDone) {
                    val i = decoder.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val size = extractor.readSampleData(decoder.getInputBuffer(i)!!, 0)
                        if (size < 0) {
                            decoder.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            decoder.queueInputBuffer(i, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val o = decoder.dequeueOutputBuffer(info, 10_000)
                if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val f = decoder.outputFormat
                    val newRate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    if (newRate != rate) {
                        resampler?.let { write(file, it.finish()) }
                        resampler = null
                        rate = newRate
                    }
                    channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    isFloat = f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                        f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                } else if (o >= 0) {
                    if (info.size > 0) {
                        val buffer = decoder.getOutputBuffer(o)!!
                        buffer.position(info.offset)
                        buffer.limit(info.offset + info.size)
                        val to16k = resampler ?: Resampler(rate, 16000).also { resampler = it }
                        write(file, to16k.add(mono(buffer.order(ByteOrder.nativeOrder()), channels, isFloat)))
                    }
                    decoder.releaseOutputBuffer(o, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                }
            }
            resampler?.let { write(file, it.finish()) }
            file.flush()
            done = true
        } finally {
            try { decoder?.stop() } catch (ignored: Throwable) {}
            decoder?.release()
            try { file?.close() } catch (ignored: Throwable) {}
            extractor.release()
            if (!done) File(out).delete()
        }
    }

    private fun mono(buffer: ByteBuffer, channels: Int, isFloat: Boolean): ShortArray {
        if (isFloat) {
            val all = buffer.asFloatBuffer()
            return ShortArray(all.remaining() / channels) { n ->
                var sum = 0f
                for (c in 0 until channels) sum += all.get(n * channels + c)
                (sum / channels * 32767).toInt().coerceIn(-32768, 32767).toShort()
            }
        }
        val all = buffer.asShortBuffer()
        return ShortArray(all.remaining() / channels) { n ->
            var sum = 0
            for (c in 0 until channels) sum += all.get(n * channels + c)
            (sum / channels).toShort()
        }
    }

    private fun write(file: OutputStream, samples: ShortArray) {
        val bytes = ByteBuffer.allocate(samples.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        bytes.asShortBuffer().put(samples)
        file.write(bytes.array())
    }
}
