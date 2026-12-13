// MPYC RaceDay trial Worker.
// Entry requests and API routes reach the Worker. Other assets bypass it.
import { entryResponse } from "./entry.js";

import { fetchAllStations, pickPrimary } from "./weather.js";
import { handleDispatch, scheduledPush } from "./push.js";
import { handleDeleteAccount } from "./account.js";

const WEATHER_CACHE_SECONDS = 60;

function json(body, init = {}) {
  return new Response(JSON.stringify(body, null, 2), {
    ...init,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "access-control-allow-origin": "*",
      ...(init.headers || {}),
    },
  });
}

async function weather(request, env, ctx) {
  // Edge cache keyed on the URL: at most one upstream NOAA call per minute
  // per Cloudflare location, replacing the every-minute Cloud Scheduler job.
  const cache = caches.default;
  const cacheKey = new Request(new URL("/api/weather", request.url), { method: "GET" });
  const hit = await cache.match(cacheKey);
  if (hit) {
    const res = new Response(hit.body, hit);
    res.headers.set("x-cache", "HIT");
    return res;
  }
  const stations = await fetchAllStations(env);
  const res = json(
    { fetchedAt: new Date().toISOString(), primary: pickPrimary(stations), stations },
    { headers: { "cache-control": `public, max-age=${WEATHER_CACHE_SECONDS}`, "x-cache": "MISS" } },
  );
  ctx.waitUntil(cache.put(cacheKey, res.clone()));
  return res;
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") {
      return new Response(null, {
        headers: {
          "access-control-allow-origin": "*",
          "access-control-allow-methods": "GET, POST, OPTIONS",
          "access-control-allow-headers": "content-type, authorization",
        },
      });
    }
    if (url.pathname === "/" || url.pathname === "/index.html") {
      return entryResponse(request, env);
    }
    switch (url.pathname) {
      case "/api/race": {
        if (request.method !== "GET") return new Response(null, {status:405});
        const headers = {"cache-control":"no-store"};
        try {
          const response = await fetch(new URL("/rest/v1/rpc/public_race_display", env.SUPABASE_URL), {
            method: "POST", body: "{}",
            headers: {apikey: env.SUPABASE_PUBLISHABLE_KEY, "Content-Type":"application/json"},
            signal: AbortSignal.timeout(6000),
          });
          if (response.status === 204) return json(null, {headers});
          if (response.ok) return json(await response.json(), {headers});
        } catch {
          // Fail closed. Never substitute the authenticated position feed.
        }
        return json(null, {status:503, headers});
      }
      case "/api/replays": {
        if (request.method !== "GET") return new Response(null, {status: 405});
        const headers = {"cache-control": "no-store"};
        const id = url.searchParams.get("race");
        if (id !== null && !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(id)) {
          return json(null, {status: 400, headers});
        }
        try {
          const response = await fetch(new URL("/rest/v1/rpc/public_race_replays", env.SUPABASE_URL), {
            method: "POST",
            body: JSON.stringify(id === null ? {} : {p_event: id}),
            headers: {apikey: env.SUPABASE_PUBLISHABLE_KEY, "Content-Type": "application/json"},
            signal: AbortSignal.timeout(8000),
          });
          if (response.ok) {
            const data = response.status === 204 ? null : await response.json();
            return json(data, {status: data == null && id !== null ? 404 : 200, headers});
          }
        } catch {
          // The public snapshot is the only source for this endpoint.
        }
        return json(null, {status: 503, headers});
      }
      case "/api/account/delete":
        return handleDeleteAccount(request, env);
      case "/api/health":
        return json({
          ok: true,
          worker: env.WORKER_NAME ?? "mpyc-raceday-trial",
          colo: request.cf?.colo ?? null,
          supabaseUrl: env.SUPABASE_URL,
          time: new Date().toISOString(),
        });
      case "/api/health/supabase": {
        // Probe the configured project with the same public key as the app.
        // Never return provider settings, credentials or member records.
        let ok = false;
        try {
          const result = await fetch(new URL("/auth/v1/settings", env.SUPABASE_URL), {
            headers: { apikey: env.SUPABASE_PUBLISHABLE_KEY },
            signal: AbortSignal.timeout(4000),
          });
          ok = result.ok && !!(await result.json()).external;
        } catch {
          // Keep upstream errors out of the public response.
        }
        return json({ ok }, {
          status: ok ? 200 : 503,
          headers: { "cache-control": "public, max-age=30" },
        });
      }
      case "/api/push/dispatch":
        return handleDispatch(request, env, ctx, json);
      case "/api/weather":
        if (env.CLUB_SLUG && env.CLUB_SLUG !== "mpyc") return json({ stations: [] });
        return weather(request, env, ctx);
      default:
        return json({ error: "Not found" }, { status: 404 });
    }
  },
  async scheduled(controller, env, ctx) {
    ctx.waitUntil(scheduledPush(controller, env).catch((e) => console.error("push cron", e.message)));
  },
};
