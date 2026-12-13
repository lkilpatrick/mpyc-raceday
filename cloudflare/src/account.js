// Self-service account deletion endpoint required by Apple App Store
// (Guideline 5.1.1(v)) and Google Play Data Deletion policy.
//
// Security: never trusts a client-supplied user ID. Verifies the caller's
// Supabase access token via /auth/v1/user, then deletes only that exact user
// via the Supabase Admin API using SUPABASE_SERVICE_ROLE_KEY.

const NO_STORE = {
  "content-type": "application/json; charset=utf-8",
  "access-control-allow-origin": "*",
  "cache-control": "no-store",
};

function reply(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: NO_STORE });
}

export async function handleDeleteAccount(request, env, fetcher = fetch) {
  if (request.method !== "POST") {
    return new Response(null, { status: 405, headers: NO_STORE });
  }
  if (!env.SUPABASE_URL || !env.SUPABASE_PUBLISHABLE_KEY || !env.SUPABASE_SERVICE_ROLE_KEY) {
    return reply({ error: "Account deletion is not configured" }, 503);
  }

  const authHeader = request.headers.get("authorization") || "";
  const match = authHeader.match(/^Bearer\s+(\S+)$/i);
  if (!match) {
    return reply({ error: "Authorization required" }, 401);
  }
  const token = match[1];

  let userId = null;
  try {
    const verifyRes = await fetcher(new URL("/auth/v1/user", env.SUPABASE_URL), {
      method: "GET",
      headers: {
        apikey: env.SUPABASE_PUBLISHABLE_KEY,
        authorization: `Bearer ${token}`,
      },
      signal: AbortSignal.timeout(8000),
    });
    if (!verifyRes.ok) {
      return reply({ error: "Invalid or expired session" }, 401);
    }
    const user = await verifyRes.json();
    if (typeof user?.id === "string" && /^[0-9a-f-]{36}$/i.test(user.id)) {
      userId = user.id;
    }
  } catch {
    return reply({ error: "Could not verify session" }, 503);
  }

  if (!userId) {
    return reply({ error: "Invalid user session" }, 401);
  }

  try {
    const deleteRes = await fetcher(
      new URL(`/auth/v1/admin/users/${encodeURIComponent(userId)}`, env.SUPABASE_URL),
      {
        method: "DELETE",
        headers: {
          apikey: env.SUPABASE_SERVICE_ROLE_KEY,
          authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
        },
        signal: AbortSignal.timeout(10000),
      },
    );
    if (!deleteRes.ok && deleteRes.status !== 404) {
      return reply({ error: "Could not delete account" }, 502);
    }
  } catch {
    return reply({ error: "Account deletion request failed" }, 503);
  }

  return reply({ deleted: true }, 200);
}
