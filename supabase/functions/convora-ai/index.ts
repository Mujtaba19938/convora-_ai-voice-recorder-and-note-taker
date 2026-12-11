// Convora AI backend: transcription (Groq Whisper) and summaries (Claude).
//
// Routes:
//   POST /convora-ai/transcribe  multipart form, field "audio", optional
//        field "language" (ISO 639-1; omit to detect; a Hindi guess is
//        redone as Urdu)
//        -> { text, language, durationSec, segments: [{ start, end, text }] }
//        (segments: Whisper's timed pieces in seconds, for tap-to-play)
//   POST /convora-ai/summarize   JSON { transcript, name?, recordedAt?, style?,
//        useCases? } -> { title, overview, keyPoints, tasks: [{ text, due }],
//        actionItems } (actionItems: the task texts, for apps before 0.12)
//   POST /convora-ai/notes       JSON { transcript, style: minutes | lecture |
//        study | email, name?, recordedAt?, files? } -> { title, sections:
//        [{ heading, text, bullets }], flashcards: [{ question, answer }] }
//        (files: [{ name, mediaType, data (base64) }], photos, PDFs or text
//        files the user attached to the recording)
//   POST /convora-ai/rewrite     JSON { transcript, target: roman_urdu |
//        urdu | english } -> { text }
//   POST /convora-ai/chat        JSON { messages, recordings, scope, today?,
//        files? } (files: as for notes, only with scope "one")
//        -> NDJSON stream: { t } lines, then { done } or { error }
//   Cloud backup of the signed-in user's recordings:
//   POST /convora-ai/sync-list    -> { recordings: [{ id, data, hasAudio }] }
//   POST /convora-ai/sync-put     multipart: "id", "data" (JSON), optional
//        "audio" -> { ok }
//   POST /convora-ai/sync-audio   JSON { id } -> { url } (signed, 10 min)
//   POST /convora-ai/sync-delete  JSON { ids } -> { ok }
//   POST /convora-ai/sync-purge   deletes everything of the user -> { ok }
// Errors: { error: { code, message } }
//
// Secrets (set in the Supabase dashboard, never in the app):
//   GROQ_API_KEY, ANTHROPIC_API_KEY
//   FIREBASE_PROJECT_ID (optional): the Firebase project whose ID tokens are
//   accepted; defaults to Convora's. Every request must carry a valid,
//   non-anonymous token in `X-User-Token`.
// Rate limits: per user and route, and per IP address, counted in the
// rate_limits table by rate_limit_hit() (see ROUTE_LIMITS); over a limit the
// answer is 429 rate_limited with Retry-After.
// The app sends the project's publishable key in the `apikey` header.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import Anthropic from "npm:@anthropic-ai/sdk@1.18.0";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@6.1.0";
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const MAX_AUDIO_BYTES = 25 * 1024 * 1024; // Groq's upload limit
const MAX_BACKUP_AUDIO_BYTES = 50 * 1024 * 1024; // the bucket's file limit
const MAX_BACKUP_DATA_CHARS = 1_000_000;
// The Firebase project is public (it ships in the app), so it's no secret.
const DEFAULT_FIREBASE_PROJECT = "convora-1f685";
const BUCKET = "recordings";
const MAX_TRANSCRIPT_CHARS = 400_000;
const STT_MODEL = "whisper-large-v3-turbo";
const SUMMARY_MODEL = "claude-opus-5-5";
// Spoken languages the app offers; anything else is detected instead.
const STT_LANGUAGES = new Set([
  "en", "ur", "ar", "hi", "bn", "fa", "pa", "tr", "id", "ms", "es", "fr",
  "de", "pt", "zh",
]);

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info, x-user-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type ErrorCode =
  | "bad_request"
  | "unauthorized"
  | "signed_out"
  | "too_large"
  | "not_configured"
  | "stt_failed"
  | "ai_failed"
  | "refused"
  | "not_found"
  | "sync_failed"
  | "rate_limited";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

function fail(status: number, code: ErrorCode, message: string): Response {
  return json({ error: { code, message } }, status);
}

/** Keys the app may present: the project's publishable key(s) or anon key. */
function allowedKeys(): Set<string> {
  const keys = new Set<string>();
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  if (anon) keys.add(anon);
  const published = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
  if (published) {
    try {
      for (const k of Object.values(JSON.parse(published) as Record<string, string>)) {
        keys.add(k);
      }
    } catch {
      // Malformed env: fall back to the anon key only.
    }
  }
  return keys;
}

function authorized(req: Request): boolean {
  const keys = allowedKeys();
  if (keys.size === 0) return true; // local `supabase functions serve`
  const presented = req.headers.get("apikey") ??
    req.headers.get("authorization")?.replace(/^Bearer\s+/i, "");
  return presented != null && keys.has(presented);
}

const firebaseKeys = createRemoteJWKSet(
  new URL(
    "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com",
  ),
);

/** The Firebase uid of the signed-in caller, or null. */
async function userId(req: Request): Promise<string | null> {
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID") ||
    DEFAULT_FIREBASE_PROJECT;
  const token = req.headers.get("x-user-token");
  if (!token) return null;
  try {
    const { payload } = await jwtVerify(token, firebaseKeys, {
      issuer: `https://securetoken.google.com/${projectId}`,
      audience: projectId,
    });
    const sub = payload.sub;
    // The app only signs in with email or Google; an anonymous account
    // would let a script mint users for free.
    const provider = (payload.firebase as { sign_in_provider?: unknown } | undefined)
      ?.sign_in_provider;
    if (provider === "anonymous") return null;
    // Firebase uids are at most 128 chars; keep them path-safe.
    return typeof sub === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(sub)
      ? sub
      : null;
  } catch {
    return null;
  }
}

function admin() {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return null;
  return createClient(url, key, { auth: { persistSession: false } });
}

const RECORDING_ID = /^[A-Za-z0-9_-]{1,64}$/;

