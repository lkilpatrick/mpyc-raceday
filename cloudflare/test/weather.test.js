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
