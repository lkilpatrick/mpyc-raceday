const $ = (id) => document.getElementById(id);
const svg = (tag, attrs, text) => {
  const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
  if (text != null) el.textContent = text;
  $("map").append(el);
  return el;
};
const color = (b) => (b.fleet === "B" ? "#ffbb68" : "#67efda");
const digits = (n) => String(n).padStart(2, "0");
const clock = (t) =>
  (t < 0 ? "−" : "") +
  digits(Math.floor(Math.abs(t) / 60)) +
  ":" +
  digits(Math.abs(t) % 60);
function chart({ marks, boats, demo }) {
  $("map").replaceChildren();
  const line = (points, stroke, width, extra = {}) =>
    svg("polyline", {
      points: points.join(" "),
      fill: "none",
      stroke,
      "stroke-width": width,
      ...extra,
    });
  const label = (x, y, s, fill = "#c5deed", size = 18) =>
    svg(
      "text",
      {
        x,
        y,
        fill,
        "text-anchor": "middle",
        "font-weight": 700,
        "font-size": size,
      },
      s,
    );
  for (let i = -600; i < 1600; i += 64) {
    line(
      [
        [i, 0],
        [i, 650],
      ],
      "#79adbe20",
      1,
    );
    line(
      [
        [-600, i],
        [1600, i],
      ],
      "#79adbe20",
      1,
    );
  }
  const all = [...marks, ...boats];
  if (!all.length) return;
  const meanLat = all.reduce((s, m) => s + m.lat, 0) / all.length;
  const east = 60 * Math.cos((meanLat * Math.PI) / 180);
  const extent = (key) => [
    Math.min(...all.map((m) => m[key])),
    Math.max(...all.map((m) => m[key])),
  ];
  const [w, e] = extent("lon"),
    [s, n] = extent("lat");
  const scale = Math.min(
    685 / Math.max(0.35, (e - w) * east),
    425 / Math.max(0.3, (n - s) * 60),
  );
  const project = (lat, lon) => [
    460 + (lon - (w + e) / 2) * east * scale,
    325 - (lat - (n + s) / 2) * 60 * scale,
  ];
  const point = (m) => project(m.lat, m.lon);
  const route = marks.map(point);
  if (demo) {
    // Schematic shore only. Boat positions and course geometry use the seed coordinates.
    const coast =
      "M-500 190 L-40 190 3 248 20 318 82 374 110 431 190 484 225 539 396 600 470 650 850 720 -500 720Z";
    for (const width of [90, 48, 20, 2])
      svg("path", {
        d: coast,
        stroke: "#83c5b329",
        "stroke-width": width,
        fill: "#19434b",
      });
    label(102, 534, "CANNERY ROW", "#85acae", 14);
    label(199, 611, "MONTEREY", "#91bfba", 17);
    label(567, 72, "M O N T E R E Y   B A Y", "#669baa", 16);
  }
  svg("path", { d: "M858 39l-10 34 10-7 10 7z", fill: "white" });
  label(858, 30, "N");
  const unit =
    [0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10].find((x) => scale * x > 65) ?? 10;
  line(
    [
      [840 - unit * scale, 605],
      [840 - unit * scale, 613],
      [840, 613],
      [840, 605],
    ],
    "#c0d5dd",
    2,
  );
  label(840 - (unit * scale) / 2, 596, unit + " NM", "#c0d5dd", 16);
  line(route, "#e2f5ff9c", 3, { "stroke-dasharray": "10 10" });
  for (const b of boats)
    line(
      b.trail.map(([lat, lon]) => project(lat, lon)),
      color(b),
      4,
      { opacity: 0.58 },
    );
  for (const [i, [x, y]] of route.entries()) {
    svg("circle", {
      cx: x,
      cy: y,
      r: 10,
      fill: "#f8e577",
      stroke: "#082236",
      "stroke-width": 4,
    });
    const title =
      i === 0 ? "START" : i === marks.length - 1 ? "FINISH" : "MARK";
    label(
      x,
      y + (title === "FINISH" ? 48 : -30),
      title + "  " + marks[i].code,
      "#fff4b5",
      20,
    );
  }
  const labels = [];
  for (const b of boats) {
    const [x, y] = point(b),
      tone = b.stale ? "#a1adbb" : color(b);
    svg("path", {
      d: "M0 -17 Q13 -3 9 12 L-9 12 Q-13 -3 0 -17Z",
      transform:
        "translate(" + x + " " + y + ") rotate(" + (b.heading || 0) + ")",
      fill: tone,
      stroke: "#041a2b",
      "stroke-width": 2.6,
    });
    // Keep identifiers readable even in a crowded start or finish.
    const width = String(b.id).length > 2 ? 68 : 34;
    for (let j = 0; j < 40; j++) {
      const angle = j * 2.4 + 0.55,
        radius = 36 + Math.floor(j / 5) * 20;
      const lx = x + Math.cos(angle) * radius,
        ly = y + Math.sin(angle) * radius;
      if (
        lx < 38 ||
        lx > 882 ||
        ly < 20 ||
        ly > 626 ||
        labels.some(
          ([a, c]) => Math.abs(a - lx) < width + 3 && Math.abs(c - ly) < 35,
        ) ||
        boats.some((other) => {
          const [a, c] = point(other);
          return Math.abs(a - lx) < width / 2 + 12 && Math.abs(c - ly) < 23;
        }) ||
        route.some(
          ([a, c], idx) =>
            Math.abs(a - lx) < 95 &&
            Math.abs(c + (idx === route.length - 1 ? 40 : -36) - ly) < 24,
        )
      )
        continue;
      labels.push([lx, ly]);
      line(
        [
          [x, y],
          [lx, ly],
        ],
        tone,
        1.5,
      );
      svg("rect", {
        x: lx - width / 2,
        y: ly - 15,
        width,
        height: 30,
        rx: 9,
        fill: "#071c2b",
        stroke: tone,
        "stroke-width": 2,
      });
      label(lx, ly + 7, b.id, tone, 19);
      break;
    }
  }
}
function element(tag, cls, text) {
  const el = document.createElement(tag);
  el.className = cls;
  el.textContent = text;
  return el;
}
function render(frame) {
  const { demo, boats, marks, results = [] } = frame;
  $("club").textContent = demo ? "MPYC Race Day" : frame.club + " Race Day";
  $("mode").textContent = demo ? "Simulation" : "Public broadcast";
  $("mode").classList.toggle("sim", !!demo);
  $("title").textContent = frame.title;
  $("kicker").textContent = demo ? "MONTEREY BAY  /  1.6 NM" : "RACE TRACKER";
  $("timerTitle").textContent = demo
    ? frame.clock < 0
      ? "TO CLASS A"
      : "RACE CLOCK"
    : "AS OF · LOCAL";
  $("timer").textContent = demo
    ? clock(frame.clock)
    : new Date(frame.asOf).toLocaleTimeString([], {
        hour: "2-digit",
        minute: "2-digit",
      });
  $("course").textContent = marks.map((m) => m.code).join("   →   ");
  $("listTitle").textContent = demo ? "Class standings" : "Fleet tracker";
  $("count").textContent = demo
    ? results.length + " / 6 finished"
    : boats.length + " tracked";
  $("notice").hidden = boats.length > 0;
  $("notice").textContent =
    demo && frame.clock < -300
      ? "First delayed positions in " + clock(-frame.clock - 300)
      : "Waiting for the first delayed positions";
  $("board").replaceChildren();
  for (const fleet of demo ? ["A", "B"] : ["Fleet"]) {
    const group = boats.filter((b) => !demo || b.fleet === fleet);
    if (!group.length) continue;
    const header = element("div", "group", "");
    header.style.setProperty("--color", color(group[0]));
    const until = (fleet === "A" ? 0 : 180) - frame.clock;
    header.append(
      element("span", "", demo ? "CLASS " + fleet : "BOATS"),
      element(
        "span",
        "",
        demo && until > 0 ? "START IN " + clock(until) : "KT / TIME",
      ),
    );
    $("board").append(header);
    const rank = (b) => results.findIndex((r) => r.id === b.id);
    const score = (b) => (rank(b) >= 0 ? 100 - rank(b) : b.progress || 0);
    group.sort((a, b) => score(b) - score(a));
    for (const [idx, b] of group.entries()) {
      const row = element("div", "row", "");
      row.style.setProperty("--color", color(b));
      const name = element("b", "", b.name || "Boat " + b.id);
      const state = b.stale
        ? "Signal lost"
        : b.stage === "Finished" && rank(b) < 0
          ? "Awaiting RC"
          : b.stage || "Tracking";
      name.append(
        element(
          "small",
          "",
          (demo && until <= 0 ? idx + 1 + " · " : "") + state,
        ),
      );
      const speed =
        b.stale || b.speed == null ? "—" : b.speed.toFixed(1) + " kt";
      row.append(
        element("span", "id", b.id),
        name,
        element("span", "", b.elapsed != null ? clock(b.elapsed) : speed),
      );
      $("board").append(row);
    }
  }
  $("note").textContent = demo
    ? "Order by course progress, then line honors. Times from each class start. Simulated positions delayed by 5 race minutes."
    : "Anonymous boat IDs · Positions delayed at least 5 minutes. Stale tracks disappear after 3 minutes.";
  chart(frame);
}
const spectator =
  new URLSearchParams(location.search).get("screen") === "2" ? 2 : 1;
