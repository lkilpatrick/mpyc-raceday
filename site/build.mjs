// Builds the MPYC Race Day docs site into site/dist.
// No dependencies: run with `node build.mjs` from this folder (Node 18+).
// cloudflare/stage-assets.js runs this and serves the result at /docs/ on
// mpyc-raceday.app, so every link here is relative.
//
// - src/pages/*.html are page bodies, wrapped in src/layout.html.
// - ../docs/user/*.md are the user guides, rendered to dist/guides/.
// - src/img and src/style.css are copied as they are.

import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const src = join(here, 'src');
const guidesDir = join(here, '..', 'docs', 'user');
const out = join(here, 'dist');

const layout = readFileSync(join(src, 'layout.html'), 'utf8');

// Guide file -> output name and nav title, in reading order.
const guides = [
  ['README.md', 'index', 'Overview'],
  ['GETTING_STARTED.md', 'getting-started', 'Getting started'],
  ['RACE_COMMITTEE.md', 'race-committee', 'Race committee'],
  ['SKIPPER.md', 'skipper', 'Skipper'],
  ['CREW.md', 'crew', 'Crew'],
  ['RACE_VIEWER.md', 'race-viewer', 'Race viewer'],
  ['CLUB_ADMIN.md', 'club-admin', 'Club administration'],
  ['ON_THE_WATER.md', 'on-the-water', 'On the water'],
  ['FAQ.md', 'faq', 'FAQ'],
  ['GLOSSARY.md', 'glossary', 'Glossary'],
];
const guideSlug = Object.fromEntries(guides.map(([file, slug]) => [file, slug]));

