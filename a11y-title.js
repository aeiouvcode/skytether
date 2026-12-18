/* A keyboard user must be able to START the game, and a touch user must see no change.
 *
 * The keys already work once play begins - src/main.js binds keydown on the window - but the
 * title overlay, which is the only way in, was a plain div with a click listener: it was not a
 * focus stop, it had no name, and nothing on it answered a key. So a keyboard user could reach
 * the named canvas and the mute button and still never get past the title.
 *
 * This makes the overlay a button that answers Enter and Space by calling click(), which runs
 * the page's own handler rather than duplicating it. The only visual change is the focus ring in
 * style.css, and that paints on :focus-visible, so a mouse or touch player sees what they saw.
 * A file rather than an inline script because this page's CSP is script-src 'self'.
 */
(function () {
  var t = document.getElementById('title');
  if (!t) return;
  t.setAttribute('role', 'button');
  t.setAttribute('tabindex', '0');
  t.setAttribute('aria-label', 'Start: tap or press Enter to play');
  t.addEventListener('keydown', function (e) {
    if (e.key === 'Enter' || e.key === ' ' || e.key === 'Spacebar') {
      e.preventDefault();
      t.click();
    }
  });
})();
