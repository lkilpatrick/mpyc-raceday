const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info",
  "Cache-Control": "no-store",
};
const reply = (data, status = 200) => Response.json(data, { status, headers });
const text = (value) => (typeof value === "string" ? value.trim() : "");
const scalar = (v) => (typeof v === "number" ? String(v) : text(v));

// Only ingest fields used for directory and membership matching. Never pass
// notes, street addresses, birthdays or raw API responses to the browser.
export function normalize(row) {
  const membership = row.membership ?? {};
  const tags = row.member_tags ?? [];
  if (
    !text(row.id) ||
    !Array.isArray(tags) ||
    tags.some((t) => typeof t !== "string")
  ) {
    throw new Error("Invalid person");
  }
  return {
    id: text(row.id),
    first_name: text(row.first_name),
    last_name: text(row.last_name),
    email: text(row.email).toLowerCase(),
    mobile_number: text(row.mobile_number) || null,
    tags: tags.map(text).filter(Boolean).sort(),
    member_number: scalar(membership.member_number) || null,
    status: text(membership.status).toLowerCase(),
    category: text(membership.category) || null,
    membership_id: text(membership.id),
    plan: text(membership.plan),
    start: scalar(membership.start_date),
    end: scalar(membership.end_date),
    primary: typeof row.primary === "boolean" ? row.primary : null,
    relationship: text(row.relationship),
  };
}

export async function fetchRoster(request, config) {
  const people = new Map();
  const url = new URL("https://api.theclubspot.com/api/v1/members");
  url.searchParams.set("club_id", config.source);
  // Omit primary_only so household members are included.
  const deadline = AbortSignal.timeout(60000);
  for (let page = 0; page < 500; page++) {
    url.searchParams.set("skip", String(people.size));
    const result = await request(url.toString(), {
      headers: { "api-key": config.key },
      redirect: "error",
      signal: deadline,
    });
    if (!result.ok) throw new Error("Upstream unavailable");
    const body = await result.json();
    const data = body.data;
    if (
      body.status !== "succeeded" ||
      !Array.isArray(data?.members) ||
      typeof data.has_more !== "boolean" ||
      !data.members.length
    )
      throw new Error("Incomplete page");
    for (const row of data.members) {
      const person = normalize(row);
      if (people.has(person.id) || people.size >= 20000)
        throw new Error("Unstable roster");
      people.set(person.id, person);
    }
    if (!data.has_more) return [...people.values()];
  }
  throw new Error("Page limit");
}

function sampleRoster() {
  return ["Lee", "Sam", "Alex", "Bo", "Jo"].map((name, i) =>
    normalize({
      id: "sample-" + (i + 1),
      first_name: name,
      last_name: "Example",
      email: (i === 2 ? "sam" : name.toLowerCase()) + "@example.invalid",
      membership: {
        status: i === 4 ? "inactive" : "active",
        category: "Sample",
        member_number: 100 + i,
      },
      member_tags: i === 0 ? ["Board"] : [],
    }),
  );
}

export function handler({ url, service, request }) {
  async function rpc(name, params) {
    return request(url + "/rest/v1/rpc/" + name, {
      method: "POST",
      redirect: "error",
      signal: AbortSignal.timeout(25000),
      headers: {
        apikey: service,
        Authorization: "Bearer " + service,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(params),
    });
  }
  return async (req) => {
    if (req.method === "OPTIONS") return new Response(null, { headers });
    if (req.method !== "POST") return reply({ error: "method" }, 405);
    const bearer = req.headers.get("authorization");
    if (!bearer?.startsWith("Bearer ")) return reply({ error: "login" }, 401);
    try {
      const auth = await request(url + "/auth/v1/user", {
        headers: { apikey: service, Authorization: bearer },
        redirect: "error",
        signal: AbortSignal.timeout(8000),
      });
      if (!auth.ok) return reply({ error: "login" }, 401);
      const { id } = await auth.json();
      if (!id) return reply({ error: "login" }, 401);
      const { action, preview } = await req.json();
      if (
        !["sample", "preview", "apply"].includes(action) ||
        (action === "apply" &&
          (typeof preview !== "string" || !/^[a-f0-9]{64}$/.test(preview)))
      ) {
        return reply({ error: "request" }, 400);
      }
      const configResult = await rpc("clubspot_roster_config", { p_actor: id });
      if (!configResult.ok) return reply({ error: "admin" }, 403);
      const config = await configResult.json();
      const sample = action === "sample";
      if (!sample && (!config.source || !config.key))
        return reply({ error: "setup" }, 422);
      let people;
      try {
        people = sample ? sampleRoster() : await fetchRoster(request, config);
      } catch {
        return reply({ error: "source" }, 502);
      }
      const result = await rpc("import_clubspot_roster", {
        p_actor: id,
        p_source: sample ? "sample" : config.source,
        p_people: people,
        p_sample: sample,
        p_expected: action === "apply" ? preview : null,
      });
      if (!result.ok)
        return reply(
          { error: result.status === 409 ? "changed" : "database" },
          result.status === 409 ? 409 : 503,
        );
      const report = await result.json();
      return reply({
        newCount: report.newCount,
        updatedCount: report.updatedCount,
        unchangedCount: report.unchangedCount,
        heldCount: report.heldCount,
        preview: report.preview,
        review: report.review,
      });
    } catch {
      return reply({ error: "unavailable" }, 503);
    }
  };
}
