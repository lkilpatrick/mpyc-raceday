import test from "node:test";
import assert from "node:assert/strict";
import { handleDeleteAccount } from "../src/account.js";

const ENV = {
  SUPABASE_URL: "https://example.supabase.co",
  SUPABASE_PUBLISHABLE_KEY: "sb_publishable_test",
  SUPABASE_SERVICE_ROLE_KEY: "sb_secret_test",
};

test("rejects non-POST and missing bearer tokens", async () => {
  const getRes = await handleDeleteAccount(
    new Request("https://mpyc-raceday.app/api/account/delete", { method: "GET" }),
    ENV,
  );
  assert.equal(getRes.status, 405);

  const noAuth = await handleDeleteAccount(
    new Request("https://mpyc-raceday.app/api/account/delete", { method: "POST" }),
    ENV,
  );
  assert.equal(noAuth.status, 401);
});

test("rejects invalid session tokens without calling admin delete", async () => {
  const calls = [];
  const fakeFetch = async (url, init) => {
    calls.push([String(url), init.method]);
    return new Response(JSON.stringify({ message: "invalid" }), { status: 401 });
  };
  const res = await handleDeleteAccount(
    new Request("https://mpyc-raceday.app/api/account/delete", {
      method: "POST",
      headers: { authorization: "Bearer bad-token" },
    }),
    ENV,
    fakeFetch,
  );
  assert.equal(res.status, 401);
  assert.equal(calls.length, 1);
  assert.equal(calls[0][0], "https://example.supabase.co/auth/v1/user");
});

test("verifies bearer token and deletes only that authenticated user", async () => {
  const uid = "11111111-2222-3333-4444-555555555555";
  const calls = [];
  const fakeFetch = async (url, init) => {
    calls.push({ url: String(url), method: init.method, headers: init.headers });
    if (init.method === "GET") {
      return new Response(JSON.stringify({ id: uid, email: "member@example.com" }), {
        status: 200,
      });
    }
    return new Response(JSON.stringify({}), { status: 200 });
  };
  const res = await handleDeleteAccount(
    new Request("https://mpyc-raceday.app/api/account/delete", {
      method: "POST",
      headers: { authorization: "Bearer valid-jwt" },
      body: JSON.stringify({ userId: "99999999-9999-9999-9999-999999999999" }),
    }),
    ENV,
    fakeFetch,
  );
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { deleted: true });
  assert.equal(calls.length, 2);
  assert.equal(calls[0].url, "https://example.supabase.co/auth/v1/user");
  assert.equal(calls[0].headers.authorization, "Bearer valid-jwt");
  assert.equal(
    calls[1].url,
    `https://example.supabase.co/auth/v1/admin/users/${uid}`,
  );
  assert.equal(calls[1].method, "DELETE");
  assert.equal(calls[1].headers.authorization, "Bearer sb_secret_test");
});

test("fails closed when service role secret is missing", async () => {
  const res = await handleDeleteAccount(
    new Request("https://mpyc-raceday.app/api/account/delete", {
      method: "POST",
      headers: { authorization: "Bearer valid-jwt" },
    }),
    { SUPABASE_URL: ENV.SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY: ENV.SUPABASE_PUBLISHABLE_KEY },
  );
  assert.equal(res.status, 503);
});

test("reports failure, not success, when the admin delete is refused", async () => {
  const fakeFetch = async (_url, init) =>
    init.method === "GET"
      ? new Response(JSON.stringify({ id: "11111111-2222-3333-4444-555555555555" }), { status: 200 })
      : new Response(JSON.stringify({ msg: "Database error deleting user" }), { status: 500 });
  const res = await handleDeleteAccount(
    new Request("https://mpyc-raceday.app/api/account/delete", {
      method: "POST",
      headers: { authorization: "Bearer valid-jwt" },
    }),
    ENV,
    fakeFetch,
  );
  assert.equal(res.status, 502);
  assert.notEqual((await res.json()).deleted, true);
});

test("never calls admin delete when the verified user id is malformed", async () => {
  const calls = [];
  const fakeFetch = async (url, init) => {
    calls.push(init.method);
    return new Response(JSON.stringify({ id: "../../admin/users" }), { status: 200 });
  };
  const res = await handleDeleteAccount(
    new Request("https://mpyc-raceday.app/api/account/delete", {
      method: "POST",
      headers: { authorization: "Bearer valid-jwt" },
    }),
    ENV,
    fakeFetch,
  );
  assert.equal(res.status, 401);
  assert.deepEqual(calls, ["GET"]);
});
