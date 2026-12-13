// Push notification sender: drains Supabase push_outbox and delivers through
// the FCM HTTP v1 API (Android directly, iOS via FCM's APNs bridge).
//
// Secrets (wrangler secret put):
//   FCM_SERVICE_ACCOUNT_JSON   Google service account JSON with the
//                              "Firebase Cloud Messaging API Admin" role only
//   SUPABASE_SERVICE_ROLE_KEY  calls claim_push_batch / complete_push
//   PUSH_DISPATCH_SECRET       bearer token the Supabase ping must present
// Without them the dispatcher reports "not configured" and sends nothing.

const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const TOKEN_URL = "https://oauth2.googleapis.com/token";
// FCM errors that mean the token will never work again.
const DEAD_TOKEN_CODES = new Set(["UNREGISTERED", "INVALID_ARGUMENT", "NOT_FOUND"]);
const SEND_CONCURRENCY = 20;

export function pushConfigured(env) {
  return Boolean(env.FCM_SERVICE_ACCOUNT_JSON && env.SUPABASE_SERVICE_ROLE_KEY && env.SUPABASE_URL);
}

const b64url = (bytes) =>
  btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlJson = (obj) => b64url(new TextEncoder().encode(JSON.stringify(obj)));

function pemToPkcs8(pem) {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const raw = atob(body);
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out.buffer;
}

