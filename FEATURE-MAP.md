# FEATURE MAP (feature -> code -> verification status; CLI drivers in control-skytether.mjs when it lands)

- Procedural grid city, 9x9 blocks, 4 districts, park w/ autumn trees/pond/benches -> scripts/city.gd -> VERIFIED (C1-C3 reels).
- Pendulum web-swing (raycast facade anchor, distance-constraint rope, momentum release) -> scripts/hero.gd (_try_attach/_swing/release) -> VERIFIED (reels; constraint, not PinJoint3D).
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
- NOT DONE: persistence, encounter variety beyond 2 modes, real-phone perf data, control CLI, optimization pass.
