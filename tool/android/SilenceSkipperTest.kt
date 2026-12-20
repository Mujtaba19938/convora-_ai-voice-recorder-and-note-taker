// Runs SilenceSkipper over made-up recordings and checks what is kept.
// Run: kotlinc tool/android/SilenceSkipper.kt tool/android/SilenceSkipperTest.kt \
//        -include-runtime -d /tmp/skip.jar && java -jar /tmp/skip.jar
const val R = 1000 // frames a second, to keep the numbers readable
const val B = 100 // frames a block
var bad = 0

fun expect(name: String, ok: Boolean, detail: String = "") {
    println((if (ok) "ok   " else "FAIL ") + name + if (detail.isEmpty()) "" else " ($detail)")
    if (!ok) bad++
}

/** Seconds of sound (true) or silence (false); returns frames written and gaps. */
fun record(vararg parts: Pair<Boolean, Double>): Pair<Long, List<Pair<Long, Long>>> {
    val s = SilenceSkipper(R)
    var written = 0L
    for ((loud, sec) in parts) {
        repeat((sec * R / B).toInt()) {
            val before = s.next(if (loud) 5000 else 0, B)
            if (before != SilenceSkipper.SKIP) written += before + B
        }
    }
    s.finish()
    return written to s.gaps().map { it[0] to it[1] }
}

fun main() {
    // The sample from the bug: 7 s of nothing, 25 s of video, 5 s of nothing.
    val (w1, g1) = record(false to 7.0, true to 25.0, false to 5.0)
    expect("leading and trailing silence left out", w1 == 25_000L, "wrote $w1")
    expect("two gaps, where they were", g1 == listOf(0L to 7_000L, 32_000L to 5_000L), "$g1")

    // A pause between sentences stays whole; a long one is cut to 1 s.
    val (w2, g2) = record(true to 2.0, false to 0.6, true to 2.0, false to 10.0, true to 1.0)
    expect("short pause kept, long pause cut to a second", w2 == 6_600L, "wrote $w2")
    expect("the long pause's gap starts a second in", g2 == listOf(5_600L to 9_000L), "$g2")

    // Faint sound counts as sound.
    val s = SilenceSkipper(R)
    expect("first faint block is kept", s.next(SilenceSkipper.THRESHOLD + 1, B) == 0)
    expect("digital silence after it waits", s.next(0, B) == SilenceSkipper.SKIP)
    expect("sound writes the waiting silence first", s.next(9000, B) == B)

    // Nothing ever played: nothing is written.
    val (w3, g3) = record(false to 3.0)
    expect("all silence writes nothing", w3 == 0L && g3 == listOf(0L to 3_000L), "wrote $w3, $g3")

    // Sound all the way through: nothing is left out.
    val (w4, g4) = record(true to 4.0)
    expect("all sound is all kept", w4 == 4_000L && g4.isEmpty())

    if (bad > 0) {
        println("$bad failed")
        kotlin.system.exitProcess(1)
    }
    println("all passed")
}
