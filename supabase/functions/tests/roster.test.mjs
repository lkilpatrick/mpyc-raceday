import test from "node:test";
import assert from "node:assert/strict";
import { handler, fetchRoster } from "../clubspot-roster/roster.mjs";

const config = { source: "A+B", key: "only-in-vault" };
const member = {
  id: "foo",
  first_name: " Jo ",
  last_name: "Lee",
  email: " JO@example.invalid ",
  membership: {
    status: "Active",
    member_number: "0042",
    notes: "not-for-sync",
  },
  member_tags: ["Board"],
  dob: 1,
  address: { street: "not-for-sync" },
};
const page = (members, has_more = false) =>
  Response.json({ status: "succeeded", data: { members, has_more } });
const request = (action, preview, token = "Bearer user") =>
  new Request("https://test.invalid", {
    method: "POST",
    headers: { Authorization: token },
    body: JSON.stringify({
      action,
      preview,
      p_actor: "fake",
      p_people: [member],
    }),
  });

test("paginates by returned count and includes households, without extra private fields", async () => {
  let calls = 0;
  const people = await fetchRoster(async (url, options) => {
    const u = new URL(url);
    assert.equal(u.origin, "https://api.theclubspot.com");
    assert.equal(u.searchParams.get("club_id"), "A+B");
    assert.equal(u.searchParams.get("skip"), String(calls++));
    assert.equal(u.searchParams.has("primary_only"), false);
    assert.equal(options.headers["api-key"], config.key);
    assert.equal(options.redirect, "error");
    return calls === 1
      ? page([member], true)
      : page([{ ...member, id: "child", primary: false }]);
  }, config);
  assert.equal(people.length, 2);
  assert.equal(people[0].member_number, "0042");
  assert.equal(people[0].email, "jo@example.invalid");
  assert.equal(people[1].primary, false);
  assert.ok(!JSON.stringify(people).includes("not-for-sync"));
});
test("rejects truncated, duplicate, empty, malformed and failed responses", async () => {
  for (const reply of [
    () => page([member], true),
    () => page([]),
    () => page([{}]),
    () => Response.json({ status: "succeeded", data: { members: [member] } }),
    () => new Response("error", { status: 429 }),
  ])
    await assert.rejects(fetchRoster(reply, config));
});
function edge({ admin = true, ready = true, fail = false } = {}) {
  const imports = [];
  const run = handler({
    url: "https://test.invalid",
    service: "service",
    request: async (url, options) => {
      if (url.endsWith("/user")) return Response.json({ id: "real" });
      if (url.startsWith("https://api.theclubspot.com/")) {
        if (!admin || !ready) throw Error("unexpected upstream");
        return page([member]);
      }
      const body = JSON.parse(options.body);
      assert.equal(body.p_actor, "real");
      assert.equal(options.headers.Authorization, "Bearer service");
      if (url.endsWith("_config"))
        return Response.json(ready ? config : {}, {
          status: admin ? 200 : 403,
        });
      imports.push(body);
      if (fail) return new Response(config.key, { status: 409 });
      return Response.json({
        newCount: 1,
        preview: body.p_sample ? null : "a".repeat(64),
        key: config.key,
      });
    },
  });
  return { run, imports };
}
test("no key needed for a non-writable sample and no arbitrary data from client", async () => {
  const { run, imports } = edge({ ready: false });
  assert.equal((await run(request("preview"))).status, 422);
  const preview = await run(request("sample", "a".repeat(64)));
  assert.equal(preview.status, 200);
  assert.equal(imports.length, 1);
  assert.equal(imports[0].p_sample, true);
  assert.equal(imports[0].p_expected, null);
  assert.equal(imports[0].p_people.length, 5);
  assert.ok(!(await preview.text()).includes(config.key));
});
test("deny anonymous requests, nonadmins, missing confirmation and stale preview", async () => {
  assert.equal((await edge().run(request("preview", null, ""))).status, 401);
  assert.equal(
    (await edge({ admin: false }).run(request("sample"))).status,
    403,
  );
  assert.equal((await edge().run(request("apply"))).status, 400);
  const response = await edge({ fail: true }).run(
    request("apply", "a".repeat(64)),
  );
  assert.equal(response.status, 409);
  assert.ok(!(await response.text()).includes(config.key));
});
test("confirmation refetches server data with the exact preview digest", async () => {
  const { run, imports } = edge();
  const { preview } = await (await run(request("preview"))).json();
  assert.equal((await run(request("apply", preview))).status, 200);
  assert.equal(imports[0].p_expected, null);
  assert.equal(imports[1].p_expected, preview);
  assert.equal(imports[1].p_people[0].status, "active");
  assert.equal(imports[1].p_source, config.source);
});
