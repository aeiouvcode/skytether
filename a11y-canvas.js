/* A keyboard user must be able to find and SEE the city, and a touch user must see no change.
 *
 * The keys already work: src/main.js binds keydown on the window - Space jumps, M opens the big map,
 * N toggles sound - so they fire without any focus at all. What was missing is disclosure: the main
 * canvas had no name, no tab stop and nothing told a keyboard user those keys existed. This names the
 * canvas the renderer creates (everything that is not the minimap), puts it in the tab order, and
 * paints a ring only after the first real key press. A file because this page's CSP is script-src
 * 'self', which refuses inline scripts silently.
 */
(function () {
  var root = document.documentElement, set = false;
  window.addEventListener('keydown', function () { if (!set) { set = true; root.classList.add('kb'); } }, true);
  var tries = 0;
  (function find() {
    // three.js creates canvases for textures too: pick the one that is actually laid out on the page,
    // not merely present in memory.
    var c = null, all = document.querySelectorAll('canvas');
    for (var i = 0; i < all.length; i++) {
      var el = all[i];
      if (el.id === 'minimap') continue;
      if (!el.isConnected || !el.parentElement) continue;
      if (el.clientWidth < 40 || el.clientHeight < 40) continue;
      c = el;
    }
    if (c) {
      c.setAttribute('tabindex', '0');
      c.setAttribute('role', 'application');
      c.setAttribute('aria-label', 'Skytether, a grid city. Space jumps, M opens the big map, N toggles sound.');
      return;
    }
    if (tries++ < 300) requestAnimationFrame(find);
  })();
})();
