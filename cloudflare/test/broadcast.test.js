import { test } from "node:test";
import assert from "node:assert/strict";
import { Race, boats, demoTime, end, marks, position } from "../../web/watch/race.mjs";
import worker from "../src/index.js";

test("ten independent trackers, four crew, two officials and two viewers", () => {
  const race = new Race();
  const count = (role, os) =>
    race.devices.filter((d) => d.role === role && (!os || d.os === os)).length;
  assert.equal(race.devices.length, 18);
  assert.equal(count("Skipper", "iOS"), 6);
  assert.equal(count("Skipper", "Android"), 4);
  // Devices 1-14 stay in the order the simulator sign-ins expect.
  assert.deepEqual(
    race.devices.slice(0, 14).map((d) => d.role + (d.boat ?? "")),
    ["Skipper1", "Skipper2", "Skipper3", "Skipper4", "Skipper5", "Skipper6",
      "Crew1", "Crew2", "Crew4", "Crew5", "RC", "RC", "Spectator", "Spectator"],
  );
  assert.equal(count("Crew"), 4);
  for (const os of ["iOS", "Android"]) {
    assert.equal(count("RC", os), 1);
    assert.equal(count("Spectator", os), 1);
  }
  assert.deepEqual(
    boats.map((b) => b.fleet),
    ["A", "A", "A", "B", "B", "B", "A", "A", "B", "B"],
  );
  assert.deepEqual(
    boats.map((b) => b.startAt),
    [300, 300, 300, 480, 480, 480, 300, 300, 480, 480],
  );
  for (const boat of boats) {
    for (const [i, t] of [boat.startAt, boat.round, boat.finish].entries()) {
      const point = position(boat, t);
      assert.ok(
        Math.hypot(point.lat - marks[i].lat, point.lon - marks[i].lon) < 0.002,
      );
    }
  }
});

test("both screens delay starts, positions and results all the way to X", () => {
  const race = new Race();
  race.advance(299);
  assert.equal(race.frame().boats.length, 0);
  for (let t = 300; t <= end + 10; t++) {
    race.advance(t);
    for (const d of race.devices.slice(12, 14)) {
      const frame = d.frame;
      assert.equal(frame.clock, d.last - 600);
      assert.equal(frame.boats.length, 10);
      assert.equal(frame.entries, 10);
      for (const p of frame.boats) {
        assert.ok(p.time <= t - 300);
        assert.deepEqual(p.trail.at(-1), [p.lat, p.lon]);
        assert.ok(!("finish" in p));
      }
      assert.ok(frame.results.every((r) => r.time <= t - 300));
      assert.equal(
        frame.starts.length,
        d.last < 600 ? 0 : d.last < 780 ? 1 : 2,
      );
    }
  }
  assert.ok(race.devices.every((d) => d.events > 0));
  assert.equal(race.log.filter((l) => l.state === "Rounded C").length, 4);
  for (const d of race.devices.slice(12, 14)) {
    assert.equal(d.frame.results.length, 10);
    assert.ok(
      d.frame.boats.every((p) => p.stage === "Finished" && p.elapsed > 0),
    );
  }
});

test("device loss isolates one tracker and an offline viewer", () => {
  const race = new Race();
  race.advance(600);
  race.devices[0].online = race.devices[13].online = false;
  race.advance(960);
  assert.equal(race.devices[13].last, 600);
  assert.equal(race.devices[12].frame.boats[0].stale, true);
  assert.equal(race.devices[12].frame.boats[1].stale, false);
  race.devices[0].online = true;
  race.advance(1300);
  assert.equal(race.devices[12].frame.boats[0].stale, false);
});

test("public endpoint ignores client timestamps, IDs and credentials and fails closed", async (t) => {
  const env = {
    SUPABASE_URL: "https://club.invalid",
    SUPABASE_PUBLISHABLE_KEY: "public",
  };
  const request = new Request(
    "https://club.invalid/api/race?delay=0&event=private",
    { headers: { authorization: "fake" } },
  );
  let received;
  t.mock.method(globalThis, "fetch", async (url, options) => {
    received = { url: String(url), options };
    return Response.json({ boats: [] });
  });
  const r = await worker.fetch(request, env);
  assert.deepEqual(await r.json(), { boats: [] });
  assert.equal(
    received.url,
    "https://club.invalid/rest/v1/rpc/public_race_display",
  );
  assert.equal(received.options.body, "{}");
  assert.deepEqual(received.options.headers, {
    apikey: "public",
    "Content-Type": "application/json",
  });
  assert.equal(r.headers.get("cache-control"), "no-store");
  globalThis.fetch.mock.mockImplementation(
    async () => new Response("private error", { status: 500 }),
  );
  const failed = await worker.fetch(request, env);
  assert.equal(failed.status, 503);
  assert.equal(await failed.json(), null);
});


test("hosted demo loops from delayed prestart through all ten results", () => {
  const period = (end + 120 - 540) * 100;
  assert.equal(demoTime(0), 540);
  assert.equal(demoTime(period), 540);
  assert.equal(demoTime(1000), 550);
  const race = new Race();
  race.advance(demoTime(period - 1));
  assert.equal(race.devices[12].frame.results.length, 10);
  assert.equal(race.devices[13].frame.results.length, 10);
});

test("boats change leaderboard positions during the race in both classes", () => {
  const orderAt = (fleet, t) =>
    boats
      .filter((b) => b.fleet === fleet)
      .map((b) => ({ id: b.id, progress: position(b, t).progress }))
      .sort((a, b) => b.progress - a.progress)
      .map((x) => x.id)
      .join(",");

  assert.notEqual(orderAt("A", 420), orderAt("A", 900));
  assert.notEqual(orderAt("A", 900), orderAt("A", 1300));
  assert.notEqual(orderAt("B", 600), orderAt("B", 1100));
  assert.notEqual(orderAt("B", 1100), orderAt("B", 1550));
});
