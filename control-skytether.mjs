#!/usr/bin/env node
// control-skytether.mjs - control CLI for the SKYTETHER Godot project (RULE 5).
// Subcommands: doctor | snapshot | screenshot | wait-settle | interact
// Always JSON on stdout. Errors are descriptive and exit non-zero.
// Per the 18:36 rule there is exactly one try/catch: the CLI boundary handler,
// which re-reports typed errors. Internals check explicitly and fail loud.
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, statSync, mkdirSync, readdirSync, readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { homedir } from 'node:os';
import { join } from 'node:path';

const GODOT = process.env.GODOT_BIN || join(homedir(), 'godot', 'Godot_v4.5.2-stable_linux.x86_64');
const TEMPLATES = join(homedir(), '.local/share/godot/export_templates/4.5.2.stable');
const PROJ = process.env.SKY_PROJ || join(homedir(), 'sky');
const QA = process.env.SKY_QA || '/tmp/qa';

class CliError extends Error {
  constructor(code, message) { super(message); this.code = code; }
}
const out = (obj) => { console.log(JSON.stringify(obj, null, 1)); };
const fail = (code, msg) => { throw new CliError(code, msg); };
const hasFlag = (a, f) => a.includes(f);
const argVal = (a, f, d) => { const i = a.indexOf(f); return i >= 0 && a[i + 1] ? a[i + 1] : d; };

function run(cmd, args, opts = {}) {
  const r = spawnSync(cmd, args, { encoding: 'utf8', timeout: opts.timeout || 120000, ...opts });
  if (r.error) fail('SPAWN_FAILED', `${cmd}: ${r.error.message}`);
  return r;
}
function git(args) {
  const r = run('git', args, { cwd: PROJ });
  if (r.status !== 0) fail('GIT_FAILED', `git ${args[0]}: ${r.stderr.trim()}`);
  return r.stdout.trim();
}
function sha256(path) {
  return createHash('sha256').update(readFileSync(path)).digest('hex');
}

function doctor() {
  const checks = [];
  const ck = (name, ok, detail) => checks.push({ name, ok, detail });
  ck('godot_binary', existsSync(GODOT), GODOT);
  ck('godot_executable', existsSync(GODOT) && (() => { const r = run(GODOT, ['--version']); return r.status === 0; })(),
     existsSync(GODOT) ? run(GODOT, ['--version']).stdout.trim() : 'missing');
  ck('web_templates', existsSync(join(TEMPLATES, 'web_nothreads_release.zip')), TEMPLATES);
  ck('project', existsSync(join(PROJ, 'project.godot')), PROJ);
  ck('scripts_dir', existsSync(join(PROJ, 'scripts', 'main.gd')), 'scripts/main.gd');
  const xvfb = spawnSync('which', ['xvfb-run'], { encoding: 'utf8' });
  ck('xvfb', xvfb.status === 0, xvfb.stdout.trim() || 'not found');
  const dirty = git(['status', '--porcelain']).split('\n').filter(Boolean).length;
  ck('git_readable', true, `dirty_files=${dirty}`);
  const ok = checks.every(c => c.ok);
  return { ok, checks };
}

function snapshot(args) {
  const head = git(['rev-parse', 'HEAD']);
  const branch = git(['rev-parse', '--abbrev-ref', 'HEAD']);
  const dirty = git(['status', '--porcelain']).split('\n').filter(Boolean);
  let remote = null;
  if (!hasFlag(args, '--no-remote')) {
    const r = run('git', ['ls-remote', 'origin', 'godot'], { cwd: PROJ });
    remote = r.status === 0 && r.stdout ? r.stdout.split('\t')[0] : 'unavailable';
  }
  const expDir = join(PROJ, 'export');
  const exp = existsSync(expDir)
    ? readdirSync(expDir).map(f => ({ file: f, bytes: statSync(join(expDir, f)).size }))
    : [];
  return { ok: true, head, branch, dirty_files: dirty, remote_godot: remote, export_files: exp };
}

