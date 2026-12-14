// Port of functions/src/index.js doWeatherFetch: MPYC's own Ambient
// station (primary), NWS, NOAA CO-OPS and Weather Underground PWS. Same
// stations and normalisation, but returns JSON instead of writing
// Firestore docs. Ambient REST keys come from Worker secrets
// AMBIENT_APP_KEY / AMBIENT_API_KEY; without them the public dashboard is
// read, as the Cloud Function did.

const NOAA_BASE_URL = "https://api.weather.gov";
const COOPS_BASE_URL = "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter";
const NOAA_USER_AGENT = "RaceDayWeather/1.0 (https://raceday.app)";
const MS_TO_KTS = 1.94384;

const AMBIENT_DASHBOARD_ID = "c9abd46f417ec863a55314fa860ddec2";
// Weather.com's public frontend key, as used by wunderground.com pages.
const WU_API_BASE = "https://api.weather.com/v2/pws/observations/current";
const WU_PUBLIC_KEY = "6532d6454b8aa370768e63d6ba5a832e";

export const AMBIENT_STATIONS = [
  { id: "MPYC_AMBIENT", name: "MPYC Weather Station", lat: 36.602151, lon: -121.889857, distanceMi: 0.0, isPrimary: true, type: "ambient", dashboardId: AMBIENT_DASHBOARD_ID },
];

export const NWS_STATIONS = [
  { id: "KMRY", name: "Monterey Regional Airport", lat: 36.59047, lon: -121.84875, distanceMi: 2.7, isPrimary: false, type: "nws" },
  { id: "KOAR", name: "Marina Municipal / Fort Ord", lat: 36.68, lon: -121.77, distanceMi: 8.8, isPrimary: false, type: "nws" },
];

export const COOPS_STATIONS = [
  { id: "9413450", name: "Monterey Harbor (NOAA Tide)", lat: 36.60889, lon: -121.89139, distanceMi: 0.0, isPrimary: false, type: "coops" },
];

export const WU_STATIONS = [
  { id: "KCAMONTE115", name: "MPYC", lat: 36.601, lon: -121.891, distanceMi: 0.6 },
  { id: "KCAMONTE140", name: "Vorticity / Old Town", lat: 36.600, lon: -121.894, distanceMi: 0.7 },
  { id: "KCAPACIF27", name: "Lovers Point", lat: 36.626, lon: -121.916, distanceMi: 1.8 },
  { id: "KCASEASI10", name: "Sand City", lat: 36.621, lon: -121.849, distanceMi: 2.4 },
  { id: "KCAMONTE4", name: "Monte Vista", lat: 36.588, lon: -121.870, distanceMi: 2.2 },
  { id: "KCAPACIF126", name: "Asilomar / Pacific Grove", lat: 36.622, lon: -121.937, distanceMi: 2.8 },
  { id: "KCASEASI29", name: "Seaside High School", lat: 36.624, lon: -121.847, distanceMi: 3.0 },
  { id: "KCACARME151", name: "Hudson Meadow / Pt. Lobos", lat: 36.522, lon: -121.945, distanceMi: 6.5 },
].map((s) => ({ ...s, isPrimary: false, type: "wunderground" }));

const stationInfo = (cfg) => ({
  name: cfg.name, id: cfg.id, lat: cfg.lat, lon: cfg.lon,
  distanceMi: cfg.distanceMi, isPrimary: cfg.isPrimary || false, type: cfg.type,
});

const round = (v, places) => {
  const f = 10 ** places;
  return Math.round(v * f) / f;
};

function toMs(valueObj) {
  if (!valueObj || valueObj.value === null || valueObj.value === undefined) return null;
  const unit = (valueObj.unitCode || "").toLowerCase();
  if (unit.includes("km_h") || unit.includes("km/h")) return valueObj.value / 3.6;
  if (unit.includes("mi_h") || unit.includes("mph")) return valueObj.value * 0.44704;
  return valueObj.value;
}

