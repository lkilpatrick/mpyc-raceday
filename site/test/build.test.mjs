import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { build, renderMarkdown } from '../build.mjs';

const dist = join(dirname(fileURLToPath(import.meta.url)), '..', 'dist');

test('renders headings, lists, tables and links', () => {
  const { html, title, toc } = renderMarkdown(
    '# Guide\n\nSee [crew](CREW.md#set-up).\n\n## Steps\n\n1. **One** step\n   continues\n2. Two\n\n| A | B |\n| --- | --- |\n| x | `y` |\n',
  );
  assert.equal(title, 'Guide');
  assert.deepEqual(toc, [{ id: 'steps', text: 'Steps' }]);
  assert.match(html, /<a href="crew.html#set-up">crew<\/a>/);
  assert.match(html, /<ol><li><strong>One<\/strong> step continues<\/li><li>Two<\/li><\/ol>/);
  assert.match(html, /<td><code>y<\/code><\/td>/);
});

test('renders screenshots and printable checklists', () => {
  const { html } = renderMarkdown(
    'Intro\n![The Members page](../../site/src/img/admin/members.jpg)\n\n- [ ] Radio checked\n- [ ] Flags aboard\n',
  );
  assert.match(html, /<p>Intro<\/p>/);
  assert.match(html, /<figure class="shot"><a href="..\/img\/admin\/members.jpg"><img src="..\/img\/admin\/members.jpg" alt="The Members page" loading="lazy"><\/a><figcaption>The Members page<\/figcaption><\/figure>/);
  assert.match(html, /<ul class="checklist"><li><span class="box" aria-hidden="true"><\/span>Radio checked<\/li>/);
});

test('escapes HTML in guide text', () => {
  assert.match(renderMarkdown('a <script> & b').html, /a &lt;script&gt; &amp; b/);
});

test('every local link in the built site resolves', () => {
  build();
  const pages = [];
  const walk = (dir) => {
    for (const name of readdirSync(dir, { withFileTypes: true })) {
      const path = join(dir, name.name);
      if (name.isDirectory()) walk(path);
      else if (path.endsWith('.html')) pages.push(path);
    }
  };
  walk(dist);
  const missing = [];
  for (const page of pages) {
    const html = readFileSync(page, 'utf8');
    for (const [, ref] of html.matchAll(/(?:href|src)="([^"]+)"/g)) {
      if (/^(https?:|mailto:)/.test(ref)) continue;
      assert.ok(!ref.startsWith('/'), `${page}: ${ref} must be relative to work under /docs/`);
      const [file, fragment] = ref.split('#');
      let target = file ? resolve(dirname(page), file) : page;
      if (ref.split('#')[0].endsWith('/') || ref === './') target = join(target, 'index.html');
      if (!existsSync(target) || (fragment &&
          !readFileSync(target, 'utf8').includes(`id="${decodeURIComponent(fragment)}"`))) {
        missing.push(`${page}: ${ref}`);
      }
    }
  }
  assert.deepEqual(missing, []);
});

test('no em dashes in the site copy or the guides', () => {
  const guides = readdirSync(join(dist, 'guides')).map((name) => join('guides', name));
  for (const file of ['index.html', 'features.html', 'app.html', 'privacy.html', 'support.html', ...guides]) {
    assert.ok(!readFileSync(join(dist, file), 'utf8').includes('\u2014'), file);
  }
});

test('both live demo buttons target the simulator and keep the chart opt-in', () => {
  build();
  for (const file of ['index.html', 'app.html']) {
    const page = readFileSync(join(dist, file), 'utf8');
    assert.match(page, /data-live-demo="https:\/\/mpyc-raceday\.app\/watch\/\?demo=1"[^>]*>[\s\S]*?<button/);
    assert.doesNotMatch(page, /<iframe/);
    assert.match(page, /href="https:\/\/mpyc-raceday\.app\/\?web=1"/);
  }
});

test('every page loads Google Analytics once in the head, with signals and ad personalization off', () => {
  build();
  const pages = [];
  const walk = (dir) => {
    for (const name of readdirSync(dir, { withFileTypes: true })) {
      const path = join(dir, name.name);
      if (name.isDirectory()) walk(path);
      else if (path.endsWith('.html')) pages.push(path);
    }
  };
  walk(dist);
  assert.ok(pages.length > 5);
  for (const page of pages) {
    const head = readFileSync(page, 'utf8').split('</head>')[0];
    const tags = head.match(/googletagmanager\.com\/gtag\/js\?id=G-Z80TDK5XGK/g) || [];
    assert.equal(tags.length, 1, page);
    assert.match(head, /gtag\('config', 'G-Z80TDK5XGK', \{ allow_google_signals: false, allow_ad_personalization_signals: false \}\)/, page);
  }
});

test('site events only fire through a guarded gtag call', () => {
  const script = readFileSync(join(dirname(fileURLToPath(import.meta.url)), '..', 'src', 'site.js'), 'utf8');
  assert.match(script, /typeof gtag === 'function'/);
  const direct = script.split('\n').filter((line) => /gtag\(/.test(line) && !/typeof gtag/.test(line));
  assert.deepEqual(direct, []);
  for (const name of ['app_download_click', 'open_web_app', 'open_race_display', 'play_live_demo', 'generate_lead', 'guide_read']) {
    assert.ok(script.includes(`'${name}'`), name);
  }
});
