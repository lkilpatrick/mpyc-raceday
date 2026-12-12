import { test } from "node:test";
import assert from "node:assert/strict";
import { normalizeNws, normalizeCoops, NWS_STATIONS, COOPS_STATIONS } from "../src/weather.js";

test("normalizeNws converts km/h, Celsius and Pa", () => {
  const out = normalizeNws({
    windSpeed: { value: 18.52, unitCode: "wmoUnit:km_h-1" },
    windGust: { value: null },
    windDirection: { value: 275.4 },
    temperature: { value: 15 },
    relativeHumidity: { value: 80.6 },
    barometricPressure: { value: 101600 },
    timestamp: "2026-12-12T17:00:00+00:00",
    textDescription: "Clear",
  }, NWS_STATIONS[0]);
  assert.equal(out.speedKts, 10);
  assert.equal(out.gustKts, null);
  assert.equal(out.dirDeg, 275);
  assert.equal(out.tempF, 59);
  assert.equal(out.humidity, 81);
  assert.equal(out.pressureInHg, 30);
  assert.equal(out.observedAt, "2026-12-12T17:00:00.000Z");
});

test("normalizeCoops reads water temp and mbar pressure", () => {
  const out = normalizeCoops({
    water_temperature: { t: "2026-12-12 16:54", v: "56.3" },
    air_pressure: { t: "2026-12-12 16:54", v: "1016.0" },
  }, COOPS_STATIONS[0]);
  assert.equal(out.waterTempF, 56.3);
  assert.equal(out.pressureInHg, 30);
  assert.equal(out.textDescription, "Water: 56.3°F");
  assert.equal(out.observedAt, "2026-12-12T16:54:00.000Z");
});

import { normalizeAmbient, normalizeWu, extractAmbientFromHtml, pickPrimary, AMBIENT_STATIONS, WU_STATIONS } from "../src/weather.js";

test("normalizeAmbient converts mph and marks the MPYC station primary", () => {
  const out = normalizeAmbient({ windspeedmph: 11.5078, windgustmph: 23.0156, winddir: 270, tempf: 58, humidity: 71.4, baromrelin: 30.01, dateutc: 1765558800000 }, AMBIENT_STATIONS[0]);
  assert.equal(out.speedKts, 10);
  assert.equal(out.gustKts, 20);
  assert.equal(out.humidity, 71);
  assert.equal(out.station.isPrimary, true);
  assert.equal(out.station.dashboardId, undefined);
  assert.equal(out.source, "ambient");
});

test("normalizeWu reads imperial values", () => {
  const out = normalizeWu({ winddir: 300, humidity: 60, obsTimeUtc: "2026-12-12T17:00:00Z", imperial: { windSpeed: 5.7539, windGust: null, temp: 60, pressure: 30.1 } }, WU_STATIONS[0]);
  assert.equal(out.speedKts, 5);
  assert.equal(out.gustKts, null);
  assert.equal(out.station.type, "wunderground");
});

test("extractAmbientFromHtml finds embedded lastData", () => {
  const html = '<script>window.x={"lastData":{"windspeedmph":4.5,"tempf":61.2,"winddir":200}}</script>';
  const out = extractAmbientFromHtml(html);
  assert.equal(out.windspeedmph, 4.5);
  assert.equal(extractAmbientFromHtml("<html>nothing</html>"), null);
});

test("pickPrimary prefers the MPYC station, then airport, then WU", () => {
  const s = (stationId, error = null) => ({ stationId, error });
  assert.equal(pickPrimary([s("KMRY"), s("MPYC_AMBIENT")]).stationId, "MPYC_AMBIENT");
  assert.equal(pickPrimary([s("MPYC_AMBIENT", "x"), s("KOAR"), s("KMRY")]).stationId, "KMRY");
  assert.equal(pickPrimary([s("MPYC_AMBIENT", "x"), s("KCAMONTE115")]).stationId, "KCAMONTE115");
  assert.equal(pickPrimary([s("9413450")]), null);
});
