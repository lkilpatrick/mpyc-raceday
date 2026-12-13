import { readFileSync, writeFileSync, mkdirSync, cpSync, mkdtempSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { resolve, basename } from "node:path";
import { clubConfig } from "./club-config.js";

const club = clubConfig(JSON.parse(readFileSync(process.argv[2], "utf8")));
const slug = club.CLUB_SLUG;
const name = "raceday-" + slug;
const parent = resolve(".wrangler", slug);
mkdirSync(parent, {recursive:true});
const dir = mkdtempSync(resolve(parent, "release-"));
const file = resolve(dir, "club.json");
if (/[\s&|<>^%]/.test(dir)) throw new Error('Use a simple workspace path for Flutter builds');
const output = resolve(dir, "build");
const site = resolve(dir, "site");
writeFileSync(file, JSON.stringify(club));
const result = spawnSync("flutter", [
  "build", "web", "--release", "--no-web-resources-cdn", "-t", "lib/main_web.dart",
  "--dart-define-from-file=" + file, "--output=" + output,
], { cwd: "..", stdio: "inherit", shell: process.platform === "win32" });
if (result.status !== 0) throw result.error ?? new Error("Flutter build failed");
cpSync(output, site, {recursive:true, filter: path =>
  basename(path) !== "december-replays.json" &&
  !/^(?:\.env|service-account|splash|icons|favicon\.png|burgee\.png)|\.(?:csv|xlsx?|key|pem|map)$/i.test(basename(path))});
const index = resolve(site,"index.html");
const html = readFileSync(index,"utf8").replaceAll("MPYC Race Day", club.CLUB_SHORT_NAME + " Race Day")
  .replaceAll("Monterey Peninsula Yacht Club", club.CLUB_NAME)
  .replace(/<picture id="splash">[\s\S]*?<\/picture>/, "")
  .replace(/<link rel="(?:apple-touch-icon|icon)"[^>]*>/g, "");
writeFileSync(index,html);
const manifest = resolve(site,"manifest.json");
const meta=JSON.parse(readFileSync(manifest,"utf8"));
Object.assign(meta,{ name:club.CLUB_NAME + " Race Day", short_name:club.CLUB_SHORT_NAME,
  description:club.CLUB_NAME,icons:[] });
writeFileSync(manifest,JSON.stringify(meta));
const config = resolve(dir,"wrangler.json");
writeFileSync(config,JSON.stringify({
  name, main:"../../../src/index.js", compatibility_date:"2026-12-01", workers_dev:true,
  assets:{directory:"site",binding:"ASSETS",not_found_handling:"single-page-application",run_worker_first:["/api/*"]},
  // Push outbox drain; a no-op until this club's push secrets are set.
  triggers:{crons:["* * * * *"]},
  vars:{ WORKER_NAME:name, CLUB_SLUG:slug, CLUB_NAME:club.CLUB_NAME, CLUB_SHORT_NAME:club.CLUB_SHORT_NAME,
    SUPABASE_URL:club.SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY:club.SUPABASE_PUBLISHABLE_KEY },
},null,2));
console.log("Review the club and project, then run: npx wrangler deploy --config " + JSON.stringify(config));