function screenshot(args) {
  const extra = argVal(args, '--extra', null);
  // C38: portrait/phone renders need an explicit resolution and frame list
  const res = argVal(args, '--res', null);
  const resOk = res === null || /^\d{3,4}x\d{3,4}$/.test(res);
  if (!resOk) fail('BAD_RES', `--res must look like 1080x2400, got ${res}`);
  const frameArg = argVal(args, '--frames', null);
  const framesReq = frameArg ? frameArg.split(',').map(x => parseInt(x.trim(), 10)) : null;
  if (framesReq && framesReq.some(n => !Number.isFinite(n) || n < 2 || n > 5000)) fail('BAD_FRAMES', `bad --frames ${frameArg}`);
  const flags = argVal(args, '--flags', null);
  const seq = parseInt(argVal(args, '--seq', '0'), 10);
  const maxf = parseInt(argVal(args, '--max', '480'), 10);
  const demoArgs = ['--demo'];
  if (extra) demoArgs.push(extra);
  if (flags) for (const f of flags.split(/\s+/).filter(Boolean)) demoArgs.push(f);
  if (seq > 0) demoArgs.push(`--shot-every=${seq}`, `--demo-max=${maxf}`);
  if (!seq && hasFlag(args, '--max')) demoArgs.push(`--demo-max=${maxf}`);
  if (!seq && framesReq) demoArgs.push(`--shot-frames=${framesReq.join(',')}`);
  if (hasFlag(args, '--dry-run')) {
    const staticTree = ['--treestreet','--treepark'].includes(extra);
    const asserts = ['4 frame files', 'each >30000 bytes'];
    if (staticTree) asserts.push('distinct sha256 NOT required (static fixed camera; duplicate frames expected)');
    else asserts.push('distinct sha256');
    return { ok: true, dry_run: true, would_run: `xvfb-run ${GODOT} --rendering-driver opengl3 --resolution ${res || '960x540'} -- ${demoArgs.join(' ')}`, static_tree_diagnostic: staticTree, asserts };
  }
  if (!existsSync(GODOT)) fail('NO_GODOT', `engine missing at ${GODOT}`);
  mkdirSync(QA, { recursive: true });
  for (const f of readdirSync(QA).filter(f => /^(c4|seq)_f\d+\.png$/.test(f) || /^evt_\w+\.png$/.test(f))) run('rm', [join(QA, f)]);
  const [rw, rh] = (res || '960x540').split('x').map(Number);
  const screen = `-screen 0 ${Math.max(rw, 960)}x${Math.max(rh, 540)}x24`;
  const r = run('xvfb-run', ['-a', '-s', screen, GODOT,
    '--rendering-driver', 'opengl3', '--resolution', res || '960x540', '--path', PROJ, '--', ...demoArgs],
    { timeout: seq > 0 ? 420000 : 115000 });
  const errs = (r.stderr + r.stdout).split('\n').filter(l => /SCRIPT ERROR|Parse Error|must be normalized/.test(l));
  if (errs.length > 0) fail('SCRIPT_ERRORS', errs.slice(0, 3).join(' | '));
  // non-vacuous asserts: count, size, distinct digests
  if (seq > 0) {
    const files = readdirSync(QA).filter(f => /^seq_f\d+\.png$/.test(f)).sort((a, b) => parseInt(a.match(/\d+/)[0], 10) - parseInt(b.match(/\d+/)[0], 10));
    if (files.length < 4) fail('FRAMES_MISSING', `expected >=4 seq frames, got ${files.length}`);
    const got = files.map(f => {
      const p = join(QA, f);
      const bytes = statSync(p).size;
      if (bytes < 30000) fail('FRAME_SUSPICIOUS', `${p} only ${bytes} bytes - likely a blank capture`);
      return { path: p, bytes, sha256: sha256(p) };
    });
    const digests = new Set(got.map(g => g.sha256));
    if (digests.size !== got.length && !['--treestreet','--treepark'].includes(extra)) fail('FRAME_DUPLICATE', 'identical digests across seq frames - capture is not live');
    let events = [];
    if (hasFlag(args, '--need-clear')) {
      for (const e of ['yank1', 'yank2', 'yank3', 'bagdown', 'clear']) {
        const p = join(QA, `evt_${e}.png`);
        if (!existsSync(p)) fail('EVT_MISSING', `expected event frame ${p} - this reel did not cover a full clear`);
        const bytes = statSync(p).size;
        if (bytes < 30000) fail('FRAME_SUSPICIOUS', `${p} only ${bytes} bytes - likely a blank capture`);
        events.push({ path: p, bytes, sha256: sha256(p) });
      }
    }
    return { ok: true, mode: 'seq', static_tree_diagnostic: ['--treestreet','--treepark'].includes(extra), distinct_frames:digests.size, frames: got, events };
  }
  const frames = framesReq || [60, 180, 300, 420];
  const got = [];
  for (const f of frames) {
    const p = join(QA, `c4_f${f}.png`);
    if (!existsSync(p)) fail('FRAME_MISSING', `expected frame ${p}`);
    const bytes = statSync(p).size;
    if (bytes < 30000) fail('FRAME_SUSPICIOUS', `${p} only ${bytes} bytes - likely a blank capture`);
    got.push({ path: p, bytes, sha256: sha256(p) });
  }
  const digests = new Set(got.map(g => g.sha256));
  const staticTree = ['--treestreet','--treepark'].includes(extra);
  // C38: a --qa-freeze-world run is frozen by design, so identical digests are expected, not a failure
  const frozen = !!(flags && flags.includes('--qa-freeze-world'));
  if (digests.size !== got.length && !staticTree && !frozen) fail('FRAME_DUPLICATE', 'identical digests across frames - capture is not live');
  const resOut = res || '960x540';
  const out = { ok: true, resolution: resOut, static_tree_diagnostic: staticTree, frozen_world: frozen, distinct_frames: digests.size, frames: got };
  const hud = (r.stdout + r.stderr).split('\n').find(l => l.startsWith('HUDRECTS '));
  if (flags && flags.includes('--qa-hudrects')) {
    if (!hud) fail('NO_HUDRECTS', 'requested --qa-hudrects but the engine printed no HUDRECTS line');
    out.hudrects = JSON.parse(hud.slice(9));
  }
  return out;
}

