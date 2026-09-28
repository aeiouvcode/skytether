# SKYTETHER (Godot) - STATE

- **Repo/branch:** aeiouvcode/skytether, branch `godot` (main + Pages belong to the Three.js sibling - never touch).
- **HEAD:** reconstruction commit after the 2026-09-27 sandbox wipe (see git log). Original commits 0b85123 (C3) and 804a306 (C3b) were lost unpushed; content rebuilt verbatim from the task transcript and re-verified. Remote still `e74b270` (C2) - pushes gated on the owner's batch go-live yes; browser-bridge token route retired, Main coordinates the sanctioned push route.
- **Staged locally:** C3/C3b - crime encounter loop (street crew chase w/ tag x3, car pursuit web-hold), soft car body-checks, diving pedestrians, pursuit pulse + win/lose stings + mute (M / SND button), XP + FPS in HUD, big start-prompt card, QA autopilot (approach/chase/foot-sprint), crew-flee redesign, district-toast cooldown.
- **Live:** nothing. No Pages deploy of this build without explicit owner go.
- **Gated:** GitHub push; any public deploy. Backup mirror: git bundle handed to Main at each checkpoint.
- **Verified:** in-engine reels (xvfb/opengl3, 480 frames): encounter start, runner tags, FULL CLEAR (CRIMES 1 / XP 150), timeout expiry, respawn, district toasts, minimap markers. Web export builds (38MB wasm / 84KB pck), strict CSP injected; only engine splash captured at 390x844 so far (swiftshader boot exceeds capture window).
- **Done 22:09:** control-skytether.mjs (RULE 5) - doctor/snapshot/screenshot/wait-settle/interact, JSON, digest-asserted reels.
- **Done (optimization cycle 1):** `bench` subcommand (asserted BENCH line: avg_fps/p50/p95/worst). Swing pump mechanic (reel-verified: full-clear banner + toasts + status in one frame). Kept wins: minimap 10 Hz, on-change strings, 0.85 3D scale, shadow 130. Honest null: no statistically real FPS delta on swiftshader (geometry/overhead-bound; MISTAKES #13).
- **Done:** PERSISTENCE (XP/crimes/district syncs <-> localStorage, CSP-safe, no eval; save on clear+sync, restore on boot; end-to-end restore not yet camera-verified). WEB GAMEPLAY FRAME captured: 390x844 Chrome/swiftshader shot shows city + hero mid-swing + touch UI + HUD + SND button (long-standing gap closed).
- **Next:** geometry-side optimization, facade detail, persistence restore proof, real-device perf.

## Standing rules (owner, via Main)
- **Go-live gate:** nothing public (Pages / public File / store / release) without the owner's explicit yes relayed through Main. Midnight/staging windows = commits, staging, PRIVATE artifacts only.
- **Browser only when strictly necessary** - local/CLI/API routes first (18:28).
- **20-minute rule, final form (18:29):** 20 min on the same problem WITHOUT solving it -> log attempts in MISTAKES.md, escalate to the owner through Main (what was tried, what's blocking, ask advice/plan), take the next PLAN.md move while awaiting. Never silently abandon. Loop-stuck signal (18:31): re-running the same failing action IS the stuck signal.
- **Testing/code quality (18:36):** no broad catch-alls - catch specific failure modes, everything else fails LOUD; a silent failure is a defect, log it in MISTAKES.md. Tests/benchmarks assert real values and are non-vacuous (row-count/digest assertions, not "didn't crash"). Review/grading passes read failure paths before approving - no vibe-LGTM.
- **Logic over surface (19:46):** prefer moves that deepen core mechanics, algorithms, state handling, correctness, edge cases, internal coherence over looks.
- **RULE 5 (19:55):** control-skytether.mjs CLI (doctor/snapshot/screenshot/wait-settle/interact, JSON out, --dry-run on destructive, descriptive errors); verification claims go through the CLI, not throwaway scripts; FEATURE-MAP.md drives features via the CLI. Maintained daily.
- **RULE 6 (19:55):** plan in code - restate the problem in PLAN.md before coding, prototype open questions empirically, multiple candidate designs for architecture changes, readme-first for shared code, item-by-item plans with runnable proof per item.
- **Optimization bar (10:17):** hunt redundancy, strip unneeded capabilities, measure performance before/after, report real numbers. Standing, not one-off.
- **Backup convention (22:00):** verified git bundle to Main at every checkpoint; local-only state is losable.
