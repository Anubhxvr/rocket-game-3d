# Round 10 verification — 17 December 2026 (base 133f383)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no display, no browser, no iOS toolchain, no macOS runtime, no StoreKit plugin, no GPU/Metal. 0 kr, no paid plugins/accounts/network, no preview/production deploy. Full logs: `/tmp/r10suite/final_summary.txt`, `/tmp/r10suite/f_*.log`, `/tmp/r10suite/final_runner.log`. The first suite pass hit the 420 s runner limit on `planet_missions_checks` while all completed missions were still green; the final runner uses a 900 s limit for that test and all tests were run again.

| Check | Latest result |
|---|---|
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2131 failures=[]` |
| `tests/round9_builder_checks.gd` | `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3275 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=921 failures=[] matrix=13` |
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` (+14 export-font checks) |
| `tests/builder_checks.gd` / `menu_checks.gd` / `hud_checks.gd` / `touch_checks.gd` | PASS |
| `tests/rocket_design_checks.gd` / `flight_numbers_checks.gd` | `checks=654` / `checks=208` (build_ms=67.195, load_ms=1.444), `failures=[]` |
| `tests/orbit_checks.gd` | `ORBIT_CHECKS PASS passed=98 failures=0 runs=3` |
| `tests/orbit_return_checks.gd` / `orbit_math_checks.gd` / `orbit_session_checks.gd` | `passed=41` / `passed=68` / `passed=74`, `failures=0` |
| `tests/round2_checks.gd` | PASS on Mobile (`ROUND2_CHECKS PASS failures=[]`) and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` / `settings_checks.gd` / `audio.gd` | PASS |
| `tests/qa_round4b_checks.gd` | `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` |
| `tests/round6_visuals_checks.gd` / `rocket_spec_checks.gd` | `checks=841` / `checks=374`, `failures=[]` |
| `tests/world_checks.gd` / `worlds_checks.gd` | `checks=84` / `checks=1078`, `failures=[]` |
| `tests/contracts`, `edge_contracts`, `camera_checks`, `staging_checks`, `visual_checks`, `planet_theme_checks`, `profile_checks`, `perf_checks` | PASS |
| `tests/scenario_sweep.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=20836` |
| `tests/regression.gd` | `REGRESSION PASS failures=[]` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (with 900 s runner limit) |

## Round 10 deliverables

- New pure rules `scripts/interplanetary_rules.gd`: 12 missions I01–I12 (labels M01–M12), campaign list order M01, M02, M03, M05, M06, M07, M04, M09, M08, M10, M11, M12; M01 maps to existing `earth_orbit_01` (100 km kept), M02 Earth Hop uses the same orbit dv budget with a 2-day coast and return, M03/M04 Moon Orbit/Landing (propulsive), M05/M06 Mars Orbit/Landing (aerocapture / direct EDL), M07 Mercury Flyby only, M08 Venus Orbit (propulsive only), M09 Jupiter Flyby, M10 Saturn Flyby + uncrewed Titan lander beat, M11 Uranus Orbiter (high ellipse + probe), M12 Neptune Flyby; M11/M12 show `Simulation extrapolation`; new missions use 200 km LEO metadata; no Venus or gas-giant landing mission exists.
- Formula numbers from RocketMath + ComboTable + MissionDefs on real ship/tanker designs only (72 rows in `docs/round10_results.json`: 3 designs × 12 missions × 100 t/0 kg): `p_req` includes RocketMath reserve 5 % + return and active boil-off adjustment, deficit, tanker delivery `RocketMath.tanker_delivered(tanker)`, `n = max(1, ceil(1.05 * deficit / delivery))` capped at 20; calm texts `Needs more than 20 tankers`, `Cannot reach orbit with this rocket`, `Tank too small: need X t, ship holds Y t`. Samples: Orbit Runner M03 100 t `p_req 404.23 t` n=10; Orbit Runner M05 0 kg `p_req 350.97 t` n=8; Interplanetary Heavy M03 100 t `Tank too small: need 350.9 t, ship holds 300.0 t`; Orbit Runner + Heavy tanker M03 n=17; Orbit Runner + Tanker XL tanker `Needs more than 20 tankers`; Tanker XL `Cannot reach orbit with this rocket`; tutorial M01/M02 n=1 full transfer/return. Status totals over 72 rows: feasible 23, needs_bigger_tank 25, cannot_reach_orbit 24.
- New campaign engine `scripts/fleet_campaign.gd`: crew launch to LEO, tankers every 6 days, rendezvous/auto or manual docking, transfer (pump 0.5/1.0/2.0 t/s, warp 1/5/10/25, auto at 5×, START/STOP/VENT), undock, next tanker, depart only when propellant on board ≥ `p_req` (never burns reserve; refusal keeps propellant), cruise, arrival, results. Numeric details: tanker launch days 6.0 / 12.0 / 18.0; M05 8 tankers with active boil-off loss 34.98 t and 30.0 t remaining on reserve; M09 outer 9 tankers with 0.00 t boil-off; log `T-01 transferred 38.5 t (30.1 LOX + 8.4 CH4); reserve 31.2 t`; pump ETA 200 / 100 / 50 s and auto 5× 20 s; leak seed 11 loss 15.8 t at halved rate; active boil-off loss 49.99 / 4,877.06 / 39,346.93 t over 1 / 100 / 1,000 days, passive 498.75 / 39,346.93 / 99,326.21 t, outer 0; LOX 78.26 % / CH4 21.74 %; RocketMath's own 2 % table value unchanged.
- Docking gates and failures: 10 km approach gate; auto 0.10 m/s / 0.08 m / 1.0° held 30 s; manual 0.05–0.15 m/s / 0.20 m / 3.0° held 1.5 s, 60–120 s window; hard dock 2 s; bounce >0.35 m/s or >6° (+1–2 h retry, no damage, 1.5 h measured); damage >0.50 m/s or >10° (tanker replaced +1 tanker +6 d; crewed ship damage fails mission); abort to 50 m hold; port states Ready / Soft capture / Hard dock / Damaged. Seeded 1,000-roll counts (seed 42): launch 2 % 26, launch 5 % 59, transfer 2 % 14, manual 2.0 t/s 10 % 97; transfer leak/freeze loses 5–20 t and halves rate; early tanker cadence seed 9 fails launch and retries with spare +1 tanker +6 d; no life-support/radiation random failures.
- Boil-off and warp: active 0.05 %/day default, passive 0.50 %/day, outer 0 with long-duration kit; overrun advice `Boil-off overrun: add one tanker or active cooling`; warp ladder 1…10,000,000 with no-warp zones/burn max 10, auto stop at next event (3 h threshold) and event jumps.
- Payload and trial gate: payload 100 t default loaded in LEO after refuelling (launch payload 0), 0 kg toggle; trial only M01 free via `earth_orbit_01` (1 unlocked / 11 locked), others calm `Locked in full game`; full game unlocks 12; builder, autopilot and Free Flight stay available; trial→full carry-over kept.
- New overlay `scripts/interplanetary_ui.gd` opened from Mission Control `BtnInterplanetary`: mission list, Fleet view with ship cards and header stats (Tankers, Delivered, Crewed propellant, Boil-off, Next tanker, Window), tabs Fleet / Dock / Fuel / Plan (phone single column; Mac 2-column with shortcuts), Dock panel with readouts/reticle/auto/manual/closing/lateral/angle/Hold/Abort, Fuel panel with receiver/donor values/pump/warp/ETA/START/STOP/VENT/log/add-tanker cost in time and propellant, Plan panel with target/arrival/window/dv/burn/needed/on-board/margin/payload/autopilot toggle/Plan/Execute burn/add-tanker/infeasible copy, Timeline Skip/Hold/Abort, Results fields (objective, result, reason, MET, tankers launched/lost/damaged/delivered, remaining/reserve, boil-off, max docking error, max transfer rate, realism, arrival mode flown/no + card) and Retry / Next / Mission list. Layouts checked at 844×390, 1280×720, 1565×720: all visible buttons ≥ 88 px, 0 panel overlaps, 0 label overflow; calm copy, no exclamation marks. `scripts/menu_controller.gd` adds the entry button, modal/Esc close and layout forwarding.
- Save: `scripts/save_store.gd` keeps top-level `VERSION = 1` (R8 checks assert it) and adds independent `fleet_version = 1` + `fleet` campaign state; checkpoints after transfer, departure and arrival restore the same fleet on restart; retry restores `ready_departure`; v0/legacy fleet migration; unknown mission/design/part ids skipped calmly. Fixed legacy fleet dict missing-key access in `sanitize_fleet`.
- Arrivals, stated exactly: **flown arrivals: none (0). All 12 campaign arrivals M01–M12 resolve on rails (`arrival_flown = false`, `arrival_on_rails = true`); each arrival card says `Arrival resolved on rails` and results say `flown: no · resolved on rails`.** No unflown landing is claimed as flown. Existing R5 Earth–Moon flight/orbit code is untouched.
- Post-round 10 export font fix (17 Dec): Mac export packs imported `.fontdata` and not raw `assets/fonts/*.ttf`, so `InterfaceStyle._load_font` failed in exported builds. `scripts/interface_style.gd` now calls `ResourceLoader.load(path)` first (the imported/remap resource) and uses `load_dynamic_font(path)` only as fallback for editor/headless raw files; `export_presets.cfg` Web and macOS presets add `include_filter="assets/fonts/*.ttf"` so the raw `.ttf` files are also packed as non-resource fallback. `tests/round7_ui_checks.gd` adds 14 checks: loader source uses `ResourceLoader.load(path)`, both presets contain the raw include filter, and each of the three fonts loads non-null with a family name, glyph `A` support and stable cache identity. `ROUND7_UI_CHECKS PASS failures=[]`; runtime font rendering inside an exported Mac/iPhone app was not run in this Linux VM (no macOS/iOS runtime).
- Constraints kept: no part stats, RocketMath/ComboTable values, existing MissionDefs numbers, ascent/hop flight physics, orbit code, audio, R6 visual tuning or R7 design tokens changed. No campaign ladder, XP tree, share codes, codex, photo mode or Round 11 features built. No preview deploy, no production deploy. No existing assertions were weakened; `tests/round7_ui_checks.gd` was extended for the font check.
- Results doc: `docs/round10_results.json` (pass, checks_run, 8 section results, 72 formula rows, transfer/docking/boil-off/cadence/mission/save/UI numbers, arrivals detail, files, unverified).
- Unverified by design: real touch feel and physical target comfort on iPhone 17; real 3D look and frame rate on iPhone 17 and Intel Air; no GPU screenshots; FPS unmeasured; real StoreKit/TestFlight/App Store Connect unchanged; physical hardware-keyboard Esc/typing; exported macOS/iOS app runtime font rendering on device hardware; all 12 interplanetary arrivals are on rails (no flown landing).

---

# Round 9 verification — 17 December 2026 (base 6593988)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no display, no browser, no iOS toolchain, no StoreKit plugin, no GPU/Metal. 0 kr, no paid plugins/accounts/network, no preview/production deploy. Full logs: `/tmp/r9_suite/` and `/tmp/r9_checks.log`.

| Check | Latest result |
|---|---|
| `tests/round9_builder_checks.gd` | `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3275 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=921 failures=[] matrix=13` |
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` |
| `tests/builder_checks.gd` | `BUILDER_CHECKS PASS failures=[]` |
| `tests/menu_checks.gd` / `hud_checks.gd` / `touch_checks.gd` | PASS |
| `tests/rocket_design_checks.gd` | `ROCKET_DESIGN_CHECKS PASS checks=654 failures=[]` |
| `tests/flight_numbers_checks.gd` | `FLIGHT_NUMBERS_CHECKS PASS checks=208 failures=[]` |
| `tests/orbit_checks.gd` | `ORBIT_CHECKS PASS passed=98 failures=0 runs=3` |
| `tests/orbit_return_checks.gd` / `orbit_math_checks.gd` / `orbit_session_checks.gd` | `passed=41` / `passed=68` / `passed=74`, `failures=0` |
| `tests/round2_checks.gd` | PASS on Mobile (`ROUND2_CHECKS PASS failures=[]`) and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` / `settings_checks.gd` / `audio.gd` | PASS |
| `tests/qa_round4b_checks.gd` | `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` |
| `tests/round6_visuals_checks.gd` / `rocket_spec_checks.gd` | `checks=841` / `checks=374`, `failures=[]` |
| `tests/world_checks.gd` / `worlds_checks.gd` | `checks=84` / `checks=1078`, `failures=[]` |
| `tests/contracts`, `edge_contracts`, `camera_checks`, `staging_checks`, `visual_checks`, `planet_theme_checks`, `profile_checks`, `perf_checks` | PASS |
| `tests/scenario_sweep.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=18459` |
| `tests/regression.gd` | `REGRESSION PASS failures=[]` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

## Round 9 deliverables

- New touch-first stack builder in `scripts/rocket_builder.gd`: full-screen landscape three zones; 844x390 compact bottom-sheet palette; 7 slots (booster engine, booster tank, ship engine, ship tank, nose, fins, livery); tap slot -> palette -> tap part places/replaces; remove shows empty slot with calm missing hint; all visible buttons minimum and actual >= 88x88 px; no overlapping rects; stats text no clipping at 844x390, 1280x720, 1565x720 (36/68/68 buttons checked, 0.00 px max overflow).
- Live numbers via `RocketMath.evaluate` (avg 0.0725 ms, best 0.0694 ms over 5x500 calls): exact stage rows `Stage 1 (booster): Δv ideal <comma> m/s · TWR %.2f · burn %.0f s` and `Stage 2 (ship, 100 t/0 kg): ...`; totals for 100 t / 0 kg; to-orbit available/required green/red; payload default 100 t with 0 kg toggle; no single-stack dv. 9 presets + 20 fixed random combos match ComboTable rows; all 6,400 combos expressible through slots (4,682 ms).
- 9 world chips with exact R5b capability reasons 0–5 and colours; 3 combos x 9 worlds = 27 capability checks; 111 mission rows across Earth/Moon/deep-space lists match `evaluate_mission_combo` codes and reasons; interplanetary panel only at code 5 with destination, class, tankers needed, Δv after full refuel and payload selector.
- Presets/saves: all 9 presets load; editing marks Custom; SaveStore round-trip, restart, legacy `rockets.cfg` merge, unknown part ids skipped calmly and preset never overwritten; trial→full carry-over kept.
- Trial: exact 15 free / 15 locked, 15 locked palette refusals, 108 buildable trial combos, Orbit Runner orbit ok, Lunar Scout free and works; locked preset/saved rocket blocked at launch with calm `Locked in full game` reason.
- One source of truth: menu compatibility and `RocketDesign.validate()` delegate to RocketMath/ComboTable rows; launch buttons add the MissionDefs capability block; staging and stack setup take real masses, propellant, thrust, Isp and separation masses from the same combo row; HUD stage counter handles 1–4 stages; real livery/nose/fins go through R6 VehicleVisuals.
- Esc: palette first, then builder, exact return to Title and Mission Control; typing in the name field never triggers flight shortcuts or starts a mission.
- Flight smoke: custom design `Round9 Coastal Custom` (raptor_cluster, standard_850, vector_3, standard_300, starship_nose, grid_fins, midnight livery) built through the builder place/save/use path and flown headless on `earth_coastal_01`: full success, 25,368 frames, staged at 32,945 m / 900 m/s, booster and ship both `SAFE_TOUCHDOWN`, 418.7 s. Omitted: any flight test outside the existing suites and the 9 test sections.
- No part stats, RocketMath/ComboTable values, MissionDefs numbers, flight physics/orbit code, audio, R6 visual tuning or R7 design tokens changed. No campaign ladder, XP tree, share codes, photo mode, codex, challenges or interplanetary mission flight built. No existing tests were modified or weakened; the new builder keeps old node names and adds R9 nodes/APIs.
- Results doc: `docs/round9_results.json` (pass, checks, all numbers, full suite map, files, unverified).
- Unverified by design: real touch feel and physical target comfort on iPhone 17; real 3D preview look and frame rate on iPhone 17 and Intel Air; no GPU screenshots; FPS unmeasured; real StoreKit/TestFlight/App Store Connect unchanged from round 8; full 6,400-combo UI refresh frame pacing on device hardware. No preview deploy, no production deploy.

---

# Round 8 verification — 17 December 2026 (base 407c261)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no display, no browser, no iOS toolchain, no StoreKit plugin, no GPU/Metal. 0 kr, no paid plugins, no preview/production deploy.

| Check | Latest result |
|---|---|
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=921 failures=[] matrix=13` |
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` |
| `tests/hud_checks.gd` | `HUD_CHECKS PASS failures=[]` |
| `tests/touch_checks.gd` | `TOUCH_CHECKS PASS failures=[]` |
| `tests/menu_checks.gd` | `MENU_CHECKS PASS failures=[]` |
| `tests/builder_checks.gd` | `BUILDER_CHECKS PASS failures=[]` |
| `tests/settings_checks.gd` | `SETTINGS_CHECKS PASS failures=[]` |
| `tests/round2_checks.gd` | PASS on Mobile (`ROUND2_CHECKS PASS failures=[]`) and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` | `ROUND3_CHECKS PASS failures=[]` |
| `tests/qa_round4b_checks.gd` | `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` |
| `tests/round6_visuals_checks.gd` | `ROUND6_VISUALS_CHECKS PASS checks=841 failures=[]` |
| `tests/rocket_spec_checks.gd` | `ROCKET_SPEC_CHECKS PASS checks=374 failures=[]` |
| `tests/rocket_design_checks.gd` | `ROCKET_DESIGN_CHECKS PASS checks=654 failures=[]` |
| `tests/flight_numbers_checks.gd` | `FLIGHT_NUMBERS_CHECKS PASS checks=208 failures=[] build_ms=88.104 load_ms=1.617 maxpay=39645.7421875 maxdv0=12853.0942382812` |
| `tests/orbit_checks.gd` | `ORBIT_CHECKS PASS passed=98 failures=0 runs=3` |
| `tests/orbit_return_checks.gd` | `ORBIT_RETURN_CHECKS PASS passed=41 failures=0` |
| `tests/orbit_math_checks.gd` | `ORBIT_MATH_CHECKS PASS passed=68 failures=0 []` |
| `tests/orbit_session_checks.gd` | `ORBIT_SESSION_CHECKS PASS passed=74 failures=0 []` |
| `tests/world_checks.gd` / `worlds_checks.gd` | `WORLD_CHECKS PASS checks=84 failures=[]` / `WORLDS_CHECKS PASS checks=1078 failures=[]` |
| `tests/contracts`, `edge_contracts`, `profile_checks`, `staging_checks`, `camera_checks`, `planet_theme_checks`, `visual_checks`, `perf_checks`, `audio` | PASS |
| `tests/scenario_sweep.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=25419` |
| `tests/regression.gd` | `REGRESSION PASS failures=[]` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

## Round 8 deliverables

- ContentDB: 30 part design ids (26 physical + 4 non-default liveries; `stainless` free alias not counted), 9 worlds, 37 mission ids (`earth_orbit_01` + 12 hops + 24 deep-space defs, no standalone `leo_earth`), 9 presets; content version `r8-content-1`, sha256 hash `6409a8e19926c584c83f976c1f4f9cce3326309bdc38163a13edfb634baa0b09`; `has_id`, `resolve`, `all_ids`; unknown ids empty.
- SaveStore: `user://save.cfg` version 1, atomic write, corrupt/truncated/empty backups `save_bad_1..3` and fresh recovery, v0→v1 migration, legacy import, unknown id skip, round-trip/restart persistence, trial→full carry-over, settings.cfg v1 + rockets.cfg intact; 9 save cases pass.
- Entitlements/trial: exact 15 free / 15 locked design ids, `stainless` free; Earth/Moon worlds only; exactly `earth_coastal_01`, `earth_orbit_01`, `moon_touchdown`; calm lock reasons; builder cannot select locked parts; locked saved/preset rocket blocked; mission cards show `LOCKED · world locked` / `LOCKED · mission locked`; builder/autopilot/Free Flight stay available.
- Measured cut: 108 trial buildable physical combos, 27 reach Earth orbit, max LEO payload 34,781.1 kg trial vs 39,645.7 kg full (runtime RocketMath 34,781.107 / 39,645.750; ComboTable float32 full 39,645.742); full 6,400 combos / 1,509 orbit; Orbit Runner free and reaches Earth orbit (`leo_earth` code 0, 34,781.1 kg); Lunar Scout free and works on `moon_touchdown` (code 0). No part stats, RocketMath/ComboTable or MissionDefs numbers changed.
- StoreService: product `com.aetherspaceprogram.fullunlock` (non-consumable), bundle `com.aetherspaceprogram.game`; NullStore (web/unavailable, never owned, calm message), MockStore scripted outcomes, isolated AppleStore (iOS + plugin guard, fallback NullStore, no paid plugin); 13-test store matrix all pass; in-flight purchase/restore messages suppressed.
- Existing tests updated only for the default trial/dev switch and save path: added `Entitlements.set_dev_full_game_unlocked(true)` to tests that exercise full-game content (18 files) and SaveStore cleanup at start of main/UI tests; no assertions weakened.
- QA m7: Esc-in-builder still consumed/closes to opener (round7_ui_checks and round8_checks); final builder Esc behaviour will be confirmed again in R9.
- Results doc: `docs/round8_results.json` (pass, 13 matrix rows, trial split, combo numbers, save cases, files, unverified).
- Unverified by design: real StoreKit 2 purchase/restore, TestFlight, App Store Connect product setup, sandbox/receipt validation, real-device behaviour, web browser runtime this round. No preview deploy, no production deploy.

---

# Round 7 verification — 17 December 2026

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no display, no browser, no Mac/iPhone, no GPU/Metal. No preview or production deploy.

| Check | Latest result |
|---|---|
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` |
| `tests/hud_checks.gd` | `HUD_CHECKS PASS failures=[]` |
| `tests/touch_checks.gd` | `TOUCH_CHECKS PASS failures=[]` |
| `tests/menu_checks.gd` | `MENU_CHECKS PASS failures=[]` |
| `tests/builder_checks.gd` | `BUILDER_CHECKS PASS failures=[]` |
| `tests/settings_checks.gd` | `SETTINGS_CHECKS PASS failures=[]` |
| `tests/round2_checks.gd` | PASS on Mobile (`ROUND2_CHECKS PASS failures=[]`) and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` | `ROUND3_CHECKS PASS failures=[]` |
| `tests/qa_round4b_checks.gd` | `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` |
| `tests/round6_visuals_checks.gd` | `ROUND6_VISUALS_CHECKS PASS checks=841 failures=[]` |
| `tests/rocket_spec_checks.gd` | `ROCKET_SPEC_CHECKS PASS checks=374 failures=[]` |
| `tests/rocket_design_checks.gd` | `ROCKET_DESIGN_CHECKS PASS checks=654 failures=[]` |
| `tests/flight_numbers_checks.gd` | `FLIGHT_NUMBERS_CHECKS PASS checks=208 failures=[]` |
| `tests/orbit_checks.gd` | `ORBIT_CHECKS PASS passed=98 failures=0 runs=3` |
| `tests/orbit_return_checks.gd` | `ORBIT_RETURN_CHECKS PASS passed=41 failures=0` |
| `tests/orbit_math_checks.gd` | PASS passed=68 failures=0 |
| `tests/orbit_session_checks.gd` | PASS passed=74 failures=0 |
| `tests/world_checks.gd` / `worlds_checks.gd` | PASS 84 / 1078 |
| `tests/contracts`, `edge_contracts`, `profile_checks`, `staging_checks`, `camera_checks`, `planet_theme_checks`, `visual_checks`, `perf_checks`, `audio` | PASS |
| `tests/scenario_sweep.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21` |
| `tests/regression.gd` | `REGRESSION PASS failures=[]` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

## Round 7 deliverables

- Design tokens: 14 palette tokens exact, glass alpha 0.80, type scale and motion tokens checked in `tests/round7_ui_checks.gd`; local OFL fonts in `assets/fonts/`.
- Title/First Light: 5,234 tris <= 25,000; 56 particles <= 60; 1 shadowed light; SSAO false; crane 2.5%/24 s; ignite +28%/1.2 s; fade 900 ms.
- QA fixes: M7 (Pro card 280 px wide, clear of Simple panel/top bar at 1280x720 and 1565x720; forced-touch Pro < 590 px and clear of TopBar/touch), m1 (MORE drawer clear of MORE; outside tap closes), m3 (Help pauses; close resumes), m4 (Touch Lights toggles + banner), m6 (Esc Pause→Settings returns to Pause), m7 (Esc builder closes to opener; final fix with R9 note), m9 (replay hints fresh steer text; 8 hints; 100 km target; skip marks all 8).
- R5/R4/R6 preserved: warp ladder 1/10/100/1,000/10,000/100,000/1,000,000x, physics 1x/2x/4x, auto-stop event−10 s/node−duration/2, 22 map buttons, six audio buses + −0.3 dB limiter, no Ambience bus, R6 visuals 841 checks pass; no orbital math, part stat, RocketMath/ComboTable or mission rule changes.
- Screenshots: 14 offline numpy review mock-ups in `docs/screenshots/round7/` (`tools/render_round7_screenshots.py`), each marked `OFFLINE RENDER - NO GPU CAPTURE`; not Godot captures.
- Not measured in VM: real iPhone 17/Mac GPU FPS, Metal shader compile, real-device touch/haptics, audio sync, real-device look; FPS fields in `docs/ui_results.json` are null. Do not read 60 fps from `--fixed-fps 60`.

---

# Round 6 verification — 17 December 2026 (base 231a1bb)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display, no browser, no Mac/iPhone. No preview or production deploy.

| Check | Latest result |
|---|---|
| `tests/rocket_spec_checks.gd` | `ROCKET_SPEC_CHECKS PASS checks=374 failures=[]` |
| `tests/round6_visuals_checks.gd` | `ROUND6_VISUALS_CHECKS PASS checks=841 failures=[]` (particle node totals Low 212 / Balanced 376 / High 1012; draws 133/165/200) |
| `tests/qa_round4b_checks.gd` | `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` (M4/M5 unchanged) |
| `tests/visual_checks.gd` | PASS (33/33/6 bells, 5 socket children, 2 engine lights, Low MultiMesh, High inner/shock/afterburn, 2.8 s legs) |
| `tests/perf_checks.gd` | PASS (Round 6 tier contract) |
| `tests/round2_checks.gd` | PASS on Mobile and with `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` | PASS |
| Existing suite | contracts, edge_contracts, camera, touch, hud, settings, profile, planet_theme, world (84), worlds (1078), staging, builder, rocket_design (654), menu, flight_numbers (208), audio, orbit (98, 3 runs), orbit_math (68), orbit_return (41), orbit_session (74), planet_missions (12/12), scenario_sweep (21), regression: PASS |

Docs written: `docs/visuals_results.json`; 13 screenshots in `docs/screenshots/round6/`; updated `docs/AGENT_BOARD.md`, `docs/ROUND_STATE.md`, `docs/FINAL_VERIFICATION.md`, `docs/WORK_STATUS.md`, `README.md`.

Honest limits: the VM has no display/Xvfb/browser/GPU. Real iPhone 17/Mac FPS, Metal shader compile, fill-rate/thermal behavior, real-device High look, haptics/touch and audio sync were not measured; FPS fields in `docs/visuals_results.json` are null. The 13 PNGs are offline numpy software renders marked `OFFLINE RENDER - NO GPU CAPTURE`, not Godot framebuffer captures. Counts are headless scene-graph estimates, not GPU draw-call captures.

# Round 5b verification — 17 December 2026

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display, no Mac/iPhone. No preview or production deploy.

| Check | Latest result |
|---|---|
| `tests/flight_numbers_checks.gd` | `FLIGHT_NUMBERS_CHECKS PASS checks=208 failures=[]` (build 72–91 ms, reload 1.4 ms, max payload 39,645.7 kg, max dv0 12,853.1 m/s) |
| `tests/rocket_design_checks.gd` | `ROCKET_DESIGN_CHECKS PASS checks=654 failures=[]` |
| `tests/builder_checks.gd` | `BUILDER_CHECKS PASS failures=[]` |
| `tests/menu_checks.gd` | `MENU_CHECKS PASS failures=[]` |
| `tests/staging_checks.gd` | `STAGING_CHECKS PASS failures=[]` |
| `tests/orbit_checks.gd` | `ORBIT_CHECKS PASS passed=98 failures=0 runs=3` |
| `tests/orbit_session_checks.gd` | `ORBIT_SESSION_CHECKS PASS passed=74 failures=0` |
| `tests/orbit_return_checks.gd` | `ORBIT_RETURN_CHECKS PASS passed=41 failures=0` |
| `tests/orbit_math_checks.gd` | `ORBIT_MATH_CHECKS PASS passed=68 failures=0` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |
| `tests/regression.gd` | `REGRESSION PASS failures=[]` (3 trials) |
| Existing suite | contracts, edge_contracts, camera, touch, hud, settings, profile, visual, perf, planet_theme, world (84), worlds (1078), round2 Mobile, round2 GL Compatibility, round3, scenario_sweep (21), qa_round4b (14/14), audio.gd: PASS |

Docs written: `docs/combo_table_v2_schema.json`, `docs/reference_combos.json`, `docs/flight_numbers_results.json`; updated `docs/orbit_results.json` and `docs/orbit_session_results.json` for Orbit Runner.

Known note: `docs/flight_numbers_results.json` records the tanker histogram computed from the locked spec 5.2 formula (935 combos in bins 8..20) and notes that spec 6.5's listed histogram totals 1,104 but does not reproduce from the same formula. All preset tanker counts (13 / 14 / 36 / 83) and exact assertions match spec 6.4.

# Round 5 verification — 16 December 2026 (orbital flight, map, warp, nodes, transfers)

Round 5 was built on round 4b (`30467b1`) and adds the Earth–Moon orbital game. Full measurements, tables and test counts are in `docs/orbit_results.json` and `docs/ROUND_STATE.md`.

- **Headless suite (Linux VM, Godot 4.7.2, Mobile/Vulkan renderer label, headless):** `orbit_math_checks` PASS 68/68, `orbit_session_checks` PASS 74/74, `orbit_checks` PASS 98/98 (3 fresh orbital runs), `orbit_return_checks` PASS 41/41; all R1–4b tests pass: contracts, edge_contracts, camera_checks, staging_checks, touch_checks, hud_checks, menu_checks, settings_checks, profile_checks, world_checks (84), worlds_checks (1078), builder_checks (36 parts), rocket_design_checks (688), visual_checks, perf_checks, planet_theme_checks, round2_checks (Mobile + GL Compatibility), round3_checks, scenario_sweep (21/21), regression (3 trials), qa_round4b_checks (14/14 sections), planet_missions_checks (12/12 twin-landing, all both stages SAFE_TOUCHDOWN), audio.gd fast (`AUDIO_CHECKS PASS`).
- **Orbit reach:** 3 fresh Orbital Clipper ascents reached STABLE_ORBIT with Apo 100.56 km / Peri 99.92 km (|Apo−100| ≤ 10 km, |Peri−100| ≤ 10 km), 80,095 kg propellant left, ~380 s mission time. Reference values: 100 km 7,843.0 m/s / 5,184.05 s; 200 km 7,783.1 m/s / 5,304.68 s; escape 100 km 11,091.7 m/s; Hohmann 100→200 km 59.91 m/s / 2,622.12 s; deorbit 100→25 km 22.89 m/s.
- **Both-vehicle end + hold + card + freeze:** booster SAFE_TOUCHDOWN Platform A (0.95 m) + Starship STABLE ORBIT; both-final 2.5 s hold (150 frames) before the card; outcome names both vehicles; results freeze pause tree, hide HUD/touch, block keys and freeze the clock; restart/return clear it.
- **Full return:** one-tap deorbit 22.87 m/s retrograde at apoapsis (25.00 km predicted periapsis, 22.87 m/s achieved); warp stops at event−10.0 s and entry at 1×; handoff at 30.0 km; belly-flop → flip → landing burn → touchdown → **SAFE_TOUCHDOWN Platform B** (0.91 m error, 26,709 kg left); booster SAFE_TOUCHDOWN Platform A (0.95 m); 2.5 s hold + outcome card + freeze.
- **Map (2D canvas Control):** 22 buttons ≥88×88 inside 12 px safe margin, no overlaps at 844×390 and 1280×720; Simple/Pro tiers; pan/zoom/Centre/Back; node edit + dashed predicted conic + cancel/re-plan; transfer plan with SOI marker + cancel. CPU cost 0.43 ms/frame (844×390) and 0.63 ms/frame (1280×720), <1 ms.
- **Moon transfer/capture:** departure node 3,156.5 m/s, transfer 430,216.5 s, wait 3,545.2 s (≤10 periods), 3 patched events, SOI entry at 354,294.4 s, Circularize capture 644.6 m/s → Moon Apo 99.58 km / Peri 98.30 km.
- **Not verified:** device FPS per tier/device, browser/iPhone/Mac rendered look and touch feel, rendered screenshots for this round, real browser flight. No preview or production deploy (as instructed). Round 5b not started.

---

# Round 4b verification — 16 December 2026 (QA bug-fix round)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display, no Mac/iPhone. Base commit `c808f0760b2ac95672c5c14428d42d14cdfb73d7` (round 4). Logs: `/tmp/r4b_*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root; `round2_checks.gd` ran with the default Mobile renderer and with `--rendering-method gl_compatibility`. User files in `~/.local/share/AetherSpaceProgram` were cleared before each check.

## Headless checks

All 25 runs exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | QA round 4b (new, audit checks 1–12) | `tests/qa_round4b_checks.gd` | 0 | `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` |
| 2 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 3 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 4 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 5 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=84 failures=[]` |
| 6 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 7 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 8 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 9 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 10 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 11 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 12 | HUD | `tests/hud_checks.gd` | 0 | `HUD_CHECKS PASS failures=[]` |
| 13 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 14 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 15 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 16 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 17 | Settings | `tests/settings_checks.gd` | 0 | `SETTINGS_CHECKS PASS failures=[]` |
| 18 | Round 3 checks | `tests/round3_checks.gd` | 0 | `ROUND3_CHECKS PASS failures=[]` |
| 19 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5697` |
| 20 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 21 | Performance | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 22 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |
| 23 | Round 2 checks (Mobile) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 24 | Round 2 checks (GL Compatibility) | `tests/round2_checks.gd --rendering-method gl_compatibility` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 25 | Audio (fast) | `tests/audio.gd` | 0 | `AUDIO_CHECKS PASS failures=[]` |

Planet missions: 12/12 `MISSION_COMPLETE`, both stages `SAFE_TOUCHDOWN` on every world (Jupiter ship fuel 137,587 kg).

## Audio full-mission run (real time)

`tests/audio.gd -- --full-mission` (real time, `/tmp/r4b_audio_full.log`): exit 0, `AUDIO_CHECKS PASS failures=[]`, `AUDIO_FULL_MISSION done duration=394.6s master_peak=-6.02 booster=SAFE_TOUCHDOWN ship=SAFE_TOUCHDOWN`, voices started `[countdown_3, countdown_2, ignition, countdown_1, liftoff, stage_separation, ship_landed, booster_landed, success]`, 0 new audio nodes, payload 2.895 MB (music 1.004 MB), engine loops seam 0.0000 %.

Round-4 audio code was not edited in round 4b (`scripts/audio_manager.gd`, `scripts/engine_rig.gd`, `scenes/engine_rig.tscn`, `default_bus_layout.tres`, `assets/audio/*`, `tests/audio.gd` all unchanged). `docs/audio_results.json` is unchanged from round 4 (byte-identical to commit `c808f076`), so every round-4 section (`web_checks`, `web_audio_cost`, `fps_by_device`, `recordings`, `hardware_not_run`, `peak_checks`, `event_storm`, `buses`, `assets`, `payload`, `settings`, `voice_queue`, `once_callouts`, `results_gating`, `events`, `limiter`, `mission` with `post_fader_phases`/`bus_trims_default_db`) is preserved. The fast round-4b run and the full-mission round-4b run both passed and wrote their own logs; their JSON output was not merged into the tracked file to keep the round-4 payload intact.

## Findings and audit checks

All 20 findings (C1, M1–M8, m1–m11) are fixed and covered by `tests/qa_round4b_checks.gd` (14 sections) plus updated `hud_checks`, `touch_checks`, `menu_checks`, `visual_checks`. Per-finding record with file:line and test names: `docs/qa_fixes_results.json`. Audit checks 1–12 all pass in `tests/qa_round4b_checks.gd`.

## Not verified

- No iPhone 17 or Intel Mac hardware: real-device audio, FPS, touch feel and persistence not run.
- Preview deploy not attempted this round (rule); live preview still serves round 3. Production not deployed.
- Real-speaker mix balance and synthesized asset taste not judged by ear.
- Round 5 shipped after this verification; see the Round 5 section at the top of this file.

---

# Round 4 verification — 16 December 2026 (audio rebuild)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display, no Mac/iPhone. Full logs: `/tmp/r4_final/*.log` (plus `/tmp/r4_audio_full.log` for the real-time full-mission audio run). Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root; `round2_checks.gd` ran with `--rendering-method gl_compatibility` and with the default Mobile renderer. User files in `~/.local/share/AetherSpaceProgram` were cleared before each check.

## Headless checks

All 24 runs exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=84 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | HUD | `tests/hud_checks.gd` | 0 | `HUD_CHECKS PASS failures=[]` |
| 12 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 13 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 14 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 15 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 16 | Settings persistence | `tests/settings_checks.gd` | 0 | `SETTINGS_CHECKS PASS failures=[]` |
| 17 | Round 3 identity/export | `tests/round3_checks.gd` | 0 | `ROUND3_CHECKS PASS failures=[]` |
| 18 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5817` |
| 19 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 20 | Performance contracts | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 21 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |
| 22 | Round 2 checks (Compatibility) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 23 | Round 2 checks (Mobile) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 24 | Audio (fast) | `tests/audio.gd` | 0 | `AUDIO_CHECKS PASS failures=[]` |

`tests/round3_checks.gd` needs `build/macos/AetherSpaceProgram.zip`; it was rebuilt for this run (63,091,117 bytes, sha256 `9aca4fe7f229c1e538665d3886ee8d1fe8842477af8bc83d7a5e63d3338bf7d1`, not tracked in git, same as round 3). `planet_missions_checks.gd`: 12/12 missions complete with both stages `SAFE_TOUCHDOWN` (Earth Coastal 387.9 s, Earth Express 630.2 s, Earth Heavy Haul 409.0 s, Moon Touchdown 520.8 s, Moon High Hop 592.6 s, Mercury Dash 295.8 s, Venus Descent 252.9 s, Mars Landing 287.8 s, Saturn Rings 221.2 s, Uranus Ice 245.2 s, Neptune Deep 231.8 s, Jupiter Clouds 133.3 s, ship fuel 137,587 kg).

## Round 4 audio checks (`tests/audio.gd`)

Fast run (`--fixed-fps 60`, ~40 s) and full-mission run (`--script tests/audio.gd -- --full-mission`, real time, 394.6 s) both print `AUDIO_CHECKS PASS failures=[]`. The fast run writes the fast sections and keeps the mission section; the full run writes the mission section. Results: `docs/audio_results.json`.

- Buses: Master + Music, SFX, Engine, UI, Voice, all children send to Master; Master last effect `AudioEffectHardLimiter` ceiling -0.3 dB, release 0.15 s; base trims 0 / -9 / -3 / -3 / -8 / -2 dB; no gameplay script uses `AudioStreamPlayer` directly (only `scripts/audio_manager.gd` and `scripts/engine_rig.gd`).
- Event table: 26 rows (14 SFX/engine/loop rows + 12 voice rows), every row resolves to a stream and a bus; UI cooldown 30 ms / max 4; `rcs.puff` 0.14 s, pitch ±3 %, cooldown 70 ms, max 4; voice max 1, queue max 1 (newest replaces queued), captions equal the spoken words; Music and Engine -3 dB while a line plays.
- Settings: defaults 80/70/80, unmuted; save → reload; delete → defaults; corrupt file → defaults; bad values → defaults; round-3 file loads; `linear_to_db` mapping; Effects trims SFX, Engine, UI and Voice together; Pause offsets Music -6 dB, Engine/SFX/Voice silent, UI unchanged, restored on resume; `audio/general/ios/session_category=0`.
- Peak checks (real-time meters, `AudioServer.get_bus_peak_volume_left_db`): full throttle sea level Engine peak **-6.61 dB** (target -10..-3); throttle 0 after 0.5 s **-200 dB**; vacuum low -1.5 / mid -80 / high -80 dB (mid/high 75.5 and 72.5 dB below sea level); Moon low -1.5 / mid -80 / high -80 dB; Pause +0.3 s **-200 dB** (Music -6 dB, SFX -80 dB, UI 0 dB delta); resume -6.8 dB; after landing **-200 dB**; after reset **-200 dB**; limiter stress Master peak **-0.52 dB**.
- Event storm: 200 `ui.tap` in 1006 ms → 34 plays, max 2 voices, 0 new audio nodes after warm-up; 100 `rcs.puff` in 1000 ms → 15 plays, min gap 70 ms, max 2 voices.
- Once-only rules: `legs.deploy` once per false→true edge; `orbit_reached` and `deorbit_burn` once each when fired; `success`/`failure` only on the mission-conclusion signal (results audio waits for it); `ship_landed` only on landing missions.
- Full automatic mission with audio (real time 394.6 s): booster and ship `SAFE_TOUCHDOWN` (ship 386.7 s, booster and conclusion 392.0 s); Master peak **-4.91 dB** over the whole mission (never above -0.3 dB); 0 new audio nodes; voices `countdown_3, countdown_2, ignition, countdown_1, liftoff, stage_separation, ship_landed, booster_landed, success` each once; `clamps.release` 1, `stage.separate` 1, `legs.deploy` 2, `touchdown.booster` 1, `touchdown.ship` 1, `warn.new` 2; `engine.ignite` 170 / `engine.shutdown` 249 (the guidance pulses the engine at minimum throttle during powered descent; each pulse starts and cuts the rig). Marks: ignition 2.0 s, Max-Q 55.1 s (28,871.7 Pa), separation 91.9 s (31,374.5 m, 900.2 m/s), ship landing 386.7 s, booster landing and conclusion 392.0 s.
- Per-bus peaks/RMS at title, ignition, Max-Q, stage separation, booster landing, ship landing and results are in `docs/audio_results.json` (`mission.phases`). Child-bus capture taps sit at the bus input (pre-fader); `mission.post_fader_phases` adds the default trims. Post-fader highlights: title Music peak -16.41 / RMS -27.28 dB (Master -16.41 / -27.28); ignition Engine -8.83 / -18.56, Voice -7.94 / -14.28, Master -4.32 / -13.53; Max-Q Engine -11.32 / -22.13, Music -19.02 / -29.93, Master -11.64 / -21.53; stage separation Engine -6.00 / -21.05, SFX -8.46 / -29.22, UI -12.94 / -32.15, Voice -7.94 / -18.21, Master -3.22 / -16.55; booster landing SFX -7.94 / -26.39, Voice -7.94 / -15.42, Master -4.48 / -15.00; ship landing SFX -8.95 / -25.66, Voice -7.94 / -17.62, Master -3.88 / -16.90; results Voice -7.94 / -17.21, Music -17.47 / -29.55, Master -6.40 / -17.03. Engine is silent (-120 dB) at booster landing, ship landing and results.
- Assets (`tools/check_audio_assets.py` `AUDIO_ASSETS PASS`): 30 files, 3,035,291 bytes = 2.895 MB (WAV 1,982,682 bytes, music 1,052,609 bytes = 1.004 MB); loops stereo PCM WAV with Loop Forward, seam 0.0000 % of full scale, DC < 0.00004; one-shots mono; durations engine_low 2.000 s, engine_mid 1.500 s, engine_high 1.000 s, engine_shutdown 0.260 s. Credits: `docs/AUDIO_CREDITS.md`.

## Web checks (local preview server, cloud Chromium)

Build: `build/site/index.pck` 3,850,824 bytes md5 `d182c0b693dadcc2cc4dc299261ca44c`, `index.wasm.gz` 10,084,297 bytes, `index.html` 6,035 bytes (title `Aether Space Program`, `Rotate your phone` present). Checked at 1280×720 and 844×390.

- Silent before first input: `unlocked:false, scene:"", titlePlaying:false, musicPlayers:0, events:0`.
- After first key/tap: `unlocked:true, scene:"title", titlePlaying:true, musicPlayers:1, titlePos 0.73 s` and advancing.
- Tab hide/show at title: hidden → `suspended:true, titlePlaying:false, musicPlayers:0, titlePos 2.01`; 0.7 s later still 2.01; shown → `suspended:false, titlePlaying:true, musicPlayers:1, titlePos 2.98` (resumed from the held position, no doubled loop).
- Launch (Enter): `scene:"flight", flightPlaying:true, titlePlaying:false, musicPlayers:1, enginePlaying:true, engineLayers:3, caption:"LIFTOFF"`.
- Tab hide/show in flight: hidden → `flightPlaying:false, enginePlaying:false, engineLayers:0, musicPlayers:0, flightPos 5.96`; 0.7 s later still 5.96, 0 layers; shown → `flightPlaying:true, enginePlaying:true, engineLayers:3, musicPlayers:1, flightPos 6.93`.
- Pause: `musicDb -18.1` (default -12.1, so -6 dB), `engineDb -80`, `engineLayers 0`, `enginePlaying:false`, `flightPlaying:true`; resume: `musicDb -12.1, engineDb -4.94, engineLayers 3`.
- Restart (R): `flightPlaying:true, titlePlaying:false, musicPlayers:1, engineLayers:3, flightPos 15.51 → 17.5`, caption `IGNITION`; no stacked players.
- Mute and sliders: mute toggles `muted` true/false; Master slider at 30 % → `master 0.28, masterDb -11.06`; defaults restored to 0.8 / 0.7 / 0.8 / unmuted.
- Persistence across reload: mute ON + Master 0.28 saved, reload 8 s later (IndexedDB flush) → `muted:true, master:0.28, unlocked:false`; first tap then starts title music. Note: `user://settings.cfg` is written via temp file + rename; the cloud browser's IndexedDB sync is asynchronous, so a reload within ~3 s of the last change could miss the last write.
- Console: 0 errors, 0 warnings other than WebGL `ReadPixels` performance messages caused by screenshot capture.
- Screenshots: `docs/screenshots/round4/title_1280x720.png`, `title_844x390.png`, `pause_audio_1280x720.png`, `pause_audio_844x390.png`, `launch_caption_1280x720.png`.

## Audio cost and FPS per device and preset

- Web Low launch, 1280×720, 30 s rAF after Launch (countdown + liftoff, 3 engine layers + flight music): audio on 93 frames / 30,087 ms = **323.52 ms/frame (3.09 fps)**; all muted 90 frames / 30,113 ms = **334.59 ms/frame (2.99 fps)**; difference **-11.07 ms/frame** (audio on slightly faster), below the run-to-run spread (max frame gaps 483 vs 550 ms). Audio cost is **not measurable** in the cloud browser's software-like WebGL renderer.
- Web Low 844×390 flight: 8–9 fps (round-3 measurement, not re-measured in round 4).
- iPhone 17 High: not measured (no iPhone 17 in the VM). Mac IntelBook Air High / Balanced / Low: not measured (no Mac in the VM).

## Not run / unverified

- iPhone 17 (High): Ring/Silent switch, call or Siri interruption then resume, background/foreground, speaker and headphones, real FPS and audio cost — no device.
- Mac Intel Air: volume/mute persistence across relaunch, output-device change, Pause, real FPS and audio cost — no Mac.
- Bluetooth latency; mix balance and loudness comfort on real speakers/headphones; quality/taste of the synthesized assets and comms-tone callouts (no TTS at 0 kr).
- Preview deploy: attempted once, refused with `site_deployed_from_another_chat` (live preview belongs to chat "GitHub Repo Code Visibility Question"); the public preview still serves the round-3 build. Production not deployed.
- Real gameplay recordings: no ffmpeg/capture tool; `docs/recordings/round4_{launch,staging,landing}_18s.ogg` are offline preview mixes from the shipped assets.

---

# Round 3 verification — 16 December 2026 (UI refresh, identity, Mac renderer, export, saves)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display, no Mac/iPhone. Full logs: `/tmp/r3_final/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root; `round2_checks.gd` ran with `--rendering-method gl_compatibility` and with the default Mobile renderer. User files in `~/.local/share/AetherSpaceProgram` (`settings.cfg`, `pilot_profile.cfg`, `rockets.cfg`) were cleared before each check.

## Headless checks

All 23 runs exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=84 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | HUD | `tests/hud_checks.gd` | 0 | `HUD_CHECKS PASS failures=[]` |
| 12 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 13 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 14 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 15 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 16 | Settings persistence | `tests/settings_checks.gd` | 0 | `SETTINGS_CHECKS PASS failures=[]` |
| 17 | Round 3 identity/export | `tests/round3_checks.gd` | 0 | `ROUND3_CHECKS PASS failures=[]` |
| 18 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5335` |
| 19 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 20 | Performance contracts | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 21 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |
| 22 | Round 2 checks (Compatibility) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 23 | Round 2 checks (Mobile) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |

After the final Low cloud-shell edit, `round2_checks.gd` (Compatibility) was rerun and passed.

## New round-3 checks

- `tests/hud_checks.gd`: Simple/Pro modes and saved choice, grouped Pro rows, one warning at a time with priority (crash imminent > out of fuel > off course > low TWR > low fuel), amber then red, 2 Hz blink for 3 cycles then steady, hints one at a time from state, fade, shown once via `hints_seen`, replay, beats for launch/stage/touchdown/blocked.
- `tests/touch_checks.gd`: 6 main buttons and More drawer 6 items, main 112×112 units, all targets ≥ 88×88 units, text ≥ 24 units, safe-area rectangle from `DisplayServer.get_display_safe_area()` recomputed on resize/rotation, Stage 0.35 s hold with ring, multi-touch by touch index, layouts at 1565×720 and 1280×720 with no overlap.
- `tests/settings_checks.gd`: defaults (quality low on web / high native, HUD simple, 80/70/80, unmuted, shake on, hints empty); change all → restart → restored; delete file → defaults; corrupt file → defaults; bad values → defaults; file without future keys still loads; clamping.
- `tests/round3_checks.gd`: project name, custom user dir, icon PNG 1024×1024, ICNS chunks and sizes, macOS preset universal/bundle ID/version/ETC2 ASTC/unsigned, exactly 3 tiers, web [Low, Balanced], native [Low, Balanced, High], defaults, renderer labels, renderer log lines (`web`, `web_ios`, `macos`, `ios`), settings file path/version.

## FPS per device and preset

| Device / preset | Title | In flight | Pause open |
|---|---|---|---|
| Web Low (cloud Chromium, 1280×720) | 3.77 fps / 265.44 ms/frame, 66 draws | 8–9 fps at 844×390 phone viewport (87 draws ascent, 70 pause) | 8 fps at 844×390; 3–4 fps at 1280×720 |
| Web Balanced (cloud Chromium, 1280×720) | 3.27 fps / 305.80 ms/frame, 90 draws | not measured | not measured |
| iPhone 17 High | not measured (no hardware) | not measured | not measured |
| Intel MacBook Air High | not measured (no hardware) | not measured | not measured |
| Intel MacBook Air Balanced | not measured (no hardware) | not measured | not measured |
| Intel MacBook Air Low | not measured (no hardware) | not measured | not measured |

Cloud-browser WebGL fragment throughput is software-like; these are not laptop or phone predictions. The 50–60 fps laptop and 30+ fps phone targets are not verified on real hardware.

## Low pass profiling (cloud Chromium, 1280×720, Low, one toggle at a time)

| Build | ms/frame | fps | Delta vs baseline |
|---|---|---|---|
| Low baseline | 279.84 | 3.57 | — |
| Sky off (`nobg=1`) | 192.77 | 5.19 | −87.07 ms |
| Ground off (`noground=1`) | 155.96 | 6.41 | −123.88 ms (dominant) |
| Clouds off (`noclouds=1`) | 266.19 | 3.76 | −13.65 ms |
| Shadows off (`noshadow=1`) | 269.47 | 3.71 | −10.37 ms |

Low now uses an analytic ground/sea/glint path (triangle waves, no noise, no `pow`) and keeps the 2-octave cloud shell; Balanced and High keep the full ground shader. The wrapped Low path was compiled and checked headlessly, but its browser re-measure could not be done because the preview deploy backend failed (below).

## Identity, export, renderer log, saves

- `project.godot`: name `Aether Space Program`; `use_custom_user_dir=true`; `custom_user_dir_name="AetherSpaceProgram"`; `icon=res://icon.png`; `macos_native_icon=res://icon.icns`; `rendering_method="mobile"`; `.web="gl_compatibility"`; no `.mobile` override; features `["4.7", "Mobile"]`.
- Icons: `icon.png` 1024×1024 (50,133 bytes); `icon.icns` 188,226 bytes with icp4/icp5/icp6/ic07–ic14 chunks.
- macOS preset: universal, bundle ID `com.aetherspaceprogram.game`, version 0.3.0, `icon.icns`, Import ETC2 ASTC on, unsigned. Exported `build/macos/AetherSpaceProgram.zip`: 60,385,518 bytes, sha256 `0f744d5feb09f0a44bb71716fd473db1f73ad405cfc44e25598c4141ba1ca3e3`; Info.plist checked inside the zip. Finder/Dock icon screenshot not possible without macOS.
- Renderer log lines (checked by `round3_checks`): web `AETHER_RENDERER platform=web renderer=GL Compatibility driver=OpenGL`; web on iPhone `platform=web_ios renderer=GL Compatibility driver=OpenGL`; Mac `platform=macos renderer=Mobile driver=Metal`; iPhone `platform=ios renderer=Mobile driver=Metal`. Real Mac/iPhone driver lines are unverified (no hardware).
- Save persistence: `SETTINGS_CHECKS PASS` (all keys restored after restart; delete/corrupt/bad values fall back to defaults; partial file loads).

## Browser checks and screenshots

- Live preview (round-3 UI build, deployed 21:39 UTC, `index.pck` md5 `3d186326345fde12bb26852ec227e893`): title at 1280×720 and 844×390; flight Simple HUD + hint at 1280×720; Pro HUD; Pause; Settings & More at 1280×720 and 844×390; flight and Pause at 844×390; 100 km and 200 km photo shots on web Low. No console errors (only WebGL ReadPixels warnings from screenshots).
- Screenshots in `docs/screenshots/round3/`: `r3-title-1280x720-low.png`, `r3-title-844x390.png`, `r3-countdown-1280x720.png`, `r3-flight-simple-hint-1280x720.png`, `r3-flight-simple-1280x720.png`, `r3-flight-pro-1280x720.png`, `r3-pause-1280x720.png`, `r3-settings-1280x720.png`, `r3-settings-pro-selected-1280x720.png`, `title_844x390.png`, `flight_simple_844x390.png`, `pause_844x390.png`, `settings_844x390.png`, `earth_100km_low_web.png`, `earth_200km_low_web.png`.
- Final local web rebuild (`build/site/index.pck` 710,064 bytes, md5 `1c9b1344a77102245464990ea0d9dfdb`) is not live: the Sites deploy tool returned `environment_not_found` for every attempt from 21:40 UTC onward.

## Not verified in this VM

- High (Mobile/Metal) rendering on MacBook Air and iPhone 17; High screenshots at 100 km and 200 km; real High/Balanced/Low FPS on those devices; real startup renderer log lines on Mac/iPhone; Finder/Dock icon screenshot.
- Browser re-measure and 100/200 km screenshots after the wrapped Low ground path (preview deploy backend unavailable).
- Real phone touch/audio/mouse feel; 50–60 fps laptop and 30+ fps phone targets.
- Production deployment (not done; waits for round 7).

---

# Round 2 brief verification — 16 December 2026 (Aether Space Program: curved horizon, sky, themes, launch effects, tiers)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/r2_final/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root; `round2_checks.gd` ran twice, once with `--rendering-method gl_compatibility` and once with the default Forward+ renderer. User profile files were cleared before each check. All 20 runs finished in one loop in about 2.5 minutes.

## Headless checks

All 20 runs exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=84 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 15 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=6111` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Performance contracts | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 18 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |
| 19 | Round 2 checks (Compatibility) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 20 | Round 2 checks (Forward+) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |

Round-2 check numbers: `ROUND2_HORIZON horizon_80km=1012798 grid_radius_80km=1265998 ratio=1.25 drop_500km=19650.5`; `ROUND2_COUNTS casters=30 bad_casters=0 ground_rings=64x128`.

## New behaviour checks (`tests/round2_checks.gd`, `tests/planet_theme_checks.gd`)

- Horizon formula: exact sphere drop from each theme radius, grid radius >= 1.2× horizon at 80 km (actual 1.25), raw local vertex bend (no `world_vertex_coords`), camera-following snapped ring grid, ring counts 32×64 / 48×96 / 64×128 by tier.
- 9 `PlanetTheme` resources: radius, gravity, atmosphere top, scale height, airless/gas-giant/ocean flags, sun elevation 25–35° for Earth (30°), sea on +X; physics overlay reads the same values and physics constants are unchanged.
- Airless worlds: stars always visible, no clouds; gas giants: cloud tops, no solid surface.
- Sky shader compiles on Compatibility and Forward+; density `exp(-h/H)`, star fade, sun disc 0.5° with positive `dot(EYEDIR, LIGHT0_DIRECTION)`, clouds analytic sphere intersection, no SSR/volumetric fog.
- Tiers: shadow modes/atlases (High PSSM 2×2048, Mobile PSSM 2×1024, Low/Balanced Orthogonal 1024), tonemap AgX (High/Mobile) vs Filmic (Low/Balanced), glow High/Mobile only, radiance 256/128/128/64, particle backend CPU (Low/Balanced) vs GPU (Mobile/High), plume inner cone + shock diamonds High only, only rocket/pad/tower cast shadows (30 casters, 0 bad).
- FPS/draw-call hooks (`AETHER_STATS`), photo mode, launch effects (two emitters, one plume cone, one nozzle light).

## Earth regression and planet missions

Earth regression unchanged: booster error 1.69 m / 61,214 kg; ship error 0.83 m (trial 1, 3) and 0.44 m (trial 2) / 218,754–219,342 kg; mission 387.9 s; both `SAFE_TOUCHDOWN` in all three trials. All 12 planet missions pass with both stages `SAFE_TOUCHDOWN` (table in the round-3 section below); Jupiter ship fuel 137,587 kg.

## Performance measurement (cloud browser, 1024 × 693)

- Method: fresh URL, wait 10.5 s + 2 s, count `requestAnimationFrame` for 5 s at the title screen; renderer `ANGLE (AMD, AMD Radeon RX 9060 XT (0x00007590) Direct3D11 vs_5_0 ps_5_0, D3D11)`.
- **Before (round-1 final build):** 8.08 fps Balanced (41 frames / 5,073.2 ms).
- **After (final build):** **Balanced 4.22 fps** (22 frames / 5,212 ms), **Low 4.63 fps** (24 frames / 5,181.1 ms). Title draw calls 85 Balanced / 64 Low; flight draw calls 146 (ignition), 114 (liftoff), 97–99 (ascent), 114 (results). 0 console errors.
- The cloud browser's WebGL fragment throughput is software-like; the richer curved ground, sky, clouds and shadows lowered the cloud-browser number from round 1. The 50–60 fps laptop target and 30+ fps phone target are NOT verified on real hardware.

## Web build and browser flight

- Final preview deploy `r2-aether-preview-20261216-e` (16 December 2026 20:13 UTC): `index.pck` 385,824 bytes (md5 `f23d4fd1442a2c379fa8edb9ad89306d`), `index.wasm.gz` 10,084,297 bytes, HTML title `Aether Space Program`, "Rotate your phone" head include present.
- **Full browser flight to touchdown (default Balanced):** Enter started Earth Coastal Flight / 01; screenshots at T+00:02 (pad/tower/HUD) and T+00:13 (liftoff, 546 m, plume visible); mission ran to the results screen: **FULL MISSION SUCCESS**, Coastal Flight / 01 · Earth, XP +100, Mission Duration 387.9 s, Booster `SAFE_TOUCHDOWN` error 1.69 m / 61,214 kg, Ship `SAFE_TOUCHDOWN` error 0.59 m / 219,081 kg (Vv −1.72 m/s, Vh 0.86 m/s), best landing error Booster 1.69 m · Ship 0.59 m. No console errors.
- Screenshots: `docs/screenshots/round2/earth_{100m,5km,30km,80km}_balanced_gl_compatibility.png` (photo mode, fixed sun/pitch, Balanced, Compatibility); `docs/web-r4-title.png`, `docs/web-r4-title-low.png`, `docs/web-r4-launch.png`, `docs/web-r4-liftoff.png`, `docs/web-r4-flight-1.png`, `docs/web-r4-flight-2.png`, `docs/web-r4-flight-3.png`, `docs/web-r4-results.png`.

## Not verified in this VM

- High (Forward+ Metal) and Mobile (Mobile Metal) rendering on a MacBook and iPhone 17; only headless protocol/table checks ran for those tiers.
- 50–60 fps on a real laptop and 30+ fps on a phone; phone touch input, audio balance, mouse feel, portrait hint on a real device.
- Production deployment (not done; needs Anubhav's OK). Nothing is pushed to GitHub.

---

# Round 3 verification — 16 December 2026 (speed, camera, gimbal, real staging/ascent)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/r3final/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root. User profile files were cleared before each check. All 18 checks ran in one loop in about 2.5 minutes.

## Headless checks

All 18 checks exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=78 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 15 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5890` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Performance contracts | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 18 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

## New behaviour checks

- **Speed (`tests/perf_checks.gd`):** `PERF_COUNTS scenery_meshes=1 site_meshes=25 platform_a_meshes=13 platform_b_meshes=13`; no `SphereMesh` clouds, no `OmniLight3D` beacons, ocean plane >= 600 km, DelugeSteam <= 64 particles; phone -> Low (0), laptop -> Balanced (1); `OptQuality` labels; `LblFPS` updates only on change; hidden HUD makes no text writes and unchanged values make no extra writes; minimap bounds cover platforms at (120000, -40000) and (60000, -90000); Low = 0.70 scale, cheap sky/ocean `low_detail = 1.0`, clouds hidden, shadows + MSAA off; Balanced = 0.75 scale, `low_detail = 0.0`, clouds visible, shadows + MSAA off.
- **Camera (`tests/camera_checks.gd`):** near 0.5 / far 600,000; look-ahead 24 m; 1800 m/s horizontal chase max distance 111.02 m, max view angle 13.23 deg, settled offset error 0.0 m; 1749 m/s ascending max distance 111.02 m, angle 12.97 deg, settled error 0.001 m; 30 vs 120 fps after 3 s at 1800 m/s offset difference 0.0011 m; after staging `selected_vehicle == ship`, `tracked_vehicle == ship`; toggles go booster (0), ship (1), alternating. Mode cycle, orbit ground clamp, frame-rate settle and vertical roll sweep still pass.
- **Gimbal (`tests/visual_checks.gd`):** stack 7 gimbal pivots; full pitch and full yaw tilt bells, `Plume` and `ExhaustCore` by 8.0 deg on stack, booster and ship; 0.5/-0.5 command gives 4.0 deg on each axis; engine off gives 0.0 deg; zero command returns upright; axes distinct; exhaust core top stays on the mount.
- **Staging/ascent (`tests/staging_checks.gd`, `world_checks.gd`, `worlds_checks.gd`, `planet_missions_checks.gd`):** `separation_altitude` present on all missions/planets/MissionConfig; GameManager writes staging altitude and speed; stack tilt stays below 1 deg under 950 m and tilts after the pitch kick; separation only at or above the altitude and speed targets; booster cold-gas flip occurs near apogee with engine off and `rcs_activity` > 0.15, then the first post-staging ignition is BOOSTBACK_BURN; camera/ship selection after staging; Earth hop and orbital staging ranges below.

## Earth regression (`docs/regression_results.json`)

All 3 reset trials pass with both stages `SAFE_TOUCHDOWN` (`failures: []`). New baseline after the ascent/guidance rebuild:

| Vehicle | Error from centre (m) | Fuel left (kg) | Vertical (m/s) | Horizontal (m/s) | Mission time (s) |
|---|---|---|---|---|---|
| Booster (all trials) | 1.691 | 61,213.9 | -1.361 | 0.771 | 387.9 |
| Ship (trials 1, 3) | 0.833 | 218,754.5 | -1.803 | 0.755 | 387.9 |
| Ship (trial 2) | 0.443 | 219,341.7 | -1.673 | 0.922 | 387.9 |

Independent-recovery, pause, camera cycling, manual handback, fuel-starved and unreachable-target cases still pass.

## Planet missions (automatic flight, recommended rockets)

| Mission | World | Rocket | Staging | Booster | Ship | Time (s) |
|---|---|---|---|---|---|---|
| earth_coastal_01 | Earth | Coastal Standard | 31,375 m @ 900 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 387.9 |
| earth_express | Earth | Interplanetary Heavy | 68,000 m @ 1,831 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 630.2 |
| earth_heavy_haul | Earth | Interplanetary Heavy | 34,015 m @ 1,132 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 409.0 |
| moon_touchdown | Moon | Lunar Scout | 3,003 m @ 300 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 520.8 |
| moon_high_hop | Moon | Lunar Scout | 4,000 m @ 348 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 592.6 |
| mercury_dash | Mercury | Lunar Scout | 5,004 m @ 367 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 295.8 |
| venus_descent | Venus | Interplanetary Heavy | 8,003 m @ 437 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 252.9 |
| mars_landing | Mars | Lunar Scout | 5,003 m @ 366 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 287.8 |
| saturn_rings | Saturn | Interplanetary Heavy | 10,005 m @ 517 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 221.2 |
| uranus_ice | Uranus | Interplanetary Heavy | 10,006 m @ 538 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 245.2 |
| neptune_deep | Neptune | Interplanetary Heavy | 11,854 m @ 560 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 231.8 |
| jupiter_clouds | Jupiter | Titan Ultra | 6,007 m @ 485 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 133.3 |

Earth hops are in the 30–40 km / 900–1200 m/s range (31.4 km/900, 34.0 km/1,132); Earth orbital is in the 65–70 km / 1.6–2.0 km/s range (68.0 km/1,831). Jupiter ship fuel 137,587 kg (>= 60,000 kg check passes). Booster fuel/error rows are in `docs/WORK_STATUS.md`; cold-gas flip 8.3–12.3 s, peak rate 14.7 deg/s, RCS 0.20–1.00, engine off, starts near apogee (29.6–30.0 m/s vertical), then boostback burn.

## Performance measurement (cloud browser)

- Browser: cloud Chromium, 1024 x 693, dpr 1, renderer string `ANGLE (AMD, AMD Radeon RX 9060 XT (0x00007590) Direct3D11 vs_5_0 ps_5_0, D3D11)`. Method: clear browser cache, load the preview URL fresh, wait 10.5 s + 2 s, count `requestAnimationFrame` frames for 5 s at the title screen.
- **Before:** 32 frames / 5,088.7 ms = **6.29 fps** (`?r3=before`).
- **After:** 41 frames / 5,073.2 ms = **8.08 fps** (`?r3=after&final=1`, default Balanced, shadows/MSAA off, 0.75 scale, full sky/sea, clouds).
- Probe build measurements (same browser/viewport): Low title 9.96 fps; cheap-shader 0.75 probe 9.23 fps; Balanced without shadows/MSAA 8.44 fps; Balanced default (shadows + MSAA) 4.7 fps. In-flight early rAF count 7.51 fps; pause FPS label read 8. Raw WebGL benchmarks in the same browser: simple full-screen gradient or 4-sin shader 60 fps, 400 small draw calls 60 fps, 24-iteration sin/cos/pow full-screen shader 12.65 fps. The cloud browser's fragment throughput is software-like, so 50–60 fps was not reached there; the laptop and phone targets remain unverified on real hardware.

## Web build and public browser verification

- Preview redeployed on 16 December 2026 after round 3: `index.wasm` 39,514,754 bytes, `index.pck` 317,572 bytes, `build/site/index.wasm.gz` 10,084,297 bytes, mobile head include present.
- Cloud Chromium at 1024 x 693, fresh query `?r3=after&final=1`: title loaded and defaulted to `Graphics: Balanced`; Enter started the Earth mission with HUD and touch controls; at T+01:11 the stack was at 19.25 km / 641.7 m/s in the gravity turn with the camera centered; at T+02:15 the top bar showed `TRACKING: SHIP`, `SECO AND COAST`, 60.04 km (camera stayed on ship after staging); V switched to `TRACKING: BOOSTER` (`COAST TO APOGEE`) and back to the ship; pause showed `FPS: 8`, `Graphics: Balanced`. No console errors; only WebGL ReadPixels warnings from screenshots.
- Screenshots: `docs/web-r3-title-final.png`, `docs/web-r3-pause-final.png`, `docs/web-r3-flight-early.png`, `docs/web-r3-flight-mid.png`, `docs/web-r3-flight-staged.png`, `docs/web-r3-flight-booster-view.png`, `docs/web-r3-flight-ship-view.png`.
- Not done in the browser: full flight to landing (covered headless for all 12 missions), phone viewport, touch-device testing, Low-preset click-through on the final build (covered headless and in an earlier probe build).

## Not verified in this VM

- 50–60 fps on a real laptop and 30+ fps on a phone; phone frame rate, touch input on a physical phone, portrait hint on a real device.
- Audio balance and sound output; mouse orbit feel; prolonged manual flight.
- Native OpenGL rendering/screenshots after the graphics pass; `docs/native_results.json` remains historical data from 30 October 2026.
- Mac performance; native macOS export (not produced).
- Production deployment (not done; needs Anubhav's OK). Nothing is pushed to GitHub.

---

# Round 2 verification — 16 December 2026 (launch block + Jupiter margin)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/final3/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root. User profile files were cleared before the run.

## Headless checks

All 17 checks exit 0 and print no `SCRIPT ERROR` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=76 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1007 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 15 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=4453` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

Checks 1–16 ran in one loop; check 17 ran separately (about 70 s) after clearing the user profile. New this round: `tests/menu_checks.gd` adds the launch-block checks (Mission Control launch, title Start button, direct `start_mission()`, Enter/launch action, message clearing, valid Titan Ultra launch, Earth baseline); `tests/planet_missions_checks.gd` adds a Jupiter ship fuel check (at least 60,000 kg left after SAFE_TOUCHDOWN).

## Launch block

- Rule: selected rocket TWR at the selected mission's world below 1.0 blocks the launch; 1.0 or more is allowed (below the recommended value still warns only).
- Guard: `GameManager.get_launch_block_reason()`, `can_launch_selected()`, `start_mission() -> bool`, `restart_mission() -> bool`. Covers title Start button, Enter/launch action, Mission Control LAUNCH SELECTED MISSION and restart.
- Message (red, wrapped): `Launch blocked: Coastal Standard has TWR 0.63 at Jupiter. It cannot lift off. Choose or build a rocket with TWR 1.00 or more. For example Titan Ultra.` Shown on the title (`LblLaunchBlocked`) and in Mission Control (`LblLaunchBlockedMC`); blocks change no game state; clears on mission/rocket change and valid launch.

## Jupiter Cloud Deck margin (`jupiter_clouds`, Titan Ultra)

| Item | Before | After |
|---|---|---|
| Apogee target | 25,000 m | 8,000 m (actual peak about 12.2 km) |
| Separation speed | 240 m/s | 300 m/s |
| Platform B x | 3,400 m | 2,200 m |
| Recovery timeout | 900 s | 750 s |
| Ship fuel left | 11,184 kg | 63,860 kg (21.3% of the 300 t tank) |
| Booster fuel left | 339,925 kg | 205,902 kg |
| Mission time | 223.2 s | 153.5 s |
| Result | SAFE_TOUCHDOWN / SAFE_TOUCHDOWN | SAFE_TOUCHDOWN / SAFE_TOUCHDOWN |

Titan Ultra parts are unchanged: `jupiter_array`, `heavy_1300`, `titan_ship`, `standard_300`, `needle_nose`, `delta_fins`, `gilded`. TWR at Jupiter is 1.388 (>= 1.3), `validate(24.79)` is empty. All 12 missions pass with recommended rockets; Earth Coastal baseline is unchanged (booster 0.485–0.506 m, ship 0.335 m, vertical about -2.97 m/s, 234.3 s, both SAFE_TOUCHDOWN).

## Web build and public browser verification

- Preview redeployed on 16 December 2026 (fresh query `?v=6`): `index.wasm` 39,514,754 bytes, `index.pck` 298,932 bytes, `build/site/index.wasm.gz` 10,084,297 bytes, mobile head include present.
- Cloud Chromium at 1280 x 720: Mission Control with Jupiter + Coastal Standard shows the red `Launch blocked: ...` message after pressing LAUNCH SELECTED MISSION; the game does not start and Mission Control stays open. Back on the title, Start Mission stays on the title (Jupiter theme, red `TWR 0.63 at Jupiter`) and shows the same message. No console errors at load; only WebGL ReadPixels performance warnings caused by screenshots.
- Screenshots: `docs/web-round2-mc.png`, `docs/web-round2-mc-blocked.png`, `docs/web-round2-title.png`, `docs/web-round2-title-blocked.png`.

## Not verified in this VM

- Touch input on a physical phone, phone frame rate/performance, and the portrait rotation hint on a real device.
- Audio balance and sound output; mouse orbit feel; prolonged manual flight.
- Native OpenGL rendering/screenshots after the graphics and planet-theme pass; `docs/native_results.json` remains historical data from 30 October 2026.
- Mac performance; native macOS export (not produced).
- Production deployment (not done; needs Anubhav's OK). Nothing is pushed to GitHub.

---

# Dream-round verification — 16 December 2026 (superseded for the launch block and Jupiter margin by round 2 above)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/final2/*.log`, summary `/tmp/final2/summary.txt`, planet mission log `/tmp/final2/planet_missions_checks.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root.

## Headless checks

All 17 checks exit 0 and print no `SCRIPT ERROR` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=76 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1007 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5006` |
| 15 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

`tests/planet_missions_checks.gd` was run separately (about 70 s) after clearing the user profile (`pilot_profile.cfg`, `rockets.cfg`). Checks 1–16 ran in one loop.

## Earth regression (`docs/regression_results.json`)

All 3 reset trials pass with both stages `SAFE_TOUCHDOWN` (`failures: []`). New baseline after the guidance retune:

| Vehicle | Error from centre (m) | Fuel left (kg) | Vertical (m/s) | Horizontal (m/s) | Mission time (s) |
|---|---|---|---|---|---|
| Booster (trials 1, 3) | 0.506 | 432,312.2 | −2.969 | 0.112 | 234.3 |
| Booster (trial 2) | 0.485 | 432,187.7 | −2.982 | 0.137 | 234.3 |
| Ship (all trials) | 0.335 | 189,247.1 | −2.966 | 0.068 | 234.3 |

This differs slightly from the earlier round (booster 0.023–0.254 m, ship 0.424 m, vertical about −0.91 m/s) and stays inside the safe contact limits. Independent-recovery, pause, camera, manual handback, fuel-starved and unreachable-target cases are still part of `tests/regression.gd` and pass.

## Planet missions (automatic flight, recommended rockets)

| Mission | World | Rocket | Booster | Ship | Time (s) |
|---|---|---|---|---|---|
| earth_coastal_01 | Earth | Coastal Standard | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 234.3 |
| earth_express | Earth | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 326.7 |
| earth_heavy_haul | Earth | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 209.0 |
| moon_touchdown | Moon | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 674.1 |
| moon_high_hop | Moon | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 879.6 |
| mercury_dash | Mercury | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 430.0 |
| venus_descent | Venus | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 338.9 |
| mars_landing | Mars | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 411.7 |
| saturn_rings | Saturn | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 240.2 |
| uranus_ice | Uranus | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 237.0 |
| neptune_deep | Neptune | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 245.3 |
| jupiter_clouds | Jupiter | Titan Ultra | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 223.2 |

Margins: Jupiter Cloud Deck with Titan Ultra leaves about 11 t of ship fuel (thin). Moon High Hop uses about 880 s of its 1000 s timeout. The other ten have comfortable margins.

## Web build and public browser verification

- Export: Godot 4.7.2 Web preset, single-threaded, Compatibility; `build/web/index.wasm` 39,514,754 bytes, `build/web/index.pck` 296,468 bytes; `build/site/index.wasm.gz` 10,084,297 bytes; `site/worker.js` decompresses the wasm. The preview site was redeployed on 16 December 2026 and the new game was loaded fresh in Chromium.
- Public URL: https://starship-flight-simulation-zgstmn-preview.freebuff.site (production URL not deployed).
- Title screen (new UI: mission, world, rocket, TWR, XP, rank, completed count), Mission Control (9-world map, mission cards, planet facts, build/launch buttons), Rocket Builder (parts, stats, presets, preview, save/use/close) rendered correctly.
- Jupiter selection shows the red compatibility warning: `TWR 0.63 — this rocket cannot lift off here. Build a stronger rocket.`
- Selecting Jupiter Cloud Deck, then reloading the page, restored mission, world Jupiter, rocket and planet theme (profile persistence).
- Launching ran the mission; the HUD showed the touch-control overlay. An 844 × 390 phone-landscape viewport rendered the title and results screens cleanly.
- No console errors at load. Screenshots: `docs/web-dream-title.png`, `docs/web-dream-mc.png`, `docs/web-dream-builder.png`, `docs/web-dream-jupiter.png`, `docs/web-dream-restored.png`, `docs/web-dream-launch.png`, `docs/web-dream-phone-title.png`, `docs/web-dream-phone-results.png`.
- Edge case: launching with TWR < 1 is not blocked. The rocket fails quickly and the results screen only says `MISSION CONCLUDED` / `RECOVERY FAILED`.

## Not verified in this VM

- Touch input on a physical phone, phone frame rate/performance, and the portrait rotation hint on a real device.
- Audio balance and sound output; mouse orbit feel; prolonged manual flight.
- Native OpenGL rendering/screenshots after the graphics and planet-theme pass; `docs/native_results.json` remains historical data from 30 October 2026.
- Mac performance; native macOS export (not produced).
- Production deployment (not done; needs Anubhav's OK).

---

# Previous round verification — 16 December 2026 (guidance, physics and verification pass)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display.
Binary: `/tmp/godot/Godot_v4.7.2-stable_linux.x86_64` (SHA-512 checked against the official SHA512-SUMS.txt).
All commands run from the repo root. Full logs: `/tmp/final-checks/*.log`.

## Results

| # | Check | Command arguments | Exit | Time | Final line |
|---|---|---|---|---|---|
| 1 | Contracts | `--headless --fixed-fps 60 --script tests/contracts.gd` | 0 | <1 s | `CONTRACTS PASS[]` |
| 2 | Regression | `--headless --fixed-fps 60 --disable-render-loop --script tests/regression.gd` | 0 | 13 s | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `--headless --fixed-fps 60 --script tests/edge_contracts.gd` | 0 | <1 s | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | Inertia | `--headless --fixed-fps 60 --script test_inertia.gd` | 0 | <1 s | `TEST_INERTIA PASS failures=[]` |
| 5 | World checks | `--headless --fixed-fps 60 --script tests/world_checks.gd` | 0 | 1 s | `WORLD_CHECKS PASS checks=76 failures=[]` |
| 6 | Camera checks | `--headless --fixed-fps 60 --script tests/camera_checks.gd` | 0 | <1 s | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `--headless --fixed-fps 60 --script tests/staging_checks.gd` | 0 | 1 s | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `--headless --fixed-fps 60 --script tests/visual_checks.gd` | 0 | <1 s | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Scenario sweep | `--headless --fixed-fps 60 --disable-render-loop --script tests/scenario_sweep.gd` | 0 | 5 s | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=4169` |
| 10 | Startup smoke | `--headless --quit-after 120` | 0 | 1 s | engine banner only, no script errors |

Each command was wrapped in the plan's `timeout` bound (180/900/120/60/120/120/180/120/300/60 s).
No check printed a `WARNING`, `ERROR`, `Leaked`/`leaked` or `SCRIPT ERROR` line. The two earlier ObjectDB leak warnings (contracts 2, regression 4) did not appear. The startup smoke log contains only the container notice `libfontconfig.so.1: cannot open shared object file` and the engine banner; that notice comes from the VM, not the project.

## Regression landing results (docs/regression_results.json)

All 3 reset trials and both independent recoveries passed. `failures: []`.

| Trial | Vehicle | Result | Error from centre (m) | Fuel left (kg) | Vertical (m/s) | Horizontal (m/s) | Mission time (s) |
|---|---|---|---|---|---|---|---|
| 1 | Booster | SAFE_TOUCHDOWN | 0.023 | 428,045.3 | −0.915 | 0.266 | 236.1 |
| 1 | Ship | SAFE_TOUCHDOWN | 0.424 | 187,580.0 | −0.902 | 0.001 | 236.1 |
| 2 | Booster | SAFE_TOUCHDOWN | 0.254 | 427,933.7 | −0.917 | 0.260 | 236.1 |
| 2 | Ship | SAFE_TOUCHDOWN | 0.424 | 187,580.0 | −0.902 | 0.001 | 236.1 |
| 3 | Booster | SAFE_TOUCHDOWN | 0.023 | 428,045.3 | −0.915 | 0.266 | 236.1 |
| 3 | Ship | SAFE_TOUCHDOWN | 0.424 | 187,580.0 | −0.902 | 0.001 | 236.1 |

Independent Booster recovery: SAFE_TOUCHDOWN. Independent Ship recovery: SAFE_TOUCHDOWN.
Adversarial fuel-starved and unreachable-target cases still fail honestly.

## Scenario sweep (21 scenarios)

- Tilt offsets ±10° (4), rate offsets ±0.2 rad/s (4), inverted and near-inverted ship flips (2), high-fuel baselines (2), low fuel above reserve (2), starvation (2), thrust 90%/110% (2), 45° large initial error with gimbal saturation (1), 120 Hz timestep pair (2): all 21 PASS.
- Booster high-fuel error 2.753 m at 60 Hz vs 2.515 m at 120 Hz (difference 0.238 m). Ship 0.406 m vs 0.409 m (difference 0.004 m).
- Low-fuel booster landed at 6.768 m error with 42.6 t left above its 35 t reserve; ship 0.158 m with 46.3 t left.
- Starvation cases ended `FUEL_EXHAUSTED` with `is_touchdown=false`.
- Gimbal demand stayed within [-1, 1] in every scenario; nominal runs hit full saturation (clamped at 1.000).

## Not verified in this VM

- Native OpenGL rendering, screenshots, sky/star/particle appearance and shader output (no display).
- Audio balance and sound output.
- Mouse orbit feel, keyboard interaction and HUD/menu visual layout at 1280x720 or larger windows.
- Frame rate and performance on the 2018 Intel MacBook Air; docs/native_results.json remains historical data from 30 October 2026 and was not rerun.
- Manual-flight feel after the new gimbal/aero/RCS actuator model.
- The failure-guard branches of tests/regression.gd (missing/freed bodies, staging or mission timeouts) — only reachable when something breaks.
- The scenario sweep printed one transient `Jolt Physics job system exceeded the maximum number of jobs` warning in the author's first run; it did not recur in the final verification run.
