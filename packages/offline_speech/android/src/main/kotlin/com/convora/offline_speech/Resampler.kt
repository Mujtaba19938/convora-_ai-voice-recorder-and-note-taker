package com.convora.offline_speech

import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Turns mono sound at [from] samples a second into sound at [to], piece by
 * piece, cutting off what the lower rate can't hold (without that, high
 * sounds would fold down into the speech).
 *
 * Plain Kotlin with no Android types, so ResamplerTest.kt can run it on a
 * desktop JVM.
 */
class Resampler(private val from: Int, private val to: Int) {
    private val cutoff = min(1.0, to.toDouble() / from) * 0.94

    /** How many input samples count on each side of an output sample. */
    private val half = ceil(16 / cutoff).toInt()

    /** The filter, worked out once for each of [STEPS] positions between samples. */
    private val taps = Array(STEPS + 1) { step ->
        val shift = step.toDouble() / STEPS
        val row = DoubleArray(half * 2)
        var sum = 0.0
        for (i in row.indices) {
            val x = i - half + 1 - shift
            val sinc = if (x == 0.0) 1.0 else sin(PI * x * cutoff) / (PI * x * cutoff)
            val window = if (x <= -half || x >= half) 0.0 else 0.5 + 0.5 * cos(PI * x / half)
            row[i] = sinc * window
            sum += row[i]
        }
        FloatArray(row.size) { (row[it] / sum).toFloat() }
    }

    /** Input not used up yet; it starts with silence, for the first samples. */
    private var held = ShortArray(half - 1)

    /** Input samples dropped from the front of [held] so far. */
    private var dropped = -(half - 1).toLong()
    private var made = 0L
    private var taken = 0L

    /** The output that [input]'s first [count] samples complete. */
    fun add(input: ShortArray, count: Int = input.size): ShortArray {
        taken += count
        return run(input, count, Long.MAX_VALUE)
    }

    /** What's left at the end. */
    fun finish(): ShortArray {
        val pad = ShortArray(half + 1)
        return run(pad, pad.size, (taken * to + from - 1) / from)
    }

    private fun run(input: ShortArray, count: Int, limit: Long): ShortArray {
        val all = held.copyOf(held.size + count)
        System.arraycopy(input, 0, all, held.size, count)
        val out = ShortArray(((all.size.toLong() * to) / from + 2).toInt())
        var n = 0
        while (made < limit) {
            val whole = made * from / to
            val part = (made * from % to).toDouble() / to
            val first = (whole - half + 1 - dropped).toInt()
            if (first + half * 2 > all.size) break
            val row = taps[(part * STEPS).roundToInt()]
            var sum = 0f
            for (i in row.indices) sum += row[i] * all[first + i]
            out[n++] = sum.roundToInt().coerceIn(-32768, 32767).toShort()
            made++
        }
        val next = (made * from / to - half + 1 - dropped).toInt().coerceIn(0, all.size)
        held = all.copyOfRange(next, all.size)
        dropped += next
        return out.copyOf(n)
    }

    private companion object {
        const val STEPS = 256
    }
}
