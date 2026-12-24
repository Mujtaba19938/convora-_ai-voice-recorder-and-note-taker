// Convora AI backend: transcription (Groq Whisper) and summaries (Claude).
//
// Routes:
//   POST /convora-ai/transcribe  multipart form, field "audio", optional
//        field "language" (ISO 639-1; omit to detect; a Hindi guess is
//        redone as Urdu)
//        -> { text, language, durationSec, segments: [{ start, end, text }] }
//        (segments: Whisper's timed pieces in seconds, for tap-to-play;
//        "music" labels and runs of a repeated line, which Whisper makes up
//        in silence, are dropped: see transcript_clean.ts)
//        (field "purpose" = "chat": a question spoken in the AI chat, up to
//        2 minutes. It needs a chat message left but uses up nothing itself;
//        the answer counts as the message.)
//   POST /convora-ai/summarize   JSON { transcript, name?, recordedAt?, style?,
//        useCases?, frames? } -> { title, overview, keyPoints, tasks: [{ text,
//        due }], actionItems } (actionItems: the task texts, for apps before
//        0.12)
//        (frames: [{ atSec, data (base64 JPEG) }], stills the app took from a
//        video, up to 12; with frames the transcript may be empty, for a
//        video without speech. notes and chat (scope "one") take them too.)
//   POST /convora-ai/notes       JSON { transcript, style: minutes | lecture |
//        study | email, name?, recordedAt?, files?, frames? } -> { title, sections:
//        [{ heading, text, bullets }], flashcards: [{ question, answer }] }
//        (files: [{ name, mediaType, data (base64) }], photos, PDFs or text
//        files the user attached to the recording)
//   POST /convora-ai/rewrite     JSON { transcript, target: roman_urdu |
//        urdu | english } -> { text }
//   POST /convora-ai/chat        JSON { messages, recordings, scope, today?,
//        files?, frames? } (files, frames: as for notes, only with scope "one")
//        -> NDJSON stream: { t } lines, then { done } or { error }
//   Cloud backup of the signed-in user's recordings:
//   POST /convora-ai/sync-list    -> { recordings: [{ id, data, hasAudio }] }
//   POST /convora-ai/sync-put     multipart: "id", "data" (JSON), optional
//        "audio" -> { ok }
//   POST /convora-ai/sync-audio   JSON { id } -> { url } (signed, 10 min)
//   POST /convora-ai/sync-delete  JSON { ids } -> { ok }
//   POST /convora-ai/sync-purge   deletes everything of the user -> { ok }
//   AI chat history of the signed-in user, on every plan (chats are small):
//   POST /convora-ai/chat-list    -> { chats: [{ id, data, updatedAtMs,
//        deleted }] } (deleted: removed on another phone; data is {})
//   POST /convora-ai/chat-put     JSON { chats: [{ id, data, updatedAtMs }] }
//        (up to 50) -> { ok, kept: [ids] } (kept: the server had a newer
//        edit or a deletion, so these weren't written)
//   POST /convora-ai/chat-delete  JSON { ids } -> { ok }
//   POST /convora-ai/account-delete  the backup, chats, plan records and AI
//        reports of the user, before the app deletes the account -> { ok }
//        (this month's usage counts stay, marked deleted, until the month
//        ends, so deleting can't reset a plan's limits)
//   POST /convora-ai/report       JSON { kind: chat | summary | notes |
//        transcript, text, recordingId? } stores a report of AI content
//   POST /convora-ai/plan         -> { plan, expiresAt, month, usage:
//        { transcriptions, minutes, messages }, limits } (see PLAN_LIMITS)
//   POST /convora-ai/billing-webhook  RevenueCat events (Authorization:
//        REVENUECAT_WEBHOOK_SECRET); keeps the entitlements table current
// Errors: { error: { code, message } }; over a plan's limit: 402 with
// { error: { code: "plan_limit", message, limit, plan } } (limit: one of
// transcriptions, minutes, length, messages, summaries, rewrites, files,
// backup). Every AI route counts against the plan: summarize as summaries,
// rewrite as rewrites. A limit is checked and counted in one database step
// (usage_take), and given back when the request fails. transcribe
// takes an optional "durationSec" form field for that check. Pro's
// sync-put keeps the data and drops the audio; Free's gets backup 402.
//
// Secrets (set in the Supabase dashboard, never in the app):
//   GROQ_API_KEY, ANTHROPIC_API_KEY
//   REVENUECAT_WEBHOOK_SECRET: the webhook's Authorization value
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
import { cleanTranscript } from "./transcript_clean.ts";
import { doubtfulEnglish, urduIsBetter } from "./language_check.ts";

const MAX_AUDIO_BYTES = 25 * 1024 * 1024; // Groq's upload limit
const MAX_BACKUP_AUDIO_BYTES = 50 * 1024 * 1024; // the bucket's file limit
const MAX_BACKUP_DATA_CHARS = 1_000_000;
// The Firebase project is public (it ships in the app), so it's no secret.
const DEFAULT_FIREBASE_PROJECT = "convora-1f685";
const BUCKET = "recordings";
// Far more than the longest recording a plan transcribes (50 minutes is
// about 60,000 characters), so real transcripts always fit.
const MAX_TRANSCRIPT_CHARS = 150_000;
// A question spoken in the chat: the app stops at 2 minutes.
const MAX_QUESTION_SEC = 130;
const MAX_QUESTION_BYTES = 5 * 1024 * 1024;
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
  | "rate_limited"
  | "plan_limit";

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