function waitSettle(args) {
  const url = argVal(args, '--url', null);
  const file = argVal(args, '--file', null);
  const timeoutS = parseInt(argVal(args, '--timeout', '30'), 10);
  const t0 = Date.now();
  if (url) {
    while (Date.now() - t0 < timeoutS * 1000) {
      const r = spawnSync('curl', ['-s', '-o', '/dev/null', '-w', '%{http_code}', url], { encoding: 'utf8' });
      if (r.status === 0 && r.stdout.trim() === '200') return { ok: true, settled: 'url_200', waited_ms: Date.now() - t0 };
      spawnSync('sleep', ['1']);
    }
    fail('TIMEOUT', `${url} did not return 200 within ${timeoutS}s`);
  }
  if (file) {
    let last = -1;
    while (Date.now() - t0 < timeoutS * 1000) {
      if (existsSync(file)) {
        const sz = statSync(file).size;
        if (sz === last && sz > 0) return { ok: true, settled: 'file_stable', bytes: sz, waited_ms: Date.now() - t0 };
        last = sz;
      }
      spawnSync('sleep', ['1']);
    }
    fail('TIMEOUT', `${file} not stable within ${timeoutS}s`);
  }
  fail('BAD_ARGS', 'wait-settle needs --url or --file');
}

function bench(args) {
  // fixed 480-frame demo run; parses the game's BENCH line. Non-vacuous: asserts
  // the line exists and fps is a positive number, so a dead run cannot "pass".
  const maxf = parseInt(argVal(args, '--max', '480'), 10);   // default = game default, protocol unchanged
  const r = run('xvfb-run', ['-a', '-s', '-screen 0 960x540x24', GODOT,
    '--rendering-driver', 'opengl3', '--resolution', '960x540', '--path', PROJ, '--', '--demo', `--demo-max=${maxf}`],
    { timeout: 115000 });
  const text = r.stdout + r.stderr;
  const errs = text.split('\n').filter(l => /SCRIPT ERROR|Parse Error|must be normalized/.test(l));
  if (errs.length > 0) fail('SCRIPT_ERRORS', errs.slice(0, 3).join(' | '));
  const line = text.split('\n').find(l => l.startsWith('BENCH '));
  if (!line) fail('NO_BENCH', 'game produced no BENCH line - run died early or instrumentation missing');
  const stats = JSON.parse(line.slice(6));
  if (!(stats.avg_fps > 0) || !(stats.frames > 100)) fail('VACUOUS_BENCH', 'implausible stats: ' + line);
  return { ok: true, renderer: 'opengl3-swiftshader-xvfb-960x540', relative_only: true, ...stats };
}

