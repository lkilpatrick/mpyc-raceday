import { accessSync, cpSync, rmSync } from "node:fs";
import { basename } from "node:path";
import { fileURLToPath } from "node:url";
import { build as buildDocs } from "../site/build.mjs";

const source = new URL("../build/web/", import.meta.url);
const target = new URL(".wrangler/site/", import.meta.url);
const docs = new URL("../site/dist/", import.meta.url);
for (const name of ["index.html", "main.dart.js", "flutter_bootstrap.js"]) {
  accessSync(new URL(name, source));
}
// A reused Flutter output directory may still have the retired demo archive.
const safe = path => basename(path) !== "december-replays.json" &&
  !/^(?:\.env|service-account)|\.(?:csv|xlsx?|key|pem|map)$/i.test(basename(path));
// Only clear this script's generated copy. Keep the Flutter build intact.
rmSync(target, { recursive: true, force: true });
cpSync(source, target, { recursive: true, filter: safe });

// The docs site (site/) is plain HTML served at /docs/ next to the app.
buildDocs();
accessSync(new URL("index.html", docs));
cpSync(fileURLToPath(docs), fileURLToPath(new URL("docs/", target)), { recursive: true, filter: safe });
