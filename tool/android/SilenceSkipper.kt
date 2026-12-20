/**
 * Leaves long silences out of a phone-only recording.
 *
 * When the phone plays nothing, playback capture is pure digital silence.
 * Speech recognition invents words in such stretches ("music", "thanks for
 * watching") and loses its place in the speech around them, so they are
 * not written: nothing before the first sound, at most [KEEP_SEC] of any
 * pause after it (a natural pause stays), and nothing after the last sound.
 *
 * Positions are in frames of the recording as it happened (pauses of the
 * recording excluded), so the app can move its marks to match the file.
 */
class SilenceSkipper(sampleRate: Int) {
    private val keepFrames = (sampleRate * KEEP_SEC).toLong()
    private var heard = false
    private var pending = 0L
    private var position = 0L
    private val gaps = ArrayList<LongArray>()

    /**
     * For the next [n] frames, whose loudest sample is [peak]: how many
     * frames of silence to write before them, or [SKIP] when the frames
     * themselves are left out (for now).
     */
    fun next(peak: Int, n: Int): Int {
        val start = position
        position += n
        if (peak <= THRESHOLD) {
            if (heard) pending += n else addGap(start, n.toLong())
            return SKIP
        }
        heard = true
        val keep = minOf(pending, keepFrames)
        if (pending > keep) addGap(start - pending + keep, pending - keep)
        pending = 0
        return keep.toInt()
    }

    /** At the end: silence still waiting for sound is left out. */
    fun finish() {
        if (pending > 0) addGap(position - pending, pending)
        pending = 0
    }

    /** The left-out stretches as (start, length) frame pairs, in order. */
    fun gaps(): List<LongArray> = gaps

    private fun addGap(start: Long, length: Long) {
        val last = gaps.lastOrNull()
        if (last != null && last[0] + last[1] == start) last[1] += length
        else gaps.add(longArrayOf(start, length))
    }

    companion object {
        const val SKIP = -1
        /** About -66 dBFS: quieter than any real sound a video plays. */
        const val THRESHOLD = 16
        /** The longest pause kept between sounds. */
        const val KEEP_SEC = 1.0
    }
}
