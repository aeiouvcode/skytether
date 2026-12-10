// C39 web-runtime harness: loads the real Web export from the subpath it will live at,
// proves gameplay was reached, taps, swings, samples frame times, and saves frames.
// Exit 0 = reached gameplay and played; exit 1 = FAILURE (any reason).
import puppeteer from 'puppeteer-core';
import fs from 'node:fs';

const args = Object.fromEntries(process.argv.slice(2).map(a => {
  const m = a.match(/^--([^=]+)(?:=(.*))?$/); return m ? [m[1], m[2] ?? 'true'] : [a, 'true'];
}));
const BASE0 = args.base || 'http://127.0.0.1:8100/skytether/godot/index.html';
const BASE = BASE0 + (BASE0.includes('?') ? '&' : '?') + 'qa=1';
const OUT = args.out || '/tmp/harness/out';
const BOOT_TIMEOUT = Number(args['boot-timeout'] || 90000);
const PLAY_TIMEOUT = Number(args['play-timeout'] || 20000);
const LABEL = args.label || 'run';
fs.mkdirSync(OUT, { recursive: true });

const log = [];
const errors = [];
const csp = [];
let bootMarker = null, playMarker = null;

const browser = await puppeteer.launch({
  executablePath: '/usr/bin/google-chrome',
  headless: 'new',
  args: ['--no-sandbox', '--disable-dev-shm-usage', '--use-gl=angle',
         '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
         '--disable-features=Translate', '--mute-audio'],
});

const page = await browser.newPage();
await page.setViewport({ width: 412, height: 915, deviceScaleFactor: 2.625, isMobile: true, hasTouch: true });

page.on('console', m => {
  const t = m.text();
  log.push({ type: m.type(), text: t });
  if (t.includes('SKYBOOT')) bootMarker = t;
  if (t.includes('SKYPLAY')) playMarker = t;
  if (/Content Security Policy|Refused to/i.test(t)) csp.push(t);
  if (m.type() === 'error') errors.push(t);
});
page.on('pageerror', e => errors.push('pageerror: ' + e.message));
page.on('requestfailed', r => errors.push('requestfailed: ' + r.url() + ' ' + (r.failure()?.errorText || '')));

const result = { label: LABEL, url: BASE, reachedGameplay: false, played: false,
                 viewport: null, bootMarker: null, playMarker: null,
                 cspViolations: csp, consoleErrors: errors, frames: null,
                 shots: {}, notes: [] };

const t0 = Date.now();
try {
  await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 60000 });
  result.viewport = await page.evaluate(() => ({
    innerWidth: window.innerWidth, innerHeight: window.innerHeight,
    dpr: window.devicePixelRatio, maxTouchPoints: navigator.maxTouchPoints,
    coarse: window.matchMedia('(pointer: coarse)').matches,
  }));

  // 1. reached gameplay = the engine booted and is drawing the scene (SKYBOOT marker)
  const bootDeadline = Date.now() + BOOT_TIMEOUT;
  while (!bootMarker && Date.now() < bootDeadline) await new Promise(r => setTimeout(r, 250));
  if (!bootMarker) {
    await page.screenshot({ path: `${OUT}/${LABEL}_00_no_boot.png` });
    result.shots.noBoot = `${OUT}/${LABEL}_00_no_boot.png`;
    result.notes.push('no SKYBOOT marker before the boot deadline; engine did not reach gameplay');
  } else {
    result.reachedGameplay = true;
    result.bootMarker = bootMarker;
    await new Promise(r => setTimeout(r, 1200));
    await page.screenshot({ path: `${OUT}/${LABEL}_01_start_prompt.png` });
    result.shots.startPrompt = `${OUT}/${LABEL}_01_start_prompt.png`;

    // 2. start the game with a real touch tap, then swing with a drag
    await page.touchscreen.tap(206, 560);
    const playDeadline = Date.now() + PLAY_TIMEOUT;
    while (!playMarker && Date.now() < playDeadline) await new Promise(r => setTimeout(r, 200));
    if (playMarker) {
      result.played = true;
      result.playMarker = playMarker;

      // frame-time sampler in page context
      await page.evaluate(() => {
        window.__ft = []; let last = performance.now();
        const tick = t => { window.__ft.push(t - last); last = t; requestAnimationFrame(tick); };
        requestAnimationFrame(tick);
      });

      // swing: touch drag upward on the right half (touch-mode swing gesture)
      const cdp = await page.createCDPSession();
      const touch = (type, x, y) => cdp.send('Input.dispatchTouchEvent', {
        type, touchPoints: type === 'touchEnd' ? [] : [{ x, y, id: 1 }] });
      await touch('touchStart', 300, 700);
      for (let i = 1; i <= 8; i++) { await touch('touchMove', 300, 700 - i * 40); await new Promise(r => setTimeout(r, 40)); }
      await touch('touchEnd', 300, 380);
      // desktop swing key too, so the same run proves the keyboard path in a desktop build
      await page.keyboard.down('e'); await new Promise(r => setTimeout(r, 900)); await page.keyboard.up('e');

      await new Promise(r => setTimeout(r, 2500));
      result.frames = await page.evaluate(() => {
        const f = (window.__ft || []).slice(2);
        if (!f.length) return null;
        const s = [...f].sort((a, b) => a - b);
        const q = p => s[Math.min(s.length - 1, Math.floor(p * s.length))];
        return { samples: f.length, p50_ms: +q(0.5).toFixed(1), p95_ms: +q(0.95).toFixed(1),
                 min_ms: +s[0].toFixed(1), max_ms: +s[s.length - 1].toFixed(1) };
      });
      await page.screenshot({ path: `${OUT}/${LABEL}_02_gameplay.png` });
      result.shots.gameplay = `${OUT}/${LABEL}_02_gameplay.png`;
    } else {
      result.notes.push('start prompt shown but no SKYPLAY marker after the tap');
      await page.screenshot({ path: `${OUT}/${LABEL}_02_no_play.png` });
      result.shots.noPlay = `${OUT}/${LABEL}_02_no_play.png`;
    }
  }
} catch (e) {
  result.notes.push('harness exception: ' + e.message);
} finally {
  result.elapsed_s = +((Date.now() - t0) / 1000).toFixed(1);
  result.cspViolations = csp; result.consoleErrors = errors;
  result.pass = result.reachedGameplay && result.played;
  fs.writeFileSync(`${OUT}/${LABEL}_result.json`, JSON.stringify(result, null, 2));
  console.log(JSON.stringify({ pass: result.pass, reachedGameplay: result.reachedGameplay,
    played: result.played, viewport: result.viewport, boot: result.bootMarker,
    play: result.playMarker, frames: result.frames, csp: csp.length,
    errors: errors.length, elapsed_s: result.elapsed_s, notes: result.notes,
    shots: result.shots }, null, 2));
  await browser.close();
  process.exit(result.pass ? 0 : 1);
}
