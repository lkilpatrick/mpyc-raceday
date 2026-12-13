const $ = (id) => document.getElementById(id);
const svg = (tag, attrs, text, parent = $("map")) => {
  const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
  if (text != null) el.textContent = text;
  parent.append(el);
  return el;
};
// One distinct colour per boat for hull, track and standings chip.
const PALETTE = [
  "#ef4444", "#f97316", "#eab308", "#22c55e", "#14b8a6",
  "#3b82f6", "#8b5cf6", "#ec4899", "#06b6d4", "#84cc16",
];
const color = (b) => PALETTE[(Number(b.id) - 1) % PALETTE.length] ?? PALETTE[0];
const classColor = (fleet) => (fleet === "B" ? "#ffbb68" : "#67efda");
const digits = (n) => String(n).padStart(2, "0");
const clock = (t) =>
  (t < 0 ? "−" : "") +
  digits(Math.floor(Math.abs(t) / 60)) +
  ":" +
  digits(Math.abs(t) % 60);
const MAP_W = 920;
const MAP_H = 650;
const TILE_SIZE = 256;
// cloudflare/build-web.js replaces this placeholder with the restricted CARTO
// client key. Left as is (local preview), tiles load unkeyed and watermarked.
const CARTO_KEY = "__CARTO_BASEMAPS_API_KEY__";
const CARTO_QUERY = CARTO_KEY.startsWith("__")
  ? ""
  : `?key=${encodeURIComponent(CARTO_KEY)}`;
const CARTO_TILE = (z, x, y) =>
  `https://basemaps.cartocdn.com/rastertiles/voyager/${z}/${x}/${y}.png${CARTO_QUERY}`;

// Exact Web Mercator projection so real CARTO tiles align pixel-for-pixel with
// real GPS course marks and boat tracks.
function mercatorPx(lat, lon, zoom) {
  const scale = TILE_SIZE * Math.pow(2, zoom);
  const x = ((lon + 180) / 360) * scale;
  const sinLat = Math.sin((lat * Math.PI) / 180);
  const y =
    (0.5 - Math.log((1 + sinLat) / (1 - sinLat)) / (4 * Math.PI)) * scale;
  return [x, y];
}

// Locked viewport computed ONLY from stationary marks so marks NEVER move as
// boats sail around the course.
let lockedViewKey = "";
let lockedView = null;

function computeFixedView(marks, fallbackBoats) {
  const anchor = marks.length ? marks : fallbackBoats;
  if (!anchor.length) return null;
  const key = marks.length
    ? marks.map((m) => `${m.code}:${m.lat.toFixed(5)},${m.lon.toFixed(5)}`).join("|")
    : "boats-only";
  if (lockedView && lockedViewKey === key) return lockedView;

  const lats = anchor.map((m) => m.lat);
  const lons = anchor.map((m) => m.lon);
  const minLat = Math.min(...lats);
  const maxLat = Math.max(...lats);
  const minLon = Math.min(...lons);
  const maxLon = Math.max(...lons);
  const centerLat = (minLat + maxLat) / 2;
  const centerLon = (minLon + maxLon) / 2;

  // Choose the highest integer zoom where all marks fit with generous margin
  // so boats rounding marks stay well inside the frame without panning.
  let zoom = 15;
  for (let z = 16; z >= 10; z--) {
    const [x1, y1] = mercatorPx(maxLat, minLon, z);
    const [x2, y2] = mercatorPx(minLat, maxLon, z);
    const spanX = Math.max(1, Math.abs(x2 - x1));
    const spanY = Math.max(1, Math.abs(y2 - y1));
    if (spanX <= MAP_W * 0.62 && spanY <= MAP_H * 0.62) {
      zoom = z;
      break;
    }
  }
  const [cx, cy] = mercatorPx(centerLat, centerLon, zoom);
  const originX = cx - MAP_W / 2;
  const originY = cy - MAP_H / 2;
  const metersPerPx =
    (156543.03392 * Math.cos((centerLat * Math.PI) / 180)) /
    Math.pow(2, zoom);
  const pxPerNm = 1852 / metersPerPx;

  lockedViewKey = key;
  lockedView = { zoom, originX, originY, pxPerNm };
  return lockedView;
}

let renderedStaticKey = "";