function audioPath(uid: string, id: string): string {
  return `${uid}/${id}.m4a`;
}

async function syncList(uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Backup isn't set up yet.");
  const { data, error } = await db
    .from("recordings")
    .select("id, data, has_audio")
    .eq("user_id", uid)
    .limit(5000);
  if (error) {
    console.error(`sync-list failed: ${error.code}`);
    return fail(502, "sync_failed", "Couldn't load your backup.");
  }
  return json({
    recordings: data.map((r) => ({
      id: r.id,
      data: r.data,
      hasAudio: r.has_audio,
    })),
  });
}

async function syncPut(req: Request, uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Backup isn't set up yet.");
  const declared = Number(req.headers.get("content-length") ?? "0");
  if (declared > MAX_BACKUP_AUDIO_BYTES + MAX_BACKUP_DATA_CHARS * 4) {
    return fail(413, "too_large", "Recording is too large to back up.");
  }
  let id: string;
  let data: unknown;
  let audio: File | null = null;
  try {
    const form = await req.formData();
    const rawId = form.get("id");
    const rawData = form.get("data");
    if (typeof rawId !== "string" || !RECORDING_ID.test(rawId)) {
      return fail(400, "bad_request", "Missing or bad id.");
    }
    if (typeof rawData !== "string" || rawData.length > MAX_BACKUP_DATA_CHARS) {
      return fail(400, "bad_request", "Missing or oversized data.");
    }
    id = rawId;
    data = JSON.parse(rawData);
    const value = form.get("audio");
    if (value instanceof File) audio = value;
  } catch {
    return fail(400, "bad_request", "Expected multipart form data.");
  }
  if (typeof data !== "object" || data === null || Array.isArray(data)) {
    return fail(400, "bad_request", "Data must be an object.");
  }
  if (audio) {
    if (audio.size === 0 || audio.size > MAX_BACKUP_AUDIO_BYTES) {
      return fail(413, "too_large", "Recording is too large to back up.");
    }
    const { error } = await db.storage.from(BUCKET).upload(
      audioPath(uid, id),
      audio,
      { upsert: true, contentType: "audio/mp4" },
    );
    if (error) {
      console.error(`audio upload failed: ${error.name}`);
      return fail(502, "sync_failed", "Couldn't back up the audio.");
    }
  }
  const row: Record<string, unknown> = {
    user_id: uid,
    id,
    data,
    updated_at: new Date().toISOString(),
  };
  if (audio) row.has_audio = true;
  const { error } = await db.from("recordings").upsert(row, {
    onConflict: "user_id,id",
  });
  if (error) {
    console.error(`sync-put failed: ${error.code}`);
    return fail(502, "sync_failed", "Couldn't back up the recording.");
  }
  return json({ ok: true });
}

async function syncAudio(req: Request, uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Backup isn't set up yet.");
  let id: unknown;
  try {
    id = (await req.json())?.id;
  } catch {
    return fail(400, "bad_request", "Expected JSON.");
  }
  if (typeof id !== "string" || !RECORDING_ID.test(id)) {
    return fail(400, "bad_request", "Missing or bad id.");
  }
  const { data, error } = await db.storage
    .from(BUCKET)
    .createSignedUrl(audioPath(uid, id), 600);
  if (error || !data) return fail(404, "not_found", "No audio for that recording.");
  return json({ url: data.signedUrl });
}

async function syncDelete(req: Request, uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Backup isn't set up yet.");
  let ids: unknown;
  try {
    ids = (await req.json())?.ids;
  } catch {
    return fail(400, "bad_request", "Expected JSON.");
  }
  if (
    !Array.isArray(ids) || ids.length === 0 || ids.length > 1000 ||
    !ids.every((i) => typeof i === "string" && RECORDING_ID.test(i))
  ) {
    return fail(400, "bad_request", "Expected ids.");
  }
  const remove = await db.storage
    .from(BUCKET)
    .remove(ids.map((i: string) => audioPath(uid, i)));
  if (remove.error) {
    console.error(`audio delete failed: ${remove.error.name}`);
    return fail(502, "sync_failed", "Couldn't delete from your backup.");
  }
  const { error } = await db
    .from("recordings")
    .delete()
    .eq("user_id", uid)
    .in("id", ids);
  if (error) {
    console.error(`sync-delete failed: ${error.code}`);
    return fail(502, "sync_failed", "Couldn't delete from your backup.");
  }
  return json({ ok: true });
}

async function syncPurge(uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Backup isn't set up yet.");
  for (let round = 0; round < 50; round++) {
    const { data, error } = await db.storage
      .from(BUCKET)
      .list(uid, { limit: 1000 });
    if (error) {
      console.error(`purge list failed: ${error.name}`);
      return fail(502, "sync_failed", "Couldn't delete your backup.");
    }
    if (data.length === 0) break;
    const remove = await db.storage
      .from(BUCKET)
      .remove(data.map((f) => `${uid}/${f.name}`));
    if (remove.error) {
      console.error(`purge remove failed: ${remove.error.name}`);
      return fail(502, "sync_failed", "Couldn't delete your backup.");
    }
  }
  const { error } = await db.from("recordings").delete().eq("user_id", uid);
  if (error) {
    console.error(`purge failed: ${error.code}`);
    return fail(502, "sync_failed", "Couldn't delete your backup.");
  }
  return json({ ok: true });
}

