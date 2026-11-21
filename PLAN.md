# PLAN (ranked; gap -> move -> pass-test). Synced with fleet-doc v3 block.

## Problem restatement (RULE 6)
SKYTETHER-Godot has every brief feature but thin depth: crimes were markers, the world didn't react, and QA evidence was fragile (AVI truncation, web frames unreachable). The goal is a game loop that survives contact with a player, proven by non-vacuous checks (real frames, asserted numbers), on a codebase stripped to what the job needs.

1. **Encounter loop depth** -> crimes playable: street crew chase (tag 3, 25 s) + car pursuit (web-hold 2 s, 45 s); XP, banners, stings -> PASS: reel shows start + tags + full clear (DONE: CRIMES 1 / XP 150 on camera, C3b).
2. **control-skytether.mjs** (RULE 5) -> doctor/snapshot/screenshot/wait-settle/interact wrapping engine + export + git, JSON out -> DONE 22:09: doctor 7/7 ok; screenshot 4 frames with distinct sha256 + size asserts; interact 60 frames 0 script errors.
3. **Optimization pass (10:17 bar)** -> CYCLE 1 DONE with honest null result: bench harness built (control CLI `bench`, BENCH line asserted non-vacuous), suspects disproven by measurement (MISTAKES #13); kept free wins (minimap 10 Hz, on-change strings, 0.85 scale, shadow 130). NEXT: geometry-side costs (collision shape count, instance counts) + real-device numbers.
4. **Web gameplay frame truth** -> DONE 2026-09-28: 390x844 shot shows city, swinging hero, touch pad (stick/JUMP/SWING/SPRINT), HUD, minimap, SND button. 55s virtual-time budget needed for wasm boot.
5. **Facade richness** -> cornices, storefront variety, brick shader detail -> PASS = close-range wall frame shows readable detail, no shimmer.
6. **Physics fidelity** -> swing PUMP added (steer with motion to feed the arc; direct control reduced 10->6) - reel-verified clear still lands; rope slack/tension + sag visual still open.
7. **Sound depth** -> city ambience bed, swing-release whoosh -> PASS = spectrogram, mean <= -30 dB, max <= -12 dB, no harsh highs.
8. **Persistence** -> CODE COMPLETE (save on clear/sync, restore on boot; xp/crimes/synced). OPEN: two-load camera proof of a restored save.
9. **Pursuit camera framing** -> keep pursuer + target framed in car encounters -> PASS = reel frames show both.

## Canary C6 (2026-11-21): third encounter mode - SKY SNATCH
Problem: only two encounter mechanics exist (street tag x3, car web-hold); CRIME_NAMES lists 4 names but 3 reuse the street path. Depth gap, logic-over-surface rule.
Move: aerial intercept mode. A drone hauling loot hops between rooftops (city.buildings tops, pause 2.5 s per hop); hero must close within 5 m 3D for a web-yank, 3 yanks down it (drone speeds up 18% per yank); loot bag drops to the street and must be recovered within the remaining 60 s. Reward 200 XP (harder), banner reward made mode-dependent.
Pass-tests: (1) interact 60 frames 0 script errors; (2) `--demo --air` reel shows encounter on camera - HUD // SKY SNATCH, yanks counter, drone frame; (3) bench before/after within noise (mode adds 1 node when idle); (4) security check: no new web/eval surface, CSP untouched.
RESULT 2026-11-21: PASS. (1) interact 120+400 frames 0 errors. (2) reel: trigger + hops + dip live on camera across 3 runs; run 3 f420 shows YANKS 1/3 - yank path runtime-proven. (3) bench identical within noise. (4) confirmed: --air is local arg / query-param string find only. Open: yanks 2-3 + bag recovery not camera-proven (same code path).

## Canary C7 (2026-11-21): facade detail - DONE
Problem: towers read flat up close (critic's biggest visual gap, 5.5/10).
Shipped (shaders/building.gdshader only): brick coursing with per-axis fwidth fade (masonry styles), window frame reveals (darker opening edges), storefront awnings with per-storefront colour variety.
RESULT: PASS. Before/after standard reels: close-range wall frames show window reveals + subtle coursing, zero speckle; first iteration aliased badly at grazing angles (u-axis hash not faded, glass towers included) - caught on camera, fixed (per-axis fade, style 3 excluded). Bench: 7.5/133.3/142.9 vs 7.5/133.3/143.7 baseline - no measurable cost (swiftshader).
Notes: critic nit recorded - yank-3 frame never shows a 3/3 counter (expiring 2/3 toast stacks above DRONE DOWN), doc-only, no rework. Critic score-mover queued: one shipping-scale capture without QA aids, or a note on why demo scale is representative - QA aids are cosmetic scale/framing only, encounter logic identical; no-aids reel candidate for a future canary.

## Critic score-movers after C7 (8.6/~5.6), ranked
1. Second facade style in the same frame as the brick - prove the variety claim (awning variety only partially proven: one awning in frame).
2. SHADOWING STEP (blob/projected shadows or better) - lighting/atmosphere is now the largest visual deduction, bigger lift than more texture work. Candidate: projected blob shadows under hero/cars/peds, or enable directional shadow tuning pass; measure bench before/after.
3. Motion clip at grazing angles proving the fwidth fade (no shimmer in movement, not just stills).

## Process rules
- Browser only when strictly necessary (local/CLI/API first).
- 20-minute cap without a solve -> log, escalate to owner via Main, take next move; loop-stuck (same failing action re-run) IS the signal.
- No broad catch-alls; fail loud; silent failure = defect logged in MISTAKES.md.
- Tests assert real values (digests/counts); reviews read failure paths; no vibe-LGTM.
- Logic depth over surface features when choosing moves.
- Prototype open questions empirically; scrap sketches that implementation proves wrong.
- Git-bundle backup to Main at every checkpoint.
