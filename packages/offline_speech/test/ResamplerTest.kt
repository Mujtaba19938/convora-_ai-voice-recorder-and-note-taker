// Runs Resampler on made-up sound and checks what comes out.
// Run from packages/offline_speech:
//   kotlinc android/src/main/kotlin/com/convora/offline_speech/Resampler.kt \
//     test/ResamplerTest.kt -include-runtime -d /tmp/resampler.jar \
//     && java -jar /tmp/resampler.jar
import com.convora.offline_speech.Resampler
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.random.Random

var failures = 0

fun check(name: String, ok: Boolean, detail: String = "") {
    println((if (ok) "ok   " else "FAIL ") + name + if (detail.isEmpty()) "" else " ($detail)")
    if (!ok) failures++
}

fun tone(rate: Int, hz: Double, seconds: Double) =
    ShortArray((rate * seconds).toInt()) { (sin(2 * PI * hz * it / rate) * 10000).toInt().toShort() }

fun resample(from: Int, input: ShortArray, piece: () -> Int): ShortArray {
    val r = Resampler(from, 16000)
    val out = mutableListOf<Short>()
    var at = 0
    while (at < input.size) {
        val n = minOf(piece(), input.size - at)
        out.addAll(r.add(input.copyOfRange(at, at + n)).toList())
        at += n
    }
    out.addAll(r.finish().toList())
    return out.toShortArray()
}

fun rms(s: ShortArray) = sqrt(s.sumOf { it.toDouble() * it } / s.size)

fun main() {
    for (rate in listOf(8000, 16000, 22050, 44100, 48000)) {
        val out = resample(rate, tone(rate, 440.0, 2.0)) { 1024 }
        check("$rate: 2 s stay 2 s", abs(out.size - 32000) <= 1, "${out.size}")
        val want = tone(16000, 440.0, 2.0)
        val worst = (200 until 31800).maxOf { abs(out[it] - want[it]) }
        check("$rate: a 440 Hz tone is unchanged and in time", worst < 100, "off by $worst of 10000")
    }
    for (rate in listOf(44100, 48000)) {
        val high = resample(rate, tone(rate, 11000.0, 1.0)) { 1024 }
        check("$rate: 11 kHz is removed, not folded down", rms(high) < 30, "rms ${rms(high)}")
        val speech = resample(rate, tone(rate, 6000.0, 1.0)) { 1024 }
        check("$rate: 6 kHz stays", rms(speech) > 6300, "rms ${rms(speech)}")
    }
    val random = Random(1)
    val input = ShortArray(100000) { random.nextInt(-20000, 20000).toShort() }
    val whole = resample(44100, input) { input.size }
    val pieces = resample(44100, input) { random.nextInt(1, 3000) }
    check("pieces give the same as the whole", whole.contentEquals(pieces))
    check("a few samples only", resample(48000, ShortArray(5)) { 5 }.size == 2)
    if (failures > 0) kotlin.system.exitProcess(1)
}