async function transcribe(req: Request): Promise<Response> {
  const groqKey = Deno.env.get("GROQ_API_KEY");
  if (!groqKey) {
    return fail(503, "not_configured", "Transcription isn't set up yet.");
  }
  const declared = Number(req.headers.get("content-length") ?? "0");
  if (declared > MAX_AUDIO_BYTES + 64 * 1024) {
    return fail(413, "too_large", "Recording is too long to transcribe (max 25 MB).");
  }

  let audio: File;
  let language: string | null = null;
  try {
    const form = await req.formData();
    const value = form.get("audio");
    if (!(value instanceof File)) {
      return fail(400, "bad_request", "Missing audio file.");
    }
    audio = value;
    const lang = form.get("language");
    if (typeof lang === "string" && STT_LANGUAGES.has(lang)) language = lang;
  } catch {
    return fail(400, "bad_request", "Expected multipart form data.");
  }
  if (audio.size === 0) return fail(400, "bad_request", "Audio file is empty.");
  if (audio.size > MAX_AUDIO_BYTES) {
    return fail(413, "too_large", "Recording is too long to transcribe (max 25 MB).");
  }

  let result = await whisper(groqKey, audio, language);
  // Spoken Urdu and Hindi sound alike, and Whisper's guess often lands on
  // Hindi (Devanagari script). The app's users speak Urdu far more often,
  // so redo those as Urdu; someone who speaks Hindi picks it in Settings.
  if (
    !(result instanceof Response) && !language &&
    result.language?.toLowerCase() === "hindi"
  ) {
    const urdu = await whisper(groqKey, audio, "ur");
    if (!(urdu instanceof Response)) result = { ...urdu, language: "urdu" };
  }
  if (result instanceof Response) return result;
  return json({
    text: (result.text ?? "").trim(),
    language: result.language ?? null,
    durationSec: result.duration ?? null,
    segments: timedSegments(result.segments),
  });
}

type WhisperSegment = { start?: number; end?: number; text?: string };
type WhisperResult = {
  text?: string;
  language?: string;
  duration?: number;
  segments?: WhisperSegment[];
};

/** Whisper's timed pieces, for tap-to-play: seconds to 0.1 s, no blanks. */
function timedSegments(segments: WhisperSegment[] | undefined) {
  const out: { start: number; end: number; text: string }[] = [];
  for (const s of segments ?? []) {
    const text = (s.text ?? "").trim();
    if (!text || typeof s.start !== "number" || typeof s.end !== "number") {
      continue;
    }
    out.push({
      start: Math.round(s.start * 10) / 10,
      end: Math.round(s.end * 10) / 10,
      text,
    });
  }
  return out;
}

/** One Groq Whisper call; an error Response when it fails. */
async function whisper(
  groqKey: string,
  audio: File,
  language: string | null,
): Promise<WhisperResult | Response> {
  const upstream = new FormData();
  upstream.append("file", audio, audio.name || "recording.m4a");
  upstream.append("model", STT_MODEL);
  upstream.append("response_format", "verbose_json");
  if (language) upstream.append("language", language);

  const res = await fetch("https://api.groq.com/openai/v1/audio/transcriptions", {
    method: "POST",
    headers: { Authorization: `Bearer ${groqKey}` },
    body: upstream,
  });
  if (!res.ok) {
    console.error(`groq transcription failed: HTTP ${res.status}`);
    if (res.status === 401) {
      return fail(503, "not_configured", "Transcription key was rejected.");
    }
    if (res.status === 413) {
      return fail(413, "too_large", "Recording is too long to transcribe.");
    }
    if (res.status === 429) {
      return fail(429, "stt_failed", "Transcription limit reached, try again shortly.");
    }
    return fail(502, "stt_failed", "Transcription failed.");
  }
  return await res.json() as WhisperResult;
}

const REWRITE_MODEL = "claude-sonnet-5-5";
const REWRITE_CHUNK_CHARS = 6_000;
const REWRITE_TARGETS: Record<string, string> = {
  roman_urdu:
    "Roman Urdu: Urdu written in Latin letters the way Pakistanis text " +
    "(e.g. \"kal meeting 3 baje hai, report bhej dena\"). Keep English words " +
    "and names in normal English spelling. Use common, readable spellings.",
  urdu:
    "Urdu in Urdu (Nastaliq/Arabic) script, with proper Urdu spelling. Keep " +
    "English technical words and names as the speaker said them, in Urdu script.",
  english:
    "English. Translate faithfully and completely into natural English, " +
    "keeping names, numbers and dates exactly.",
};

const REWRITE_PROMPT =
  "You convert speech-to-text transcripts for Convora, a voice notes app. " +
  "The input may be in Urdu script, in Devanagari (speech recognition often " +
  "writes spoken Urdu in Hindi script; treat it as Urdu), in English, or a " +
  "mix, because people switch between Urdu and English mid-sentence. " +
  "Rewrite ALL of it in the target form below. Keep every sentence and its " +
  "order; do not summarize, shorten, explain, or add anything. Fix obvious " +
  "speech-recognition misspellings only when the meaning is clear. Output " +
  "only the rewritten transcript text, nothing else.\n\nTarget: ";

/** Splits [text] at sentence ends into pieces of about [size] characters. */
function chunks(text: string, size: number): string[] {
  const out: string[] = [];
  let rest = text.trim();
  while (rest.length > size) {
    const window = rest.slice(0, size);
    const cut = Math.max(
      window.lastIndexOf(". "),
      window.lastIndexOf("۔"),
      window.lastIndexOf("? "),
      window.lastIndexOf("؟"),
      window.lastIndexOf("।"),
      window.lastIndexOf("\n"),
    );
    const end = cut > size / 2 ? cut + 1 : window.lastIndexOf(" ") > 0
      ? window.lastIndexOf(" ")
      : size;
    out.push(rest.slice(0, end).trim());
    rest = rest.slice(end).trim();
  }
  if (rest) out.push(rest);
  return out;
}