function chart({ marks, boats }) {
  const view = computeFixedView(marks, boats);
  if (!view) return;
  const { zoom, originX, originY, pxPerNm } = view;
  const project = (lat, lon) => {
    const [wx, wy] = mercatorPx(lat, lon, zoom);
    return [wx - originX, wy - originY];
  };
  const point = (m) => project(m.lat, m.lon);
  const route = marks.map(point);

  const line = (points, stroke, width, extra = {}, parent) =>
    svg(
      "polyline",
      {
        points: points.join(" "),
        fill: "none",
        stroke,
        "stroke-width": width,
        ...extra,
      },
      null,
      parent,
    );
  const label = (x, y, s, fill = "#082236", size = 18, parent) =>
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
      parent,
    );

  // Render CARTO tiles + course route + stationary marks ONCE per course view
  // so tiles never flicker and marks stay 100% fixed while only boats move.
  let staticLayer = $("static-layer");
  let dynamicLayer = $("dynamic-layer");
  if (!staticLayer || !dynamicLayer || renderedStaticKey !== lockedViewKey) {
    $("map").replaceChildren();
    staticLayer = svg("g", { id: "static-layer" });
    dynamicLayer = svg("g", { id: "dynamic-layer" });

    const minTx = Math.floor(originX / TILE_SIZE);
    const maxTx = Math.floor((originX + MAP_W) / TILE_SIZE);
    const minTy = Math.floor(originY / TILE_SIZE);
    const maxTy = Math.floor((originY + MAP_H) / TILE_SIZE);
    const maxIndex = Math.pow(2, zoom) - 1;
    for (let tx = minTx; tx <= maxTx; tx++) {
      for (let ty = minTy; ty <= maxTy; ty++) {
        if (ty < 0 || ty > maxIndex) continue;
        const wrappedX =
          ((tx % (maxIndex + 1)) + (maxIndex + 1)) % (maxIndex + 1);
        svg(
          "image",
          {
            href: CARTO_TILE(zoom, wrappedX, ty),
            x: tx * TILE_SIZE - originX,
            y: ty * TILE_SIZE - originY,
            width: TILE_SIZE + 0.5,
            height: TILE_SIZE + 0.5,
          },
          null,
          staticLayer,
        );
      }
    }

    // North arrow + scale bar on dark pills for readability over map tiles.
    svg(
      "rect",
      { x: 836, y: 12, width: 44, height: 68, rx: 10, fill: "#071c2bcc" },
      null,
      staticLayer,
    );
    svg(
      "path",
      { d: "M858 39l-10 34 10-7 10 7z", fill: "white" },
      null,
      staticLayer,
    );
    label(858, 30, "N", "#ffffff", 15, staticLayer);

    const unit =
      [0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10].find((x) => pxPerNm * x > 65) ?? 10;
    const barW = unit * pxPerNm;
    svg(
      "rect",
      {
        x: 840 - barW - 14,
        y: 576,
        width: barW + 28,
        height: 46,
        rx: 8,
        fill: "#071c2bcc",
      },
      null,
      staticLayer,
    );
    line(
      [
        [840 - barW, 605],
        [840 - barW, 613],
        [840, 613],
        [840, 605],
      ],
      "#ffffff",
      2,
      {},
      staticLayer,
    );
    label(840 - barW / 2, 596, unit + " NM", "#ffffff", 15, staticLayer);

    line(route, "#0d3b66cc", 3.5, { "stroke-dasharray": "10 8" }, staticLayer);
    for (const [i, [x, y]] of route.entries()) {
      svg(
        "circle",
        {
          cx: x,
          cy: y,
          r: 10,
          fill: "#f59e0b",
          stroke: "#082236",
          "stroke-width": 3.5,
        },
        null,
        staticLayer,
      );
      const title =
        i === 0 ? "START" : i === marks.length - 1 ? "FINISH" : "MARK";
      const text = title + " " + marks[i].code;
      const ly = y + (title === "FINISH" ? 36 : -26);
      const pillW = Math.max(76, text.length * 10 + 16);
      svg(
        "rect",
        {
          x: x - pillW / 2,
          y: ly - 17,
          width: pillW,
          height: 24,
          rx: 6,
          fill: "#071c2be6",
        },
        null,
        staticLayer,
      );
      label(x, ly, text, "#fff4b5", 15, staticLayer);
    }
    renderedStaticKey = lockedViewKey;
  }

  // Only redraw boat tracks and hulls each tick. A dark casing keeps light
  // colours readable on the pale basemap.
  dynamicLayer.replaceChildren();
  const round = { "stroke-linejoin": "round", "stroke-linecap": "round" };
  for (const b of boats) {
    const pts = b.trail.map(([lat, lon]) => project(lat, lon));
    line(pts, "#041a2b", 2.8, { opacity: 0.28, ...round }, dynamicLayer);
    line(pts, b.stale ? "#a1adbb" : color(b), 2, round, dynamicLayer);
  }
  for (const b of boats) {
    const [x, y] = point(b),
      tone = b.stale ? "#a1adbb" : color(b);
    svg(
      "path",
      {
        d: "M0 -11 Q8.5 -2 6 8 L-6 8 Q-8.5 -2 0 -11Z",
        transform:
          "translate(" + x + " " + y + ") rotate(" + (b.heading || 0) + ")",
        fill: tone,
        stroke: "#041a2b",
        "stroke-width": 1.8,
      },
      null,
      dynamicLayer,
    );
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
    ? results.length + " / " + (frame.entries ?? boats.length) + " finished"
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
    header.style.setProperty("--color", demo ? classColor(fleet) : "#67efda");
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
    const demoHost = ["mpyc-raceday.app", "127.0.0.1", "localhost"].includes(location.hostname);
    $("demoLink").hidden = error.message !== "idle" || !demoHost;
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
if (query.get("replays") === "1") {
  $("archive-link").hidden = true;
  const { mountReplays } = await import("./replays.mjs");
  mountReplays({ $, chart, element, clock, color }, query.get("race"));
} else if (query.get("demo") === "1") {
  // Explicit demo only. The real feed is never read, even between loops.
  const { Race, demoTime } = await import("./race.mjs");
  let race = new Race();
  let demoOffsetMs = 0;
  const device = Number(query.get("device")) - 1;
  function showDemo() {
    const now = demoTime(Date.now() + demoOffsetMs);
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
  $("restart").hidden = false;
  $("restart").onclick = () => {
    demoOffsetMs = -Date.now();
    race = new Race();
    showDemo();
  };
  showDemo();
  setInterval(showDemo, 300);
} else {
  poll();
}
