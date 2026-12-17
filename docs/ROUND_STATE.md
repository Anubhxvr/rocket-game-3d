# Round 5b state — 17 December 2026 (corrected catalog, RocketMath, ComboTable v2)

Base: `2496e89` (round 5, verified on `main`). Branch: `freebuff/41c87f7a24d36d56889b53ba` → pushed to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 5b

- **Catalog** — `scripts/part_catalog.gd`: spec 1.3 values/order, 26 physical parts + 5 livery rows (31 rows, 30 design IDs; `stainless` is the default alias row, liveries excluded from ComboTable).
- **Math** — `scripts/rocket_math.gd`: pure static constants, world table, two-stage Tsiolkovsky, burn time, hop/orbit losses, TWR, landing/return dv, tanker delivered/deficit/N, max payload search, mission evaluation, world capability, validation. Stack thrust = booster only; no ×1.25; two-stage dv only.
- **ComboTable v2** — `scripts/combo_table.gd`: 6,400 rows = 5×5×4×4×4×4, index formula per spec, 83 float32 + 19 int32 per row (408 B), typed arrays, `user://combo_table_v2.bin` (`AETH` header v2, count 6400, 63-bit catalog hash 7668225855351651724, world ids), hash cache invalidates on catalog change, 1.4 ms reload, ~1.1–1.4 ms build per 100 rows.
- **Missions** — `scripts/mission_defs.gd`: 37 defs (12 hop + 24 deep-space + `leo_earth`), reason strings and world-cap strings; `scripts/mission_catalog.gd` keeps R5 `earth_orbit_01` with recommended rocket Orbit Runner.
- **Presets** — 9 corrected presets (Coastal Standard, Lunar Scout, Interplanetary Heavy, Cargo Hauler, Titan Ultra, Lightest, Heaviest, Orbit Runner, Tanker XL); Orbital Clipper removed. Exact spec 6.1/6.2 dv/TWR targets matched within tolerance; tanker counts 13 (Interplanetary Heavy), 14 (Orbit Runner), 36 (Titan Ultra), 83 (Heaviest).
- **Staging/flight** — `scripts/staging_manager.gd`: stage when booster propellant reaches 5% reserve OR (altitude, speed) target; reserve stays in booster. `earth_orbit_01` staging target 16 km / 900 m/s; `recovery_guidance.gd` boostback horizontal limit 2000 m/s; RCS budget scale 0.04 so cold-gas flips stay above activity 0.15 for the heavier Interplanetary Heavy booster.
- **Builder/menu** — `scripts/rocket_builder.gd`: per-stage dv rows, total ideal dv 100 t/0 kg, to-orbit, 9 world chips, mission list with reasons, tanker panel, payload toggle; `scripts/menu_controller.gd` compatibility reads RocketMath + ComboTable row + mission reason.
- **Docs JSON** — `docs/combo_table_v2_schema.json`, `docs/reference_combos.json` (9 presets, ids, 83 floats + 19 ints, TWR, caps, tankers, mission codes), `docs/flight_numbers_results.json` (hash, constants before/after, R5 telemetry/calibration, 6,400 aggregates, max payload/dv, tanker histogram, orbit counts, 9×37 codes, timing, pass/fail).

## Verification numbers

- `tests/flight_numbers_checks.gd`: `FLIGHT_NUMBERS_CHECKS PASS checks=208 failures=[]` (build 72–91 ms, cache reload 1.4 ms, max payload LEO 39,645.7 kg, max ideal dv 0 kg 12,853.1 m/s).
- `tests/rocket_design_checks.gd`: `PASS checks=654`; `builder_checks`: PASS; `menu_checks`: PASS; `staging_checks`: PASS.
- `orbit_checks`: PASS 98 (3 runs, Orbit Runner; booster SAFE_TOUCHDOWN, ship STABLE_ORBIT 100.6/99.9 km); `orbit_session_checks`: PASS 74; `orbit_return_checks`: PASS 41; `orbit_math_checks`: PASS 68.
- `planet_missions_checks`: PASS 12/12; `regression`: PASS 3 trials; `worlds_checks`: PASS 1078; `world_checks`: PASS 84.
- contracts/edge_contracts/camera/touch/hud/settings/profile/visual/perf/planet_theme/round2 Mobile/round2 GL Compatibility/round3/scenario_sweep 21/qa_round4b 14/14: PASS; `audio.gd`: PASS when run alone (first parallel run had a flaky -2.87 dB engine peak failure).
- Calibration: no constants tuned; locked preset dv/TWR and exact tanker counts match spec. Tanker histogram note: locked formula gives 935 combos in bins 8..20 vs spec 6.5's 1,104 total; preset tanker counts exact.

## Unverified / open

- No browser/iPhone/Mac hardware; no preview/production deploy. Tanker histogram discrepancy noted above.

---

# Round 5 state — 16 December 2026 (orbital flight, map, warp, nodes, transfers)

Base: `30467b1` (round 4b, verified on `main`). Branch: `freebuff/41c87f7a24d36d56889b53ba` → pushed to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 5