async function rewrite(req: Request): Promise<Response> {
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return fail(503, "not_configured", "Rewriting isn't set up yet.");
  let body: { transcript?: unknown; target?: unknown };
  try {
    body = await req.json();
  } catch {
    return fail(400, "bad_request", "Expected a JSON body.");
  }
  const transcript = typeof body.transcript === "string" ? body.transcript.trim() : "";
  const target = typeof body.target === "string" ? REWRITE_TARGETS[body.target] : undefined;
  if (!transcript) return fail(400, "bad_request", "Transcript is empty.");
  if (!target) return fail(400, "bad_request", "Unknown target.");
  if (transcript.length > MAX_TRANSCRIPT_CHARS) {
    return fail(413, "too_large", "Transcript is too long to rewrite.");
  }

  anthropic ??= new Anthropic({ apiKey, timeout: 120_000, maxRetries: 1 });
  const client = anthropic;
  const pieces = chunks(transcript, REWRITE_CHUNK_CHARS);
  const results: string[] = new Array(pieces.length);
  let next = 0;
  let problem: Response | null = null;

  async function worker() {
    while (problem === null && next < pieces.length) {
      const i = next++;
      const response = await client.beta.messages.create({
        model: REWRITE_MODEL,
        max_tokens: 16000,
        betas: ["server-side-fallback-2026-07-01"],
        fallbacks: "default",
        output_config: { effort: "low" },
        system: REWRITE_PROMPT + target,
        messages: [{ role: "user", content: `<transcript>\n${pieces[i]}\n</transcript>` }],
      });
      if (response.stop_reason === "refusal") {
        problem = fail(422, "refused", "This transcript couldn't be rewritten.");
        return;
      }
      if (response.stop_reason === "max_tokens") {
        problem = fail(502, "ai_failed", "The rewrite was cut off.");
        return;
      }
      results[i] = response.content
        .flatMap((b) => (b.type === "text" ? [b.text] : []))
        .join("")
        .trim();
    }
  }

  try {
    await Promise.all(
      Array.from({ length: Math.min(4, pieces.length) }, () => worker()),
    );
  } catch (e) {
    if (e instanceof Anthropic.AuthenticationError) {
      console.error("anthropic: key rejected");
      return fail(503, "not_configured", "Rewrite key was rejected.");
    }
    if (e instanceof Anthropic.RateLimitError) {
      return fail(429, "ai_failed", "Rewrite limit reached, try again shortly.");
    }
    if (e instanceof Anthropic.APIError) {
      console.error(`anthropic: HTTP ${e.status}`);
      return fail(502, "ai_failed", "Rewrite failed.");
    }
    throw e;
  }
  if (problem) return problem;
  return json({ text: results.join("\n\n") });
}

const SUMMARY_SCHEMA = {
  type: "object",
  properties: {
    title: {
      type: "string",
      description: "A short title for the recording, at most 8 words.",
    },
    overview: {
      type: "string",
      description: "Two to four sentences on what the recording is about.",
    },
    keyPoints: {
      type: "array",
      items: { type: "string" },
      description: "The main points, one sentence each.",
    },
    tasks: {
      type: "array",
      items: {
        type: "object",
        properties: {
          text: {
            type: "string",
            description: "The task, decision to act on or follow-up, one sentence.",
          },
          due: {
            anyOf: [{ type: "string" }, { type: "null" }],
            description:
              "When it is due, if the speaker said so: \"YYYY-MM-DD\", or " +
              "\"YYYY-MM-DDTHH:MM\" (24-hour) when a time was said too. " +
              "null when no day or time was said.",
          },
        },
        required: ["text", "due"],
        additionalProperties: false,
      },
      description: "Tasks, decisions to act on or follow-ups that were said.",
    },
  },
  required: ["title", "overview", "keyPoints", "tasks"],
  additionalProperties: false,
} as const;

const STYLE_HINTS: Record<string, string> = {
  balanced: "",
  brief:
    "The user wants brief summaries: an overview of one or two sentences " +
    "and at most 4 key points.",
  detailed:
    "The user wants detailed summaries: a fuller overview and up to 8 " +
    "key points that keep specifics such as numbers, names and dates.",
  actionFocused:
    "The user cares most about follow-ups: be thorough with action items " +
    "and decisions, naming owners and dates when they were said, and keep " +
    "the overview short.",
};

const USE_CASE_NAMES: Record<string, string> = {
  meetings: "meetings and team calls",
  lectures: "lectures and talks",
  interviews: "interviews",
  voiceNotes: "personal voice notes",
  podcasts: "podcasts",
  salesCalls: "sales calls",
};

/** Extra system-prompt lines from the user's onboarding choices. */
function preferenceHints(style: unknown, useCases: unknown): string {
  const lines: string[] = [];
  if (typeof style === "string" && STYLE_HINTS[style]) {
    lines.push(STYLE_HINTS[style]);
  }
  if (Array.isArray(useCases)) {
    const kinds = useCases
      .filter((u): u is string => typeof u === "string" && u in USE_CASE_NAMES)
      .map((u) => USE_CASE_NAMES[u]);
    if (kinds.length > 0) {
      lines.push(
        `This user mostly records ${kinds.join(", ")}; use vocabulary and ` +
          "emphasis that suit the kind of recording this one is.",
      );
    }
  }
  return lines.length ? " " + lines.join(" ") : "";
}

const SYSTEM_PROMPT =
  "You summarize transcripts of voice recordings for Convora, a note-taking app. " +
  "The transcript comes from speech recognition, so it can contain misheard words; " +
  "read through them for the intended meaning. " +
  "Use only what was said. Leave keyPoints or tasks empty rather than " +
  "inventing anything, and keep at most 8 items in each. " +
  "For each task's due date, resolve words like \"tomorrow\", \"Friday\", " +
  "\"kal\", \"parson\" or \"next week\" against the date the recording was " +
  "made (given below); \"kal\" about a task means tomorrow. Give a time only " +
  "when one was said. Never guess a date that wasn't said. " +
  "Write in the language the speaker used.";

let anthropic: Anthropic | null = null;