export async function signServiceAccountJwt(account, nowSeconds = Math.floor(Date.now() / 1000)) {
  const header = { alg: "RS256", typ: "JWT", kid: account.private_key_id };
  const claims = {
    iss: account.client_email,
    scope: FCM_SCOPE,
    aud: account.token_uri || TOKEN_URL,
    iat: nowSeconds,
    exp: nowSeconds + 3600,
  };
  const unsigned = `${b64urlJson(header)}.${b64urlJson(claims)}`;
  const key = await crypto.subtle.importKey(
    "pkcs8", pemToPkcs8(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  return `${unsigned}.${b64url(sig)}`;
}

// Access tokens live an hour; reuse within an isolate for 55 minutes.
let cachedToken = null;
export function resetTokenCache() { cachedToken = null; }

async function accessToken(account, fetchImpl) {
  const now = Date.now();
  if (cachedToken && cachedToken.email === account.client_email && cachedToken.expiresAt > now) {
    return cachedToken.value;
  }
  const assertion = await signServiceAccountJwt(account);
  const res = await fetchImpl(account.token_uri || TOKEN_URL, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`Google token exchange failed (${res.status})`);
  const body = await res.json();
  cachedToken = {
    email: account.client_email,
    value: body.access_token,
    expiresAt: now + Math.min(55 * 60, (body.expires_in || 3600) - 60) * 1000,
  };
  return cachedToken.value;
}

// FCM data values must be strings.
function stringData(data) {
  const out = {};
  for (const [k, v] of Object.entries(data || {})) {
    if (v !== null && v !== undefined) out[k] = typeof v === "string" ? v : JSON.stringify(v);
  }
  return out;
}

export function buildMessage(item, device) {
  const data = stringData({ ...item.data, outbox_id: String(item.id), club_id: item.club_id });
  const urgent = ["broadcast", "weather", "course_selected", "fleet_notification"].includes(item.kind);
  return {
    message: {
      token: device.token,
      notification: { title: item.title, body: item.body },
      data,
      android: {
        priority: urgent ? "HIGH" : "NORMAL",
        notification: {
          channel_id: urgent ? "raceday_urgent" : "raceday_general",
          tag: `${item.kind}:${item.id}`,
        },
      },
      apns: {
        headers: { "apns-priority": urgent ? "10" : "5" },
        payload: {
          aps: {
            sound: "default",
            "thread-id": item.kind,
            ...(urgent ? { "interruption-level": "time-sensitive" } : {}),
          },
        },
      },
    },
  };
}

async function sendOne(projectId, bearer, item, device, fetchImpl) {
  const res = await fetchImpl(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
    method: "POST",
    headers: { authorization: `Bearer ${bearer}`, "content-type": "application/json" },
    body: JSON.stringify(buildMessage(item, device)),
  });
  if (res.ok) return { ok: true };
  let code = String(res.status);
  try {
    const err = (await res.json()).error || {};
    const fcm = (err.details || []).find((d) => d.errorCode)?.errorCode;
    code = fcm || err.status || code;
  } catch {
    // Non-JSON error body; keep the HTTP status.
  }
  return { ok: false, code, dead: DEAD_TOKEN_CODES.has(code) };
}

async function pool(items, limit, fn) {
  const results = new Array(items.length);
  let next = 0;
  const workers = Array.from({ length: Math.min(limit, items.length) }, async () => {
    while (next < items.length) {
      const i = next++;
      results[i] = await fn(items[i]);
    }
  });
  await Promise.all(workers);
  return results;
}

async function rpc(env, fn, args, fetchImpl) {
  const res = await fetchImpl(new URL(`/rest/v1/rpc/${fn}`, env.SUPABASE_URL), {
    method: "POST",
    headers: {
      apikey: env.SUPABASE_SERVICE_ROLE_KEY,
      authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
      "content-type": "application/json",
    },
    body: JSON.stringify(args),
  });
  if (!res.ok) throw new Error(`Supabase ${fn} failed (${res.status})`);
  const text = await res.text();
  return text ? JSON.parse(text) : null;
}

// Claims due outbox rows, sends them and records results. Returns a summary
// with counts only (no tokens or user ids).
export async function dispatchPush(env, { fetchImpl = fetch, batches = 4, batchSize = 50 } = {}) {
  if (!pushConfigured(env)) return { configured: false, processed: 0, sent: 0, failed: 0 };
  const account = JSON.parse(env.FCM_SERVICE_ACCOUNT_JSON);
  const projectId = env.FCM_PROJECT_ID || account.project_id;
  const summary = { configured: true, processed: 0, sent: 0, failed: 0, deadTokens: 0 };
  for (let b = 0; b < batches; b++) {
    const items = (await rpc(env, "claim_push_batch", { p_limit: batchSize }, fetchImpl)) || [];
    if (!items.length) break;
    const bearer = await accessToken(account, fetchImpl);
    for (const item of items) {
      const devices = Array.isArray(item.tokens) ? item.tokens : [];
      const results = await pool(devices, SEND_CONCURRENCY, (d) =>
        sendOne(projectId, bearer, item, d, fetchImpl).catch((e) => ({ ok: false, code: e.message })));
      const sent = results.filter((r) => r.ok).length;
      const dead = devices.filter((_, i) => results[i].dead).map((d) => d.token);
      const failed = results.length - sent - dead.length;
      const errors = [...new Set(results.filter((r) => !r.ok).map((r) => r.code))];
      await rpc(env, "complete_push", {
        p_id: item.id, p_sent: sent, p_failed: failed,
        p_error: errors.length ? errors.join(",").slice(0, 200) : null,
        p_dead_tokens: dead,
      }, fetchImpl);
      summary.processed++;
      summary.sent += sent;
      summary.failed += failed;
      summary.deadTokens += dead.length;
    }
    if (items.length < batchSize) break;
  }
  return summary;
}

function timingSafeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

// POST /api/push/dispatch, called by the Supabase outbox trigger (pg_net).
export async function handleDispatch(request, env, ctx, json) {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  const auth = request.headers.get("authorization") || "";
  if (!env.PUSH_DISPATCH_SECRET || !timingSafeEqual(auth, `Bearer ${env.PUSH_DISPATCH_SECRET}`)) {
    return json({ error: "Unauthorized" }, { status: 401 });
  }
  if (!pushConfigured(env)) return json({ configured: false }, { status: 503 });
  // Reply at once; sending continues in the background.
  ctx.waitUntil(dispatchPush(env).catch((e) => console.error("push dispatch", e.message)));
  return json({ accepted: true }, { status: 202 });
}

// Cron: every minute drain the outbox; once a day (18:00 UTC by default,
// PUSH_REMINDER_HOUR_UTC) enqueue tomorrow's duty and crew reminders.
export async function scheduledPush(controller, env, { fetchImpl = fetch } = {}) {
  if (!pushConfigured(env)) return { configured: false };
  const when = new Date(controller.scheduledTime ?? Date.now());
  const reminderHour = Number(env.PUSH_REMINDER_HOUR_UTC ?? 18);
  if (when.getUTCHours() === reminderHour && when.getUTCMinutes() === 0) {
    await rpc(env, "enqueue_race_reminders", {}, fetchImpl);
  }
  return dispatchPush(env, { fetchImpl });
}
