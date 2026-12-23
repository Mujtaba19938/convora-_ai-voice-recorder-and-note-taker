// Catches Whisper hearing English in speech that isn't.
//
// With quiet or far-away Urdu, Whisper's language guess can land on
// English. It then writes made-up English that loosely follows the speech.
// Such a transcript is one Whisper itself isn't sure of, so an unsure
// English guess is transcribed again as Urdu and the surer one is kept.

export type Scored = {
  text?: string;
  start?: number;
  end?: number;
  avg_logprob?: number;
  compression_ratio?: number;
};

/** English with a score below this is worth a second opinion. Clear speech
 * is usually well above it. */
const SURE = -0.3;

/** Text that compresses better than this is the same words on repeat, which
 * Whisper is wrongly sure of. This is Whisper's own limit. */
const MAX_COMPRESSION = 2.4;

/** How sure Whisper was, weighted by how long each piece lasts; null when
 * it didn't say. 0 is certain, and lower is less sure. */
export function sureness(segments: Scored[] | undefined): number | null {
  let sum = 0;
  let total = 0;
  for (const s of segments ?? []) {
    if (typeof s.avg_logprob !== "number") continue;
    const length = Math.max((s.end ?? 0) - (s.start ?? 0), 0.1);
    sum += s.avg_logprob * length;
    total += length;
  }
  return total === 0 ? null : sum / total;
}

/** Whether a transcript detected as [language] should be tried as Urdu. */
export function doubtfulEnglish(
  language: string | undefined,
  segments: Scored[] | undefined,
): boolean {
  if (language?.toLowerCase() !== "english") return false;
  const sure = sureness(segments);
  return sure !== null && sure < SURE;
}

/** Whether the [urdu] try is a better reading than the [english] one. */
export function urduIsBetter(
  english: Scored[] | undefined,
  urdu: Scored[] | undefined,
): boolean {
  const a = sureness(english);
  const b = sureness(urdu);
  if (a === null || b === null || b <= a) return false;
  const looping = (urdu ?? []).filter(
    (s) => (s.compression_ratio ?? 0) > MAX_COMPRESSION,
  ).length;
  return looping * 2 < (urdu ?? []).length;
}