/**
 * The signed-in caller: their Firebase uid, and their email address when
 * Google (or a confirmed email link) has verified it, else null.
 */
type Caller = { uid: string; email: string | null };

async function caller(req: Request): Promise<Caller | null> {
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
    if (typeof sub !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(sub)) {
      return null;
    }
    // An email only counts once it's verified: anyone can type any address
    // into an email-and-password sign-up.
    const email = payload.email_verified === true &&
        typeof payload.email === "string"
      ? payload.email.trim().toLowerCase()
      : null;
    return { uid: sub, email };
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

// ---- Plans -----------------------------------------------------------------
// What each plan allows per calendar month (UTC). Recording itself is free
// and unlimited; only the AI work and the backup cost money.
type Plan = "free" | "pro" | "ultra";
type Limits = {
  /** Transcriptions a month; null when minutes count instead. */
  transcriptions: number | null;
  /** Transcribed minutes a month; null when transcriptions count instead. */
  minutes: number | null;
  /** Longest recording one transcription may be, in minutes. */
  maxMinutes: number;
  /** Chat questions plus notes made, a month. */
  messages: number;
  /** Summaries made, a month (one comes with every transcription). */
  summaries: number;
  /** Rewrites a month: transcripts converted to another script, and
   * translations into English. */
  rewrites: number;
  /** Photos and files per recording. */
  files: number;
  backup: "none" | "text" | "all";
  beta: boolean;
};
const PLAN_LIMITS: Record<Plan, Limits> = {
  free: {
    transcriptions: 15, minutes: null, maxMinutes: 30, messages: 20,
    summaries: 45, rewrites: 45, files: 3, backup: "none", beta: false,
  },
  pro: {
    transcriptions: null, minutes: 1_500, maxMinutes: 50, messages: 300,
    summaries: 600, rewrites: 600, files: 3, backup: "text", beta: false,
  },
  ultra: {
    transcriptions: null, minutes: 6_000, maxMinutes: 50, messages: 1_500,
    summaries: 3_000, rewrites: 3_000, files: 10, backup: "all", beta: true,
  },
};
const PLAN_RANK: Record<Plan, number> = { free: 0, pro: 1, ultra: 2 };
// A renewal's webhook can land a little after the old period ends.
const RENEWAL_SLACK_MS = 2 * 60 * 60 * 1000;

function isPlan(v: unknown): v is Plan {
  return v === "free" || v === "pro" || v === "ultra";
}

type Usage = {
  transcriptions: number;
  minutes: number;
  messages: number;
  summaries: number;
  rewrites: number;
};
type Account = { plan: Plan; expiresAt: string | null; usage: Usage };

function monthStart(): string {
  const now = new Date();
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1))
    .toISOString().slice(0, 10);
}

/**
 * The caller's plan (the best of a live purchase, a plan given by hand to
 * their account and one given to their verified email address in
 * email_plans) and this month's use. Null when the database can't be reached: the
 * caller then lets the request through, as the rate limits do.
 */
async function account(
  uid: string,
  email: string | null = null,
): Promise<Account | null> {
  const db = admin();
  if (!db) return null;
  const [ent, over, use, byEmail] = await Promise.all([
    db.from("entitlements").select("plan, expires_at").eq("user_id", uid)
      .maybeSingle(),
    db.from("plan_overrides").select("plan, until").eq("user_id", uid)
      .maybeSingle(),
    db.from("usage").select("transcriptions, minutes, messages, summaries, rewrites")
      .eq("user_id", uid).eq("month", monthStart()).maybeSingle(),
    email
      ? db.from("email_plans").select("plan, until").eq("email", email)
        .maybeSingle()
      : Promise.resolve({ data: null, error: null }),
  ]);
  if (ent.error || over.error || use.error || byEmail.error) {
    console.error("plan lookup failed");
    return null;
  }
  const now = Date.now();
  let plan: Plan = "free";
  let expiresAt: string | null = null;
  const e = ent.data;
  if (
    e && isPlan(e.plan) &&
    (e.expires_at == null ||
      Date.parse(e.expires_at) + RENEWAL_SLACK_MS > now)
  ) {
    plan = e.plan;
    expiresAt = e.expires_at;
  }
  const o = over.data;
  if (
    o && isPlan(o.plan) && Date.parse(o.until) > now &&
    PLAN_RANK[o.plan] > PLAN_RANK[plan]
  ) {
    plan = o.plan;
    expiresAt = o.until;
  }
  const m = byEmail.data;
  if (
    m && isPlan(m.plan) && (m.until == null || Date.parse(m.until) > now) &&
    PLAN_RANK[m.plan] > PLAN_RANK[plan]
  ) {
    plan = m.plan;
    expiresAt = m.until;
  }
  const u = use.data;
  return {
    plan,
    expiresAt,
    usage: {
      transcriptions: Number(u?.transcriptions ?? 0),
      minutes: Number(u?.minutes ?? 0),
      messages: Number(u?.messages ?? 0),
      summaries: Number(u?.summaries ?? 0),
      rewrites: Number(u?.rewrites ?? 0),
    },
  };
}

type LimitKind =
  | "transcriptions"
  | "minutes"
  | "length"
  | "messages"
  | "summaries"
  | "rewrites"
  | "files"
  | "backup";

