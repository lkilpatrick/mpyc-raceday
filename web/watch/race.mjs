// Fictional virtual devices. All times are seconds on the same simulated clock.
export const marks = [
  { code: "MY1", lat: 36.611483, lon: -121.876817 },
  { code: "C", lat: 36.614917, lon: -121.89575 },
  { code: "X", lat: 36.605517, lon: -121.887083 },
];
export const DELAY = 300;
const names = [
  "Kestrel",
  "Zephyr",
  "Solstice",
  "Blue Heron",
  "Meridian",
  "Osprey",
  "Tern",
  "Wildcat",
  "Saltwind",
  "Halcyon",
];
// The first six keep their classes so the 14 simulator sign-ins still match.
const fleets = "AAABBBAABB";
const speeds = [6.05, 6.22, 6.08, 5.75, 5.38, 5.30, 6.20, 6.08, 5.72, 5.42];
// Per-boat leg profiles (early beat, late beat, rounding, downwind/reach) so
// boats tack into puffs and trade the lead multiple times on the leaderboard.
const legProfiles = [
  [0.84, 1.30, 0.96, 0.88], // 1 Kestrel (A): slow start, surges to lead at mark, fades downwind
  [1.04, 0.92, 1.18, 1.38], // 2 Zephyr (A): strong start, drops mid-beat, flies on reach
  [1.24, 0.96, 0.84, 0.90], // 3 Solstice (A): early beat leader, fades later
  [0.88, 1.36, 1.20, 1.06], // 4 Blue Heron (B): slow start, surges late beat & rounding
  [1.24, 0.84, 0.88, 0.88], // 5 Meridian (B): early Class B leader, fades later
  [0.82, 0.98, 1.18, 1.32], // 6 Osprey (B): trails early, passes boats downwind
  [0.98, 1.22, 1.04, 1.30], // 7 Tern (A): mid-beat & downwind challenger that passes for the win
  [1.18, 0.86, 1.20, 1.02], // 8 Wildcat (A): fast start & mark rounding
  [1.28, 0.90, 1.10, 1.38], // 9 Saltwind (B): strong start, drops mid-beat, flies on reach
  [1.02, 1.28, 0.82, 0.92], // 10 Halcyon (B): surges late beat, loses places rounding
];
// Within-class slot spreads boats on the start line and at the marks.
const slot = (i) => [...fleets.slice(0, i)].filter((f) => f === fleets[i]).length;
const east = 60 * Math.cos((marks[0].lat * Math.PI) / 180);
const xy = marks.map((m) => [
  (m.lon - marks[0].lon) * east,
  (m.lat - marks[0].lat) * 60,
]);
const shift = ([x, y], dx, dy) => [x + dx, y + dy];
const distance = ([x, y], [u, v]) => Math.hypot(x - u, y - v);
const mix = ([x, y], [u, v], f) => [x + (u - x) * f, y + (v - y) * f];
const coord = ([x, y]) => ({
  lat: marks[0].lat + y / 60,
  lon: marks[0].lon + x / east,
});

