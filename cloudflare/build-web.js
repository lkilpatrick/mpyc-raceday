import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";

const key = process.env.CARTO_BASEMAPS_API_KEY;
if (!key || !/^[A-Za-z0-9._-]+$/.test(key)) {
  throw new Error("Set CARTO_BASEMAPS_API_KEY to the client map key.");
}
const result = spawnSync("flutter", [
  "build", "web", "--release", "--no-web-resources-cdn", "--pwa-strategy=none",
  "-t", "lib/main_web.dart", "--dart-define=BACKEND=supabase",
  "--dart-define=CARTO_BASEMAPS_API_KEY=" + key,
], { cwd: "..", stdio: "inherit", shell: process.platform === "win32" });
if (result.error) throw result.error;
if (result.status !== 0) {
  process.exitCode = result.status ?? 1;
} else {
  // The static /watch/ page is not compiled by Flutter, so stamp the same
  // client key into its copy in the build output.
  const placeholder = "__CARTO_BASEMAPS_API_KEY__";
  const watch = new URL("../build/web/watch/screen.mjs", import.meta.url);
  const source = readFileSync(watch, "utf8");
  if (!source.includes(placeholder)) {
    throw new Error("CARTO key placeholder missing from build/web/watch/screen.mjs");
  }
  writeFileSync(watch, source.replaceAll(placeholder, key));
}