- **64-bit orbital model** — `scripts/orbit_math.gd`: separate double state (x,y,z,vx,vy,vz), state↔elements (a,e,i,Ω,ω,ν), elliptic and hyperbolic Kepler, circular/equatorial safe, vis-viva, SOI radius `r_orbit·(m/m_parent)^(2/5)`, patched-conic trace with max 3 SOI patches then `prediction_stops`, predicted atmosphere entry/impact/SOI events, impulsive burn helpers and rocket-equation propellant.
- **Bodies** — Earth/Moon in the PlanetTheme table only: Earth R 6,371,000 m, μ 3.980484e14, atmosphere top 50 km, scale height 7,500 m; Moon R 1,737,400 m, μ 4.890065e12, airless, parent Earth, orbit 384,400,000 m, matching period. No drag/entry on the Moon. Earth/Moon themes extended; catalogue overlay copies `parent_id`/`airless` as strings/bools.
- **Session** — `scripts/orbital_session.gd`: phases STABLE_ORBIT, RAISE_APOAPSIS, CIRCULARIZE, NODE_WAIT/NODE_BURN, DEORBIT_COAST/DEORBIT_BURN, ENTRY_COAST/ENTRY, ENTRY_HANDOFF, FAILED/LANDED; orbital ascent guidance (climb-rate radial/tangential split); circularize/deorbit/transfer planning; finite node burns (midpoint start, full throttle, cut at ±1% or ±2 m/s, real propellant, honest shortfall); live node prediction, node execution log; one-tap Circularize. Cancel always via `cancel_execution()`/`cancel_transfer()`. Deorbit predicts post-burn entry events during coast; entry burns at 1×; handoff at 30 km passes state/propellant to the Jolt ship.
- **Time warp** — `scripts/time_warp.gd` + GameManager: analytic steps 1×, 10×, 100×, 1,000×, 10,000×, 100,000×, 1,000,000× for vacuum coasting only; physics 1×/2×/4× substeps; >4× rejected under thrust or atmosphere; entry forces 1×; stops at event−10 s or node burn start; manual input drops to 1×; stable orbit auto-drops to 1×; pause freezes clock.
- **Mission/staging** — `scripts/mission_catalog.gd`, `profile.gd`: `earth_orbit_01` is the default mission (`flight_profile=orbit`, 100 km circular); 12 existing missions stay `twin_landing`. `StagingManager` orbit path: orbital pitch schedule, automatic boosting reserve staging, OrbitalSession attach, frozen ship until handoff, both-final check + **2.5 s hold** + orbit result fields, entry handoff signal.
- **GameManager** — orbit warp API, `request_deorbit`, `request_circularize`, `request_plan_transfer`, `cycle_transfer_target`, entry handoff (Jolt ship at Platform B−10 km, 30 km, belly-flop attitude, velocity from entry state), orbit results context, map toggle hiding 3D World, results freeze.
- **2D map** — `scripts/orbit_map.gd` (Control canvas, not a 3D viewport): primary, Moon orbit, Moon + SOI circle + radius, live orbit, Apo/Peri, predicted events, node + dashed predicted conic, transfer path/SOI markers, vessel, time/warp; Simple/Pro tiers; 22 buttons ≥88×88 at 844×390 and 1280×720; drag pan, wheel/+/− zoom, pinch, Centre Vessel→Primary→Target, Back, auto-fit; grid/markers cached; measured **0.43 ms/frame** at 844×390 and **0.63 ms/frame** at 1280×720.
- **HUD/touch/menu** — HUD orbit telemetry overrides + HH:MM:SS timer, map wiring (`set_orbit_session`, `toggle_orbit_map`, `close_orbit_map`), touch More > MAP opens the orbital map, touch hidden while map open; outcome card names both vehicles (Booster SAFE_TOUCHDOWN Platform A / Starship STABLE ORBIT Apo/Peri or SAFE_TOUCHDOWN Platform B, or FAILED with cause) plus cause line and hold.
- **Preset** — "Orbital Clipper" from new parts (`raptor_orbital_heavy`, `vacuum_orbital`, `orbital_1800`, `orbital_1500`, `needle_nose`, `stub_fins`): stack wet 4,171.2 t, TWR 2.93, stack Δv 6,726.7 m/s (booster 5,899.8, ship 9,650.8), ship dry 126.2 t / prop 1.5 Mt / 36 MN / 385 s. New parts: `raptor_orbital`, `raptor_orbital_heavy`, `vacuum_orbital`, `orbital_1200`, `orbital_1500` (catalog 36 parts).

## Measured results (Linux headless, Godot 4.7.2, Mobile/Vulkan)