// Beat west in alternating tacks. Pass north then west of C (port rounding),
// ease onto a reach and cross the line beside X. Coordinates in nautical miles.
function course(i) {
  const [start, c, x] = xy;
  // Each boat picks its own lane and tack width so tracks fan out.
  const lane = (((i * 7) % 10) - 4.5) * 0.011,
    side = i % 2 ? -1 : 1,
    width = 0.7 + 0.15 * ((i * 3) % 5),
    shiftTack = 0.035 * (((i * 3) % 5) - 2);
  const j = slot(i);
  const origin = shift(start, 0, 0.025 + j * 0.022);
  const path = [origin];
  for (const [f, offset] of [
    [0.19, 0.14],
    [0.46, -0.07],
    [0.72, 0.13],
  ]) {
    path.push(shift(mix(origin, c, f + shiftTack), 0, side * offset * width + lane));
  }
  const radius = 0.016 + j * 0.006;
  for (const angle of [70, 120, 175, 220]) {
    const rad = (angle * Math.PI) / 180;
    path.push(shift(c, radius * Math.cos(rad), radius * Math.sin(rad)));
  }
  path.push(
    shift(mix(c, x, 0.52), lane, lane * 0.7),
    shift(x, 0.012 + j * 0.014, 0),
  );
  const startAt = fleets[i] === "A" ? 300 : 480;
  let total = 0,
    time = startAt;
  const legs = path.slice(1).map((to, k) => {
    const from = path[k],
      length = distance(from, to);
    const prof = legProfiles[i];
    const phase = k < 2 ? prof[0] : k < 4 ? prof[1] : k < 7 ? prof[2] : prof[3];
    const speed =
      speeds[i] *
      (k >= 7 ? 1.16 : k >= 4 ? 0.72 : 1) *
      phase *
      (1 + 0.05 * Math.sin(3 * i + k));
    const segment = { from, to, speed, at: time, along: total, length };
    time += (length * 3600) / speed;
    total += length;
    return { ...segment, end: time };
  });
  return {
    startAt,
    finish: Math.ceil(time),
    total,
    legs,
    origin,
    round: Math.ceil(legs[6].end),
  };
}
export const boats = names.map((name, i) => ({
  name,
  id: i + 1,
  fleet: fleets[i],
  ...course(i),
}));
export const end = Math.max(...boats.map((b) => b.finish)) + DELAY;
export function position(b, t) {
  const waiting = t < b.startAt,
    done = t >= b.finish;
  const leg = b.legs.find((l) => t < l.end) ?? b.legs.at(-1);
  const f = Math.min(1, Math.max(0, (t - leg.at) / (leg.end - leg.at)));
  const point = waiting
    ? shift(
        b.origin,
        Math.min(0.13, (b.startAt - t) * 0.0008),
        0.012 * Math.sin(t / 23 + b.id),
      )
    : mix(leg.from, leg.to, f);
  return {
    id: b.id,
    name: b.name,
    fleet: b.fleet,
    ...coord(point),
    time: t,
    speed: waiting || done ? 0 : leg.speed,
    heading:
      ((Math.atan2(leg.to[0] - leg.from[0], leg.to[1] - leg.from[1]) * 180) /
        Math.PI +
        360) %
      360,
    progress: done ? 1 : (leg.along + leg.length * f) / b.total,
    stage: waiting
      ? "Prestart"
      : done
        ? "Finished"
        : t < b.round
          ? "To C"
          : "To X",
    elapsed: done ? b.finish - b.startAt : null,
  };
}
function device(role, os, name, boat) {
  return {
    role,
    os,
    name,
    boat,
    online: true,
    events: 0,
    state: "Ready",
    last: null,
  };
}
export class Race {
  constructor() {
    this.time = -1;
    // Devices 1-14 match the simulator sign-ins: six skippers, four crew,
    // two RC boats, two spectators. Skippers of boats 7-10 follow them.
    const skipper = (b, i) =>
      device("Skipper", i < 4 || i > 7 ? "iOS" : "Android", b.name, b.id);
    this.devices = [
      ...boats.slice(0, 6).map(skipper),
      ...[0, 1, 3, 4].map((i, k) =>
        device("Crew", k % 2 ? "Android" : "iOS", boats[i].name, boats[i].id),
      ),
      device("RC", "iOS", "Start boat"),
      device("RC", "Android", "Finish boat"),
      device("Spectator", "iOS", "Clubhouse"),
      device("Spectator", "Android", "Web spectator"),
      ...boats.slice(6).map((b, k) => skipper(b, k + 6)),
    ];
    this.skippers = boats.map((_, i) => this.devices[i < 6 ? i : i + 8]);
    this.tracks = boats.map(() => []);
    this.log = [];
    this.starts = new Set();
    this.results = [];
  }
  record(d, state, announce = false) {
    d.state = state;
    d.last = this.time;
    d.events++;
    if (announce)
      this.log.unshift({ time: this.time, name: d.name, role: d.role, state });
  }
  advance(target) {
    while (this.time < Math.min(Math.floor(target), end + 120)) {
      const t = ++this.time;
      const [starter, finisher] = this.devices.slice(10, 12);
      if (starter.online) {
        for (const [fleet, gun] of [
          ["A", 300],
          ["B", 480],
        ]) {
          const signal = new Map([
            [300, "Warning"],
            [240, "Preparatory"],
            [60, "One minute"],
            [0, "Start"],
          ]).get(gun - t);
          if (signal) {
            this.record(starter, signal + " · Class " + fleet, true);
            if (t === gun) this.starts.add(fleet);
          }
        }
      }
      for (const [i, b] of boats.entries()) {
        const d = this.skippers[i],
          p = position(b, t);
        if (d.online && (t % 3 === 0 || t === b.finish) && t <= b.finish) {
          if (t === 0) this.record(d, "Checked in", true);
          if (t < b.startAt || this.starts.has(b.fleet)) {
            this.tracks[i].push(p);
            this.record(d, p.stage + " · " + p.speed.toFixed(1) + " kt");
          } else this.record(d, "Start signal missing");
        }
        if (finisher.online && t === b.finish && this.starts.has(b.fleet)) {
          this.results.push({ time: t, id: b.id, fleet: b.fleet });
          this.record(finisher, b.name + " finished", true);
        }
      }
      for (const d of this.devices.slice(6, 10)) {
        if (!d.online) continue;
        const b = boats[d.boat - 1];
        if (t === 10 + d.boat) this.record(d, "Aboard", true);
        if (t === b.startAt && this.starts.has(b.fleet))
          this.record(d, "Start acknowledged", true);
        if (t === b.round) this.record(d, "Rounded C", true);
        if (t === b.finish) this.record(d, "Across X", true);
      }
      for (const d of this.devices.slice(12, 14)) {
        if (d.online && t % (d.os === "iOS" ? 3 : 5) === 0) {
          d.frame = this.frame();
          this.record(
            d,
            d.frame.boats.length +
              " boats · " +
              d.frame.results.length +
              " finished",
          );
        }
      }
    }
  }
  frame() {
    const cutoff = this.time - DELAY;
    const visible = this.tracks.flatMap((track) => {
      const last = track.findLastIndex((p) => p.time <= cutoff);
      if (last < 0) return [];
      const p = track[last];
      return [
        {
          ...p,
          stale: p.stage !== "Finished" && cutoff - p.time > 30,
          // Whole course so far, from the start gun. Prestart milling is left out.
          trail: track
            .slice(0, last + 1)
            .filter((q, k, all) => q.stage !== "Prestart" || k === all.length - 1)
            .map(({ lat, lon }) => [lat, lon]),
        },
      ];
    });
    return {
      demo: true,
      title: "Course 29",
      marks,
      boats: visible,
      entries: boats.length,
      delay: DELAY,
      clock: cutoff - 300,
      results: this.results.filter((r) => r.time <= cutoff),
      starts: [...this.starts].filter((f) => cutoff >= (f === "A" ? 300 : 480)),
    };
  }
}

// Same wall-clock phase on all screens, including a prestart and a results hold.
export function demoTime(nowMs) {
  const first = 540;
  return first + (Math.floor(nowMs / 100) % (end + 120 - first));
}
