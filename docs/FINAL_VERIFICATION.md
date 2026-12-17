# Round 12 verification — 17 December 2026 (base 07b1631)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview/production/release deploy. No changes to flight physics, RocketMath/ComboTable values, 30 part stats, audio, R6 visuals, trial cut, XP table/node placement. Logs: `tests/_logs/suite/final_summary.txt`, `tests/_logs/suite/f_*.log`.

| Check | Latest result |
|---|---|
| `tests/round12_flight_safety_checks.gd` (new) | `ROUND12_FLIGHT_SAFETY_CHECKS PASS checks=1187 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=970 failures=[]` (version 3 expectation) |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS checks=2133 failures=[]` (version 3 expectation) |
| `tests/round11b_content_checks.gd` | `ROUND11B_CONTENT_CHECKS PASS checks=1477 failures=[]` (I11/I12 feasible) |
| Full R1–12 suite (38 runs) | ALL 38 unique runs PASS (37 existing + round12; `round12` checks=1187); first pass had `round3_checks` missing the gitignored macOS zip (rebuilt, PASS) and `qa_round4b_checks` old failure-screen expectations (updated, PASS); logs `tests/_logs/suite/final_summary.txt` |

Round 12 note: the fresh runner had no `build/macos/AetherSpaceProgram.zip` (gitignored build artifact), so the first `round3_checks` run failed on `macOS export zip missing`. The macOS export was rebuilt headlessly from the current project with the installed template (`build/macos/AetherSpaceProgram.zip`, 65,185,330 bytes) and `round3_checks` then passed. No source change was needed. One old failure-screen test needed new expectations: `tests/qa_round4b_checks.gd` section 3 now checks the Round 12 debrief line (`Launch failed — ...`), debrief numbers (stage/fuel), `Retry from ascent`, and `Retry from launch`; the old stack failure details assertion (`Stack -> IGNITION_FAILED`, `Remaining Propellant`) is kept.

## Round 12 deliverables

- **Ladder reachability**: `DV_BUDGET_OVERRIDES` in `scripts/interplanetary_rules.gd` changes only I11 (9900 → 7700 m/s) and I12 (8250 → 7600 m/s); `scripts/campaign_ladder.gd` briefs quote 7,700 / 7,600. 6400-combo probe: unreachable=[]; I11 22 feasible, best margin 5.49%, min p_req 193,491.4 kg; I12 46 feasible, best margin 6.88%, min p_req 187,487.4 kg. Details in `docs/round12_results.json` (`retuned_steps`, `probe`).
- **FlightSnapshot** `scripts/flight_snapshot.gd`: version 1 plain dict (mission id, step, design, stage, vehicles with pos/vel/quat/ang vel/propellant/engine/docked/tanker flags, body/orbit, flags/objectives, time/warp, camera, active phase, pending result); named phases and 4 mission-type maps; 31 existing phase entries round-trip; header `Resume: M04, coast, T+ 1:05`.
- **Failure debrief** `scripts/failure_cause.gd`: 11 rules, 12-case injected failure matrix; title + sentence + numbers + hint; primary `Retry from [phase]` + `Retry from launch`; no auto-skip/retry; third-failure single offer (assist for ascent/staging/orbit_insertion/coast/landing, coach tip otherwise); success resets; streak persists; XP never paid twice on retry/restart/resume.
- **Save v3** `scripts/save_store.gd`: main + `save.cfg.prev` + progression-only `save.cfg.safe`; temp-write-then-replace; corrupt main falls back to prev; both-bad keeps XP/unlocked nodes/entitlements and has no flight to resume; v1/v2 migrate to same v3 shape; v2 no-slot loads no slot; active-flight slot with header; autosave at phase start, staging, docking, transfer, pause, focus loss and close; 30-iteration interrupted-save loop / 23 kills / 0 errors; finish and abandon clear slot; XP once.
- **UI**: Title/MC resume cards (88 px, clear on finish/abandon), Pause `Save and exit` + `Retry from [phase]`, failure debrief labels/buttons, title card wrapping fix, compact hides title cards when resume card visible and hides pause helper labels. Layout records for 844×390, 1280×720, 1565×720 in JSON; all new controls ≥88 px tall and positioned at x/y ≥ 0; pre-existing MC right column and results panel min-size overflow at 844×390 remains (right column width 550 ends at 892; results height >390), not introduced by round 12.
- **Tests/docs**: `docs/round12_results.json` written by test; `docs/round11b_results.json`, `docs/round8_results.json`, `docs/round10_results.json` refreshed by passing tests; this file, `ROUND_STATE`, `WORK_STATUS`, `AGENT_BOARD`, `README` updated.

## Unverified / needs Mac

- Real macOS Metal window look, High shaders and frame pacing; actual FPS/GPU ms/draw calls (not measured); physical phone touch targets and comfort at 844×390 (layout simulated headless); real focus loss/close app on Mac (notification handlers and crash-save hooks are covered headlessly); real device audio/haptics; StoreKit purchase/restore and saved entitlements on device. No preview or production deploy.

## What Anubhav should check first on Mac

1. Launch the game: Title should show the same First Light look; start a mission, reach ascent or max-q, press Pause → `Save and exit`; Title now shows a `Resume: <mission>, <phase>, T+ ...` card; press it and confirm flight resumes at that phase with the same vehicle/propellant/time. Pause again while flying, force-quit/refocus or close the app, relaunch and confirm the Resume card returns.
2. Trigger a failure (e.g. hard landing) and check the Results debrief: title — sentence, key numbers, hint, `Retry from [phase]`, `Retry from launch`; fail three times at the same phase and confirm one assist/coach offer appears; succeed and confirm the offer/streak resets and XP is not paid twice on retry or resume.
3. Mission Control: confirm the Resume card sits with the mission cards and Pause has both safety buttons; check layouts at 1565×720, 1280×720 and compact 844×390 (88 px targets).
4. Campaign ladder: I11 (Uranus Orbiter) and I12 (Neptune Flyby) should now plan feasibly with the probe combos and briefs quote 7,700 / 7,600; check `TREE`/`CAMPAIGN` still behave.
5. Save migration/robustness: with an old v1/v2 save, confirm it loads as v3 with XP/nodes/ladder intact; corrupt `save.cfg` and confirm calm recovery from `save.cfg.prev`; corrupt both and confirm campaign/XP/unlocks stay and no Resume card appears.

---

# Round 11B verification — 17 December 2026 (base 30d9da8)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview/production/release deploy. No changes to flight physics, RocketMath/ComboTable values, the 30 part stats, MissionDefs numbers, trial cut, audio, or R6/R7/R11 UI tokens/motion. Logs: `/tmp/r11suite/final_summary.txt`, `/tmp/r11suite/f_*.log`.

| Check | Latest result |
|---|---|
| `tests/round11b_content_checks.gd` (new) | `ROUND11B_CONTENT_CHECKS PASS checks=1471 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=970 failures=[] matrix=13` (was 921) |
| `tests/round9_builder_checks.gd` | `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3299 failures=[]` (was 3293) |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2131 failures=[]` |
| `tests/round11_ui_feel_checks.gd` | `ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=918 failures=[]` |
| `tests/round7_ui_checks.gd` / `menu_checks.gd` / `builder_checks.gd` / `hud_checks.gd` / `touch_checks.gd` | PASS |
| `tests/staging_checks.gd` / `audio.gd` / `regression.gd` / `planet_missions_checks.gd` / `scenario_sweep.gd` | PASS after explicit dev-node setup; `planet_missions` 12/12, `scenario_sweep` 21/21 |
| `tests/round6_visuals_checks.gd` / `rocket_spec_checks.gd` / `rocket_design_checks.gd` | `checks=841` / `checks=374` / `checks=654`, `failures=[]` |
| `tests/flight_numbers_checks.gd` | `checks=208 failures=[]` (numbers unchanged) |
| `tests/orbit_math_checks.gd` / `orbit_session_checks.gd` / `orbit_checks.gd` / `orbit_return_checks.gd` | `passed=68` / `74` / `98 runs=3` / `41`, `failures=0` |
| `tests/round2_checks.gd` | PASS on Mobile and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` / `qa_round4b_checks.gd` / `settings_checks.gd` / `profile_checks.gd` | PASS (`qa_round4b` 14 sections, 0 failed) |
| `tests/world_checks.gd` / `worlds_checks.gd` / `contracts` / `edge_contracts` / `camera_checks` / `visual_checks` / `perf_checks` / `planet_theme_checks` | PASS (`world` 84 checks, `worlds` 1078 checks) |
| Full R1–11 suite (37 runs) | ALL 37 PASS in `/tmp/r11suite/final_summary.txt` (0 failures) |

First full-suite pass caught `staging_checks.gd` failing because old dev-full setup owned `Coastal Standard` but did not unlock its paid `grid_fins` node under the new progression gate. Fixed by calling `SaveStore.dev_unlock_all_nodes()` explicitly in `tests/staging_checks.gd` and `tests/audio.gd` (same setup pattern already used by the other old dev-full tests); neither test tests progression/trial locking, and R8/R11B tests assert that full ownership alone does not unlock paid nodes. Full suite was re-run green after the fix.

## Round 11B deliverables

- **Ladder** `scripts/campaign_ladder.gd`: 15 ordered steps `earth_coastal_01`, `earth_orbit_01`, `moon_touchdown`, then `I01`–`I12` (labels M01–M12); each has step, title, world, one “Today you learn” line and a calm 2–4 sentence brief from real defs (no `!`, no unflown landing claims; I01–I12 briefs say resolved on rails / not flown). Campaign view in Mission Control grouped by world (11 groups: Earth steps 1–2, Moon, Earth 4–5, Moon 6–7, Mars 8–9, Mercury, Venus, Jupiter, Saturn, Uranus, Neptune); cards show step, title, world, learn line, state (Done · Replay / Next / Locked / Full game locked) and best result if done. Done cards replayable; steps open after prior done; trial steps 1–3 work with existing 15 free parts; steps 4–15 full-game locked in trial; Free Flight unchanged; Title `CAMPAIGN` and MC `CAMPAIGN` entries. Results show `Next: step N — title` (or `Back to Campaign` if next locked/final); non-ladder missions keep legacy Next Mission behavior; failed ladder runs show no ladder Next. Help `campaign_ladder` and `tech_tree` added.
- **XP / tech tree** `scripts/xp_rules.gd` + `scripts/tech_tree.gd` + `scripts/tech_tree_ui.gd`: 5 tiers First Flight (8 free), Orbital Class (7 free), Heavy Lift (5 × 300 XP), Deep Space (5 × 400 XP), Flagship Finish (5 × 500 XP); exactly 30 design part IDs once each; tiers 1–2 = the 15 trial-free IDs unlocked from start; tiers 3–5 = 15 paid nodes (6000 XP total); `stainless` alias not a node. Step XP: Earth 300/350/450; I01 450, I02 450, I03–I09 500, I10 600, I11 700, I12 700 = 7500 total = exactly 125% of 6000 paid cost. XP only first-time ladder completion; replays 0; unlock explicit; ownership (`Entitlements`) separate from progression (`scripts/progression.gd`); selectable only if owned AND unlocked; trial earns/keeps XP steps 1–3; purchase preserves XP/nodes/ladder; owned-but-not-unlocked in presets/saves shows calm `Not unlocked yet` (vs trial `Locked in full game`), cannot launch, no silent swaps. Tree opens from Mission Control `TREE` and Builder `TREE`; state labels Unlocked / Can unlock · N XP / Not enough XP · N XP / Full game locked; 30 existing part thumbnails; existing style/backdrop/Motion/reduce-motion; 32 visible buttons (30 nodes + help/back), ≥88 px targets, 5 tiers, 2/3/3 columns at 844×390 / 1280×720 / 1565×720 (JSON `ui.tech_tree_layouts`).
- **SaveStore v2** `scripts/save_store.gd`: top-level `VERSION = 2`, `xp`, `unlocked_nodes`, derived `spent_xp`, `ladder`. `migrate(1, data)` / on-disk v1 migration marks completed ladder missions done and grants their first-time ladder XP once (idempotent), skips unknown/garbage IDs calmly; `save.cfg` v1 readable, `rockets.cfg` and `settings.cfg` v1 intact. Aliases `unlocked_node_ids` / `ladder_progress` sanitized. `SaveStore.dev_unlock_all_nodes()` explicit dev/test helper; full ownership alone does not unlock paid nodes (asserted).
- **ContentDB / wiring**: 49 missions (37 flight defs + I01–I12), derived 15 ladder-step IDs and 30 tech-node IDs, content version `r11b-content-1`; GameManager progression sync + launch gates + ladder result context; builder progression gating + TREE button; InterplanetaryUI completion hook/ladder Next/back-to-campaign signal; InterplanetaryRules lazy entitlements load (rules untouched); MenuController campaign view/tree overlay/Results ladder branch/Esc order; Help articles + screen keys.
- **Reachability audit** `docs/round11b_results.json`: 12 rows for steps 4–15 with prior cumulative XP, concrete cheapest-first affordable paid-node set (3 nodes at step 4 up to all 15 by step 14/15), free Orbit Runner combo at 0 kg payload, real `InterplanetaryRules.plan` result. Steps 4–13 (`I01`–`I10`) feasible with free combo `[titan_cluster, orbital_1800, vacuum_9, long_600, needle_nose, delta_fins, arctic_white]`; all 15 paid nodes total 6000 spent of 7500 XP at end. Steps 14 (`I11` Uranus Orbiter) and 15 (`I12` Neptune Flyby) are **not** reachable under accepted R10 mission numbers: exhaustive 6400-combo probe (5×5×4×4×4×4, livery fixed `arctic_white`, 0 kg payload, all 30 nodes) found 0 feasible plans for each; max full-refuel ship dv 8528.8 m/s (`raptor_cluster,scout_400,vacuum_9,xl_1000,needle_nose,stub_fins`) < required 10395 m/s (I11) / 8662.5 m/s (I12); minimum p_req with the 1000 t ship tank 1687.2 t (I11) / 1038.6 t (I12) > 1000 t. `hard_requirement_satisfied: false`; `working_combo: null` with evidence. Mission numbers, physics and part stats were not changed per brief. Disclosed blocker needing an Anubhav decision in a later round.

## Unverified / needs Mac

- Real macOS/iOS visual look and feel for Campaign cards and Tech Tree nodes at 844×390, 1280×720 and 1565×720; actual font metrics/readability and label wrapping on device; real pointer/touch target comfort, hover/press/motion feel, reduce-motion; actual FPS/GPU ms and draw-call cost of the new overlays (FPS not measured); Safari/WKWebView export; real StoreKit purchase/restore and saved `Not unlocked yet` presets on device; real device persistence of v2 save migration (save.cfg v1 / rockets.cfg preservation is checked headlessly); actual device trial/full transition and I01–I10 playthrough; I11/I12 blocker above. No preview or production deploy.

## What Anubhav should check first on Mac

1. Title → `CAMPAIGN`: 15 cards grouped by world; step 1 Next, step 2/3 Locked, steps 4–15 `Full game locked` in trial; press step 1 to fly Coastal Flight; complete steps 1–3 and check Results `Next: step 2 — Earth Orbit` / `Next: step 3 — Lunar Touchdown`, then `Back to Campaign` when step 4 is full-game locked; replay a Done card and confirm XP does not increase again.
2. Mission Control → `CAMPAIGN` and `TREE`; Builder → `TREE`: tree sits above the Builder, Esc closes it first; check 5 tiers, 30 nodes with thumbnails, names, costs and states `Unlocked` / `Can unlock` / `Not enough XP` / `Full game locked`; press a Can-unlock node once to unlock it; check the `?` Help articles `campaign_ladder` and `tech_tree`; check `Reduce motion`.
3. Full game ownership path: trial XP and ladder progress survive ownership; paid parts owned but not unlocked show calm `Not unlocked yet` in presets/saves and cannot launch; unlocking in TREE makes them selectable; a saved v1 save migrates to v2 once without double XP.
4. Campaign cards for I01–I10 open the interplanetary preview; finish a run and check `Next: step N — title` in both Results screens. I11/I12 preview calmly refuses with the tank message (documented reachability blocker; mission numbers unchanged).
5. Layouts at 1565×720, 1280×720 and compact 844×390 (phone web): card readability, tree scroll and 88 px targets, hover/press feel and real-device FPS.

---

# Round 11 verification — 17 December 2026 (base c582b4b)

Environment: Godot 4.7.2.stable.official (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview or production deploy. Full logs: `/tmp/r11suite/final_summary.txt`, `/tmp/r11suite/f_*.log`, reruns `/tmp/r11suite/rerun_menu_checks.log`, `/tmp/r11suite/rerun_builder_checks.log`. New `tests/round11_ui_feel_checks.gd` PASS on standalone and suite runs. The full suite ran all 36 tests green; `menu_checks` and `builder_checks` were rerun after the last small wiring edits (Mission Control Help button, builder selection pop) and passed.

| Check | Latest result |
|---|---|
| `tests/round11_ui_feel_checks.gd` | `ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=880 failures=[]` |
| `tests/round9_builder_checks.gd` | `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3293 failures=[]` |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2131 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=921 failures=[] matrix=13` |
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` |
| `tests/menu_checks.gd` / `builder_checks.gd` / `hud_checks.gd` / `touch_checks.gd` | PASS (menu and builder rerun after final wiring) |
| `tests/round6_visuals_checks.gd` / `rocket_spec_checks.gd` / `rocket_design_checks.gd` | `checks=841` / `checks=374` / `checks=654`, `failures=[]` |
| `tests/flight_numbers_checks.gd` | `checks=208 failures=[] build_ms=87.052 load_ms=1.161 maxpay=39645.7421875 maxdv0=12853.0942382812` |
| `tests/orbit_math_checks.gd` / `orbit_session_checks.gd` / `orbit_checks.gd` / `orbit_return_checks.gd` | `passed=68` / `74` / `98 runs=3` / `41`, `failures=0` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (SEC 673, 900 s runner limit) |
| `tests/scenario_sweep.gd` / `regression.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21` / `REGRESSION PASS failures=[]` |
| `tests/round2_checks.gd` | PASS on Mobile and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` / `qa_round4b_checks.gd` / `settings_checks.gd` / `audio.gd` / `profile_checks.gd` | PASS (`qa_round4b` 14 sections, 0 failed) |
| `tests/world_checks.gd` / `worlds_checks.gd` / `contracts` / `edge_contracts` / `camera_checks` / `staging_checks` / `visual_checks` / `perf_checks` / `planet_theme_checks` | PASS (`world` 84 checks, `worlds` 1078 checks) |