function loadreport(args) {
  // launches the game with --loadreport, which prints the restored save state and quits
  // before gameplay. Non-vacuous: asserts 0 script errors and a well-typed LOADREPORT line.
  const r = run(GODOT, ['--headless', '--path', PROJ, '--', '--loadreport'], { timeout: 60000 });
  // C17: check actual child termination before trusting any output - a dying engine can
  // still have printed a well-typed LOADREPORT line (critic reproduced this false pass).
  if (r.status !== 0 || r.signal)
    fail('ENGINE_EXIT', `loadreport engine did not exit cleanly: status=${r.status} signal=${r.signal}`);
  const text = r.stdout + r.stderr;
  const errs = text.split('\n').filter(l => /SCRIPT ERROR|Parse Error|must be normalized/.test(l));
  if (errs.length > 0) fail('SCRIPT_ERRORS', errs.slice(0, 3).join(' | '));
  const line = text.split('\n').find(l => l.startsWith('LOADREPORT '));
  if (!line) fail('NO_LOADREPORT', 'game produced no LOADREPORT line - run died early or instrumentation missing');
  const st = JSON.parse(line.slice(11));
  if (!(Number.isInteger(st.xp) && st.xp >= 0) || !(Number.isInteger(st.crimes) && st.crimes >= 0)
      || !(Array.isArray(st.synced) && st.synced.length === 4 && st.synced.every(x => typeof x === 'boolean')))
    fail('VACUOUS_LOADREPORT', 'implausible state: ' + line);
  return { ok: true, state: st };
}

function qarun(args) {
  // C37: generic QA launcher - runs the game headless with the given extra flags, enforces a
  // clean engine exit and zero script errors, and returns WARNING lines plus the LOADREPORT
  // state when present, so save-path warnings become CLI-verifiable assertions.
  const r = run(GODOT, ['--headless', '--path', PROJ, '--', ...args], { timeout: 60000 });
  if (r.status !== 0 || r.signal)
    fail('ENGINE_EXIT', `qarun engine did not exit cleanly: status=${r.status} signal=${r.signal}`);
  const text = r.stdout + r.stderr;
  const errs = text.split('\n').filter(l => /SCRIPT ERROR|Parse Error|must be normalized/.test(l));
  if (errs.length > 0) fail('SCRIPT_ERRORS', errs.slice(0, 3).join(' | '));
  const warnings = text.split('\n').filter(l => l.includes('WARNING')).map(l => l.trim());
  const line = text.split('\n').find(l => l.startsWith('LOADREPORT '));
  return { ok: true, warnings, state: line ? JSON.parse(line.slice(11)) : null };
}