async function summarize(req: Request): Promise<Response> {
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return fail(503, "not_configured", "Summaries aren't set up yet.");

  let body: {
    transcript?: unknown;
    name?: unknown;
    recordedAt?: unknown;
    style?: unknown;
    useCases?: unknown;
  };
  try {
    body = await req.json();
  } catch {
    return fail(400, "bad_request", "Expected a JSON body.");
  }
  const transcript = typeof body.transcript === "string" ? body.transcript.trim() : "";
  const name = typeof body.name === "string" ? body.name.slice(0, 200) : "";
  const recordedAt = typeof body.recordedAt === "string"
    ? body.recordedAt.slice(0, 40)
    : "";
  if (!transcript) return fail(400, "bad_request", "Transcript is empty.");
  if (transcript.length > MAX_TRANSCRIPT_CHARS) {
    return fail(413, "too_large", "Transcript is too long to summarize.");
  }

  anthropic ??= new Anthropic({ apiKey, timeout: 120_000, maxRetries: 1 });
  try {
    const response = await anthropic.beta.messages.create({
      model: SUMMARY_MODEL,
      max_tokens: 16000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: {
        effort: "medium",
        format: { type: "json_schema", schema: SUMMARY_SCHEMA },
      },
      system: SYSTEM_PROMPT + preferenceHints(body.style, body.useCases),
      messages: [{
        role: "user",
        content:
          (name ? `Recording name: ${name}\n` : "") +
          (recordedAt ? `Recorded on: ${recordedAt}\n` : "") +
          (name || recordedAt ? "\n" : "") +
          `<transcript>\n${transcript}\n</transcript>`,
      }],
    });

    if (response.stop_reason === "refusal") {
      return fail(422, "refused", "This recording couldn't be summarized.");
    }
    if (response.stop_reason === "max_tokens") {
      return fail(502, "ai_failed", "The summary was cut off. Try again.");
    }
    const text = response.content
      .flatMap((b) => (b.type === "text" ? [b.text] : []))
      .join("");
    const parsed = JSON.parse(text) as {
      title: string;
      overview: string;
      keyPoints: string[];
      tasks: { text: string; due: string | null }[];
    };
    const due = /^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2})?$/;
    const tasks = parsed.tasks.map((t) => ({
      text: t.text,
      due: typeof t.due === "string" && due.test(t.due) ? t.due : null,
    }));
    // actionItems keeps 0.11 apps working; newer apps read tasks.
    return json({ ...parsed, tasks, actionItems: tasks.map((t) => t.text) });
  } catch (e) {
    if (e instanceof Anthropic.AuthenticationError) {
      console.error("anthropic: key rejected");
      return fail(503, "not_configured", "Summary key was rejected.");
    }
    if (e instanceof Anthropic.RateLimitError) {
      return fail(429, "ai_failed", "Summary limit reached, try again shortly.");
    }
    if (e instanceof Anthropic.APIError) {
      console.error(`anthropic: HTTP ${e.status}`);
      return fail(502, "ai_failed", "Summary failed.");
    }
    if (e instanceof SyntaxError) {
      console.error("anthropic: unparseable structured output");
      return fail(502, "ai_failed", "Summary failed.");
    }
    throw e;
  }
}

// Notes in a chosen style: meeting minutes, lecture notes, a study guide
// with flashcards, or an email recap.
const NOTES_SCHEMA = {
  type: "object",
  properties: {
    title: { type: "string", description: "A short title for these notes." },
    sections: {
      type: "array",
      items: {
        type: "object",
        properties: {
          heading: { type: "string" },
          text: {
            type: "string",
            description: "Prose for this section; empty when it's only bullets.",
          },
          bullets: { type: "array", items: { type: "string" } },
        },
        required: ["heading", "text", "bullets"],
        additionalProperties: false,
      },
    },
    flashcards: {
      type: "array",
      items: {
        type: "object",
        properties: {
          question: { type: "string" },
          answer: { type: "string" },
        },
        required: ["question", "answer"],
        additionalProperties: false,
      },
      description: "Only for the study style; empty otherwise.",
    },
  },
  required: ["title", "sections", "flashcards"],
  additionalProperties: false,
} as const;

const NOTE_STYLES: Record<string, string> = {
  minutes:
    "Write meeting minutes. Sections, in this order, leaving out any with " +
    "nothing said: \"Attendees\" (names mentioned as present), " +
    "\"Agenda\", \"Discussion\" (a bullet per topic, with who said what " +
    "when it's clear), \"Decisions\", \"Action items\" (each as " +
    "\"Owner: task (due)\" when an owner or date was said), \"Next " +
    "meeting\". Bullets, not prose. No flashcards.",
  lecture:
    "Write lecture notes a student would keep. One section per topic in the " +
    "order taught, each with a one- or two-sentence explanation in text and " +
    "bullets for definitions, formulas, examples and facts worth " +
    "remembering. End with a \"Key takeaways\" section. No flashcards.",
  study:
    "Write a study guide: a \"Summary\" section in prose, a \"Key " +
    "terms\" section with bullets as \"Term: meaning\", and a \"Likely " +
    "questions\" section. Then 6 to 15 flashcards that test the most " +
    "important facts and ideas, each answer one or two sentences.",
  email:
    "Write a recap email to send to the people involved. One section headed " +
    "\"Subject\" whose text is the subject line, then one headed \"Email\" " +
    "whose text is the whole email: a greeting, a short summary, the " +
    "decisions and next steps (as lines starting with \"- \"), and a sign-off " +
    "without a name. Plain, friendly and brief. No bullets, no flashcards.",
};

const NOTES_PROMPT =
  "You turn transcripts of voice recordings into notes for Convora, a " +
  "note-taking app. The transcript comes from speech recognition, so it can " +
  "contain misheard words; read through them for the intended meaning. " +
  "Use only what was said, never invent names, numbers or dates, and leave " +
  "a section out rather than filling it with guesses. Resolve words like " +
  "\"tomorrow\" or \"Friday\" against the date the recording was made " +
  "(given below) and write the date. Write in the language the speaker used.";

