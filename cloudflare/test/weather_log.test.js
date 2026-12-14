import { test } from "node:test";
import assert from "node:assert/strict";
import {
  currentRows, primaryEntry, isLogMinute, dirLabel, recordWeather,
} from "../src/weather_log.js";

const CLUB = "11111111-1111-1111-1111-111111111111";
const kmry = {
  stationId: "KMRY", dirDeg: 290, speedKts: 12.4, gustKts: 18, tempF: 58.1,
  humidity: 72, pressureInHg: 30.01, waterTempF: null, textDescription: "Clear",
  observedAt: "2026-12-13T20:00:00.000Z", source: "noaa", stationType: "nws",
  station: { id: "KMRY", name: "Monterey Regional Airport", lat: 36.59, lon: -121.85, isPrimary: false, type: "nws" },
  error: null,
};
const ambientDown = {
  stationId: "MPYC_AMBIENT", source: "ambient", stationType: "ambient",
  station: { id: "MPYC_AMBIENT", name: "MPYC Weather Station", isPrimary: true, type: "ambient" },
  error: "Ambient dashboard returned 403",
};
const tide = {
  stationId: "9413450", dirDeg: 0, speedKts: 0, waterTempF: 56.3, pressureInHg: 30,
  observedAt: "2026-12-13T19:54:00.000Z", source: "noaa", stationType: "coops",
  station: { id: "9413450", name: "Monterey Harbor (NOAA Tide)", isPrimary: false, type: "coops" },
  error: null,
};

test("dirLabel maps degrees to 16 compass points", () => {
  assert.equal(dirLabel(0), "N");
  assert.equal(dirLabel(290), "WNW");
  assert.equal(dirLabel(359), "N");
  assert.equal(dirLabel(null), null);
});

test("isLogMinute logs every 10 minutes, every 5 during a race", () => {
  assert.equal(isLogMinute(new Date("2026-12-13T20:10:00Z"), false), true);
  assert.equal(isLogMinute(new Date("2026-12-13T20:15:00Z"), false), false);
  assert.equal(isLogMinute(new Date("2026-12-13T20:15:00Z"), true), true);
  assert.equal(isLogMinute(new Date("2026-12-13T20:17:00Z"), true), false);
});

test("currentRows keeps failed stations with their error and no wind", () => {
  const rows = currentRows(CLUB, [kmry, ambientDown], "2026-12-13T20:00:30.000Z");
  assert.equal(rows.length, 2);
  assert.equal(rows[0].speed_kts, 12.4);
  assert.equal(rows[1].station_id, "MPYC_AMBIENT");
  assert.equal(rows[1].is_primary, true);
  assert.equal(rows[1].speed_kts, null);
  assert.match(rows[1].error, /403/);
});

test("primaryEntry converts pressure and labels the station", () => {
  const e = primaryEntry(CLUB, kmry, { eventId: "e1", waterTempF: 56.3 });
  assert.equal(e.source, "station");
  assert.equal(e.event_id, "e1");
  assert.equal(e.wind_direction_label, "WNW");
  assert.equal(e.pressure_mb, 1016.3);
  assert.equal(e.notes, "Auto: Monterey Regional Airport (KMRY) · water 56.3°F");
  assert.equal(primaryEntry(CLUB, ambientDown), null);
  assert.equal(primaryEntry(CLUB, null), null);
});

function fakeSupabase({ activeEvent = null } = {}) {
  const calls = [];
  const fetchImpl = async (url, init = {}) => {
    const u = new URL(url);
    calls.push({ path: u.pathname + u.search, method: init.method || "GET", body: init.body ? JSON.parse(init.body) : null });
    const p = u.pathname;
    let body = "";
    if (p.endsWith("/clubs")) body = JSON.stringify([{ id: CLUB }]);
    else if (p.endsWith("/race_events")) body = JSON.stringify(activeEvent ? [{ id: activeEvent }] : []);
    else if (p.endsWith("/club_settings")) body = JSON.stringify([]);
    return new Response(body, { status: init.method === "POST" ? 201 : 200 });
  };
  return { calls, fetchImpl };
}

const env = { SUPABASE_URL: "https://example.supabase.co", SUPABASE_SERVICE_ROLE_KEY: "service", CLUB_SLUG: "mpyc" };
const stations = async () => [ambientDown, kmry, tide];

test("recordWeather is a no-op without the service role key", async () => {
  assert.deepEqual(await recordWeather({}, { fetchImpl: () => assert.fail("fetched") }), { configured: false, logged: false });
});

test("recordWeather skips off-interval minutes", async () => {
  const { calls, fetchImpl } = fakeSupabase();
  const r = await recordWeather(env, { now: new Date("2026-12-13T20:03:00Z"), fetchImpl, fetchStations: stations });
  assert.equal(r.logged, false);
  assert.equal(calls.filter((c) => c.method === "POST").length, 0);
});

test("recordWeather upserts all stations and logs the fallback primary, linked to the active race", async () => {
  const { calls, fetchImpl } = fakeSupabase({ activeEvent: "ev-1" });
  const r = await recordWeather(env, { now: new Date("2026-12-13T20:05:00Z"), fetchImpl, fetchStations: stations });
  assert.deepEqual(r, { configured: true, logged: true, stations: 3, failedStations: 1, primary: "KMRY", eventLinked: true });
  const upsert = calls.find((c) => c.path.startsWith("/rest/v1/weather_current"));
  assert.match(upsert.path, /on_conflict=club_id,station_id/);
  assert.equal(upsert.body.length, 3);
  const entry = calls.find((c) => c.path === "/rest/v1/weather_entries").body;
  assert.equal(entry.event_id, "ev-1");
  assert.equal(entry.wind_speed_kts, 12.4);
  assert.match(entry.notes, /water 56.3/);
  const ev = calls.find((c) => c.path.startsWith("/rest/v1/race_events"));
  assert.match(decodeURIComponent(ev.path), /is_demo=eq.false/);
});