function motion(args) {
  const record = hasFlag(args, '--record');
  const input = argVal(args, '--file', null);
  const log = argVal(args, '--log', null);
  if (!log || (!record && !input)) fail('BAD_ARGS', 'motion needs --log and either --record or --file');
  const output = mkdtempSync('/tmp/qa/replay-');
  const gameArgs = record ? ['--demo', '--orientlog', '--demo-max=420'] : [`--replay=${input}`,`--motion-out=${output}`];
  const r = run('xvfb-run', ['-a','-s','-screen 0 960x540x24',GODOT,'--rendering-driver','opengl3','--resolution','960x540','--path',PROJ,'--',...gameArgs], {timeout:110000});
  const text = r.stdout + r.stderr;
  writeFileSync(log, text);
  if (r.status !== 0 || r.signal) fail('ENGINE_EXIT', `motion status=${r.status} signal=${r.signal}; raw log ${log}`);
  const errs = text.split('\n').filter(l=>/SCRIPT ERROR|Parse Error|must be normalized/.test(l));
  if(errs.length) fail('TARGETED_DIAGNOSTICS', `see ${log}: `+errs.slice(0,3).join(' | '));
  if(record) {
    const records = text.split('\n').filter(l=>l.startsWith('MOTIONREC '));
    if(!records.length) fail('NO_EVENTS','no recorded motion events');
    return {ok:true,log,records};
  }
  const shots = text.split('\n').filter(l=>l.startsWith('REPLAYSHOT '));

  const sample = JSON.parse(readFileSync(input,'utf8'));
  const count=sample.samples.length;
  if(shots.length!==count) fail('BAD_SAMPLE_COUNT',`expected ${count}, got ${shots.length}`);
  if(sample.samples[1].tick!==sample.event_tick) fail('EVENT_PLACEMENT','event not at sample 1');
  for(let i=1;i<count;i++) if(sample.samples[i].tick!==sample.samples[i-1].tick+1) fail('NONCONSECUTIVE_TICKS','record ticks not consecutive');
  const actual=text.split('\n').filter(l=>l.startsWith('REPLAYACTUAL ')).map(l=>JSON.parse(l.slice(13)));
  if(actual.length!==count) fail('POSE_COUNT','missing actual pose data');
  function equal(a,b) {
    if(typeof a==='number') return typeof b==='number' && Number.isFinite(b) && Math.abs(a-b)<0.00001;
    if(a===null || typeof a!=='object') return a===b;
    return b && Object.keys(a).length===Object.keys(b).length && Object.keys(a).every(k=>equal(a[k],b[k]));
  }
  for(let i=0;i<count;i++) for(const k of ['hero','camera','nodes']) if(!equal(sample.samples[i][k],actual[i][k])) fail('POSE_MISMATCH',`sample ${i} ${k}`);
  const files = shots.map((line,i)=>{
    if(Number(line.match(/tick=([0-9.]+)/)[1])!==sample.samples[i].tick) fail('TICK_MISMATCH',line);
    const path=join(output,`actual_${String(i).padStart(2,'0')}.png`);
    return {path,sha256:sha256(path)};
  });
  if(new Set(files.map(f=>f.sha256)).size!==count) fail('DUPLICATE_SAMPLES','actual-pose playback has duplicate rendered images');
  return {ok:true,log,event_tick:sample.event_tick,first_tick:sample.samples[0].tick,last_tick:sample.samples[count-1].tick,files};
}

function orienttest(args) {
  // launches the game with --orienttest: degenerate-input _orient cases; PASS requires a sane
  // orthonormal basis after every case, 0 script/axis errors, and a clean child exit.
  const r = run(GODOT, ['--headless', '--path', PROJ, '--', '--orienttest'], { timeout: 60000 });
  if (r.status !== 0 || r.signal)
    fail('ENGINE_EXIT', `orienttest engine did not exit cleanly: status=${r.status} signal=${r.signal}`);
  const text = r.stdout + r.stderr;
  const errs = text.split('\n').filter(l => /SCRIPT ERROR|Parse Error|must be normalized/.test(l));
  if (errs.length > 0) fail('SCRIPT_ERRORS', errs.slice(0, 3).join(' | '));
  const line = text.split('\n').find(l => l.startsWith('ORIENTTEST '));
  if (!line) fail('NO_ORIENTTEST', 'game produced no ORIENTTEST line - run died early or instrumentation missing');
  if (!line.startsWith('ORIENTTEST PASS')) fail('ORIENTTEST_FAIL', line);
  return { ok: true, result: line };
}

