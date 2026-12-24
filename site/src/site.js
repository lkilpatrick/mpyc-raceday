// Google Analytics events. The tag is loaded in layout.html; if it is blocked
// or missing, gtag is undefined and nothing is sent. Events carry only which
// link or page was used, never anything a visitor typed.
function track(name, params) {
  if (typeof gtag === 'function') gtag('event', name, params || {});
}

// Where on the page an element sits, so header, footer and page links can be told apart.
function section(element) {
  if (element.closest('.site-header')) return 'header';
  if (element.closest('.site-footer')) return 'footer';
  if (element.closest('.guide-nav')) return 'guide_nav';
  if (element.closest('.hero')) return 'hero';
  return 'content';
}

// Swaps a screenshot for the live demo when someone presses Play.
// The demo runs on mpyc-raceday.app; loading it only on request keeps the
// docs site fast and avoids starting the map until a visitor wants it.
document.querySelectorAll('[data-live-demo]').forEach((frame) => {
  const button = frame.querySelector('button');
  if (!button) return;
  button.addEventListener('click', () => {
    track('play_live_demo', { page_section: section(frame) });
    const iframe = document.createElement('iframe');
    iframe.src = frame.dataset.liveDemo;
    iframe.title = 'RaceDay live demo';
    iframe.loading = 'eager';
    iframe.allow = 'fullscreen';
    frame.replaceChildren(iframe);
  });
});

// Store links: apps.apple.com and play.google.com, or any element marked
// data-store="ios|android|web" (for example a future download button).
function storeFor(element, url) {
  const marked = element.dataset.store;
  if (marked === 'ios' || marked === 'android' || marked === 'web') return marked;
  if (!url) return null;
  if (url.hostname === 'apps.apple.com' || url.hostname === 'itunes.apple.com') return 'ios';
  if (url.hostname === 'play.google.com') return 'android';
  return null;
}

// Which guide this page is, from its file name (guides/skipper.html -> skipper).
const guideName = document.querySelector('.guide-layout')
  ? (location.pathname.split('/').pop() || 'index').replace(/\.html$/, '') || 'index'
  : null;

document.addEventListener('click', (event) => {
  const element = event.target.closest && event.target.closest('a[href], [data-store]');
  if (!element) return;
  let url = null;
  try {
    if (element.href) url = new URL(element.href, location.href);
  } catch (error) {
    url = null;
  }
  const where = section(element);

  const store = storeFor(element, url);
  if (store) {
    track('app_download_click', { store, page_section: where });
    return;
  }
  if (!url) return;

  const appHost = url.hostname === 'mpyc-raceday.app' || url.hostname === location.hostname;
  if (appHost && url.pathname === '/' && url.searchParams.get('web') === '1') {
    track('open_web_app', { page_section: where });
  } else if (appHost && url.pathname.startsWith('/watch/')) {
    const mode = url.searchParams.has('demo') ? 'demo' : url.searchParams.has('replays') ? 'replays' : 'live';
    track('open_race_display', { mode, page_section: where });
  } else if (/(^|\.)mpyc\.org$/.test(url.hostname)) {
    track('contact_club_click', { page_section: where });
  } else if (guideName && element.closest('.toc')) {
    track('guide_section_click', { guide: guideName, section: url.hash.slice(1) });
  }
});

// Any form on the site counts as a lead when sent. Only the form's id or name
// is recorded, never its fields.
document.addEventListener('submit', (event) => {
  const form = event.target;
  if (!(form instanceof HTMLFormElement)) return;
  track('generate_lead', { form_id: form.id || form.getAttribute('name') || 'form' });
});

// Guide engagement: one event when a reader reaches the end of a guide.
const guideBody = guideName && document.querySelector('.guide-layout .prose');
if (guideBody && 'IntersectionObserver' in window) {
  const end = document.createElement('span');
  end.setAttribute('aria-hidden', 'true');
  guideBody.appendChild(end);
  const observer = new IntersectionObserver((entries) => {
    if (entries.some((entry) => entry.isIntersecting)) {
      track('guide_read', { guide: guideName });
      observer.disconnect();
    }
  });
  observer.observe(end);
}