async function notes(req: Request): Promise<Response> {
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return fail(503, "not_configured", "Notes aren't set up yet.");

  let body: {
    transcript?: unknown;
    style?: unknown;
    name?: unknown;
    recordedAt?: unknown;
    files?: unknown;
  };
  try {
    body = await req.json();
  } catch {
    return fail(400, "bad_request", "Expected a JSON body.");
  }
  const transcript = typeof body.transcript === "string" ? body.transcript.trim() : "";
  const style = typeof body.style === "string" ? body.style : "";
  const name = typeof body.name === "string" ? body.name.slice(0, 200) : "";
  const recordedAt = typeof body.recordedAt === "string"
    ? body.recordedAt.slice(0, 40)
    : "";
  if (!transcript) return fail(400, "bad_request", "Transcript is empty.");
  if (!(style in NOTE_STYLES)) return fail(400, "bad_request", "Unknown style.");
  if (transcript.length > MAX_TRANSCRIPT_CHARS) {
    return fail(413, "too_large", "Transcript is too long for notes.");
  }
  const files = fileBlocks(body.files);
  if (typeof files === "string") return fail(400, "bad_request", files);

  anthropic ??= new Anthropic({ apiKey, timeout: 120_000, maxRetries: 1 });
  try {
    const response = await anthropic.beta.messages.create({
      model: SUMMARY_MODEL,
      max_tokens: 16000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: {
        effort: "medium",
        format: { type: "json_schema", schema: NOTES_SCHEMA },
      },
      system: NOTES_PROMPT + " " + NOTE_STYLES[style] +
        (files.length ? " " + FILES_NOTE : ""),
      messages: [{
        role: "user",
        content: [
          ...files,
          {
            type: "text",
            text: (name ? `Recording name: ${name}\n` : "") +
              (recordedAt ? `Recorded on: ${recordedAt}\n` : "") +
              (name || recordedAt ? "\n" : "") +
              `<transcript>\n${transcript}\n</transcript>`,
          },
        ],
      }],
    });
    if (response.stop_reason === "refusal") {
      return fail(422, "refused", "Notes couldn't be made for this recording.");
    }
    if (response.stop_reason === "max_tokens") {
      return fail(502, "ai_failed", "The notes were cut off. Try again.");
    }
    const text = response.content
      .flatMap((b) => (b.type === "text" ? [b.text] : []))
      .join("");
    const parsed = JSON.parse(text) as {
      title: string;
      sections: { heading: string; text: string; bullets: string[] }[];
      flashcards: { question: string; answer: string }[];
    };
    return json({
      ...parsed,
      flashcards: style === "study" ? parsed.flashcards : [],
    });
  } catch (e) {
    if (e instanceof Anthropic.AuthenticationError) {
      console.error("anthropic: key rejected");
      return fail(503, "not_configured", "Notes key was rejected.");
    }
    if (e instanceof Anthropic.RateLimitError) {
      return fail(429, "ai_failed", "Notes limit reached, try again shortly.");
    }
    if (e instanceof Anthropic.APIError) {
      console.error(`anthropic: HTTP ${e.status}`);
      return fail(502, "ai_failed", "Notes failed.");
    }
    if (e instanceof SyntaxError) {
      console.error("anthropic: unparseable structured output");
      return fail(502, "ai_failed", "Notes failed.");
    }
    throw e;
  }
}

// Files the user attached to a recording: photos and screenshots, PDFs and
// text files, read by Claude with the transcript.
const MAX_FILES = 10;
const MAX_FILES_BYTES = 20 * 1024 * 1024;
const FILE_TYPES: Record<string, { kind: "image" | "pdf" | "text"; max: number }> = {
  "image/jpeg": { kind: "image", max: 5 * 1024 * 1024 },
  "image/png": { kind: "image", max: 5 * 1024 * 1024 },
  "image/webp": { kind: "image", max: 5 * 1024 * 1024 },
  "image/gif": { kind: "image", max: 5 * 1024 * 1024 },
  "application/pdf": { kind: "pdf", max: 10 * 1024 * 1024 },
  "text/plain": { kind: "text", max: 400 * 1024 },
};

type FileBlock =
  | {
    type: "image";
    source: {
      type: "base64";
      media_type: "image/jpeg" | "image/png" | "image/webp" | "image/gif";
      data: string;
    };
  }
  | {
    type: "document";
    title: string;
    source:
      | { type: "base64"; media_type: "application/pdf"; data: string }
      | { type: "text"; media_type: "text/plain"; data: string };
  };

/** Bytes a base64 string decodes to. */
function base64Bytes(data: string): number {
  const pad = data.endsWith("==") ? 2 : data.endsWith("=") ? 1 : 0;
  return Math.floor((data.length * 3) / 4) - pad;
}

/**
 * The request's `files` as content blocks for Claude, or an error message.
 * Absent or empty `files` gives no blocks.
 */
function fileBlocks(files: unknown): FileBlock[] | string {
  if (files == null) return [];
  if (!Array.isArray(files) || files.length > MAX_FILES) {
    return `Up to ${MAX_FILES} files can be sent.`;
  }
  const blocks: FileBlock[] = [];
  let total = 0;
  for (const f of files) {
    const x = f as Record<string, unknown>;
    const name = typeof x?.name === "string" ? x.name.slice(0, 200) : "file";
    const type = typeof x?.mediaType === "string" ? FILE_TYPES[x.mediaType] : undefined;
    const data = x?.data;
    if (!type || typeof data !== "string" || !/^[A-Za-z0-9+/]+={0,2}$/.test(data)) {
      return "A file isn't a photo, PDF or text file.";
    }
    const bytes = base64Bytes(data);
    total += bytes;
    if (bytes === 0 || bytes > type.max || total > MAX_FILES_BYTES) {
      return "The files are too large.";
    }
    if (type.kind === "image") {
      blocks.push({
        type: "image",
        source: {
          type: "base64",
          media_type: x.mediaType as "image/jpeg",
          data,
        },
      });
    } else if (type.kind === "pdf") {
      blocks.push({
        type: "document",
        title: name,
        source: { type: "base64", media_type: "application/pdf", data },
      });
    } else {
      let text: string;
      try {
        text = new TextDecoder("utf-8", { fatal: false }).decode(
          Uint8Array.from(atob(data), (c) => c.charCodeAt(0)),
        );
      } catch {
        return "A text file couldn't be read.";
      }
      if (!text.trim()) continue;
      blocks.push({
        type: "document",
        title: name,
        source: { type: "text", media_type: "text/plain", data: text },
      });
    }
  }
  return blocks;
}