function interact(args) {
  const frames = parseInt(argVal(args, '--frames', '60'), 10);
  if (hasFlag(args, '--dry-run')) {
    return { ok: true, dry_run: true, would_run: `${GODOT} --headless --path ${PROJ} --quit-after ${frames}`, asserts: ['exit 0', '0 SCRIPT ERROR lines'] };
  }
  const r = run(GODOT, ['--headless', '--path', PROJ, '--quit-after', String(frames)], { timeout: 90000 });
  const lines = (r.stderr + r.stdout).split('\n');
  const errs = lines.filter(l => /SCRIPT ERROR|Parse Error|must be normalized/.test(l));
  if (errs.length > 0) fail('SCRIPT_ERRORS', errs.slice(0, 5).join(' | '));
  return { ok: true, frames_requested: frames, script_errors: 0, output_lines: lines.length };
}

const argv = process.argv.slice(2);
const cmd = argv[0];
try {
  if (!cmd || cmd === 'help' || cmd === '--help') {
    out({ ok: true, subcommands: ['doctor', 'snapshot [--no-remote]', 'screenshot [--extra --air] [--seq N --max M] [--dry-run]', 'wait-settle --url U | --file F [--timeout S]', 'interact [--frames N] [--dry-run]', 'bench', 'loadreport', 'qarun [--game-flags]'] });
  } else if (cmd === 'doctor') out(doctor());
  else if (cmd === 'snapshot') out(snapshot(argv.slice(1)));
  else if (cmd === 'screenshot') out(screenshot(argv.slice(1)));
  else if (cmd === 'wait-settle') out(waitSettle(argv.slice(1)));
  else if (cmd === 'interact') out(interact(argv.slice(1)));
  else if (cmd === 'bench') out(bench(argv.slice(1)));
  else if (cmd === 'loadreport') out(loadreport(argv.slice(1)));
  else if (cmd === 'qarun') out(qarun(argv.slice(1)));
  else if (cmd === 'treeaudit') { const r=run('xvfb-run',['-a','-s','-screen 0 640x360x24',GODOT,'--rendering-driver','opengl3','--path',PROJ,'--','--treeaudit']); const text=r.stdout+r.stderr; if(r.status!==0 || /SCRIPT ERROR|Parse Error|must be normalized/.test(text)) fail('TREEAUDIT_FAIL',text); const line=text.split('\n').find(l=>l.startsWith('TREEAUDIT ')); if(!line) fail('NO_TREEAUDIT',text); out({ok:true,...JSON.parse(line.slice(10))}); }
  else if (cmd === 'carstats') { const r=run(GODOT,['--headless','--path',PROJ,'--','--car','--loadreport']); const text=r.stdout+r.stderr; if(r.status!==0 || /SCRIPT ERROR|Parse Error|must be normalized/.test(text)) fail('CARSTATS_FAIL',text); const line=text.split('\n').find(l=>l.startsWith('CARSTATS ')); if(!line) fail('NO_CARSTATS',text); out({ok:true,result:line}); }
  else if (cmd === 'fallbacktest') { const r=run(GODOT,['--headless','--path',PROJ,'--','--fallbacktest']); const text=r.stdout+r.stderr; if(r.status!==0 || /SCRIPT ERROR|Parse Error|must be normalized/.test(text) || !text.includes('FALLBACKTEST PASS')) fail('FALLBACK_FAIL',text); out({ok:true,raw:text}); }
  else if (cmd === 'motion') out(motion(argv.slice(1)));
  else if (cmd === 'orienttest') out(orienttest(argv.slice(1)));
  else fail('UNKNOWN_COMMAND', `no such subcommand: ${cmd}`);
} catch (e) {
  // CLI boundary handler: the single sanctioned catch. Typed errors keep their code.
  if (e instanceof CliError) { out({ ok: false, error: { code: e.code, message: e.message } }); process.exit(1); }
  out({ ok: false, error: { code: 'UNEXPECTED', message: String(e && e.message || e) } }); process.exit(2);
}
