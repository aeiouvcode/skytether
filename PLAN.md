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

## Canary C8 (2026-11-22): shadowing step - critic's top score-mover (lighting/atmosphere)
Problem: sun shadows only reach 130 m and peds cast none - streets read flat-lit and floating. Move: instanced blob shadows (one multimesh, ~370 discs) under every car/van/ped, following the existing per-frame transform loops. Cars elongated along heading, peds circular. Hero keeps the real directional shadow.
Pass-tests: reel frame shows blobs grounding traffic/peds; bench within noise.
Result (2026-11-22): SHIPPED. One unshaded transparent multimesh (blob_mm, ~370 discs, cast_shadow OFF) updated in the existing car/ped transform loops; cars/vans elongated along heading (1.0-1.15 x 2.2-2.5), peds circular (0.5), y=0.06 road / sidewalk+0.02. New QA vantage `--street` pins a roadside camera so traffic actually reads on reel frames (mid-block was too sparse; red-phase queue at an intersection is the reliable capture). Proof: zoom_f60_queue (red car + white van grounded by discs) vs zoom_f180_queue (same spot after the queue cleared, clean asphalt). Ped blobs share the same multimesh path; no close ped pass landed in the final reels, so ped proof is not claimed on camera this pass. Bench: p50 133.3 -> 133.3 ms, p95 143.7 -> 144.0 ms - within noise, zero script errors.

## Canary C9 (2026-11-22): sun-aligned blob direction - critic score-mover #1 after C8 (8.7/~5.7)
Problem: C8 blobs elongated along vehicle heading, so they read as decals, not shadows. Move: compute one shared blob basis from the DirectionalLight3D rotation (euler -48/-32, same as main.gd) projected horizontal, and apply it to every disc instead of the heading basis; peds get a slight ellipse (0.42 x 0.62) along the same axis.
Pass-tests: before/after composite on the same deterministic queue frame shows discs re-oriented off the body axis; blob direction matches the hero's real directional shadow in the same frame; bench within noise.
Result (2026-11-22): SHIPPED. `blob_basis` derived once per build from the sun rotation (runtime Basis, no hand-derived azimuth). Proof: c8_vs_c9 composite (same red-phase queue, deterministic spawn) - C8 patch hugs the car body, C9 patch re-oriented off-axis; direction consistent with the hero's real sun shadow in the same frame (zq_hero_f60). Tilt is ~30 deg off the avenue axis on avenue-aligned cars; larger on cross-street headings. Bench: p50 133.3 -> 133.3 ms, p95 144.0 -> 145.2/144.2 ms across two runs - within noise; 0 script errors.