const FILES_NOTE =
  "The user attached photos, screenshots or documents to this recording " +
  "(for example slides, a whiteboard, a handout or an agenda); they are " +
  "included. Read them with the transcript and use what matters in them; " +
  "say what came from a file when that helps.";

const MAX_CHAT_MESSAGES = 40;
const MAX_CHAT_MESSAGE_CHARS = 8_000;

const CHAT_PROMPT = `You are Convora's assistant. The user records voice notes, \
meetings and lectures; their recordings are given below, each with its name, \
date, length, summary and transcript.

Answer only from those recordings. When a point comes from a specific \
recording, say which one (by name, and date if it helps). If the answer is not \
in the recordings, say so plainly instead of guessing.

"Key notes" means short, skimmable bullets of what matters: decisions, facts, \
numbers, names, dates, and things to do.

Write plain text for a phone screen: short paragraphs, and "•" bullets for \
lists. No markdown headings, bold, tables or code blocks. Keep answers as \
short as the question allows. Reply in the language the user writes in.`;

type ChatRecording = {
  name: string;
  date: string;
  durationMin: number;
  summary?: string;
  transcript?: string;
};

function escapeTag(text: string): string {
  return text.replaceAll("</recording>", "</ recording>");
}

function recordingsBlock(
  recordings: ChatRecording[],
  focused: boolean,
  today: string,
): string {
  const now = today ? `Today is ${today}.\n\n` : "";
  const intro = now + (focused
    ? "The user is asking about this one recording:"
    : `The user's recordings, newest first (${recordings.length}):`);
  const parts = recordings.map((r) =>
    `<recording name="${escapeTag(r.name).replaceAll('"', "'")}" ` +
    `date="${r.date}" minutes="${r.durationMin}">\n` +
    (r.summary ? `Summary:\n${escapeTag(r.summary)}\n\n` : "") +
    (r.transcript
      ? `Transcript:\n${escapeTag(r.transcript)}`
      : "(Transcript not included; summary only.)") +
    "\n</recording>"
  );
  return `${intro}\n\n${parts.join("\n\n")}`;
}

function parseChat(body: Record<string, unknown>):
  | {
    messages: { role: "user" | "assistant"; content: string }[];
    recordings: ChatRecording[];
    focused: boolean;
    today: string;
  }
  | string {
  if (!Array.isArray(body.messages) || body.messages.length === 0) {
    return "Expected messages.";
  }
  const messages = body.messages.slice(-MAX_CHAT_MESSAGES).flatMap((m) => {
    const role = (m as { role?: unknown })?.role;
    const content = (m as { content?: unknown })?.content;
    if ((role !== "user" && role !== "assistant") || typeof content !== "string") {
      return [];
    }
    const text = content.trim().slice(0, MAX_CHAT_MESSAGE_CHARS);
    return text ? [{ role, content: text } as const] : [];
  });
  // The conversation must start and end with the user.
  while (messages.length > 0 && messages[0].role !== "user") messages.shift();
  if (messages.length === 0 || messages[messages.length - 1].role !== "user") {
    return "The last message must be from you.";
  }
  if (!Array.isArray(body.recordings)) return "Expected recordings.";
  const recordings = body.recordings.flatMap((r): ChatRecording[] => {
    const x = r as Record<string, unknown>;
    if (typeof x?.name !== "string") return [];
    return [{
      name: x.name.slice(0, 200),
      date: typeof x.date === "string" ? x.date.slice(0, 40) : "",
      durationMin: typeof x.durationMin === "number" ? Math.round(x.durationMin * 10) / 10 : 0,
      summary: typeof x.summary === "string" ? x.summary : undefined,
      transcript: typeof x.transcript === "string" ? x.transcript : undefined,
    }];
  });
  return {
    messages,
    recordings,
    focused: body.scope === "one",
    today: typeof body.today === "string" ? body.today.slice(0, 40) : "",
  };
}

/**
 * Answers a question about the user's recordings, streamed as NDJSON:
 * `{"t": text}` lines, then `{"done": true}` or `{"error": {...}}`.
 */