function escapeHtml(text) {
  return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

function slugify(text) {
  return text.toLowerCase().replace(/<[^>]+>/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
}

function rewriteHref(href) {
  const [path, hash] = href.split('#');
  if (/^[A-Z_]+\.md$/.test(path) && guideSlug[path]) {
    const target = guideSlug[path] === 'index' ? './' : `${guideSlug[path]}.html`;
    return hash ? `${target}#${hash}` : target;
  }
  return href;
}

// Guides point at site images as ../../site/src/img/... so the pictures also
// show on GitHub. The built guides live in dist/guides/, one level below img/.
function rewriteSrc(src) {
  return src.replace(/^(\.\.\/)+site\/src\/img\//, '../img/');
}

const imageLine = /^!\[([^\]]*)\]\(([^)\s]+)\)\s*$/;

function inline(text) {
  const codes = [];
  let html = escapeHtml(text).replace(/`([^`]+)`/g, (_, code) => {
    codes.push(`<code>${code}</code>`);
    return `\u0000${codes.length - 1}\u0000`;
  });
  html = html
    .replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, label, href) => {
      const target = rewriteHref(href.replace(/&amp;/g, '&'));
      const external = /^https?:/.test(target) ? ' rel="noopener"' : '';
      return `<a href="${escapeHtml(target)}"${external}>${label}</a>`;
    })
    .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
    .replace(/(^|[\s(])\*([^*\s][^*]*)\*/g, '$1<em>$2</em>');
  return html.replace(/\u0000(\d+)\u0000/g, (_, i) => codes[Number(i)]);
}

function splitRow(line) {
  return line.trim().replace(/^\|/, '').replace(/\|$/, '').split('|').map((cell) => cell.trim());
}

// A small Markdown renderer for the subset the guides use: headings,
// paragraphs, ordered and unordered lists (with wrapped lines), "[ ]"
// checklists, tables, block quotes, images on their own line and inline
// bold, italics, code and links.
export function renderMarkdown(markdown) {
  const lines = markdown.replace(/\r\n/g, '\n').split('\n');
  const html = [];
  const toc = [];
  let title = '';
  let i = 0;

  while (i < lines.length) {
    const line = lines[i];
    if (!line.trim()) {
      i++;
      continue;
    }

    const image = line.match(imageLine);
    if (image) {
      const alt = escapeHtml(image[1]);
      const src = escapeHtml(rewriteSrc(image[2]));
      html.push(
        `<figure class="shot"><a href="${src}"><img src="${src}" alt="${alt}" loading="lazy"></a>` +
          (alt ? `<figcaption>${alt}</figcaption>` : '') +
          '</figure>',
      );
      i++;
      continue;
    }

    const heading = line.match(/^(#{1,4})\s+(.*)$/);
    if (heading) {
      const level = heading[1].length;
      const text = inline(heading[2]);
      const id = slugify(heading[2]);
      if (level === 1 && !title) title = heading[2].replace(/\*\*/g, '');
      if (level === 2) toc.push({ id, text });
      html.push(`<h${level} id="${id}">${text}</h${level}>`);
      i++;
      continue;
    }

    if (line.trim().startsWith('|') && lines[i + 1] && /^\s*\|?\s*:?-{3,}/.test(lines[i + 1])) {
      const head = splitRow(line);
      i += 2;
      const rows = [];
      while (i < lines.length && lines[i].trim().startsWith('|')) {
        rows.push(splitRow(lines[i]));
        i++;
      }
      html.push(
        '<div class="table-wrap"><table><thead><tr>' +
          head.map((cell) => `<th>${inline(cell)}</th>`).join('') +
          '</tr></thead><tbody>' +
          rows.map((row) => '<tr>' + row.map((cell) => `<td>${inline(cell)}</td>`).join('') + '</tr>').join('') +
          '</tbody></table></div>',
      );
      continue;
    }

    if (line.startsWith('>')) {
      const quote = [];
      while (i < lines.length && lines[i].startsWith('>')) {
        quote.push(lines[i].replace(/^>\s?/, ''));
        i++;
      }
      html.push(`<blockquote><p>${inline(quote.join(' '))}</p></blockquote>`);
      continue;
    }

    const listStart = line.match(/^(\s*)([-*]|\d+\.)\s+/);
    if (listStart) {
      const ordered = /\d/.test(listStart[2]);
      const items = [];
      while (i < lines.length) {
        const current = lines[i];
        const item = current.match(/^\s*([-*]|\d+\.)\s+(.*)$/);
        if (item && /\d/.test(item[1]) === ordered) {
          items.push(item[2]);
          i++;
        } else if (current.trim() && /^\s{2,}\S/.test(current) && items.length) {
          items[items.length - 1] += ' ' + current.trim();
          i++;
        } else if (!current.trim() && lines[i + 1] && /^\s*([-*]|\d+\.)\s+/.test(lines[i + 1])) {
          i++;
        } else {
          break;
        }
      }
      const tag = ordered ? 'ol' : 'ul';
      const checklist = !ordered && items.every((text) => /^\[ \]\s/.test(text));
      html.push(
        (checklist ? `<${tag} class="checklist">` : `<${tag}>`) +
          items
            .map((text) =>
              checklist
                ? `<li><span class="box" aria-hidden="true"></span>${inline(text.replace(/^\[ \]\s+/, ''))}</li>`
                : `<li>${inline(text)}</li>`,
            )
            .join('') +
          `</${tag}>`,
      );
      continue;
    }

    const paragraph = [];
    while (
      i < lines.length &&
      lines[i].trim() &&
      !imageLine.test(lines[i]) &&
      !/^(#{1,4})\s/.test(lines[i]) &&
      !/^\s*([-*]|\d+\.)\s+/.test(lines[i]) &&
      !lines[i].trim().startsWith('|') &&
      !lines[i].startsWith('>')
    ) {
      paragraph.push(lines[i].trim());
      i++;
    }
    html.push(`<p>${inline(paragraph.join(' '))}</p>`);
  }

  return { html: html.join('\n'), title, toc };
}

function page({ title, description, body, active, depth = 0 }) {
  // Links are relative so the site works under /docs/ on mpyc-raceday.app.
  const root = depth === 0 ? './' : '../'.repeat(depth);
  const nav = (name) => (active === name ? ' aria-current="page"' : '');
  return layout
    .replaceAll('{{title}}', escapeHtml(title))
    .replaceAll('{{description}}', escapeHtml(description))
    .replaceAll('{{root}}', root)
    .replaceAll('{{nav-home}}', nav('home'))
    .replaceAll('{{nav-features}}', nav('features'))
    .replaceAll('{{nav-app}}', nav('app'))
    .replaceAll('{{nav-guides}}', nav('guides'))
    .replaceAll('{{year}}', String(new Date().getFullYear()))
    .replace('{{body}}', () => body.replaceAll('{{root}}', root));
}

function write(path, content) {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, content);
}

export function build() {
  rmSync(out, { recursive: true, force: true });
  mkdirSync(out, { recursive: true });
  cpSync(join(src, 'img'), join(out, 'img'), { recursive: true });
  cpSync(join(src, 'style.css'), join(out, 'style.css'));
  if (existsSync(join(src, 'site.js'))) cpSync(join(src, 'site.js'), join(out, 'site.js'));

  const pages = {
    'index.html': ['home', 'RaceDay', 'Run club racing from one app: courses, starts, check-in, finishes, live tracking and results.'],
    'features.html': ['features', 'Features', 'Everything RaceDay does for the race committee, racers, members ashore and club officers.'],
    'app.html': ['app', 'See the app', 'The RaceDay desktop views, the live demo and the splash screen.'],
    'privacy.html': ['privacy', 'Privacy Policy', 'Privacy policy and account deletion instructions for RaceDay.'],
    'support.html': ['support', 'Support', 'Help, user guides and contact information for RaceDay.'],
  };
  for (const [file, [active, title, description]] of Object.entries(pages)) {
    const body = readFileSync(join(src, 'pages', file), 'utf8');
    write(join(out, file), page({ title: title === 'RaceDay' ? title : `${title} | RaceDay`, description, body, active }));
  }

  const guideFiles = new Set(readdirSync(guidesDir).filter((name) => name.endsWith('.md')));
  const sidebar = guides
    .filter(([file]) => guideFiles.has(file))
    .map(([file, slug, label]) => ({ file, href: slug === 'index' ? './' : `${slug}.html`, label }));

  for (const [file, slug] of guides) {
    if (!guideFiles.has(file)) continue;
    const { html, title, toc } = renderMarkdown(readFileSync(join(guidesDir, file), 'utf8'));
    const side =
      '<nav class="guide-nav" aria-label="Guides"><p class="eyebrow">Guides</p><ul>' +
      sidebar
        .map((link) => `<li><a href="${link.href}"${link.file === file ? ' aria-current="page"' : ''}>${link.label}</a></li>`)
        .join('') +
      '</ul>' +
      (toc.length
        ? '<p class="eyebrow">On this page</p><ul class="toc">' +
          toc.map((entry) => `<li><a href="#${entry.id}">${entry.text}</a></li>`).join('') +
          '</ul>'
        : '') +
      '</nav>';
    const body = `<div class="container guide-layout">${side}<article class="prose">${html}</article></div>`;
    write(
      join(out, 'guides', `${slug}.html`),
      page({ title: `${title} | RaceDay`, description: `${title} for RaceDay.`, body, active: 'guides', depth: 1 }),
    );
  }

  console.log(`Built ${Object.keys(pages).length} pages and ${sidebar.length} guides into ${out}`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) build();
