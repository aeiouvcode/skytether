# PLAN (ranked; gap -> move -> pass-test). Synced with fleet-doc v3 block.

## Problem restatement (RULE 6)
SKYTETHER-Godot has every brief feature but thin depth: crimes were markers, the world didn't react, and QA evidence was fragile (AVI truncation, web frames unreachable). The goal is a game loop that survives contact with a player, proven by non-vacuous checks (real frames, asserted numbers), on a codebase stripped to what the job needs.

1. **Encounter loop depth** -> crimes playable: street crew chase (tag 3, 25 s) + car pursuit (web-hold 2 s, 45 s); XP, banners, stings -> PASS: reel shows start + tags + full clear (DONE: CRIMES 1 / XP 150 on camera, C3b).
2. **control-skytether.mjs** (RULE 5) -> doctor/snapshot/screenshot/wait-settle/interact wrapping engine + export + git, JSON out -> DONE 22:09: doctor 7/7 ok; screenshot 4 frames with distinct sha256 + size asserts; interact 60 frames 0 script errors.
3. **Optimization pass (10:17 bar)** -> measure first: per-frame cost hot spots (traffic loop, minimap update mode, shadow distance, synth voices), strip redundant work (e.g. minimap UPDATE_ALWAYS, per-frame status string when unchanged) -> PASS: before/after numbers from the control CLI bench, no feature loss.
4. **Web gameplay frame truth** -> 390x844 real gameplay (not splash): longer Chrome budget or engine-driven capture -> PASS = pixels show city + touch HUD.
5. **Facade richness** -> cornices, storefront variety, brick shader detail -> PASS = close-range wall frame shows readable detail, no shimmer.
6. **Physics fidelity** -> rope slack/tension states; hero-vs-car capsule collision (soft push DONE C3) -> PASS = reel of bump + rope sag.
7. **Sound depth** -> city ambience bed, swing-release whoosh -> PASS = spectrogram, mean <= -30 dB, max <= -12 dB, no harsh highs.
8. **Persistence** -> district syncs, XP, best times in localStorage (JavaScriptBridge, CSP-safe) -> PASS = reload keeps progress.
9. **Pursuit camera framing** -> keep pursuer + target framed in car encounters -> PASS = reel frames show both.

## Process rules
- Browser only when strictly necessary (local/CLI/API first).
- 20-minute cap without a solve -> log, escalate to owner via Main, take next move; loop-stuck (same failing action re-run) IS the signal.
- No broad catch-alls; fail loud; silent failure = defect logged in MISTAKES.md.
- Tests assert real values (digests/counts); reviews read failure paths; no vibe-LGTM.
- Logic depth over surface features when choosing moves.
- Prototype open questions empirically; scrap sketches that implementation proves wrong.
- Git-bundle backup to Main at every checkpoint.
