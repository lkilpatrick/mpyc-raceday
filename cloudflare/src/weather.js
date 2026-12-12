// Port of the NWS + NOAA CO-OPS part of functions/src/index.js
// (doWeatherFetch / refreshWeather). Same station list and normalisation,
// but returns JSON instead of writing Firestore docs. Ambient and Weather
// Underground scraping are left out of the trial.

const NOAA_BASE_URL = "https://api.weather.gov";
const COOPS_BASE_URL = "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter";
const NOAA_USER_AGENT = "MPYCRaceDay/1.0 (contact@mpyc.org)";
const MS_TO_KTS = 1.94384;

export const NWS_STATIONS = [
  { id: "KMRY", name: "Monterey Regional Airport", lat: 36.59047, lon: -121.84875, distanceMi: 2.7, type: "nws" },
  { id: "KOAR", name: "Marina Municipal / Fort Ord", lat: 36.68, lon: -121.77, distanceMi: 8.8, type: "nws" },
];

export const COOPS_STATIONS = [
  { id: "9413450", name: "Monterey Harbor (NOAA Tide)", lat: 36.60889, lon: -121.89139, distanceMi: 0.0, type: "coops" },
];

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
    station: cfg,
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
    station: cfg,
    error: null,
  };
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

export async function fetchAllStations() {
  const jobs = [
    ...NWS_STATIONS.map((cfg) => [cfg, fetchNws]),
    ...COOPS_STATIONS.map((cfg) => [cfg, fetchCoops]),
  ];
  const results = await Promise.allSettled(jobs.map(([cfg, fn]) => fn(cfg)));
  return results.map((r, i) => r.status === "fulfilled"
    ? r.value
    : { stationId: jobs[i][0].id, station: jobs[i][0], error: String(r.reason?.message || r.reason) });
}