- **Reference numbers** (`docs/orbit_results.json`): 100 km v 7,843.0 m/s (P 5,184.05 s); 200 km v 7,783.1 m/s (P 5,304.68 s); escape 100 km 11,091.7 m/s; Hohmann 100→200 km 30.01+29.90 = 59.91 m/s, 2,622.12 s; deorbit 100→25 km 22.89 m/s retrograde; Moon SOI 66,150.8 km.
- **3 fresh orbital runs** (real ascent, Orbital Clipper): all reached STABLE_ORBIT, Apo **100.56 km**, Peri **99.92 km**, propellant **80,095 kg** left, orbit time ≈**380 s** (per run in `docs/orbit_results.json` `orbital_runs`).
- **Stable-orbit mission outcome**: Booster SAFE_TOUCHDOWN Platform A (error 0.95 m, 315,239 kg), Starship STABLE ORBIT; both-final holds **150 frames = 2.5 s** before the card opens; outcome card "FULL MISSION SUCCESS!" names both; results freeze (tree paused, HUD/touch hidden, keys dead, clock frozen).
- **Full return** (`tests/orbit_return_checks.gd`): one-tap Deorbit planned 22.87 m/s retrograde to 25.00 km predicted periapsis, achieved 22.87 m/s; warp at deorbit burn 1×; entry-coast stop target = atmosphere entry − **10.0 s**; warp at entry 1×; handoff at 30.0 km (prop 78.8 t, engine off, belly-flop entry); phases BELLY FLOP ENTRY → FLIP MANEUVER → LANDING BURN → TERMINAL TOUCHDOWN → LANDED SUCCESS; Starship **SAFE_TOUCHDOWN Platform B** error **0.91 m**, 26,709 kg fuel left; Booster SAFE_TOUCHDOWN Platform A error 0.95 m; both-final hold 2.5 s; outcome card names both; results freeze.
- **Moon transfer** (`orbit_session_checks`): departure node 3,156.5 m/s, transfer time 430,216.5 s, wait 3,545.2 s (≤10 Moon periods), 3 patched events, SOI entry at 354,294.4 s; Circularize capture node 644.6 m/s; Moon orbit Apo 99.58 km / Peri 98.30 km.
- **Node/math/warp**: Hohmann execute vs predicted error 0.004 km, Δv 30.01 m/s, propellant matches rocket equation; 10-orbit elements drift ≤1.4e−16 relative; 4× vs 1× burn Apo/Peri ≤1.4e−5 relative; 3-patch stop verified; node cancel/re-plan/low-fuel covered.
- **Map cost**: 0.43 ms/frame at 844×390, 0.63 ms/frame at 1280×720 (CPU view+geometry; limit 1 ms). 22 buttons ≥88×88, inside 12 px safe margin, no overlaps at both sizes.
- **FPS per device/tier**: NOT measured (no browser/phone/Mac hardware in this VM); fields are present as `null` in `docs/orbit_results.json` `fps.targets`.

## Tests (all headless, current code)

- `tests/orbit_math_checks.gd`: **PASS 68/68** (`docs/orbit_math_results.json`).
- `tests/orbit_session_checks.gd`: **PASS 74/74** (`docs/orbit_session_results.json`).
- `tests/orbit_checks.gd`: **PASS 98/98**, 3 fresh orbital runs, map Simple/Pro at 844×390 + 1280×720, node/transfer/cancel, outcome hold/card/freeze, restart clear.
- `tests/orbit_return_checks.gd`: **PASS 41/41**, full orbit→deorbit→entry→belly-flop→Platform B.
- Existing suite (all exit 0): contracts, edge_contracts, camera_checks, staging_checks, touch_checks, hud_checks, menu_checks, settings_checks, profile_checks, world_checks (84), worlds_checks (1078), builder_checks (36 parts), rocket_design_checks (688), visual_checks, perf_checks, planet_theme_checks, round2_checks (Mobile + GL Compatibility), round3_checks, scenario_sweep (21/21), regression (3 landing trials, old values), qa_round4b_checks (14 sections), planet_missions_checks (**12/12 twin_landing**, all both stages SAFE_TOUCHDOWN), audio.gd fast (`AUDIO_CHECKS PASS`).
- Updated existing tests for the default mission change: staging/menu/profile/world/worlds/regression/audio/planet_missions now select `earth_coastal_01` explicitly for legacy landing checks or expect `earth_orbit_01` as default; `builder_checks` part count 36; `rocket_design_checks` booster_engine parts 7.

## Not verified / open

- No real browser, iPhone 17 or Mac hardware: device FPS per tier/device (map idle, warp 1,000×/100,000×, orbital view), High/Mobile visual look of orbit/entry, real-device touch feel and map ease are unverified. Map CPU cost is measured headlessly only.
- No rendered screenshots this round in the headless VM (map Simple/Pro, flight 100/200 km Low+High, orbit results, return phases). The 2D map is drawn with Control primitives and covered by geometry/layout checks; a human visual review on a rendered build is still needed.
- Preview and production were NOT deployed (as instructed). No round 5b (combo numbers) started.
- Not modelled per brief: other-body gravity beyond patched conics, rotation/ground track, 3D map, multi-node, docking/rendezvous, in-flight save; R3 export untouched. Trial/entitlements remain R8; full look R7; reentry plumes R6.
