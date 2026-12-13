import test from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";

function visit(agent, path = "/", vars = {}, method = "GET") {
  return worker.fetch(new Request("https://mpyc-raceday.app" + path, {
    method, headers: {"User-Agent": agent}
  }), {ASSETS: {fetch: req => new Response(req.url)}, ...vars});
}

const ids = {IOS_APP_ID: "123456789", ANDROID_PACKAGE_ID: "org.example.test"};
for (const [agent, store, target] of [
  ["iPhone", "App Store", "https://apps.apple.com/app/id123456789"],
  ["Macintosh Mobile/15", "App Store", "https://apps.apple.com/app/id123456789"],
  ["Android", "Google Play", "https://play.google.com/store/apps/details?id=org.example.test"],
]) {
  test(agent + " gets web option until listing is available", async () => {
    const result = await visit(agent);
    assert.equal(result.status, 200);
    assert.match(result.headers.get("Cache-Control"), /no-store/);
    assert.equal(result.headers.get("Vary"), "User-Agent");
    const html = await result.text();
    assert.ok(html.includes(store));
    for (const link of ["/watch/", "/watch/?demo=1", "/watch/?replays=1", "/docs/"]) {
      assert.ok(html.includes(`href="${link}"`), link);
    }
    assert.ok(html.includes('href="/?web=1"'));
    assert.equal((await visit(agent, "/", {}, "HEAD")).body, null);
    assert.equal((await visit(agent, "/", {IOS_APP_ID:"invalid", ANDROID_PACKAGE_ID:"a.b&c"})).status, 200);
    const redirect = await visit(agent, "/", ids);
    assert.equal(redirect.status, 302);
    assert.equal(redirect.headers.get("Location"), target);
  });
  test(agent + " preserves web override and callbacks", async () => {
    for (const path of ["/?web=1", "/?recovery=1&code=abc", "/?code=abc", "/?error_code=otp_expired&recovery=1", "/?reset=1"]) {
      assert.equal(await (await visit(agent, path, ids)).text(), "https://mpyc-raceday.app" + path);
    }
  });
}
test("desktop gets Flutter and API stays independent", async () => {
  assert.equal(await (await visit("Windows", "/", ids)).text(), "https://mpyc-raceday.app/");
  assert.equal((await visit("Android", "/api/health", ids)).status, 200);
});

test("mobile entry page uses CLUB_NAME and CLUB_SHORT_NAME when set", async () => {
  const res = await visit("iPhone", "/", {
    CLUB_SLUG: "scyc",
    CLUB_NAME: "Santa Cruz Yacht Club",
    CLUB_SHORT_NAME: "SCYC",
  });
  const html = await res.text();
  assert.ok(html.includes("Santa Cruz Yacht Club"));
  assert.ok(html.includes("SCYC Race Day"));
  assert.ok(!html.includes("Monterey Peninsula Yacht Club"));
  assert.ok(!html.includes("MPYC"));
});
