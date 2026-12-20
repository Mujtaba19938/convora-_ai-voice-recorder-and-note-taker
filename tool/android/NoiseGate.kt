import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * Keeps the microphone silent between words in a Phone + mic recording, so
 * steady room noise (fans, traffic, hum) stays out while speech comes through.
 *
 * It follows the room's background level (falling fast, rising slowly, so a
 * long stretch of talking doesn't count as background) and opens when the mic
 * is clearly louder than that, about 10 dB. Loud phone playback raises the
 * bar, so the speaker leaking into the mic doesn't open it. It opens within a
 * few milliseconds, holds a quarter second after the last loud block, and
 * fades out, so words aren't clipped and there are no clicks.
 *
 * Plain Kotlin with no Android types, so tool/android/NoiseGateTest.kt can
 * run it on a desktop JVM.
 */
class NoiseGate(private val sampleRate: Int) {
    /** Whether speech is getting through. */
    var open = false
        private set

    /** The room's background level, as a 16-bit RMS amplitude. */
    var floor = -1.0
        private set

    private var gain = 0.0
    private var holdLeft = 0
    private val holdSamples = sampleRate / 4
    private val attackStep = 1.0 / max(1, sampleRate * 5 / 1000)
    private val releaseStep = 1.0 / max(1, sampleRate * 150 / 1000)

    /**
     * Applies the gate to [n] mic samples in place. [playbackRms] is how loud
     * the phone played over the same stretch.
     */
    fun process(mic: ShortArray, n: Int, playbackRms: Double) {
        if (n <= 0) return
        val level = rms(mic, n)
        updateFloor(level, n)
        val threshold = max(max(floor * OPEN_RATIO, MIN_THRESHOLD), playbackRms * LEAK_RATIO)
        if (level > threshold) {
            open = true
            holdLeft = holdSamples
        } else if (open) {
            holdLeft -= n
            if (holdLeft <= 0 && level < threshold * CLOSE_RATIO) open = false
        }
        val target = if (open) 1.0 else 0.0
        for (i in 0 until n) {
            gain = if (gain < target) min(target, gain + attackStep)
            else max(target, gain - releaseStep)
            mic[i] = (mic[i] * gain).toInt().toShort()
        }
    }

    private fun updateFloor(level: Double, n: Int) {
        if (floor < 0) {
            // Recording may start mid-sentence, so the first moment counts
            // as a fairly quiet room at most.
            floor = level.coerceIn(MIN_FLOOR, START_FLOOR)
            return
        }
        floor = if (level < floor) {
            // Quiet moments pull the floor down quickly.
            max(MIN_FLOOR, floor + (level - floor) * FALL)
        } else {
            // Steady noise a little above the floor is the room getting
            // louder: follow it quickly. Anything well above is likely
            // speech: climb only slowly, so talking doesn't raise it.
            val dbPerSecond =
                if (level < floor * NEAR_RATIO) NEAR_RISE_DB_PER_SECOND else RISE_DB_PER_SECOND
            min(level, floor * 10.0.pow(dbPerSecond / 20 * n / sampleRate))
        }
    }

    companion object {
        /** Open about 10 dB above the room. */
        const val OPEN_RATIO = 3.16

        /** Close below about 7 dB above the room (some hysteresis). */
        const val CLOSE_RATIO = 0.7

        /** Ignore the mic below about -47 dBFS whatever the room. */
        const val MIN_THRESHOLD = 150.0

        /** The quietest a room is taken to be, about -70 dBFS. */
        const val MIN_FLOOR = 10.0

        /** Speaker leak into the mic must be this much below the playback. */
        const val LEAK_RATIO = 0.3

        /** The most the room is taken to be when recording starts, about -40 dBFS. */
        const val START_FLOOR = 300.0

        /** Within about 12 dB of the floor counts as the room, not speech. */
        const val NEAR_RATIO = 4.0

        const val FALL = 0.3
        const val RISE_DB_PER_SECOND = 1.5
        const val NEAR_RISE_DB_PER_SECOND = 6.0

        fun rms(pcm: ShortArray, n: Int): Double {
            var sum = 0.0
            for (i in 0 until n) {
                val s = pcm[i].toDouble()
                sum += s * s
            }
            return sqrt(sum / n)
        }
    }
}