async function poll() {
  let ms = 10000;
  try {
    const r = await fetch("/api/race?screen=" + spectator, {
      cache: "no-store",
      signal: AbortSignal.timeout(8000),
    });
    if (!r.ok) throw Error();
    const frame = await r.json();
    if (!frame) throw Error("idle");
    $("demoLink").hidden = true;
    render(frame);
    if (frame.demo) ms = 300;
  } catch (error) {
    $("map").replaceChildren();
    if ($("mode").classList.contains("sim")) ms = 1000;
    for (const id of [
      "board",
      "count",
      "course",
      "note",
      "timer",
      "timerTitle",
    ])
      $(id).replaceChildren();
    $("title").textContent = "Race tracker";
    $("demoLink").hidden = error.message !== "idle" || location.hostname !== "mpyc-raceday.app";
    $("notice").hidden = false;
    $("notice").textContent =
      error.message === "idle"
        ? "No race is on air. This screen will update automatically."
        : "Broadcast unavailable. Reconnecting…";
  }
  setTimeout(poll, ms);
}
$("full").hidden = !document.fullscreenEnabled;
$("full").onclick = () =>
  document.fullscreenElement
    ? document.exitFullscreen()
    : document.documentElement.requestFullscreen();
const query = new URLSearchParams(location.search);
if (query.get("demo") === "1") {
  // Explicit demo only. The real feed is never read, even between loops.
  const { Race, demoTime } = await import("./race.mjs");
  let race = new Race();
  const device = Number(query.get("device")) - 1;
  function showDemo() {
    const now = demoTime(Date.now());
    if (now < race.time) race = new Race();
    race.advance(now);
    render(race.devices[spectator === 2 ? 13 : 12].frame);
    $("mode").textContent = "Demo \u00b7 10\u00d7";
    const actor = race.devices[device];
    if (actor) {
      $("device").hidden = false;
      $("device").textContent = [actor.name, actor.os, actor.role, "Simulator: " + actor.state].join(" \u00b7 ");
    }
  }
  showDemo();
  setInterval(showDemo, 300);
} else {
  poll();
}