function isoOrNow(ts) {
  const dt = ts ? new Date(ts) : null;
  return dt && !isNaN(dt.getTime()) ? dt.toISOString() : new Date().toISOString();
}

export function normalizeNws(obs, cfg) {
  const windMs = toMs(obs.windSpeed) ?? 0;
  const gustMs = toMs(obs.windGust);
  const tempC = obs.temperature?.value ?? null;
  const humidity = obs.relativeHumidity?.value ?? null;
  const pressurePa = obs.barometricPressure?.value ?? null;
  const speedKts = round(windMs * MS_TO_KTS, 2);
  const gustKts = gustMs !== null ? round(gustMs * MS_TO_KTS, 2) : null;
  return {
    stationId: cfg.id,
    dirDeg: Math.round(obs.windDirection?.value ?? 0),
    speedKts,
    speedMph: round(speedKts * 1.15078, 2),
    gustKts,
    gustMph: gustKts !== null ? round(gustKts * 1.15078, 2) : null,
    tempF: tempC !== null ? round(tempC * 9 / 5 + 32, 1) : null,
    humidity: humidity !== null ? Math.round(humidity) : null,
    pressureInHg: pressurePa !== null ? round(pressurePa / 100 * 0.02953, 2) : null,
    waterTempF: null,
    textDescription: obs.textDescription || null,
    observedAt: isoOrNow(obs.timestamp),
    source: "noaa",
    stationType: "nws",
    station: stationInfo(cfg),
    error: null,
  };
}

export function normalizeCoops(data, cfg) {
  const water = data.water_temperature;
  const pressure = data.air_pressure;
  const waterTempF = water ? parseFloat(water.v) : null;
  const pressureMb = pressure ? parseFloat(pressure.v) : null;
  const ts = water?.t || pressure?.t;
  return {
    stationId: cfg.id,
    dirDeg: 0, speedKts: 0, speedMph: 0, gustKts: null, gustMph: null,
    tempF: null, humidity: null,
    pressureInHg: pressureMb !== null ? round(pressureMb * 0.02953, 2) : null,
    waterTempF,
    textDescription: waterTempF !== null ? `Water: ${waterTempF.toFixed(1)}°F` : null,
    observedAt: isoOrNow(ts ? ts.replace(" ", "T") + "Z" : null),
    source: "noaa",
    stationType: "coops",
    station: stationInfo(cfg),
    error: null,
  };
}

const dirLabel = (deg) => {
  const dirs = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"];
  return dirs[Math.round((deg % 360) / 22.5) % 16] || "";
};

export function normalizeAmbient(data, cfg) {
  const speedMph = data.windspeedmph ?? 0;
  const gustMph = data.windgustmph ?? null;
  const dirDeg = data.winddir ?? 0;
  const humidity = data.humidity ?? null;
  return {
    stationId: cfg.id,
    dirDeg: Math.round(dirDeg),
    speedMph,
    speedKts: round(speedMph / 1.15078, 2),
    gustMph,
    gustKts: gustMph !== null ? round(gustMph / 1.15078, 2) : null,
    tempF: data.tempf ?? null,
    humidity: humidity !== null ? Math.round(humidity) : null,
    pressureInHg: data.baromrelin ?? data.baromabsin ?? null,
    waterTempF: null,
    textDescription: `${cfg.name || "Club Station"} — ${speedMph} mph ${dirLabel(dirDeg)}`,
    observedAt: isoOrNow(data.dateutc),
    source: "ambient",
    stationType: "ambient",
    station: stationInfo(cfg),
    error: null,
  };
}

