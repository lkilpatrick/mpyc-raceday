import { test, beforeEach } from "node:test";
import assert from "node:assert/strict";
import {
  buildMessage, dispatchPush, handleDispatch, resetTokenCache, scheduledPush, signServiceAccountJwt,
} from "../src/push.js";
import worker from "../src/index.js";

async function serviceAccount() {
  const pair = await crypto.subtle.generateKey(
    { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
    true, ["sign", "verify"],
  );
  const pkcs8 = Buffer.from(await crypto.subtle.exportKey("pkcs8", pair.privateKey)).toString("base64");
  const pem = `-----BEGIN PRIVATE KEY-----\n${pkcs8.match(/.{1,64}/g).join("\n")}\n-----END PRIVATE KEY-----\n`;
  return {
    publicKey: pair.publicKey,
    account: {
      type: "service_account", project_id: "raceday-push-test", private_key_id: "kid1",
      private_key: pem, client_email: "push@raceday-push-test.iam.gserviceaccount.com",
      token_uri: "https://oauth2.googleapis.com/token",
    },
  };
}

const decode = (part) => JSON.parse(Buffer.from(part, "base64url").toString());

beforeEach(() => resetTokenCache());

test("service account JWT is RS256-signed with the FCM scope", async () => {
  const { account, publicKey } = await serviceAccount();
  const jwt = await signServiceAccountJwt(account, 1_800_000_000);
  const [h, c, s] = jwt.split(".");
  assert.deepEqual(decode(h), { alg: "RS256", typ: "JWT", kid: "kid1" });
  const claims = decode(c);
  assert.equal(claims.iss, account.client_email);
  assert.equal(claims.scope, "https://www.googleapis.com/auth/firebase.messaging");
  assert.equal(claims.exp - claims.iat, 3600);
  const ok = await crypto.subtle.verify(
    "RSASSA-PKCS1-v1_5", publicKey, Buffer.from(s, "base64url"), new TextEncoder().encode(`${h}.${c}`));
  assert.ok(ok);
});

test("messages carry string data, a route and per-kind priority", () => {
  const item = { id: 7, club_id: "c1", kind: "broadcast", title: "RC", body: "Postponed",
    data: { route: "/home", broadcast_id: "b1", n: 3 } };
  const { message } = buildMessage(item, { token: "t1", platform: "ios" });
  assert.equal(message.token, "t1");
  assert.deepEqual(message.notification, { title: "RC", body: "Postponed" });
  assert.equal(message.data.route, "/home");
  assert.equal(message.data.n, "3");
  assert.equal(message.data.outbox_id, "7");
  assert.equal(message.android.priority, "HIGH");
  assert.equal(message.android.notification.channel_id, "raceday_urgent");
  assert.equal(message.apns.headers["apns-priority"], "10");
  const quiet = buildMessage({ ...item, kind: "maintenance" }, { token: "t" }).message;
  assert.equal(quiet.android.priority, "NORMAL");
  assert.equal(quiet.apns.payload.aps["interruption-level"], undefined);
});

function fakeBackend(items) {
  const calls = { claim: 0, complete: [], fcm: [], token: 0 };
  const fetchImpl = async (url, init = {}) => {
    const u = String(url);
    if (u === "https://oauth2.googleapis.com/token") {
      calls.token++;
      assert.match(String(init.body), /grant_type=urn%3Aietf/);
      return Response.json({ access_token: "ya29.test", expires_in: 3600 });
    }
    if (u.endsWith("/rest/v1/rpc/claim_push_batch")) {
      assert.equal(init.headers.apikey, "service-key");
      return Response.json(calls.claim++ === 0 ? items : []);
    }
    if (u.endsWith("/rest/v1/rpc/complete_push")) {
      calls.complete.push(JSON.parse(init.body));
      return new Response(null, { status: 204 });
    }
    if (u.startsWith("https://fcm.googleapis.com/v1/projects/raceday-push-test/messages:send")) {
      assert.equal(init.headers.authorization, "Bearer ya29.test");
      const { message } = JSON.parse(init.body);
      calls.fcm.push(message.token);
      if (message.token === "dead") {
        return Response.json({ error: { status: "NOT_FOUND",
          details: [{ "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError", errorCode: "UNREGISTERED" }] } },
          { status: 404 });
      }
      if (message.token === "busy") return Response.json({ error: { status: "UNAVAILABLE" } }, { status: 503 });
      return Response.json({ name: "projects/x/messages/1" });
    }
    throw new Error(`unexpected fetch ${u}`);
  };
  return { calls, fetchImpl };
}

async function env() {
  const { account } = await serviceAccount();
  return {
    SUPABASE_URL: "https://abcdefghijklmnopqrst.supabase.co",
    SUPABASE_SERVICE_ROLE_KEY: "service-key",
    FCM_SERVICE_ACCOUNT_JSON: JSON.stringify(account),
    PUSH_DISPATCH_SECRET: "s3cret",
  };
}

test("dispatch sends to every token, prunes dead ones and records results", async () => {
  const items = [
    { id: 1, club_id: "c1", kind: "broadcast", title: "RC", body: "Go", data: {},
      tokens: [{ token: "a" }, { token: "dead" }, { token: "busy" }] },
    { id: 2, club_id: "c1", kind: "weather", title: "Wx", body: "Gusts", data: {}, tokens: [] },
  ];
  const { calls, fetchImpl } = fakeBackend(items);
  const summary = await dispatchPush(await env(), { fetchImpl });
  assert.deepEqual(summary, { configured: true, processed: 2, sent: 1, failed: 1, deadTokens: 1 });
  assert.deepEqual(calls.fcm.sort(), ["a", "busy", "dead"]);
  assert.equal(calls.token, 1);
  assert.deepEqual(calls.complete[0], {
    p_id: 1, p_sent: 1, p_failed: 1, p_error: "UNREGISTERED,UNAVAILABLE", p_dead_tokens: ["dead"] });
  assert.deepEqual(calls.complete[1], { p_id: 2, p_sent: 0, p_failed: 0, p_error: null, p_dead_tokens: [] });
});

test("dispatch is a no-op until secrets are configured", async () => {
  const summary = await dispatchPush({ SUPABASE_URL: "https://x.supabase.co" }, {
    fetchImpl: () => { throw new Error("no network expected"); } });
  assert.equal(summary.configured, false);
});

test("dispatch route requires the shared secret", async () => {
  const e = await env();
  const json = (b, i = {}) => Response.json(b, i);
  const waits = [];
  const ctx = { waitUntil: (p) => waits.push(p.catch(() => {})) };
  const req = (auth) => new Request("https://club.example/api/push/dispatch",
    { method: "POST", headers: auth ? { authorization: auth } : {} });
  assert.equal((await handleDispatch(req(), e, ctx, json)).status, 401);
  assert.equal((await handleDispatch(req("Bearer wrong!"), e, ctx, json)).status, 401);
  assert.equal((await handleDispatch(new Request("https://club.example/api/push/dispatch"), e, ctx, json)).status, 405);
  const res = await worker.fetch(req("Bearer s3cret"), { ...e, SUPABASE_URL: "https://127.0.0.1:9" }, ctx);
  assert.equal(res.status, 202);
  await Promise.all(waits);
});

test("cron enqueues reminders only at the reminder hour", async () => {
  const { calls, fetchImpl } = fakeBackend([]);
  let reminders = 0;
  const wrapped = async (url, init) => {
    if (String(url).endsWith("/rpc/enqueue_race_reminders")) { reminders++; return Response.json(2); }
    return fetchImpl(url, init);
  };
  const e = await env();
  await scheduledPush({ scheduledTime: Date.UTC(2026, 11, 13, 17, 59) }, e, { fetchImpl: wrapped });
  assert.equal(reminders, 0);
  await scheduledPush({ scheduledTime: Date.UTC(2026, 11, 13, 18, 0) }, e, { fetchImpl: wrapped });
  assert.equal(reminders, 1);
  assert.equal(calls.claim, 2);
});
