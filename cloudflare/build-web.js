import { spawnSync } from "node:child_process";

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
process.exitCode = result.status ?? 1;