export function normalizeWu(obs, cfg) {
  const imperial = obs.imperial || {};
  const speedMph = imperial.windSpeed ?? 0;
  const gustMph = imperial.windGust ?? null;
  const humidity = obs.humidity ?? null;
  return {
    stationId: cfg.id,
    dirDeg: Math.round(obs.winddir ?? 0),
    speedMph,
    speedKts: round(speedMph / 1.15078, 2),
    gustMph,
    gustKts: gustMph !== null ? round(gustMph / 1.15078, 2) : null,
    tempF: imperial.temp ?? null,
    humidity: humidity !== null ? Math.round(humidity) : null,
    pressureInHg: imperial.pressure ?? null,
    waterTempF: null,
    textDescription: obs.neighborhood || null,
    observedAt: isoOrNow(obs.obsTimeUtc),
    source: "wunderground",
    stationType: "wunderground",
    station: { ...stationInfo(cfg), lat: obs.lat || cfg.lat, lon: obs.lon || cfg.lon },
    error: null,
  };
}

/// Pulls weather values out of the Ambient public dashboard HTML.
export function extractAmbientFromHtml(html) {
  const jsonPatterns = [
    /"lastData"\s*:\s*(\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\})/s,
    /lastData["']?\s*[:=]\s*(\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\})/s,
    /"deviceData"\s*:\s*(\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\})/s,
    /"currentConditions"\s*:\s*(\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\})/s,
  ];
  for (const pattern of jsonPatterns) {
    const m = html.match(pattern);
    if (!m) continue;
    try {
      const parsed = JSON.parse(m[1]);
      if (parsed.windspeedmph !== undefined || parsed.tempf !== undefined) return parsed;
    } catch { /* next pattern */ }
  }
  const extract = (patterns) => {
    for (const p of patterns) {
      const m = html.match(p);
      if (m) return parseFloat(m[1]);
    }
    return null;
  };
  const windspeedmph = extract([/windspeedmph["']?\s*[:=]\s*["']?([\d.]+)/i, /wind[_\s-]*speed["']?\s*[:=]\s*["']?([\d.]+)/i]);
  const tempf = extract([/tempf["']?\s*[:=]\s*["']?([\d.]+)/i]);
  const humidity = extract([/(?<!in)humidity["']?\s*[:=]\s*["']?([\d.]+)/i]);
  if (windspeedmph === null && tempf === null && humidity === null) return null;
  return {
    windspeedmph,
    windgustmph: extract([/windgustmph["']?\s*[:=]\s*["']?([\d.]+)/i]),
    winddir: extract([/winddir["']?\s*[:=]\s*["']?([\d.]+)/i]),
    tempf,
    humidity,
    baromrelin: extract([/baromrel(?:in)?["']?\s*[:=]\s*["']?([\d.]+)/i]),
    dateutc: Date.now(),
  };
}

async function fetchAmbient(cfg, env = {}) {
  if (env.AMBIENT_APP_KEY && env.AMBIENT_API_KEY) {
    const url = `https://rt.ambientweather.net/v1/devices?applicationKey=${env.AMBIENT_APP_KEY}&apiKey=${env.AMBIENT_API_KEY}`;
    const resp = await fetch(url, { headers: { Accept: "application/json" } });
    if (resp.ok) {
      const devices = await resp.json();
      if (Array.isArray(devices) && devices[0]?.lastData) {
        return normalizeAmbient(devices[0].lastData, cfg);
      }
    }
  }
  const headers = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36",
    Accept: "text/html,application/xhtml+xml",
  };
  for (const suffix of ["", "/tiles", "/share"]) {
    try {
      const resp = await fetch(`https://ambientweather.net/dashboard/${cfg.dashboardId}${suffix}`, { headers });
      if (!resp.ok) continue;
      const data = extractAmbientFromHtml(await resp.text());
      if (data) return normalizeAmbient(data, cfg);
    } catch { /* next url */ }
  }
  throw new Error("All AmbientWeather fetch strategies failed");
}

async function fetchWu(cfg) {
  const resp = await fetch(
    `${WU_API_BASE}?stationId=${cfg.id}&format=json&units=e&apiKey=${WU_PUBLIC_KEY}`,
    { headers: { "User-Agent": "Mozilla/5.0" } },
  );
  if (resp.status === 204) throw new Error(`Station ${cfg.id} offline (no recent data)`);
  if (!resp.ok) throw new Error(`WU API ${resp.status} for ${cfg.id}`);
  const obs = (await resp.json())?.observations?.[0];
  if (!obs) throw new Error(`No WU observations for ${cfg.id}`);
  return normalizeWu(obs, cfg);
}

async function fetchNws(cfg) {
  const resp = await fetch(`${NOAA_BASE_URL}/stations/${cfg.id}/observations/latest`, {
    headers: { "User-Agent": NOAA_USER_AGENT, Accept: "application/geo+json" },
  });
  if (!resp.ok) throw new Error(`NWS API ${resp.status}`);
  const obs = (await resp.json())?.properties;
  if (!obs) throw new Error("No observation properties");
  return normalizeNws(obs, cfg);
}

async function fetchCoops(cfg) {
  const data = {};
  await Promise.all(["water_temperature", "air_pressure"].map(async (product) => {
    const url = `${COOPS_BASE_URL}?date=latest&station=${cfg.id}&product=${product}` +
      "&units=english&time_zone=gmt&format=json";
    const resp = await fetch(url);
    if (!resp.ok) return;
    const row = (await resp.json())?.data?.[0];
    if (row) data[product] = row;
  }));
  if (!data.water_temperature && !data.air_pressure) throw new Error("No CO-OPS data available");
  return normalizeCoops(data, cfg);
}

function parseIdList(val) {
  if (!val) return [];
  if (Array.isArray(val)) return val.map((v) => String(v).trim()).filter(Boolean);
  return String(val)
    .split(/[\s,;]+/)
    .map((s) => s.trim())
    .filter(Boolean);
}

function normalizeStationList(raw, type, defaults = {}) {
  if (!raw) return [];
  if (Array.isArray(raw) && raw.every((x) => x && typeof x === "object")) {
    return raw
      .filter((x) => x.id || x.dashboardId)
      .map((x, idx) => ({
        id: String(x.id || `${type.toUpperCase()}_${idx + 1}`).trim(),
        name: String(x.name || x.id || defaults.name || "Station").trim(),
        lat: Number.isFinite(Number(x.lat)) ? Number(x.lat) : null,
        lon: Number.isFinite(Number(x.lon)) ? Number(x.lon) : null,
        distanceMi: Number.isFinite(Number(x.distanceMi)) ? Number(x.distanceMi) : 0,
        isPrimary: Boolean(x.isPrimary ?? defaults.isPrimary ?? false),
        type,
        ...(x.dashboardId ? { dashboardId: String(x.dashboardId).trim() } : {}),
      }));
  }
  return parseIdList(raw).map((id) => ({
    id,
    name: defaults.name ? `${defaults.name} (${id})` : id,
    lat: null,
    lon: null,
    distanceMi: 0,
    isPrimary: Boolean(defaults.isPrimary ?? false),
    type,
  }));
}

function stationsFromFlat(cfg) {
  if (!cfg || typeof cfg !== "object") return null;
  if (Array.isArray(cfg.stations) && cfg.stations.length > 0) {
    const byType = (t) => cfg.stations.filter((s) => s && String(s.type || "").toLowerCase() === t);
    const ambient = normalizeStationList(byType("ambient"), "ambient", { name: "Club Weather Station" });
    const nws = normalizeStationList(byType("nws"), "nws");
    const coops = normalizeStationList(byType("coops"), "coops", { name: "NOAA Tide" });
    const wu = normalizeStationList(byType("wunderground"), "wunderground");
    if (ambient.length || nws.length || coops.length || wu.length) {
      return { ambient, nws, coops, wu };
    }
  }
  const ambient = [];
  if (cfg.ambient) {
    ambient.push(...normalizeStationList(cfg.ambient, "ambient", { isPrimary: true, name: "Club Weather Station" }));
  } else if (cfg.ambientDashboardId && String(cfg.ambientDashboardId).trim()) {
    ambient.push({
      id: String(cfg.ambientStationId || "CLUB_AMBIENT").trim(),
      name: String(cfg.ambientStationName || "Club Weather Station").trim(),
      lat: Number.isFinite(Number(cfg.lat)) ? Number(cfg.lat) : null,
      lon: Number.isFinite(Number(cfg.lon)) ? Number(cfg.lon) : null,
      distanceMi: 0,
      isPrimary: true,
      type: "ambient",
      dashboardId: String(cfg.ambientDashboardId).trim(),
    });
  }
  const nws = normalizeStationList(cfg.nws ?? cfg.nwsStations, "nws");
  const coops = normalizeStationList(cfg.coops ?? cfg.coopsStationId ?? cfg.coopsStations, "coops", { name: "NOAA Tide" });
  const wu = normalizeStationList(cfg.wu ?? cfg.wuStations, "wunderground");
  if (!ambient.length && !nws.length && !coops.length && !wu.length) return null;
  return { ambient, nws, coops, wu };
}

/// Resolves weather stations from (1) club_settings.weather, (2) Worker env
/// WEATHER_STATIONS_JSON, or (3) MPYC defaults when CLUB_SLUG is unset or "mpyc".
export function resolveStationConfig(env = {}, clubWeatherSettings = null) {
  const fromSettings = stationsFromFlat(clubWeatherSettings);
  if (fromSettings) return fromSettings;

  if (env.WEATHER_STATIONS_JSON) {
    try {
      const parsed = JSON.parse(env.WEATHER_STATIONS_JSON);
      const fromEnv = stationsFromFlat(parsed);
      if (fromEnv) return fromEnv;
    } catch {
      // Ignore malformed WEATHER_STATIONS_JSON and fall through safely.
    }
  }

  if (!env.CLUB_SLUG || env.CLUB_SLUG === "mpyc") {
    return {
      ambient: AMBIENT_STATIONS,
      nws: NWS_STATIONS,
      coops: COOPS_STATIONS,
      wu: WU_STATIONS,
    };
  }
  return { ambient: [], nws: [], coops: [], wu: [] };
}

/// Primary reading: club's primary/Ambient station first, then NWS/airport,
/// then Weather Underground, preserving MPYC fallback order.
export function pickPrimary(stations) {
  const valid = stations.filter((s) => s && !s.error);
  const ok = (id) => valid.find((s) => s.stationId === id);
  for (const id of ["MPYC_AMBIENT", "KMRY", "KOAR", ...WU_STATIONS.map((s) => s.id)]) {
    const hit = ok(id);
    if (hit) return hit;
  }
  return (
    valid.find((s) => s.station?.isPrimary && s.stationType !== "coops") ||
    valid.find((s) => s.stationType === "ambient") ||
    valid.find((s) => s.stationType === "nws") ||
    valid.find((s) => s.stationType === "wunderground") ||
    null
  );
}

export async function fetchAllStations(env = {}, clubWeatherSettings = null) {
  const { ambient, nws, coops, wu } = resolveStationConfig(env, clubWeatherSettings);
  const jobs = [
    ...ambient.map((cfg) => [cfg, (c) => fetchAmbient(c, env)]),
    ...nws.map((cfg) => [cfg, fetchNws]),
    ...coops.map((cfg) => [cfg, fetchCoops]),
    ...wu.map((cfg) => [cfg, fetchWu]),
  ];
  if (!jobs.length) return [];
  const fetchedAt = new Date().toISOString();
  const results = await Promise.allSettled(jobs.map(([cfg, fn]) => fn(cfg)));
  return results.map((r, i) => {
    const cfg = jobs[i][0];
    return r.status === "fulfilled"
      ? { ...r.value, fetchedAt }
      : {
        stationId: cfg.id,
        station: stationInfo(cfg),
        stationType: cfg.type,
        source: cfg.type === "ambient" ? "ambient" : cfg.type === "nws" || cfg.type === "coops" ? "noaa" : cfg.type,
        fetchedAt,
        error: String(r.reason?.message || r.reason),
      };
  });
}
