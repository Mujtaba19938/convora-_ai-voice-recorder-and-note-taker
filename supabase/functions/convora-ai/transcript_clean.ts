// Cleans what Whisper hears in silence and music.
//
// Whisper fills stretches with no speech with words nobody said: a label
// such as "موسیقی" or "[Music]", or the same line over and over. Phone
// audio (a video's soundtrack) makes this common. These pieces are
// dropped, and the transcript's text is rebuilt from what is left.

export type Segment = { start: number; end: number; text: string };

/** "Music" in the languages the app offers and Whisper's usual tags. */
const SOUND_LABELS = new Set([
  "music",
  "musik",
  "musique",
  "música",
  "musica",
  "موسیقی", // Urdu, Persian
  "موسيقى", // Arabic
  "موسیقى",
  "संगीत", // Hindi
  "applause",
  "laughter",
  "silence",
  "noise",
]);

/** A run of the same line longer than this is Whisper repeating itself. */
const MAX_REPEATS = 2;

/** Lower case, without brackets, music notes, punctuation or spaces. */
function bare(text: string): string {
  return text
    .toLowerCase()
    .replace(/[\[\]\(\)\{\}♪♫♬♩*_.,!?؟،۔:;"'«»“”‘’\-–—…]/g, "")
    .replace(/\s+/g, " ")
    .trim();
}

/** Whether [text] says nothing but "music" or a note. */
export function isSoundLabel(text: string): boolean {
  const b = bare(text);
  return b === "" || SOUND_LABELS.has(b);
}

/**
 * Drops sound labels and keeps at most [MAX_REPEATS] of the same line in a
 * row. Returns the segments left and the text they make.
 */
export function cleanTranscript(
  text: string,
  segments: Segment[],
): { text: string; segments: Segment[] } {
  if (segments.length === 0) {
    const t = text.trim();
    return { text: isSoundLabel(t) ? "" : t, segments };
  }
  const kept: Segment[] = [];
  let last = "";
  let run = 0;
  for (const s of segments) {
    if (isSoundLabel(s.text)) continue;
    const b = bare(s.text);
    run = b === last ? run + 1 : 1;
    last = b;
    if (run > MAX_REPEATS) continue;
    kept.push(s);
  }
  if (kept.length === segments.length) return { text: text.trim(), segments };
  return { text: kept.map((s) => s.text).join(" ").trim(), segments: kept };
}
