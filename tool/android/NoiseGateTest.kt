// Runs NoiseGate on made-up sound and checks what gets through.
// Run: kotlinc tool/android/NoiseGate.kt tool/android/NoiseGateTest.kt \
//        -include-runtime -d /tmp/gate.jar && java -jar /tmp/gate.jar
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import kotlin.random.Random

const val RATE = 44100
const val BLOCK = 1024
var failures = 0

fun check(name: String, ok: Boolean, detail: String = "") {
    println((if (ok) "ok   " else "FAIL ") + name + if (detail.isEmpty()) "" else " ($detail)")
    if (!ok) failures++
}

/** A sound made block by block; [sample] gets the time in seconds. */
class Signal(val seconds: Double, val sample: (Double) -> Double)

fun noise(rms: Double, seed: Int = 1): (Double) -> Double {
    val r = Random(seed)
    // Uniform noise in [-a, a] has RMS a / sqrt(3).
    return { _ -> (r.nextDouble() * 2 - 1) * rms * 1.732 }
}

fun tone(rms: Double, hz: Double = 220.0): (Double) -> Double =
    { t -> sin(2 * PI * hz * t) * rms * 1.414 }

/** Runs [gate] over [mic] with [playback] RMS per block; returns the output and per-block openness. */
fun run(
    gate: NoiseGate,
    seconds: Double,
    mic: (Double) -> Double,
    playbackRms: (Double) -> Double = { 0.0 },
): Pair<ShortArray, BooleanArray> {
    val total = (seconds * RATE).toInt() / BLOCK * BLOCK
    val out = ShortArray(total)
    val opens = BooleanArray(total / BLOCK)
    val block = ShortArray(BLOCK)
    for (b in 0 until total / BLOCK) {
        for (i in 0 until BLOCK) {
            val t = (b * BLOCK + i).toDouble() / RATE
            block[i] = mic(t).toInt().coerceIn(-32768, 32767).toShort()
        }
        gate.process(block, BLOCK, playbackRms(b.toDouble() * BLOCK / RATE))
        block.copyInto(out, b * BLOCK)
        opens[b] = gate.open
    }
    return out to opens
}

fun rmsOf(pcm: ShortArray, from: Double, to: Double): Double {
    val a = (from * RATE).toInt()
    val b = (to * RATE).toInt().coerceAtMost(pcm.size)
    return NoiseGate.rms(pcm.copyOfRange(a, b), b - a)
}

fun main() {
    val room = noise(300.0) // about -40 dBFS, a noisy room
    val voice = tone(4000.0) // about -18 dBFS, talking near the phone

    // 1. A room with nobody talking stays silent.
    run(NoiseGate(RATE), 3.0, room).let { (out, opens) ->
        check("room noise alone stays out", rmsOf(out, 0.1, 3.0) < 5, "rms ${rmsOf(out, 0.1, 3.0)}")
        check("gate never opens on room noise", opens.drop(2).none { it })
    }

    // 2. Speech after room noise comes through, then the room goes quiet again.
    val talk = { t: Double -> room(t) + if (t in 2.0..3.0) voice(t) else 0.0 }
    run(NoiseGate(RATE), 4.5, talk).let { (out, _) ->
        val during = rmsOf(out, 2.05, 2.95)
        check("speech comes through", during > 3600, "rms $during")
        val after = rmsOf(out, 3.6, 4.5)
        check("room goes quiet again after speech", after < 5, "rms $after")
        val hold = rmsOf(out, 3.0, 3.2)
        check("holds briefly after the last word", hold > 200, "rms $hold")
    }

    // 3. Steady talking for a long time keeps the gate open.
    run(NoiseGate(RATE), 6.0, { t -> room(t) + voice(t) }).let { (_, opens) ->
        check("long speech stays open", opens.drop(1).all { it })
    }

    // 4. Speech with natural pauses for ten seconds stays clear.
    val chatty = { t: Double -> room(t) + if ((t % 0.55) < 0.4) voice(t) else 0.0 }
    run(NoiseGate(RATE), 10.0, chatty).let { (out, _) ->
        val late = rmsOf(out, 9.0, 9.35)
        check("speech still comes through after 10 s", late > 3000, "rms $late")
    }

    // 5. The phone's speaker leaking into the mic doesn't open it...
    val leak = noise(2000.0, seed = 2)
    run(NoiseGate(RATE), 3.0, leak, { 10000.0 }).let { (out, _) ->
        check("speaker leak stays out", rmsOf(out, 0.2, 3.0) < 50, "rms ${rmsOf(out, 0.2, 3.0)}")
    }
    // ...but talking over it does.
    run(NoiseGate(RATE), 3.0, { t -> leak(t) + tone(6000.0)(t) }, { 10000.0 }).let { (out, _) ->
        check("voice over loud playback comes through", rmsOf(out, 0.2, 3.0) > 5000, "rms ${rmsOf(out, 0.2, 3.0)}")
    }

    // 6. Opening and closing fade, with no jumps (clicks): the gain may
    // change by at most one attack step (1/220) per sample.
    val burst = { t: Double -> if (t in 1.0..2.0) tone(5000.0)(t) else 0.0 }
    run(NoiseGate(RATE), 3.0, burst).let { (out, _) ->
        var steepest = 0.0
        var prev = -1
        var prevGain = 0.0
        for (i in out.indices) {
            val input = burst(i.toDouble() / RATE).toInt()
            if (abs(input) < 1000) continue
            val g = out[i].toDouble() / input
            if (prev >= 0) steepest = maxOf(steepest, abs(g - prevGain) / (i - prev))
            prev = i
            prevGain = g
        }
        check("fades in and out without clicks", steepest <= 1.0 / 220 + 0.002, "steepest gain step $steepest")
    }

    // 7. A quiet room still lets soft speech through.
    run(NoiseGate(RATE), 3.0, { t -> noise(30.0)(t) + if (t > 1.5) tone(800.0)(t) else 0.0 }).let { (out, _) ->
        check("soft speech in a quiet room comes through", rmsOf(out, 1.6, 3.0) > 700, "rms ${rmsOf(out, 1.6, 3.0)}")
    }

    if (failures > 0) {
        println("$failures failed")
        kotlin.system.exitProcess(1)
    }
    println("all passed")
}
