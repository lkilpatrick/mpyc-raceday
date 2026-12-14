// Weather history. The one-minute cron calls recordWeather(); every
// LOG_EVERY_MINUTES (or ACTIVE_LOG_EVERY_MINUTES while a race is on) it
// fetches every configured station, upserts the latest reading per station
// into weather_current, and appends the primary station's reading to
// weather_entries (source 'station'), linked to the race in progress if
// there is one. The app's weather log, history and analytics read those.
//
// Needs SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY; a no-op without them.

import { fetchAllStations, pickPrimary } from "./weather.js";

export const LOG_EVERY_MINUTES = 10;
export const ACTIVE_LOG_EVERY_MINUTES = 5;
const ACTIVE_SESSIONS = ["checkin_open", "start_pending", "running", "scoring"];
const IN_HG_TO_MB = 33.8639;

const DIRS = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"];
export const dirLabel = (deg) =>
  deg === null || deg === undefined ? null : DIRS[Math.round((((deg % 360) + 360) % 360) / 22.5) % 16];

const num = (v) => (typeof v === "number" && Number.isFinite(v) ? v : null);

export function weatherLogConfigured(env) {
  return Boolean(env.SUPABASE_URL && env.SUPABASE_SERVICE_ROLE_KEY);
}

/// Whether this cron minute should log. Runs on minute 0 of each interval.
export function isLogMinute(date, activeRace) {
  const every = activeRace ? ACTIVE_LOG_EVERY_MINUTES : LOG_EVERY_MINUTES;
  return date.getUTCMinutes() % every === 0;
}

/// weather_current rows (one per station) from fetchAllStations() output.
export function currentRows(clubId, stations, fetchedAt) {
  return stations
    .filter((s) => s && s.stationId)
    .map((s) => ({
      club_id: clubId,
      station_id: s.stationId,
      station_name: s.station?.name ?? "",
      station_type: s.stationType ?? s.station?.type ?? null,
      station_lat: num(s.station?.lat),
      station_lon: num(s.station?.lon),
      is_primary: Boolean(s.station?.isPrimary),
      dir_deg: s.error ? null : num(s.dirDeg),
      speed_kts: s.error ? null : num(s.speedKts),
      gust_kts: s.error ? null : num(s.gustKts),
      temp_f: num(s.tempF),
      water_temp_f: num(s.waterTempF),
      humidity: num(s.humidity),
      pressure_inhg: num(s.pressureInHg),
      text_description: s.textDescription ?? null,
      source: s.source ?? "unknown",
      error: s.error ?? null,
      observed_at: s.observedAt ?? null,
      fetched_at: fetchedAt,
    }));
}

/// The weather_entries row for the primary reading, or null if none.
export function primaryEntry(clubId, primary, { eventId = null, waterTempF = null } = {}) {
  if (!primary || primary.error) return null;
  const pressure = num(primary.pressureInHg);
  const label = primary.station?.name ? `${primary.station.name} (${primary.stationId})` : primary.stationId;
  return {
    club_id: clubId,
    event_id: eventId,
    observed_at: primary.observedAt ?? new Date().toISOString(),
    source: "station",
    tag: "routine",
    wind_speed_kts: num(primary.speedKts),
    wind_gust_kts: num(primary.gustKts),
    wind_direction_deg: num(primary.dirDeg),
    wind_direction_label: dirLabel(num(primary.dirDeg)),
    temperature_f: num(primary.tempF),
    humidity: num(primary.humidity),
    pressure_mb: pressure !== null ? Math.round(pressure * IN_HG_TO_MB * 10) / 10 : null,
    forecast_summary: primary.textDescription ?? null,
    notes: `Auto: ${label}${waterTempF !== null ? ` · water ${waterTempF}°F` : ""}`,
  };
}

function rest(env, fetchImpl) {
  const headers = {
    apikey: env.SUPABASE_SERVICE_ROLE_KEY,
    authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
    "content-type": "application/json",
  };
  return async (path, init = {}) => {
    const res = await fetchImpl(new URL(`/rest/v1/${path}`, env.SUPABASE_URL), {
      ...init,
      headers: { ...headers, ...(init.headers || {}) },
      signal: AbortSignal.timeout(5000),
    });
    if (!res.ok) throw new Error(`Supabase ${path.split("?")[0]} failed (${res.status})`);
    const text = await res.text();
    return text ? JSON.parse(text) : null;
  };
}

/// Cron entry point. Returns a summary (counts only).
export async function recordWeather(env, {
  now = new Date(),
  fetchImpl = fetch,
  fetchStations = fetchAllStations,
  force = false,
} = {}) {
  if (!weatherLogConfigured(env)) return { configured: false, logged: false };
  const db = rest(env, fetchImpl);
  const slug = encodeURIComponent(env.CLUB_SLUG || "mpyc");
  const clubs = await db(`clubs?select=id&slug=eq.${slug}&limit=1`);
  const clubId = clubs?.[0]?.id;
  if (!clubId) return { configured: true, logged: false, reason: "no club" };

  const active = await db(
    `race_events?select=id&club_id=eq.${clubId}&is_demo=eq.false` +
      `&session_status=in.(${ACTIVE_SESSIONS.join(",")})&order=event_date.desc&limit=1`,
  );
  const eventId = active?.[0]?.id ?? null;
  if (!force && !isLogMinute(now, Boolean(eventId))) {
    return { configured: true, logged: false, reason: "not a log minute" };
  }

  const settings = await db(`club_settings?select=value&club_id=eq.${clubId}&key=eq.weather&limit=1`);
  const stations = await fetchStations(env, settings?.[0]?.value ?? null);
  const fetchedAt = now.toISOString();
  const rows = currentRows(clubId, stations, fetchedAt);
  if (rows.length) {
    await db("weather_current?on_conflict=club_id,station_id", {
      method: "POST",
      headers: { prefer: "resolution=merge-duplicates,return=minimal" },
      body: JSON.stringify(rows),
    });
  }
  const water = stations.find((s) => !s.error && num(s.waterTempF) !== null);
  const entry = primaryEntry(clubId, pickPrimary(stations), {
    eventId,
    waterTempF: water ? num(water.waterTempF) : null,
  });
  if (entry) {
    await db("weather_entries", {
      method: "POST",
      headers: { prefer: "return=minimal" },
      body: JSON.stringify(entry),
    });
  }
  return {
    configured: true,
    logged: Boolean(entry),
    stations: rows.length,
    failedStations: rows.filter((r) => r.error).length,
    primary: entry ? pickPrimary(stations)?.stationId : null,
    eventLinked: Boolean(eventId),
  };
}