## Round 11 deliverables

- **Backdrop** `scripts/ui_backdrop.gd`: offline-baked blurred Earth plates `assets/ui/earth_backdrop.webp` 1920x1080 15,804 B, `earth_backdrop_phone.webp` 1748x804 (874:402) 10,664 B, `earth_backdrop_high.webp` 2560x1440 23,036 B (all WebP q85, <250 KB; no runtime blur shader). Plate scale 1.07; drift 8 px/60 s; 4 satellites (52/68/78/44 s at 8/-12/14/-6°, 1 Hz alpha beacon); rocket every 32 s; far ±2.6 px / near ±8 px / touch ±4 px; smoothing `1-exp(-6*delta)`. Low: no parallax, 2 satellites at 30 fps, base plate; Balanced: 4 satellites, base plate; High: 4 satellites, cloud-glow band + high-res plate. Draw calls 5/7/8 (budget 12). Pauses on sheets, Help, pause, results, settings, interplanetary, compact palette, builder Help and focus loss. Builder dim copy alpha 0.64.
- **Motion** `scripts/motion.gd`: tokens 100/180/280/450/900 ms; hover 1.04 + 6% 140 ms QUAD/OUT; press 0.95 + 8% 70 ms; release 1.03→1.0 180 ms BACK; card lift -4 px/solar 40%/160 in/120 out; card entry 14 px/240 ms/stagger 40 ms max 7 CUBIC/OUT; panel 28 px+fade 240/backdrop 160/out 180; tabs 200/140; HUD pulse 1.08 180, bars 220; alert 16 px 200; selection 1.15 180 BACK; ripple 1.2x 250 clipped rounded; one tween per node. Reduced motion: 110 ms fades (90-120), scales snap, drift/parallax stop, slight press tint.
- **Help** `scripts/help_content.gd` + `scripts/help_screen.gd`: 18 articles, 5 categories exactly (Quick Start 4 one-sentence steps, Controls touch+keyboard tables, Flight throttle/staging/map/warp/landing, Building presets/part preview/ghost/stages, Reference alert colors/symbols/units); schema `{id, category, title, steps, diagram, keywords}`; search title/keywords/body, “No match” + category list, topic chips under Quick Start; reachable Title `?`, Mission Control `?`, Pause `HELP`, Settings `OPEN HELP`, HUD `?`, hint `?`, builder `?`, card `?`; pauses sim + backdrop. Scattered instructions removed; short result/status strings required by existing tests kept.
- **Builder previews**: 31 thumbnails in `assets/ui/parts` (30 design ids + `stainless`, 256x256 RGBA transparent, generated offline); runtime ResourceLoader/Image fallback cached once, no live SubViewport per card. Info card 260x208 desktop / 520x140 phone over palette; 96 px thumbnail, 17 pt name, role, 2-4 stat bars + mono numbers, `PLACE`, `?`; disabled on invalid. Ghost `Preview/Ghost`: alpha 0.45, emission/rim 0.6, shadows off, no scripts/collisions; solar valid rim, alert invalid rim; connector highlight + stage badge; consecutive placements walk build order and land on right slots; selection pop 180 ms.
- **Future build (step 6)**: `scripts/ghost_service.gd` shipped; PartDef / RocketDesign v2 / RocketAssembler / BuildRules / BuildCommands plan only in `docs/round11_future_build_plan.md`. No RocketMath/ComboTable/MissionDefs/flight physics changes.
- **Export**: both presets `include_filter="assets/fonts/*.ttf,assets/ui/*.webp,assets/ui/parts/*.png"`; round 10 font fix kept. `tests/round7_ui_checks.gd` export check widened to font-prefix; round 11 asserts fonts + UI assets in both presets.
- **Review screenshots** `docs/screenshots/round11/` (`title`, `main_menu`, `builder_card_ghost`, `help`, 1280x720) are offline numpy mock-ups using actual backdrop and actual thumbnails, stamped OFFLINE RENDER - NO GPU CAPTURE — not device captures.

