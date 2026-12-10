// Convora AI backend: transcription (Groq Whisper) and summaries (Claude).
//
// Routes:
//   POST /convora-ai/transcribe  multipart form, field "audio", optional
//        field "language" (ISO 639-1; omit to detect)
//        -> { text, language, durationSec }
//   POST /convora-ai/summarize   JSON { transcript, name?, style?, useCases? }
//        -> { title, overview, keyPoints, actionItems }
//   POST /convora-ai/chat        JSON { messages, recordings, scope, today? }
//        -> NDJSON stream: { t } lines, then { done } or { error }
// Errors: { error: { code, message } }
//
// Secrets (set in the Supabase dashboard, never in the app):
//   GROQ_API_KEY, ANTHROPIC_API_KEY
//   FIREBASE_PROJECT_ID (optional): when set, every request must carry a
//   Firebase ID token for that project in `X-User-Token`.
// The app sends the project's publishable key in the `apikey` header.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import Anthropic from "npm:@anthropic-ai/sdk@1.18.0";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@6.1.0";

const MAX_AUDIO_BYTES = 25 * 1024 * 1024; // Groq's upload limit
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
  | "not_found";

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

/** Whether the request carries a valid Firebase ID token, when required. */
async function signedIn(req: Request): Promise<boolean> {
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
  if (!projectId) return true; // sign-in not enforced yet
  const token = req.headers.get("x-user-token");
  if (!token) return false;
  try {
    const { payload } = await jwtVerify(token, firebaseKeys, {
      issuer: `https://securetoken.google.com/${projectId}`,
      audience: projectId,
    });
    return typeof payload.sub === "string" && payload.sub.length > 0;
  } catch {
    return false;
  }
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
  const data = await res.json() as {
    text?: string;
    language?: string;
    duration?: number;
  };
  return json({
    text: (data.text ?? "").trim(),
    language: data.language ?? null,
    durationSec: data.duration ?? null,
  });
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
    actionItems: {
      type: "array",
      items: { type: "string" },
      description: "Tasks, decisions to act on or follow-ups that were said.",
    },
  },
  required: ["title", "overview", "keyPoints", "actionItems"],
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
  "Use only what was said. Leave keyPoints or actionItems empty rather than " +
  "inventing anything, and keep at most 8 items in each. " +
  "Write in the language the speaker used.";

let anthropic: Anthropic | null = null;

async function summarize(req: Request): Promise<Response> {
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return fail(503, "not_configured", "Summaries aren't set up yet.");

  let body: {
    transcript?: unknown;
    name?: unknown;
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
          (name ? `Recording name: ${name}\n\n` : "") +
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
      actionItems: string[];
    };
    return json(parsed);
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
            { type: "text", text: CHAT_PROMPT },
            { type: "text", text: context, cache_control: { type: "ephemeral" } },
          ],
          messages: parsed.messages,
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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return fail(405, "bad_request", "Use POST.");
  if (!authorized(req)) return fail(401, "unauthorized", "Missing or wrong app key.");
  if (!(await signedIn(req))) {
    return fail(401, "signed_out", "Please sign in again.");
  }

  const route = new URL(req.url).pathname.split("/").filter(Boolean).pop();
  try {
    switch (route) {
      case "transcribe":
        return await transcribe(req);
      case "summarize":
        return await summarize(req);
      case "chat":
        return await chat(req);
      default:
        return fail(404, "not_found", "Unknown route.");
    }
  } catch (e) {
    console.error(`unexpected error: ${e instanceof Error ? e.name : "unknown"}`);
    return fail(500, "ai_failed", "Something went wrong.");
  }
});
