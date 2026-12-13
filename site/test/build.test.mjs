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
      if (/^(https?:|mailto:|#)/.test(ref)) continue;
      assert.ok(!ref.startsWith('/'), `${page}: ${ref} must be relative to work under /docs/`);
      let target = resolve(dirname(page), ref.split('#')[0]);
      if (ref.split('#')[0].endsWith('/') || ref === './') target = join(target, 'index.html');
      if (!existsSync(target)) missing.push(`${page}: ${ref}`);
    }
  }
  assert.deepEqual(missing, []);
});

test('no em dashes in the site copy', () => {
  for (const file of ['index.html', 'features.html', 'app.html']) {
    assert.ok(!readFileSync(join(dist, file), 'utf8').includes('—'), file);
  }
});
