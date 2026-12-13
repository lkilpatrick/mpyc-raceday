# Race Day docs site

The public docs and feature site, served at
[mpyc-raceday.app/docs/](https://mpyc-raceday.app/docs/) by the same
Cloudflare Worker as the app.

- `src/pages/` holds the home, features and "See the app" pages.
- `../docs/user/*.md` are the user guides, rendered to `/docs/guides/`.
- `src/img/` holds screenshots from the live site and the splash pennant.
- `build.mjs` renders everything into `dist/` with no dependencies.

## Build and preview

```sh
cd site
node build.mjs          # writes dist/
node --test test/*.test.mjs
```

Open `dist/index.html` in a browser to preview. All links are relative, so
the same files work at `/docs/` on the live site.

## How it ships

`cloudflare/stage-assets.js` (run by `npm run deploy` in `cloudflare/`) builds
this site and copies `dist/` to `.wrangler/site/docs/` next to the Flutter web
build. Nothing else is needed: the next production deploy (a push to `main`)
publishes it. The Worker serves `/docs/` straight from static assets, so no
Worker code changes.

## Keeping it honest

Only list features the app has today. Mark planned work with
`<span class="soon">Coming soon</span>` on a list item with `class="coming"`.
When the guides change, the site picks them up on the next build.

To refresh a screenshot, capture the live page at 1440 by 900 and save it as
a JPEG over the matching file in `src/img/`. The web dashboard needs a sign-in,
so its screens are not on the site yet.
