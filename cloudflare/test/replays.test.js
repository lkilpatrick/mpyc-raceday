import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import worker from "../src/index.js";
import { mountReplays, replayFrame } from "../../web/watch/replays.mjs";

const races = JSON.parse(readFileSync(new URL("./fixtures/december-replays.json", import.meta.url)));
test("three completed December fixtures have four boats sampled every 20 seconds", () => {
  assert.deepEqual(races.map((r) => r.date), ["2026-12-02", "2026-12-05", "2026-12-09"]);
  for (const r of races) {
    assert.deepEqual(r.marks.map((m) => m.code), ["MY1","C","X"]);
    assert.equal(r.boats.length, 4);
    for (const boat of r.boats) {
      for (let i = 1; i < boat.points.length; ++i) assert.equal(boat.points[i][0]-boat.points[i-1][0], 20);
    }
    assert.equal(replayFrame(r, 0).length, 2);
    assert.equal(replayFrame(r, 20)[0].trail.length, 2);
    assert.equal(replayFrame(r, 0)[0].trail.length, 1);
    assert.equal(replayFrame(r, r.duration).filter((b) => b.stage === "Finished").length, 4);
  }
});

for (const [status, notice] of [
  [200, "No races have been published yet."],
  [503, "The replay archive is unavailable. Please try again later."],
]) {
  test(`replay page uses only club publications and handles HTTP ${status}`, async (t) => {
    const calls = [];
    t.mock.method(globalThis, "fetch", async (url) => {
      calls.push(url);
      return Response.json([], { status });
    });
    const elements = new Map();
    const $ = (id) => {
      if (!elements.has(id)) elements.set(id, { setAttribute() {} });
      return elements.get(id);
    };
    await mountReplays({ $ }, "old-demo-link");
    assert.deepEqual(calls, ["/api/replays"]);
    assert.equal($("notice").textContent, notice);
    assert.equal($("replay-picker").hidden, true);
    assert.equal($("replay-controls").hidden, true);
    assert.equal($("demoLink").hidden, false);
  });
}

test("published races still open from a shared link and support stepping", async (t) => {
  const id = "00000000-0000-4000-8000-000000000001";
  const published = { ...races[0], id, title: "Published race", season: "2027" };
  const calls = [];
  t.mock.method(globalThis, "fetch", async (url) => {
    calls.push(url);
    return Response.json(url === "/api/replays" ? [published] : published);
  });
  const elements = new Map();
  const element = () => ({
    setAttribute() {}, style: { setProperty() {} }, append() {}, add() {},
    replaceChildren(...options) { this.options = options; },
  });
  const $ = (key) => {
    if (!elements.has(key)) elements.set(key, element());
    return elements.get(key);
  };
  globalThis.Option = class {
    constructor(text, value = text) { this.value = value; }
  };
  let url;
  globalThis.history = { replaceState: (_, __, path) => { url = path; } };
  t.after(() => { delete globalThis.Option; delete globalThis.history; });
  await mountReplays({ $, element, chart() {}, clock: String, color() {} }, id);
  assert.deepEqual(calls, ["/api/replays", "/api/replays?race=" + id]);
  assert.equal(url, "?replays=1&race=" + id);
  assert.equal($("replay-race").options.length, 1);
  assert.equal($("title").textContent, "Published race");
  assert.equal($("replay-controls").hidden, false);
  $("replay-forward").onclick();
  assert.equal($("timer").textContent, "20");
});

test("guest replay lookup uses the public snapshot RPC and rejects invalid IDs", async (t) => {
  const origin = "https://mpyc-raceday.app";
  const env = {SUPABASE_URL: "https://club.example", SUPABASE_PUBLISHABLE_KEY: "public"};
  const id = "00000000-0000-4000-8000-000000000000";
  const calls = [];
  t.mock.method(globalThis, "fetch", async (url, init) => {
    calls.push([url.pathname, JSON.parse(init.body), init.headers.apikey]);
    return Response.json(JSON.parse(init.body).p_event ? null : []);
  });
  const invalid = await worker.fetch(new Request(origin + "/api/replays?race=bad"), env);
  assert.equal(invalid.status, 400);
  const catalog = await worker.fetch(new Request(origin + "/api/replays"), env);
  assert.deepEqual(await catalog.json(), []);
  assert.equal(catalog.headers.get("cache-control"), "no-store");
  const unavailable = await worker.fetch(new Request(origin + "/api/replays?race=" + id), env);
  assert.equal(unavailable.status, 404);
  assert.deepEqual(calls, [
    ["/rest/v1/rpc/public_race_replays", {}, "public"],
    ["/rest/v1/rpc/public_race_replays", {p_event: id}, "public"],
  ]);
});
