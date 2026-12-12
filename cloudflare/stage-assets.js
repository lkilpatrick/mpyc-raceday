import { accessSync, cpSync, rmSync } from "node:fs";
import { basename } from "node:path";

const source = new URL("../build/web/", import.meta.url);
const target = new URL(".wrangler/site/", import.meta.url);
for (const name of ["index.html", "main.dart.js", "flutter_bootstrap.js"]) {
  accessSync(new URL(name, source));
}
// Only clear this script's generated copy. Keep the Flutter build intact.
rmSync(target, { recursive: true, force: true });
cpSync(source, target, {
  recursive: true,
  filter: path => !/^(?:\.env|service-account)|\.(?:csv|xlsx?|key|pem|map)$/i.test(basename(path)),
});
