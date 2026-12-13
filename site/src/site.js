// Swaps a screenshot for the live demo when someone presses Play.
// The demo runs on mpyc-raceday.app; loading it only on request keeps the
// docs site fast and avoids starting the map until a visitor wants it.
document.querySelectorAll('[data-live-demo]').forEach((frame) => {
  const button = frame.querySelector('button');
  if (!button) return;
  button.addEventListener('click', () => {
    const iframe = document.createElement('iframe');
    iframe.src = frame.dataset.liveDemo;
    iframe.title = 'MPYC Race Day live demo';
    iframe.loading = 'eager';
    iframe.allow = 'fullscreen';
    frame.replaceChildren(iframe);
  });
});
