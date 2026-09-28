# FEATURE MAP (feature -> code -> verification status)

## Control CLI (RULE 5): `node control-skytether.mjs <cmd>` (JSON out)
- `doctor` - env health (engine/templates/project/xvfb/git); exits 0 when healthy. VERIFIED 22:09: all 7 checks ok.
- `snapshot` - HEAD, branch, dirty files, remote head, export artifacts + sizes.
- `screenshot` - full QA reel; asserts 4 frames, each >30KB, distinct sha256. VERIFIED 22:09: 4 frames 263-383KB, 4 distinct digests.
- `wait-settle --url|--file` - poll a server/file until settled (for export serving).
- `interact [--frames N]` - headless boot; asserts 0 script errors. VERIFIED 22:09: 60 frames clean.
- `bench` - fixed 480-frame run, parses in-game BENCH line (avg_fps/p50/p95/worst); asserts line exists + fps>0 + frames>100. VERIFIED 2026-09-28: baseline 8.0/125/141.7/150.
- User POV driving: play locally via engine (`--path . `), QA frames via `screenshot`, build via build.sh (CLI bench subcommand planned with the optimization pass).

- Procedural grid city, 9x9 blocks, 4 districts, park w/ autumn trees/pond/benches -> scripts/city.gd -> VERIFIED (C1-C3 reels).
- Pendulum web-swing (raycast anchor, distance-constraint rope, momentum release, PUMP: steer with motion to add energy) -> scripts/hero.gd -> VERIFIED (reels; constraint, not PinJoint3D; pump reel-verified 2026-09-28).
- Wall run / climb / ledge vault -> scripts/hero.gd (_try_wall/_wall) -> VERIFIED (C3 reels).
- Rooftop + ground sprinting -> scripts/hero.gd (_ground) -> VERIFIED.
- Instanced traffic (cars/vans, signal phases) + pedestrians -> scripts/traffic.gd -> VERIFIED.
- Crime encounter loop: street crew chase (tag 3, grouped flight w/ stragglers), car pursuit (web-hold), timers, XP, banners -> scripts/main.gd (_crimes/_enc_*) -> VERIFIED: full clear on camera (C3b reel, CRIMES 1 / XP 150).
- Traffic interaction: soft car body-check, peds dive -> scripts/main.gd (_traffic_reactions), scripts/traffic.gd (dive) -> CODE VERIFIED only.
- Daylight WorldEnvironment, sun shadows, fog -> scripts/main.gd (_environment) -> VERIFIED.
- HUD: objective card, status (XP/districts/crimes/speed/FPS), toasts, banners, compass, SubViewport minimap, district fog, crime markers -> scripts/hud.gd -> VERIFIED.
- Touch controls + SND mute button -> scripts/touch.gd, scripts/hud.gd -> VERIFIED C2 (390px shot); C3 web frame pending.
- Synthesized audio: wind, web, thud, steps, chimes, alert, pursuit pulse, win/lose stings, mute -> scripts/synth.gd -> VERIFIED C2 levels (mean -36.9 dB, max -15.3 dB); new voices code-verified.
- Title gate / big start-prompt card -> scripts/hud.gd -> VERIFIED in-engine.
- Strict CSP web build (no eval; hashed inline scripts) -> build.sh -> VERIFIED (meta in export/index.html).
- District sync beacons + fast-travel unlock + toast cooldown -> scripts/city.gd, scripts/main.gd (_districts) -> VERIFIED.
- QA autopilot (approach/chase crimes, foot-sprint within 40 m) -> scripts/main.gd (_autopilot) -> VERIFIED.
- Persistence (XP/crimes/district syncs, localStorage via get_interface, no eval) -> scripts/main.gd (_save/_load) -> CODE VERIFIED; restore proof pending.
- Web phone build end-to-end -> build.sh + export/ -> VERIFIED 2026-09-28: 390x844 gameplay frame (c5_phone390.png).
- NOT DONE: encounter variety beyond 2 modes, real-phone perf data, persistence restore proof, geometry-side optimization.