## Canary C10 (2026-11-22): baked street-level AO - critic score-mover #2 after C8
Problem: flatness now concentrates where buildings meet the ground; no contact darkening there. Renderer is gl_compatibility (web + swiftshader), so real SSAO/SSIL is Forward+-only and DEAD for this project - no prototype needed. Baked route: (1) sidewalk slab gets a shader with a darkened contact band along block-interior edges (buildings fill their lots to within ~1.5 m of block edges, so the band lands at building bases), (2) facade shader base gradient deepened and tightened.
Pass-tests: street vantage zoom shows contact darkening at building bases vs before; bench within noise (draw count unchanged, shader-only).
Result (2026-11-22): SHIPPED + critic PASS 8.9/~5.9. Corrected pair (v2) after the v1 pair was rejected as evidence (MISTAKES #15: worktree captures loaded the current build - control-skytether.mjs PROJ is hardcoded to ~/sky unless SKY_PROJ is set - and fixed rng seeds made the runs byte-identical). V2 self-verified before sending: different SHA256, diff 30385/192000 px in the foot band vs 99/211200 on the road control. Critic pixel check: sidewalk strip darkens 238/248/255 -> 115/123/136 at wall, 140/149/165 near curb = wall-to-curb gradient; road identical. Scope limits: does not prove building-scale occlusion, alleys, moving lights, or swinging-height appearance.

## Canary C11 (2026-11-22): second facade style in one frame - proof-only
Problem: facade variety claimed since C7 but never shown: two distinct facade styles in a single frame.
Result: SHIPPED. New `--duo` QA vantage (pinned at (0,0.3,-120), heading N 000) frames the adjacent towers at z=-160: left style-2 masonry (irregular window sizes, horizontal coursing), right style-3 glass curtain (uniform per-floor bands, regular mullions), ~26 m standoff. `--probe` QA flag dumps per-building style/height for vantage picking. Fix on the way: duo had to join the autopilot pin branch or the hero sprinted off-map. Proof: c4_f300 full frame + same-frame crops duo_left_masonry/duo_right_glass. No perf-affecting change (QA flags + one dict field), no bench run.

## Critic score-movers after C8 (8.7/~5.7), ranked
1. ~~Sun-aligned disc direction~~ DONE (C9, 2026-11-22): blob basis from sun rotation; reads as shadows not decals.
2. ~~Building self-shadowing or baked AO at street level~~ DONE (C10, 2026-11-22): sidewalk contact band + facade base gradient; corrected C9/C10 pair PASSED (8.9/~5.9). Claim wording per critic: sidewalk-local base shading with a falloff toward the road (covers full visible sidewalk width, not only the contact line).
3. ~~Ped closeup pass~~ DONE (2026-11-22): navy ped ellipse grounding confirmed, sun-consistent axis; C8 narrowed claim closed.
4. ~~Second facade style in one frame~~ DONE (C11, 2026-11-22): `--duo` QA vantage faces the adjacent style-2 masonry and style-3 glass towers at z=-160 from the z=-120 road; same frame plus same-frame crops.
5. ~~Motion clip at grazing angles proving the fwidth fade~~ DONE (C12, 2026-11-22): 5-frame clip f80-f120, face-on -> grazing -> corner turn on one brick wall.

## Canary C12 (2026-11-22): grazing-angle motion clip - proof-only
Problem: C7's coursing fwidth fade was proven on stills only; shimmer is a motion defect.
Result: SHIPPED, critic-narrowed. Dense seq capture (--seq 10 --max 220, 19 frames); segment f80-f120 tracks one brick wall face-on -> grazing -> corner turn; delivered as c12_grazing_clip.gif + all five native-res frames. Approved claim (critic, verbatim): "No gross coursing instability or band inversion visible in five native-resolution traversal samples, captured every 10 frames." NOT established: absence of temporal shimmer (9 unseen states per interval; consecutive-frame capture declined as not worth the cost, earns no score either way). Fwidth attribution unverified without shader inspection. High-frequency window detail is not only the yellow lit-interior texture; blue/red patterning present too. QA-only, no bench.

## Process rules
- Browser only when strictly necessary (local/CLI/API first).
- 20-minute cap without a solve -> log, escalate to owner via Main, take next move; loop-stuck (same failing action re-run) IS the signal.
- No broad catch-alls; fail loud; silent failure = defect logged in MISTAKES.md.
- Tests assert real values (digests/counts); reviews read failure paths; no vibe-LGTM.
- Logic depth over surface features when choosing moves.
- Prototype open questions empirically; scrap sketches that implementation proves wrong.
- Git-bundle backup to Main at every checkpoint.

## Canary C13 (2026-11-22): persistence restore proof + native save backend
Problem: _save/_load were web-only (localStorage early-return on native); persistence never proven on any path, and no browser is available locally for the web path.
Change: _save/_load refactored - web keeps localStorage verbatim; native now writes/reads user://skytether.save (same JSON schema: xp, crimes, synced). Desktop/debug builds gain real persistence; web path untouched.
Proof (native backend): save deleted; run 1 (seq capture to f300) ended with save {"xp":150,"crimes":1}; run 2 (fresh process) frame c4_f60 shows HUD XP 150 / CRIMES 1 while its first crime is still in progress (19 m, not stopped) - state restored before any new stop. Run 2 ended with save xp 450 = 150 restored + 2 new stops, so the save/update cycle continues across processes. Baseline control: C12-era launches (no save file) show XP 0 / CRIMES 0 at f80.
Scope: proves the JSON round trip + restore-apply path on the NATIVE file backend only. The web localStorage path shares the same schema and call sites but has no local browser harness - end-to-end web proof stays open until a browser run exists.
Critic follow-up (screenshot-only not accepted): added qa_persist.sh harness (delete save; run A --qa-sync0 marks district 0 synced through the win-path statements + autopilot crime stop; run B fresh process, no flags). Log shows launch/exit boundaries and save snapshots: after A {"crimes":1,"synced":[true,false,false,false],"xp":150}; after B xp 450 (+2 stops), synced preserved. Run B f60 HUD: XP 150 / CRIMES 1 / DISTRICTS 1/4 with the first crime still in progress - all three schema fields restored across the process boundary. --qa-sync0 is QA-only scaffolding; the restore path it verifies (_load + apply) is shipping code.

## Known gaps logged at C13 close (critic, 2026-11-22) - not re-openers
1. qa_persist.sh is a diagnostic log producer, not self-validating QA: PROJ defaults to ~/sky regardless of cwd (same hazard class as MISTAKES #15), hardcodes /tmp/qa, no assertions on process errors or snapshot mismatches. Before calling it reproducible: bind SKY_PROJ + GODOT_BIN and assert schema/expected deltas.
2. Save robustness: native read dereferences FileAccess.open without null check after file_exists; writes non-atomic and ignore open failure; no schema/range validation beyond dict/array length. Happy path proven only. Small hardening commit queued before any APK/go-live, not now.
3. Terminology: district syncing is the proximity/beacon path in _districts, NOT the crime encounter-win path; --qa-sync0 duplicates beacon-sync statements, Run A's crime stop exercises the crime save call. Web path preserved semantically, not literally line-identical (wording per critic). No browser rerun done (critic env lacks the Godot binary).

## Canary C14 (2026-11-22): geometry optimization - tree canopy decimation - DONE
Baseline (BENCH now emits draw_calls/objects/primitives via Performance monitors): 167-203 draw calls, 438 objects, 1,451,636 primitives, p50 133.3 / p95 144.8.
Attribution: --geomprobe census found street trees dominate the scene: 909 street trees x 4 canopy blobs = 3636 sphere instances at 96 tris (U.sph 8x5) = 349k of 436k scene tris (80%), all shadow-casting. (Two _trees callsites shared a node name, so the street-tree MMs showed as auto-named - now disambiguated.)
Change (one line): canopy sphere U.sph(1.0, 8, 5) -> U.sph(1.0, 6, 4). Per-blob tris 96 -> 60, not 48 as first written - Godot SphereMesh tris = 2*radial*(rings+1): 8x5=96, 6x4=60. Reconciles exactly: 435,750 - (349,056-218,160) - (26,112-16,320) = 295,062.
Result: scene tris 435,750 -> 295,062 (geomprobe, -32%). Save-state-bound BENCH pair (fresh save before EACH run; the first 1.45M baseline was confounded by a restored C13-harness save): rendered primitives 1,510,814 -> 1,065,230 (-29.5%); p50 133.3 -> 133.3 flat; p95 143.9 -> 144.7 (noise). No frame-time win measurable under swiftshader; real-GPU raster/shadow benefit remains a HYPOTHESIS until profiled on device (critic wording). Visual blast radius self-verified on same-vantage before/after frames: buildings 0/85500 px, road 0/100000 px (byte-identical), near-tree region 1416/19500 px (7.3%, expected canopy faceting), canopy still reads as stylized blobs.
Gotcha logged: QA captures now RESTORE the persisted save (C13 backend) - HUD counters are no longer guaranteed fresh; delete ~/.local/share/godot/app_userdata/SKYTETHER/skytether.save before any capture whose claim involves HUD state.

## Canary C15 (2026-11-22): naming fix + save/harness hardening - DONE
Three fixes from the C14 close directions and C13 known gaps:
(a) Street-tree multimeshes really named: _trees gained a tag param - mm_foliage_street/mm_trunks_street vs mm_foliage_park/mm_trunks_park. Verified via geomprobe (second _trees call no longer auto-renames to @...@297).
(b) Save hardening: atomic-ish write (tmp + DirAccess.rename_absolute), null-checked read open, schema/range validation (xp/crimes clamped to non-negative ints, synced entries must be bool). Corrupt-file tests: "garbage" and {"xp":"lots","crimes":-5,"synced":"yes"} both load clean - 0 script errors, safe defaults, next save writes valid JSON.
(c) Harness hardening: qa_persist.sh now binds PROJ to its own checkout (SKY_PROJ override honored, never blindly ~/sky), checks GODOT_BIN executable + project.godot, asserts CLI ok:true, asserts save schema + minimum deltas after each phase (assert_save), takes phase arg a|b|all for shells with time caps. Phase A passed with assertions: save {xp 150, crimes 1, synced[true,false,false,false]}. Phase B: run B was killed at my 120 s shell cap (not a harness failure); its partial state still satisfies the assertions (save xp 300, crimes 2, synced[0] true) and its f60 frame shows DISTRICTS 1/4. Note for future restore frames: gameplay RNG meant run B banked a crime BEFORE f60 this time, so the screenshot leg alone no longer separates restored vs earned - the asserted save snapshots at the process boundary are the primary evidence.
Also applied critic label corrections: census = static-city allocated geometry (probe returns before traffic/hero/HUD), 96->60 = 37.5% per-blob reduction (not halving), near-tree diff 7.3% at >12 threshold (5,336 px at threshold 0), calls/objects deltas are workload differences not pure tri attribution.
No bench: save/harness changes are not perf-sensitive; naming is cosmetic.

## Canary C16 (2026-11-22): hardening fixes per C15 review - DONE
Critic's five bounded issues, fixed:
1. Harness phase logic: b no longer launches run A; b's prerequisite (phase-a snapshot) is checked BEFORE any work; phases are a|b|all.
2. Assertions: rc==0 asserted, CLI ok compared as literal true, save schema uses type() is int (rejects True). The restore comparison is now exact: phase a snapshots the save; phase b runs a new --loadreport mode (prints restored state, quits before gameplay) in a separate process and asserts reported state == snapshot. No RNG, no timing - the killed-run-B leg is retired.
3. --loadreport QA mode in main.gd + loadreport subcommand in control-skytether.mjs (RULE 5: verification through the CLI; asserts 0 script errors and well-typed state).
4. _load validates types BEFORE conversion: counters accepted only as JSON numbers (TYPE_INT/TYPE_FLOAT; bool/string/container rejected, no coercion), then clamped; synced entries must be bool.
5. _save: tmp-file write error and rename return code checked, failures push_warning and keep the previous save; comment softened (not power-loss-proof).
Fixtures + logs: qa_fixtures/corrupt_{garbage,types,bools}.save + qa_loadtest.sh (each fixture through a fresh loadreport process; all restore safe defaults, 0 script errors, no coercion - raw log attached). Harness log: run A snapshot {xp 150, crimes 1, synced [true,false,false,false]}, fresh-process loadreport restored exactly that state - HARNESS PASS.

## Canary C17 (2026-11-22): QA failure-detection fixes per C16 verdict - DONE
Critic reproduced two false passes with a fake engine + isolated HOME; both now fail correctly:
1. control-skytether.mjs loadreport never checked child termination - a fake engine printing a
   well-typed LOADREPORT then exiting 17 still returned rc 0 / ok:true. Now asserts
   r.status === 0 && !r.signal before parsing (ENGINE_EXIT). Verified: same fake engine now
   returns rc 1, code ENGINE_EXIT. (bench/interact/screenshot have the same pattern; left as-is
   this canary - screenshot seq kills its child deliberately, so a blanket status check there
   needs per-flow design, noted as a known gap.)
2. qa_loadtest.sh: save dir is mkdir -p'd + verified, each fixture install must cp successfully
   AND byte-match the fixture (cmp), CLI rc==0 is asserted (was only printed), output goes to a
   per-run mktemp dir. Verified negative: save path as a directory -> FAIL "installed bytes
   differ" rc 1 (was: silent cp failure + PASS). Positive: 3 fixtures restore safe defaults, PASS.
3. qa_persist.sh: snapshot + CLI outputs moved to a per-run mktemp dir bound across phases by a
   pointer file (was global /tmp names = stale/cross-checkout evidence risk); phase b refuses a
   missing run dir and a snapshot from a different checkout (manifest.proj); snapshot cp checked
   (cp + cmp); phase A rejects a vacuous all-default snapshot and requires the --qa-sync0 marker
   (synced[0] is true), so future runs cannot pass on empty coverage.
Full harness re-run after hardening: phase a snapshot {xp 150, crimes 1, synced [true,false,false,false]}
(non-vacuous check fired OK), phase b fresh-process loadreport restored exactly that state - HARNESS PASS.
Claim-scope record (C17 verdict): (1) manifest.head is recorded but never compared - phase b rejects a different checkout PATH only, NOT a changed HEAD within the same checkout; RUNPTR is a single global pointer assuming serialized use. (2) Phase A's non-vacuous gate is satisfied by the synced[0] marker alone - all-zero xp/crimes snapshots can still pass; three-field coverage is demonstrated by the 150/1 log, not guaranteed by the harness. Bundle packaging: future bundles must include HEAD (refspecs) so a plain clone checks out godot without warning.

## Canary C18 (2026-11-22): facade hierarchy I - masonry window discipline - DONE (score-mover #1, first slice)
Critic direction: "Windows should read first as architecture, fine texture secondary"; canary = one matched native street closeup + one normal traversal view; preserve C12 distance stability; one change per canary, stop for review.
Change (shaders/building.gdshader, masonry styles only; style 3 glass untouched):
(a) restrained glass: lit windows from ~6% scatter (h>0.94) to ~1.4% floor-clustered (h>0.975 AND per-floor hash gate); tint range narrowed (0.35+0.3h^2+0.2sky vs 0.25+0.45h^2+0.25sky). This is the change that reads in the normal gameplay camera: facades go from Christmas-tree amber scatter to a calm uniform grid.
(b) bay rhythm: every third window column suppressed (pier) via floor(cell.x)/3.0 fract gate at 0.5. First draft was a no-op (0.6667 threshold vs 2/3=0.66666..., and continuous cell.x instead of integer column) - caught in self-critique before capture.
(c) spandrel band under each opening (wall*0.82), distance-faded via fwidth like the C12 coursing fix (anti-moire).
(d) storefront pilasters at unit edges + rare recessed entrance bays (per-unit hash p=0.07; first draft picked one unit per face by index but faces shorter than 8 units would get none - caught in self-critique).
Evidence: matched pairs (old vs new shader, same vantage, save deleted before each capture):
- --foot closeup: 16,771/518,400 px differ >12 (3.2%); scene 15,227, hud_top 1,544 (live FPS text, environmental). Near building at this vantage is style-3 glass - unchanged BY DESIGN.
- --street traversal: 15,588 px (3.0%); scene 15,490, minimap 98 (crime-marker position jitter between runs, not shader).
Visual self-verification: lit-window scatter clearly reduced on traversal-view masonry (bronze + dark-brown mid-block facades read as uniform grids); trees/road/sidewalk/hero/car/sky byte-stable outside the >12 facade regions; style-3 tower identical by inspection. Bay rhythm/spandrels/pilasters are below the resolution of these two vantages - NOT claimed as visually proven here; they are small-amplitude structure for close masonry views.
Bench (save deleted first; vs C14 baseline): primitives 1,060,078 vs 1,065,230 (-0.5% noise - shader-only, no geometry added); p50 133.3 vs 133.3 flat; p95 144.3 vs 144.7 (noise); calls 174 vs 178, objects 428 both (workload jitter, not attribution). No perf claim; headless swiftshader ~6-7.5 FPS environmental.

## Canary C19 (2026-11-22): facade hierarchy I corrections per C18 verdict - DONE
Three fixes (critic): (1) style guards - lit-window condition split: style 3 keeps original h>0.94 scatter, masonry keeps C18 rare/clustered rule; storefront pilasters + entrance bays multiplied by a style!=3 guard. MISTAKES #16 logged (crop-based preservation claim was false). (2) masonry LOD cover target 0.29 -> 0.194 to match the new paired-bay occupancy (~0.1941 vs old ~0.2912) so distance LOD converges to the NEW average, not the old. Analytical fix: no frame region shows a measurable delta from it (most distant facade in the traversal frame is below the fw>0.25 fade threshold, 0 px) - no pop claim, no temporal/shimmer claim without motion evidence. (3) blast radius re-measured with attributed ROIs instead of whole-frame totals.
ROI diffs (>12 threshold), C19 vs C18 frame: foot near dark-masonry facade 0/122,400 (C18 treatment retained byte-stable); foot bg_masonry 250/103,500 (lit-window/cover interplay); trav left_masonry 349/135,200; pure glass tower 47/27,200 (run jitter); hero 0, road control 0, true sky 0, street control 0; minimap 51 (marker jitter); car ROI 2,457/16,000 (vehicle moves between runs - environmental, not shader). Style-3 restoration proof: pure glass tower C19 vs PRE-C18 frame = the same 47/27,200 px as vs the C18 frame - within run jitter of pre-C18 rendering. Correction of my C18 reading: the foot near facade is dark MASONRY, not style-3 glass - C18 changed it by 2,888 px vs old, C19 retains it at 0.
Bench (save deleted first; vs C18/C14): primitives 1,097,952 vs 1,060,078/1,065,230 (within ~3.5% workload jitter - shader-only, no geometry); p50 133.3 flat; p95 143.3 vs 144.3/144.7; calls 187 vs 174/178, objects 436 vs 428 (jitter). No perf claim; headless swiftshader ~5-7.5 FPS environmental.

## Canary C20 (2026-11-22): facade hierarchy slice II - window pane structure + entrance re-read - DONE
Critic direction after C19: fine window interior noise + entrance read at close masonry distance; dark albedo bays must not be sold as physical recesses.
Change (shaders/building.gdshader, masonry-only guarded):
(a) pane structure: mullion + transom lines inside each window opening (col*0.5, fwidth-faded like coursing) - flat window tint becomes 4-pane read. PROVEN in the normal traversal camera: left_masonry ROI 2,957/135,200 px vs HEAD frame, visually confirmed as clean 4-pane windows on bronze + dark mid-block facades.
(b) entrance re-read: flat near-black bay replaced by glazed double door (soft blue-gray, darker toward top), center split line, lintel shadow (top 0.55 fade), jamb shading at unit edges - shading-only depth suggestion, NO geometry, and not claimed as a physical recess. UNPROVEN this slice: no unit in either proof frame won the p=0.07 entrance hash (foot storefront_band ROI 0/35,700), so the entrance treatment exists in code but has NO visual evidence yet. Targeted proof offered as follow-up (find a winning unit via probe + pin a vantage).
ROI diffs vs HEAD (>12, builder-computed, masks not critic-recomputed): trav left_masonry 2,957/135,200; distant_white_tower 364/19,200; pure glass tower 0/27,200 (style-3 untouched holds); hero 0; road control 0; true sky 0; minimap 0; car ROI 1,742/16,000 (vehicle jitter between runs, environmental). Foot: near_masonry 60/122,400 (panes faint at that angle); storefront_band 0; bg_masonry 677/103,500; street control 0; hero 0.
Bench: post-wake box slowdown made the 480-frame protocol exceed the 115s harness timeout on BOTH old and new shader (control test: old shader timed out too - environmental, not the edit). bench subcommand gained --max N (default 480 = unchanged protocol, passes --demo-max through). C20 bench at --max 240 (210 measured frames, disclosed): primitives 1,059,678 vs C19 1,097,952 / C18 1,060,078 / C14 1,065,230 (within the ~3.5% jitter band; shader-only, no geometry); p50 133.3 flat; p95 147.3 vs 143.3-144.7 (noise, smaller sample); calls 173, objects 425. No perf claim; headless swiftshader ~5-7.5 FPS environmental.
Pre-existing intermittent engine error noted during diagnosis: hero.gd _orient Basis.looking_at axis "must be normalized" (axis length ~1.0003) - rare (0 hits in a 30s run, 1 in a 100s run), not caused by shader work, logged for future hardening.

## Canary C21 (2026-11-22): entrance proof + reversed-smoothstep fix + wrapper strictness - DONE (bench blocked, see below)
C20 verdict items: (1) jamb smoothstep(0.16, 0.10, ...) had reversed edges (undefined per Godot docs) - door branch rewritten entirely (see below). (2) Wrapper now treats the hero.gd _orient "must be normalized" engine error as NOT clean (all four CLI error filters) - and it immediately did its job: bench --max 240 refused to pass a demo run spamming the axis error (axis ~(-0.999307, 0, 0.000012), intermittent pre-existing, fdir/cur_up near-parallel degenerate in Basis.looking_at at hero.gd:313). Bench for this canary is therefore BLOCKED on the pre-existing hero bug - fixing that is next (C22), small guarded fallback-up fix. No perf claim this slice.
Entrance discoverability + proof:
- Selection moved from GPU-unpredictable sin-hash (precision-chaotic at these magnitudes: float32 vs float64 sin at ~1e5 rad inputs randomizes fract) to a CPU-reproducible rule: mod(unit,7) == floor(cust.g*7), using the EXISTING per-instance custom channel (no new rng calls - city layout/sequence unchanged). city.gd stores gseed + door_unit per building (f32-rounded via Color to match INSTANCE_CUSTOM); density 1/7 (~one door per 45m of storefront).
- New --door QA flag: finds the nearest masonry face unit matching the building's door_unit, prints DOOR pos/normal/distance, places the hero 5m out with a 2.5m lateral offset (first iteration left the hero occluding the door) and pins the camera on it.
- Proof pair at the pinned vantage (before = C20 shader via stash, same main/city): before shows plain striped storefront at that bay; after shows the glazed entrance. First treatment (dark glazed door, albedo ~storefront glass) FAILED the read - invisible at 9m; redesigned to a bright metal frame (both jambs + handle rail, vec3 0.72-0.78) around a darker recessed interior with lintel shadow. Reads clearly as an entrance at the pinned vantage. Shading-only depth suggestion, NO geometry, NOT claimed as a physical recess.
Unverified this slice (disclosed, not claimed): --street/--foot frames not recaptured after the selection change (door density doubled to 1/7 - a door may now land in those vantages' storefront bands); center-split mullion occluded by the hero in the proof frame.