const LIMIT_MESSAGES: Record<LimitKind, string> = {
  transcriptions: "You've used this month's transcriptions.",
  minutes: "You've used this month's transcription minutes.",
  length: "This recording is longer than your plan allows.",
  messages: "You've used this month's AI messages.",
  summaries: "You've used this month's AI summaries.",
  rewrites: "You've used this month's transcript conversions and translations.",
  files: "Your plan allows fewer files per recording.",
  backup: "Cloud backup isn't part of your plan.",
};

/** 402 with which limit was hit, so the app can offer the right plan. */
function planLimit(limit: LimitKind, plan: Plan): Response {
  return json({
    error: { code: "plan_limit", message: LIMIT_MESSAGES[limit], limit, plan },
  }, 402);
}

/** Adds to this month's use. Logged, not fatal, when it fails. */
async function addUsage(
  uid: string,
  add: { transcriptions?: number; minutes?: number; messages?: number },
): Promise<void> {
  const db = admin();
  if (!db) return;
  const { error } = await db.rpc("usage_add", {
    p_user: uid,
    p_transcriptions: add.transcriptions ?? 0,
    p_minutes: Math.round((add.minutes ?? 0) * 100) / 100,
    p_messages: add.messages ?? 0,
  });
  if (error) console.error(`usage add failed: ${error.code}`);
}

type UsageKind = "transcriptions" | "minutes" | "messages" | "summaries" | "rewrites";

/**
 * Checks [amount] of [kind] against [limit] and counts it, in one database
 * step, so requests sent at the same moment can't all slip under a limit.
 * "unknown" when the database can't be reached: AI routes then go ahead,
 * as the rate limits do, so an outage doesn't lock everyone out.
 */
async function take(
  uid: string,
  kind: UsageKind,
  amount: number,
  limit: number | null,
): Promise<"ok" | "over" | "unknown"> {
  const db = admin();
  if (!db) return "unknown";
  const { data, error } = await db.rpc("usage_take", {
    p_user: uid,
    p_kind: kind,
    p_amount: Math.round(amount * 100) / 100,
    p_limit: limit,
  });
  if (error) {
    console.error(`usage take failed: ${error.code}`);
    return "unknown";
  }
  return data === true ? "ok" : "over";
}

/** Gives back what [take] counted, after the request failed. */
async function giveBack(uid: string, kind: UsageKind, amount: number): Promise<void> {
  if (amount > 0) await take(uid, kind, -amount, null);
}

/**
 * Takes one [kind] (messages, summaries or rewrites) from the caller's
 * plan: a 402 when this month's are used up, else null.
 */
async function takeOne(
  uid: string,
  acct: Account | null,
  kind: "messages" | "summaries" | "rewrites",
): Promise<Response | null> {
  const plan = acct?.plan ?? "free";
  const result = await take(uid, kind, 1, acct ? PLAN_LIMITS[plan][kind] : null);
  return result === "over" ? planLimit(kind, plan) : null;
}

/**
 * Runs [work] after taking one [kind] from the plan, and gives it back
 * when [work] fails, so a failed answer doesn't cost the user.
 */
async function metered(
  uid: string,
  email: string | null,
  kind: "messages" | "summaries" | "rewrites",
  work: () => Promise<Response>,
): Promise<Response> {
  const acct = await account(uid, email);
  const gated = await takeOne(uid, acct, kind);
  if (gated) return gated;
  let res: Response;
  try {
    res = await work();
  } catch (e) {
    await giveBack(uid, kind, 1);
    throw e;
  }
  if (!res.ok) await giveBack(uid, kind, 1);
  return res;
}

/**
 * A 402 when more files come than the plan allows per recording. With the
 * plan unknown, Free's allowance applies.
 */
function filesGate(acct: Account | null, files: unknown): Response | null {
  if (!Array.isArray(files)) return null;
  const plan = acct?.plan ?? "free";
  return files.length > PLAN_LIMITS[plan].files ? planLimit("files", plan) : null;
}

async function planInfo(uid: string, email: string | null): Promise<Response> {
  const acct = await account(uid, email);
  if (!acct) return fail(503, "not_configured", "Plans aren't available right now.");
  return json({
    plan: acct.plan,
    expiresAt: acct.expiresAt,
    month: monthStart(),
    usage: acct.usage,
    limits: PLAN_LIMITS[acct.plan],
  });
}

// ---- RevenueCat webhook ------------------------------------------------------
// RevenueCat sends the Authorization header set in its dashboard; the same
// value lives in the REVENUECAT_WEBHOOK_SECRET secret. app_user_id is the
// Firebase uid (the app logs in to RevenueCat with it).

