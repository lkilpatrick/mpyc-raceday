function platformFor(request) {
  const agent = request.headers.get("user-agent") || "";
  if (/Android/i.test(agent)) return "Android";
  if (/iPhone|iPad|iPod|Macintosh.*Mobile\//i.test(agent)) return "iOS";
  return null;
}

function storeUrl(platform, env) {
  if (platform === "iOS" && /^[1-9][0-9]{5,14}$/.test(env.IOS_APP_ID || "")) {
    return "https://apps.apple.com/app/id" + env.IOS_APP_ID;
  }
  if (platform === "Android" && /^[a-zA-Z]\w*(\.[a-zA-Z]\w*)+$/.test(env.ANDROID_PACKAGE_ID || "")) {
    return "https://play.google.com/store/apps/details?id=" + env.ANDROID_PACKAGE_ID;
  }
  return null;
}

export async function entryResponse(request, env) {
  const url = new URL(request.url);
  const platform = platformFor(request);
  // Only the bare landing URL routes to stores. Keep all callback parameters
  // on this origin, including PKCE codes, errors and explicit web requests.
  const mobile = platform && !url.search && ["GET", "HEAD"].includes(request.method);
  const headers = {
    "Cache-Control": "private, no-store",
    "Vary": "User-Agent",
    "Referrer-Policy": "no-referrer",
  };
  if (!mobile) {
    const asset = await env.ASSETS.fetch(request);
    const response = new Response(asset.body, asset);
    for (const [key, value] of Object.entries(headers)) response.headers.set(key, value);
    return response;
  }

  const location = storeUrl(platform, env);
  if (location) return new Response(null, {status: 302, headers: {...headers, Location: location}});
  return new Response(request.method === "HEAD" ? null : comingSoon(platform, env), {
    headers: {...headers, "Content-Type": "text/html; charset=utf-8"},
  });
}

function esc(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function comingSoon(platform, env = {}) {
  const isMpyc = !env.CLUB_SLUG || env.CLUB_SLUG === "mpyc";
  const clubName = esc(
    env.CLUB_NAME || (isMpyc ? "Monterey Peninsula Yacht Club" : "RaceDay Yacht Club"),
  );
  const shortName = esc(
    env.CLUB_SHORT_NAME || (isMpyc ? "MPYC" : "RaceDay"),
  );
  const appTitle = shortName.toLowerCase().includes("race")
    ? shortName
    : `${shortName} Race Day`;
  const store = platform === "iOS" ? "the App Store" : "Google Play";
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${appTitle} for ${platform}</title>
<link rel="icon" href="/favicon.png">
<style>
*{box-sizing:border-box}body{margin:0;background:#0e2942;color:white;font-family:system-ui,sans-serif}
main{min-height:100vh;min-height:100svh;display:flex;flex-direction:column;justify-content:flex-end;
background:linear-gradient(180deg,transparent 8%,#0e294233 26%,#0e2942 60%),url(/assets/assets/images/santanas.jpg) center top/auto 62svh no-repeat}
section{width:min(100%,32rem);margin:0 auto;padding:2rem 1.6rem max(2.5rem,env(safe-area-inset-bottom))}
header{display:flex;align-items:center;gap:.8rem;font-weight:650;letter-spacing:.01em}
img{border-radius:12px;background:white}h1{font-size:clamp(2.1rem,8vw,3rem);line-height:1.08;margin:1.3rem 0 1rem;letter-spacing:-.04em}
p{color:#dbe6ee;line-height:1.55;font-size:1.05rem;margin:0 0 1.6rem}
a{display:block;text-align:center;border-radius:12px;background:#fff;color:#103652;text-decoration:none;padding:1rem;font-weight:700}
@media (max-height:560px){main{background:#0e2942}}
</style>
</head>
<body><main><section>
<header><img src="/icons/Icon-192.png" width="48" height="48" alt="">${clubName}</header>
<h1>${appTitle}<br>for ${platform}</h1>
<p>Coming soon to ${store}. In the meantime, you can sign in or create an account on the web.</p>
<a href="/watch/" style="margin-bottom:.75rem;background:#70efda">Watch race · 5 min delay</a>
<a href="/watch/?demo=1" style="margin-bottom:.75rem">Play race demo</a>
<a href="/watch/?replays=1" style="margin-bottom:.75rem">Past race replays</a>
<a href="/?web=1">Continue on the web &rarr;</a>
<a href="/docs/" style="margin-top:.75rem">Docs</a>
</section></main></body></html>`;
}