async function chat(req: Request): Promise<Response> {
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return fail(503, "not_configured", "Chat isn't set up yet.");

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail(400, "bad_request", "Expected a JSON body.");
  }
  const parsed = parseChat(body);
  if (typeof parsed === "string") return fail(400, "bad_request", parsed);
  const files = parsed.focused ? fileBlocks(body.files) : [];
  if (typeof files === "string") return fail(400, "bad_request", files);
  // The files go first in the conversation, cached with the recordings.
  const messages: Anthropic.Beta.BetaMessageParam[] = parsed.messages.map((m, i) =>
    i === 0 && files.length
      ? {
        role: m.role,
        content: [
          ...files.slice(0, -1),
          { ...files[files.length - 1], cache_control: { type: "ephemeral" } },
          { type: "text", text: m.content },
        ],
      }
      : m
  );
  const context = recordingsBlock(parsed.recordings, parsed.focused, parsed.today);
  if (context.length > MAX_TRANSCRIPT_CHARS + 20_000) {
    return fail(413, "too_large", "Too much to read at once. Ask about one recording.");
  }

  anthropic ??= new Anthropic({ apiKey, timeout: 120_000, maxRetries: 1 });
  const client = anthropic;
  const encoder = new TextEncoder();
  const body$ = new ReadableStream<Uint8Array>({
    async start(controller) {
      const send = (value: unknown) =>
        controller.enqueue(encoder.encode(JSON.stringify(value) + "\n"));
      const error = (code: ErrorCode, message: string) =>
        send({ error: { code, message } });
      try {
        const stream = client.beta.messages.stream({
          model: SUMMARY_MODEL,
          max_tokens: 8000,
          betas: ["server-side-fallback-2026-07-01"],
          fallbacks: "default",
          output_config: { effort: "low" },
          system: [
            {
              type: "text",
              text: files.length ? CHAT_PROMPT + "\n\n" + FILES_NOTE : CHAT_PROMPT,
            },
            { type: "text", text: context, cache_control: { type: "ephemeral" } },
          ],
          messages,
        });
        for await (const event of stream) {
          if (event.type === "content_block_delta" && event.delta.type === "text_delta") {
            send({ t: event.delta.text });
          }
        }
        const final = await stream.finalMessage();
        if (final.stop_reason === "refusal") {
          error("refused", "I can't help with that one.");
        } else if (final.stop_reason === "max_tokens") {
          error("ai_failed", "The answer was cut off. Ask for less at once.");
        } else {
          send({ done: true });
        }
      } catch (e) {
        if (e instanceof Anthropic.AuthenticationError) {
          console.error("anthropic: key rejected");
          error("not_configured", "Chat key was rejected.");
        } else if (e instanceof Anthropic.RateLimitError) {
          error("ai_failed", "Chat limit reached, try again shortly.");
        } else if (e instanceof Anthropic.APIError) {
          console.error(`anthropic: HTTP ${e.status}`);
          error("ai_failed", "The answer failed. Try again.");
        } else {
          console.error(`chat: ${e instanceof Error ? e.name : "unknown"}`);
          error("ai_failed", "Something went wrong.");
        }
      } finally {
        controller.close();
      }
    },
  });
  return new Response(body$, {
    headers: {
      ...cors,
      "Content-Type": "application/x-ndjson; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

// Requests allowed per signed-in user, per route: [limit, window seconds].
// Generous for real use (a WhatsApp batch, a long chat), tight enough that
// a stolen token or a script can't run up the AI bill.
const ROUTE_LIMITS: Record<string, [number, number][]> = {
  transcribe: [[30, 600], [200, 86_400]],
  summarize: [[40, 600], [300, 86_400]],
  rewrite: [[40, 600], [300, 86_400]],
  notes: [[30, 600], [150, 86_400]],
  chat: [[30, 600], [300, 86_400]],
  "sync-list": [[60, 600]],
  "sync-put": [[600, 600], [5_000, 86_400]],
  "sync-audio": [[200, 600]],
  "sync-delete": [[100, 600]],
  "sync-purge": [[10, 3_600]],
};
// Every request from one address, signed in or not.
const IP_LIMIT: [number, number] = [900, 600];

function clientIp(req: Request): string | null {
  const ip = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ||
    req.headers.get("x-real-ip")?.trim();
  return ip && ip.length <= 64 ? ip : null;
}

/**
 * Counts this request; a 429 Response when a limit is used up. Fails open
 * if the counter can't be reached, so an outage doesn't lock everyone out.
 */
async function rateLimit(
  uid: string | null,
  route: string,
  ip: string | null,
): Promise<Response | null> {
  const db = admin();
  if (!db) return null;
  const keys: string[] = [];
  const limits: number[] = [];
  const windows: number[] = [];
  if (ip) {
    keys.push(`ip:${ip}`);
    limits.push(IP_LIMIT[0]);
    windows.push(IP_LIMIT[1]);
  }
  if (uid) {
    for (const [limit, window] of ROUTE_LIMITS[route] ?? []) {
      keys.push(`u:${uid}:${route}:${window}`);
      limits.push(limit);
      windows.push(window);
    }
  }
  if (keys.length === 0) return null;
  const { data, error } = await db.rpc("rate_limit_hit", {
    p_keys: keys,
    p_limits: limits,
    p_windows: windows,
  });
  if (error) {
    console.error(`rate limit check failed: ${error.code}`);
    return null;
  }
  const retry = typeof data === "number" ? data : 0;
  if (retry <= 0) return null;
  const minutes = Math.max(1, Math.ceil(retry / 60));
  const res = fail(
    429,
    "rate_limited",
    `Too many requests. Please try again in ${minutes} minute${minutes === 1 ? "" : "s"}.`,
  );
  res.headers.set("Retry-After", String(retry));
  return res;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return fail(405, "bad_request", "Use POST.");
  const ip = clientIp(req);
  const route = new URL(req.url).pathname.split("/").filter(Boolean).pop() ?? "";
  if (!authorized(req)) {
    return (await rateLimit(null, route, ip)) ??
      fail(401, "unauthorized", "Missing or wrong app key.");
  }
  const uid = await userId(req);
  if (!uid) {
    return (await rateLimit(null, route, ip)) ??
      fail(401, "signed_out", "Please sign in again.");
  }
  const limited = await rateLimit(uid, route, ip);
  if (limited) return limited;

  try {
    switch (route) {
      case "transcribe":
        return await transcribe(req);
      case "summarize":
        return await summarize(req);
      case "chat":
        return await chat(req);
      case "rewrite":
        return await rewrite(req);
      case "notes":
        return await notes(req);
      case "sync-list":
        return await syncList(uid);
      case "sync-put":
        return await syncPut(req, uid);
      case "sync-audio":
        return await syncAudio(req, uid);
      case "sync-delete":
        return await syncDelete(req, uid);
      case "sync-purge":
        return await syncPurge(uid);
      default:
        return fail(404, "not_found", "Unknown route.");
    }
  } catch (e) {
    console.error(`unexpected error: ${e instanceof Error ? e.name : "unknown"}`);
    return fail(500, "ai_failed", "Something went wrong.");
  }
});
