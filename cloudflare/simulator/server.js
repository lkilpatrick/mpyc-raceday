// Isolated loopback server. Never stages simulator code in the web build.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { Race, end } from "../../web/watch/race.mjs";
import { entryResponse } from "../src/entry.js";
const port = Number(process.env.PORT || 8789);
const base = "http://127.0.0.1:" + port;
const build = fileURLToPath(new URL("../../build/web/", import.meta.url));
const watch = fileURLToPath(new URL("../../web/watch/", import.meta.url));
const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript",
  ".mjs": "text/javascript",
  ".css": "text/css",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".json": "application/json",
  ".wasm": "application/wasm",
  ".woff2": "font/woff2",
};
let race = new Race(),
  speed = 10,
  paused = false,
  offset = 1050,
  loop = true;
race.advance(offset);
let last = performance.now();
function tick() {
  const now = performance.now();
  // After a long idle period, reopen midway through the race for a useful preview.
  if (!paused && loop && now - last > 120000) {
    race = new Race();
    offset = 1050;
  } else if (!paused) offset += ((now - last) * speed) / 1000;
  last = now;
  if (offset >= end + 120) {
    if (loop) {
      race = new Race();
      offset = 0;
    } else {
      offset = end + 120;
      paused = true;
    }
  }
  race.advance(offset);
}
function control(q) {
  const n = Number(q.get("value"));
  switch (q.get("action")) {
    case "pause":
      paused = !paused;
      break;
    case "loop":
      loop = !loop;
      break;
    case "speed":
      if ([1, 5, 10, 30, 60].includes(n)) speed = n;
      break;
    case "seek":
      if (Number.isInteger(n) && n >= 0 && n <= end + 120) {
        offset = n;
        race = new Race();
        race.advance(n);
      }
      break;
    case "device": {
      const d = race.devices[n];
      if (d) d.online = !d.online;
      break;
    }
  }
}
createServer(async (req, res) => {
  res.setHeader("Cache-Control", "no-store");
  const send = (status, body, type = "text/plain") => {
    res.writeHead(status, { "Content-Type": type });
    res.end(body);
  };
  const json = (data) => send(200, JSON.stringify(data), "application/json");
  try {
    if (req.headers.host !== new URL(base).host) return send(403, "Local only");
    const url = new URL(req.url, base),
      path = url.pathname;
    tick();
    if (
      req.method === "POST" &&
      path === "/sim/control" &&
      req.headers.origin === base
    )
      control(url.searchParams);
    else if (req.method !== "GET" && req.method !== "HEAD")
      return send(405, "GET only");
    if (path === "/sim/control")
      return json({
        time: race.time,
        speed,
        paused,
        loop,
        end,
        results: race.results,
        log: race.log.slice(0, 9),
        devices: race.devices.map(({ frame, ...d }) => d),
      });
    if (path === "/api/race") {
      const d = race.devices[url.searchParams.get("screen") === "2" ? 13 : 12];
      return d.online ? json(d.frame) : send(503, "Offline");
    }
    if (path === "/sim/" || path === "/sim")
      return send(
        200,
        await readFile(new URL("control.html", import.meta.url)),
        types[".html"],
      );
    if (path === "/watch") {
      res.writeHead(302, { Location: "/watch/" + url.search });
      return res.end();
    }
    if (path === "/" || path === "/index.html") {
      const reply = await entryResponse(
        new Request(url, { headers: req.headers }),
        {
          ASSETS: {
            fetch: async () =>
              new Response(await readFile(build + "index.html")),
          },
        },
      );
      return send(200, await reply.text(), types[".html"]);
    }
    const root = path.startsWith("/watch/") ? watch : build;
    const file = resolve(
      root,
      decodeURIComponent(
        root === watch ? path.slice(7) || "index.html" : path.slice(1),
      ),
    );
    if (!file.startsWith(resolve(root) + sep) || file.includes(".env"))
      return send(403, "Forbidden");
    send(
      200,
      await readFile(file),
      types[extname(file)] || "application/octet-stream",
    );
  } catch {
    send(404, "Not found");
  }
}).listen(port, "127.0.0.1", () =>
  console.log(
    "Simulation controls " + base + "/sim/  |  Spectators " + base + "/watch/",
  ),
);