function sameSecret(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

/** The plan a store product or entitlement list gives. */
function planFrom(entitlements: unknown, product: unknown): Plan | null {
  const ids = Array.isArray(entitlements)
    ? entitlements.filter((i): i is string => typeof i === "string")
    : [];
  if (ids.includes("ultra")) return "ultra";
  if (ids.includes("pro")) return "pro";
  if (typeof product === "string") {
    const p = product.toLowerCase();
    if (p.startsWith("ultra")) return "ultra";
    if (p.startsWith("pro")) return "pro";
  }
  return null;
}

const UID = /^[A-Za-z0-9_-]{1,128}$/;

async function setEntitlement(
  uid: string,
  plan: Plan,
  expiresMs: unknown,
  eventMs: number,
): Promise<boolean> {
  const db = admin();
  if (!db) return false;
  const { data: current, error: readError } = await db.from("entitlements")
    .select("updated_at").eq("user_id", uid).maybeSingle();
  if (readError) return false;
  // Events can arrive out of order; an older one never wins.
  if (current && Date.parse(current.updated_at) > eventMs) return true;
  const { error } = await db.from("entitlements").upsert({
    user_id: uid,
    plan,
    expires_at: typeof expiresMs === "number"
      ? new Date(expiresMs).toISOString()
      : null,
    source: "revenuecat",
    updated_at: new Date(eventMs).toISOString(),
  }, { onConflict: "user_id" });
  if (error) console.error(`entitlement write failed: ${error.code}`);
  return !error;
}

async function billingWebhook(req: Request): Promise<Response> {
  const secret = Deno.env.get("REVENUECAT_WEBHOOK_SECRET");
  if (!secret) return fail(503, "not_configured", "Billing isn't set up yet.");
  const presented = req.headers.get("authorization") ?? "";
  if (
    !sameSecret(presented, secret) &&
    !sameSecret(presented, `Bearer ${secret}`)
  ) {
    return fail(401, "unauthorized", "Wrong webhook secret.");
  }
  let event: Record<string, unknown>;
  try {
    const body = await req.json();
    event = body?.event;
    if (typeof event !== "object" || event === null) throw new Error();
  } catch {
    return fail(400, "bad_request", "Expected a RevenueCat event.");
  }
  const type = String(event.type ?? "");
  const eventMs = typeof event.event_timestamp_ms === "number"
    ? event.event_timestamp_ms
    : Date.now();
  const uid = typeof event.app_user_id === "string" &&
      UID.test(event.app_user_id)
    ? event.app_user_id
    : null;
  let ok = true;
  switch (type) {
    case "INITIAL_PURCHASE":
    case "RENEWAL":
    case "UNCANCELLATION":
    case "NON_RENEWING_PURCHASE":
    case "SUBSCRIPTION_EXTENDED":
    case "TEMPORARY_ENTITLEMENT_GRANT":
    // Cancelled, or a failed payment in its grace period: still paid up
    // until expiration_at_ms.
    case "CANCELLATION":
    case "BILLING_ISSUE": {
      const plan = planFrom(event.entitlement_ids, event.product_id);
      if (uid && plan) {
        ok = await setEntitlement(uid, plan, event.expiration_at_ms, eventMs);
      }
      break;
    }
    case "PRODUCT_CHANGE": {
      // Upgrades take effect now; a downgrade arrives with its RENEWAL.
      const plan = planFrom(null, event.new_product_id);
      const acct = uid ? await account(uid) : null;
      if (uid && plan && (!acct || PLAN_RANK[plan] > PLAN_RANK[acct.plan])) {
        ok = await setEntitlement(uid, plan, event.expiration_at_ms, eventMs);
      }
      break;
    }
    case "EXPIRATION":
      if (uid) ok = await setEntitlement(uid, "free", null, eventMs);
      break;
    case "TRANSFER": {
      // The purchase moved to another account (a restore while signed in
      // as someone else): the old owners lose it, the new one gets it.
      const from = Array.isArray(event.transferred_from)
        ? event.transferred_from
        : [];
      const to = Array.isArray(event.transferred_to) ? event.transferred_to : [];
      const plan = planFrom(event.entitlement_ids, event.product_id);
      for (const id of from) {
        if (typeof id === "string" && UID.test(id)) {
          ok = (await setEntitlement(id, "free", null, eventMs)) && ok;
        }
      }
      for (const id of to) {
        if (typeof id === "string" && UID.test(id) && plan) {
          ok = (await setEntitlement(id, plan, event.expiration_at_ms, eventMs)) &&
            ok;
        }
      }
      break;
    }
    default:
      // TEST, SUBSCRIPTION_PAUSED, … : nothing to change.
      break;
  }
  // A 5xx makes RevenueCat retry later.
  return ok ? json({ ok: true }) : fail(503, "sync_failed", "Try again later.");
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

async function syncPut(
  req: Request,
  uid: string,
  email: string | null,
): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Backup isn't set up yet.");
  // Free has no backup; Pro backs up everything but the audio. Restoring
  // and deleting stay open on every plan, so nobody is locked out of what
  // they backed up before.
  // Backup is paid, so it waits while the plan can't be looked up.
  const acct = await account(uid, email);
  if (!acct) return fail(503, "sync_failed", "Backup isn't available right now.");
  const backup = PLAN_LIMITS[acct.plan].backup;
  if (backup === "none") return planLimit("backup", acct.plan);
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
    if (value instanceof File && backup === "all") audio = value;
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

// ---- Chat history ------------------------------------------------------------
// One row per chat per user. The newest edit wins, so two phones can't undo
// each other's changes; a deletion leaves a marker row so it reaches the
// user's other phones.

const CHAT_ID = /^[A-Za-z0-9_-]{1,64}$/;
const MAX_CHAT_DATA_CHARS = 400_000;
const MAX_CHATS_PER_PUT = 50;

async function chatList(uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Chat backup isn't set up yet.");
  const { data, error } = await db
    .from("chats")
    .select("id, data, updated_at, deleted")
    .eq("user_id", uid)
    .order("updated_at", { ascending: false })
    .limit(5000);
  if (error) {
    console.error(`chat-list failed: ${error.code}`);
    return fail(502, "sync_failed", "Couldn't load your chats.");
  }
  return json({
    chats: data.map((r) => ({
      id: r.id,
      data: r.deleted ? {} : r.data,
      updatedAtMs: Date.parse(r.updated_at),
      deleted: r.deleted,
    })),
  });
}

async function chatPut(req: Request, uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Chat backup isn't set up yet.");
  let chats: unknown;
  try {
    chats = (await req.json())?.chats;
  } catch {
    return fail(400, "bad_request", "Expected JSON.");
  }
  if (!Array.isArray(chats) || chats.length === 0 || chats.length > MAX_CHATS_PER_PUT) {
    return fail(400, "bad_request", `Expected 1 to ${MAX_CHATS_PER_PUT} chats.`);
  }
  const incoming: { id: string; data: Record<string, unknown>; at: number }[] = [];
  for (const c of chats) {
    const x = c as Record<string, unknown>;
    const at = x?.updatedAtMs;
    if (
      typeof x?.id !== "string" || !CHAT_ID.test(x.id) ||
      typeof x.data !== "object" || x.data === null || Array.isArray(x.data) ||
      typeof at !== "number" || !Number.isFinite(at) || at <= 0
    ) {
      return fail(400, "bad_request", "A chat is missing its id, data or time.");
    }
    if (JSON.stringify(x.data).length > MAX_CHAT_DATA_CHARS) {
      return fail(413, "too_large", "A chat is too long to back up.");
    }
    incoming.push({ id: x.id, data: x.data as Record<string, unknown>, at });
  }
  const { data: current, error: readError } = await db
    .from("chats")
    .select("id, updated_at")
    .eq("user_id", uid)
    .in("id", incoming.map((c) => c.id));
  if (readError) {
    console.error(`chat-put read failed: ${readError.code}`);
    return fail(502, "sync_failed", "Couldn't back up your chats.");
  }
  const newest = new Map(current.map((r) => [r.id, Date.parse(r.updated_at)]));
  const kept: string[] = [];
  const rows = [];
  for (const c of incoming) {
    const there = newest.get(c.id);
    if (there != null && there >= c.at) {
      kept.push(c.id);
      continue;
    }
    rows.push({
      user_id: uid,
      id: c.id,
      data: c.data,
      updated_at: new Date(c.at).toISOString(),
      deleted: false,
    });
  }
  if (rows.length) {
    const { error } = await db.from("chats").upsert(rows, { onConflict: "user_id,id" });
    if (error) {
      console.error(`chat-put failed: ${error.code}`);
      return fail(502, "sync_failed", "Couldn't back up your chats.");
    }
  }
  return json({ ok: true, kept });
}

async function chatDelete(req: Request, uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Chat backup isn't set up yet.");
  let ids: unknown;
  try {
    ids = (await req.json())?.ids;
  } catch {
    return fail(400, "bad_request", "Expected JSON.");
  }
  if (
    !Array.isArray(ids) || ids.length === 0 || ids.length > 1000 ||
    !ids.every((i) => typeof i === "string" && CHAT_ID.test(i))
  ) {
    return fail(400, "bad_request", "Expected ids.");
  }
  const now = new Date().toISOString();
  const { error } = await db.from("chats").upsert(
    ids.map((id: string) => ({
      user_id: uid,
      id,
      data: {},
      updated_at: now,
      deleted: true,
    })),
    { onConflict: "user_id,id" },
  );
  if (error) {
    console.error(`chat-delete failed: ${error.code}`);
    return fail(502, "sync_failed", "Couldn't delete your chats.");
  }
  return json({ ok: true });
}

/**
 * Deletes everything the server keeps for [uid]: the backup (audio and
 * recordings), chat history, plan records, AI reports and past months'
 * usage counts. This month's counts stay, marked deleted, until the month
 * ends (usage_take then drops them): otherwise calling this would reset a
 * plan's limits while keeping the account. The app calls it before
 * deleting the sign-in account, and keeps the account if it fails.
 */
async function accountDelete(uid: string): Promise<Response> {
  const purged = await syncPurge(uid);
  if (!purged.ok) return purged;
  const db = admin();
  if (!db) return fail(503, "not_configured", "Backup isn't set up yet.");
  const past = await db.from("usage").delete().eq("user_id", uid)
    .lt("month", monthStart());
  const now = past.error ? past : await db.from("usage")
    .update({ deleted: true }).eq("user_id", uid).eq("month", monthStart());
  if (now.error) {
    console.error(`account delete (usage) failed: ${now.error.code}`);
    return fail(502, "sync_failed", "Couldn't delete your account data.");
  }
  for (
    const table of ["entitlements", "plan_overrides", "ai_reports", "chats"]
  ) {
    const { error } = await db.from(table).delete().eq("user_id", uid);
    if (error) {
      console.error(`account delete (${table}) failed: ${error.code}`);
      return fail(502, "sync_failed", "Couldn't delete your account data.");
    }
  }
  return json({ ok: true });
}

const REPORT_KINDS = new Set(["chat", "summary", "notes", "transcript"]);
const MAX_REPORT_TEXT = 4_000;

/** Stores a user's report of AI-made content, for review. */
async function report(req: Request, uid: string): Promise<Response> {
  const db = admin();
  if (!db) return fail(503, "not_configured", "Reports aren't set up yet.");
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail(400, "bad_request", "Expected JSON.");
  }
  const { kind, text, recordingId, reason } = body ?? {};
  if (
    typeof kind !== "string" || !REPORT_KINDS.has(kind) ||
    typeof text !== "string" || text.trim().length === 0 ||
    (recordingId != null &&
      (typeof recordingId !== "string" || !RECORDING_ID.test(recordingId))) ||
    (reason != null && (typeof reason !== "string" || reason.length > 500))
  ) {
    return fail(400, "bad_request", "Expected kind and text.");
  }
  const { error } = await db.from("ai_reports").insert({
    user_id: uid,
    kind,
    recording_id: recordingId ?? null,
    content: text.slice(0, MAX_REPORT_TEXT),
    reason: reason ?? null,
  });
  if (error) {
    console.error(`report failed: ${error.code}`);
    return fail(502, "sync_failed", "Couldn't send the report.");
  }
  return json({ ok: true });
}

async function transcribe(
  req: Request,
  uid: string,
  email: string | null,
): Promise<Response> {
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
  let declaredSec = 0;
  let question = false;
  try {
    const form = await req.formData();
    const value = form.get("audio");
    if (!(value instanceof File)) {
      return fail(400, "bad_request", "Missing audio file.");
    }
    audio = value;
    const lang = form.get("language");
    if (typeof lang === "string" && STT_LANGUAGES.has(lang)) language = lang;
    // The app says how long the recording is, so a plan's limits can be
    // checked before Groq is paid; the real length is counted afterwards.
    const sec = Number(form.get("durationSec"));
    if (Number.isFinite(sec) && sec > 0) declaredSec = sec;
    question = form.get("purpose") === "chat";
  } catch {
    return fail(400, "bad_request", "Expected multipart form data.");
  }
  if (audio.size === 0) return fail(400, "bad_request", "Audio file is empty.");
  if (audio.size > MAX_AUDIO_BYTES) {
    return fail(413, "too_large", "Recording is too long to transcribe (max 25 MB).");
  }
  const acct = await account(uid, email);
  const plan = acct?.plan ?? "free";
  const limits = PLAN_LIMITS[plan];
  if (question) {
    if (declaredSec > MAX_QUESTION_SEC || audio.size > MAX_QUESTION_BYTES) {
      return fail(413, "too_large", "This voice message is too long.");
    }
    if (acct && acct.usage.messages >= limits.messages) {
      return planLimit("messages", plan);
    }
    // It doesn't count towards the plan, so it has a tighter limit of its own.
    const limited = await rateLimit(uid, "voice-question", null);
    if (limited) return limited;
  }
  if (declaredSec > limits.maxMinutes * 60) return planLimit("length", plan);
  // The allowance is taken before Groq is paid, in one step, and given
  // back if the transcription fails. Plans counted in minutes take the
  // length the app declared; the real length is settled afterwards.
  const kind: UsageKind = limits.transcriptions != null ? "transcriptions" : "minutes";
  const amount = kind === "transcriptions" ? 1 : declaredSec / 60;
  const taken = question ? "unknown" : await take(
    uid,
    kind,
    amount,
    acct ? (kind === "transcriptions" ? limits.transcriptions : limits.minutes) : null,
  );
  if (taken === "over") return planLimit(kind, plan);
  const refund = () => taken === "ok" ? giveBack(uid, kind, amount) : Promise.resolve();

  let result: WhisperResult | Response;
  try {
    result = await whisper(groqKey, audio, language);
  } catch (e) {
    await refund();
    throw e;
  }
  // Spoken Urdu and Hindi sound alike, and Whisper's guess often lands on
  // Hindi (Devanagari script). The app's users speak Urdu far more often,
  // so redo those as Urdu; someone who speaks Hindi picks it in Settings.
  if (
    !(result instanceof Response) && !language &&
    result.language?.toLowerCase() === "hindi"
  ) {
    const urdu = await whisper(groqKey, audio, "ur").catch(() => null);
    if (urdu && !(urdu instanceof Response)) result = { ...urdu, language: "urdu" };
  }
  // Quiet or far-away Urdu can be taken for English and come back as
  // made-up English; when Whisper wasn't sure, the surer of the two is kept.
  if (
    !(result instanceof Response) && !language &&
    doubtfulEnglish(result.language, result.segments)
  ) {
    const urdu = await whisper(groqKey, audio, "ur").catch(() => null);
    if (
      urdu && !(urdu instanceof Response) &&
      urduIsBetter(result.segments, urdu.segments)
    ) {
      result = { ...urdu, language: "urdu" };
    }
  }
  if (result instanceof Response) {
    await refund();
    return result;
  }
  const seconds = typeof result.duration === "number" ? result.duration : declaredSec;
  if (question && seconds > MAX_QUESTION_SEC) {
    // A recording sent as a question: counted, but not handed over.
    await addUsage(uid, { transcriptions: 1, minutes: seconds / 60 });
    return fail(413, "too_large", "This voice message is too long.");
  }
  // The other counter, and the minutes: the real length, less what was
  // already taken from the declared one.
  const takenMinutes = kind === "minutes" && taken === "ok" ? declaredSec / 60 : 0;
  if (!question) {
    await addUsage(uid, {
      transcriptions: kind === "minutes" ? 1 : 0,
      minutes: seconds / 60 - takenMinutes,
    });
  }
  // A recording longer than the plan allows, sent with a shorter declared
  // length: it's counted (Groq was paid) but not handed over. A minute of
  // slack covers rounding in how phones measure length.
  if (seconds > limits.maxMinutes * 60 + 60) return planLimit("length", plan);
  // Without the "music" and repeated lines Whisper makes up in silence.
  const clean = cleanTranscript(result.text ?? "", timedSegments(result.segments));
  return json({
    text: clean.text,
    language: result.language ?? null,
    durationSec: result.duration ?? null,
    segments: clean.segments,
  });
}

type WhisperSegment = {
  start?: number;
  end?: number;
  text?: string;
  avg_logprob?: number;
  compression_ratio?: number;
};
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
    frames?: unknown;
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
  const frames = frameBlocks(body.frames);
  if (typeof frames === "string") return fail(400, "bad_request", frames);
  if (!transcript && !frames.length) return fail(400, "bad_request", "Transcript is empty.");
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
      system: SYSTEM_PROMPT + preferenceHints(body.style, body.useCases) +
        (frames.length ? " " + FRAMES_NOTE : ""),
      messages: [{
        role: "user",
        content: [
          ...frames,
          {
            type: "text",
            text: (name ? `Recording name: ${name}\n` : "") +
              (recordedAt ? `Recorded on: ${recordedAt}\n` : "") +
              (name || recordedAt ? "\n" : "") +
              `<transcript>\n${transcript || "(no speech)"}\n</transcript>`,
          },
        ],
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

async function notes(
  req: Request,
  uid: string,
  email: string | null,
): Promise<Response> {
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return fail(503, "not_configured", "Notes aren't set up yet.");

  let body: {
    transcript?: unknown;
    style?: unknown;
    name?: unknown;
    recordedAt?: unknown;
    files?: unknown;
    frames?: unknown;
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
  const frames = frameBlocks(body.frames);
  if (typeof frames === "string") return fail(400, "bad_request", frames);
  if (!transcript && !frames.length) return fail(400, "bad_request", "Transcript is empty.");
  if (!(style in NOTE_STYLES)) return fail(400, "bad_request", "Unknown style.");
  if (transcript.length > MAX_TRANSCRIPT_CHARS) {
    return fail(413, "too_large", "Transcript is too long for notes.");
  }
  const files = fileBlocks(body.files);
  if (typeof files === "string") return fail(400, "bad_request", files);
  const acct = await account(uid, email);
  const tooMany = filesGate(acct, body.files);
  if (tooMany) return tooMany;
  const gated = await takeOne(uid, acct, "messages");
  if (gated) return gated;
  const res = await makeNotes(apiKey, style, name, recordedAt, transcript, files, frames)
    .catch(async (e) => {
      await giveBack(uid, "messages", 1);
      throw e;
    });
  if (!res.ok) await giveBack(uid, "messages", 1);
  return res;
}

async function makeNotes(
  apiKey: string,
  style: string,
  name: string,
  recordedAt: string,
  transcript: string,
  files: FileBlock[],
  frames: MediaBlock[],
): Promise<Response> {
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
        (files.length ? " " + FILES_NOTE : "") +
        (frames.length ? " " + FRAMES_NOTE : ""),
      messages: [{
        role: "user",
        content: [
          ...files,
          ...frames,
          {
            type: "text",
            text: (name ? `Recording name: ${name}\n` : "") +
              (recordedAt ? `Recorded on: ${recordedAt}\n` : "") +
              (name || recordedAt ? "\n" : "") +
              `<transcript>\n${transcript || "(no speech)"}\n</transcript>`,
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

const MAX_FRAMES = 12;
const MAX_FRAME_BYTES = 600 * 1024;
const MAX_FRAMES_BYTES = 5 * 1024 * 1024;

type MediaBlock = FileBlock | { type: "text"; text: string };

/** "1:05" or "1:02:05". */
function clock(sec: number): string {
  const t = Math.max(0, Math.floor(sec));
  const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), s = t % 60;
  const ss = String(s).padStart(2, "0");
  return h ? `${h}:${String(m).padStart(2, "0")}:${ss}` : `${m}:${ss}`;
}

/**
 * The request's `frames` (stills from a video, each with the second it was
 * taken at) as a label and an image block each, in time order, or an
 * error message. Absent or empty `frames` gives no blocks.
 */
function frameBlocks(frames: unknown): MediaBlock[] | string {
  if (frames == null) return [];
  if (!Array.isArray(frames) || frames.length > MAX_FRAMES) {
    return `Up to ${MAX_FRAMES} video frames can be sent.`;
  }
  const items: { at: number; data: string }[] = [];
  let total = 0;
  for (const f of frames) {
    const x = f as Record<string, unknown>;
    const at = typeof x?.atSec === "number" && Number.isFinite(x.atSec) ? x.atSec : NaN;
    const data = x?.data;
    if (!(at >= 0) || typeof data !== "string" || !/^[A-Za-z0-9+/]+={0,2}$/.test(data)) {
      return "A video frame isn't a JPEG with its time.";
    }
    const bytes = base64Bytes(data);
    total += bytes;
    if (bytes === 0 || bytes > MAX_FRAME_BYTES || total > MAX_FRAMES_BYTES) {
      return "The video frames are too large.";
    }
    items.push({ at, data });
  }
  items.sort((a, b) => a.at - b.at);
  return items.flatMap((f): MediaBlock[] => [
    { type: "text", text: `Video frame at ${clock(f.at)}:` },
    { type: "image", source: { type: "base64", media_type: "image/jpeg", data: f.data } },
  ]);
}

const FRAMES_NOTE =
  "This recording is a video. Still frames taken from it are included, each " +
  "labelled with the time it was taken (the transcript's times match). Use " +
  "what they show along with what was said: slides, on-screen text, code, " +
  "charts, diagrams, products, places and what people are doing. Bring in " +
  "visual details where they add something, but don't describe the frames " +
  "one by one. When nobody speaks, the frames are all there is: work from " +
  "them.";

const MAX_CHAT_MESSAGES = 40;
const MAX_CHAT_MESSAGE_CHARS = 8_000;
const MAX_CHAT_CONTEXT_CHARS = 320_000;
const MAX_CHAT_RECORDINGS = 2_000;
const MAX_CHAT_SUMMARY_CHARS = 20_000;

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
  // As the apps do (300,000 characters), with a little room: transcripts
  // while they fit, then summaries only, then no more recordings. One
  // question can't carry more than this, whatever is sent.
  const recordings: ChatRecording[] = [];
  let used = 0;
  for (const r of body.recordings.slice(0, MAX_CHAT_RECORDINGS)) {
    const x = r as Record<string, unknown>;
    if (typeof x?.name !== "string") continue;
    const name = x.name.slice(0, 200);
    const summary = typeof x.summary === "string"
      ? x.summary.slice(0, MAX_CHAT_SUMMARY_CHARS)
      : undefined;
    used += name.length + (summary?.length ?? 0);
    if (used > MAX_CHAT_CONTEXT_CHARS) break;
    let transcript = typeof x.transcript === "string" ? x.transcript : undefined;
    if (transcript && used + transcript.length <= MAX_CHAT_CONTEXT_CHARS) {
      used += transcript.length;
    } else {
      transcript = undefined;
    }
    recordings.push({
      name,
      date: typeof x.date === "string" ? x.date.slice(0, 40) : "",
      durationMin: typeof x.durationMin === "number" ? Math.round(x.durationMin * 10) / 10 : 0,
      summary,
      transcript,
    });
  }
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
async function chat(
  req: Request,
  uid: string,
  email: string | null,
): Promise<Response> {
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
  const attached = parsed.focused ? fileBlocks(body.files) : [];
  if (typeof attached === "string") return fail(400, "bad_request", attached);
  const frames = parsed.focused ? frameBlocks(body.frames) : [];
  if (typeof frames === "string") return fail(400, "bad_request", frames);
  const files: MediaBlock[] = [...attached, ...frames];
  const context = recordingsBlock(parsed.recordings, parsed.focused, parsed.today);
  // parseChat already keeps the recordings within MAX_CHAT_CONTEXT_CHARS;
  // this leaves room for the tags around them.
  if (context.length > MAX_CHAT_CONTEXT_CHARS + 60_000) {
    return fail(413, "too_large", "Too much to read at once. Ask about one recording.");
  }
  const acct = await account(uid, email);
  const tooMany = parsed.focused ? filesGate(acct, body.files) : null;
  if (tooMany) return tooMany;
  // Counted when asked: the answer streams, and a question that was
  // answered in part still cost tokens.
  const gated = await takeOne(uid, acct, "messages");
  if (gated) return gated;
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
              text: CHAT_PROMPT +
                (attached.length ? "\n\n" + FILES_NOTE : "") +
                (frames.length ? "\n\n" + FRAMES_NOTE : ""),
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
  "voice-question": [[20, 600], [60, 86_400]],
  summarize: [[30, 600], [150, 86_400]],
  rewrite: [[30, 600], [150, 86_400]],
  notes: [[30, 600], [150, 86_400]],
  chat: [[30, 600], [300, 86_400]],
  "sync-list": [[60, 600]],
  "sync-put": [[600, 600], [5_000, 86_400]],
  "sync-audio": [[200, 600]],
  "sync-delete": [[100, 600]],
  "sync-purge": [[10, 3_600]],
  "chat-list": [[60, 600]],
  "chat-put": [[600, 600], [5_000, 86_400]],
  "chat-delete": [[100, 600]],
  plan: [[120, 600]],
  "account-delete": [[5, 3_600]],
  report: [[10, 600], [30, 86_400]],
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
  // RevenueCat signs in with its own secret, not a user token.
  if (route === "billing-webhook") {
    const limited = await rateLimit(null, route, ip);
    if (limited) return limited;
    try {
      return await billingWebhook(req);
    } catch {
      console.error("billing webhook failed");
      return fail(500, "sync_failed", "Something went wrong.");
    }
  }
  if (!authorized(req)) {
    return (await rateLimit(null, route, ip)) ??
      fail(401, "unauthorized", "Missing or wrong app key.");
  }
  const who = await caller(req);
  if (!who) {
    return (await rateLimit(null, route, ip)) ??
      fail(401, "signed_out", "Please sign in again.");
  }
  const { uid, email } = who;
  const limited = await rateLimit(uid, route, ip);
  if (limited) return limited;

  try {
    switch (route) {
      case "transcribe":
        return await transcribe(req, uid, email);
      case "summarize":
        return await metered(uid, email, "summaries", () => summarize(req));
      case "chat":
        return await chat(req, uid, email);
      case "rewrite":
        return await metered(uid, email, "rewrites", () => rewrite(req));
      case "notes":
        return await notes(req, uid, email);
      case "sync-list":
        return await syncList(uid);
      case "sync-put":
        return await syncPut(req, uid, email);
      case "sync-audio":
        return await syncAudio(req, uid);
      case "sync-delete":
        return await syncDelete(req, uid);
      case "sync-purge":
        return await syncPurge(uid);
      case "chat-list":
        return await chatList(uid);
      case "chat-put":
        return await chatPut(req, uid);
      case "chat-delete":
        return await chatDelete(req, uid);
      case "plan":
        return await planInfo(uid, email);
      case "account-delete":
        return await accountDelete(uid);
      case "report":
        return await report(req, uid);
      default:
        return fail(404, "not_found", "Unknown route.");
    }
  } catch (e) {
    console.error(`unexpected error: ${e instanceof Error ? e.name : "unknown"}`);
    return fail(500, "ai_failed", "Something went wrong.");
  }
});