## Unverified / needs Mac

- Real macOS/iOS visual look and feel; actual FPS/GPU ms and draw-call counts; real pointer hover/press feel, touch ripple/haptics; High plate sharpness on iPhone 17 and Intel Air tier behavior; device font metrics for card names, Help tables and compact layouts; Safari/WKWebView export; StoreKit/TestFlight (unchanged). No preview or production deploy.

## What Anubhav should check first on Mac

1. Title and Mission Control: blurred Earth plate, slow satellites/rocket, hover/press on cards and buttons, `?` opens Help and pauses backdrop; Mission Control `?` in header.
2. Builder: select a part — thumbnail + info card (260 px), ghost on the stack; place consecutively (booster → tank → engine → nose/fins/livery); invalid state shows alert rim and disabled PLACE; `?` opens the matched Building article.
3. Help: all five categories, Quick Start chips, search and “No match”, keyboard/touch tables, Esc order, Help pauses the sim from HUD/Pause.
4. Settings → Accessibility → Reduce motion: fades only, no drift/parallax/slide/bounce; press tint remains.
5. Settings → Video High vs Balanced/Low: High cloud-glow band + high-res plate, Low no parallax and fewer satellites; check FPS on Intel Air/iPhone.
6. Fly a trial mission: font fix, HUD hints + `?`, trial gate unchanged; round 10 campaign still opens.
