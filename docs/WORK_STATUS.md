# Working checkpoint — 16 December 2026 (round 2: launch block + Jupiter margin)

## Verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live, redeployed 16 December 2026):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
Production site not deployed; local commits only, nothing pushed to GitHub.

### What changed this round

- **Shared helper board:** `docs/AGENT_BOARD.md` created; rules added to `AGENTS.md` (read the board before a task, short dated entries, REQUEST/answer loop through the main agent, main agent keeps the board current, never two helpers edit the same file at once).
- **Launch block:** `scripts/game_manager.gd` adds `get_launch_block_reason()` and `can_launch_selected()`. `start_mission()` and `restart_mission()` return bool and refuse to start when the selected rocket's TWR at the selected mission's world is below 1.0. The title Start button, Enter/launch action, Mission Control LAUNCH SELECTED MISSION and restart all go through the guard. A red wrapped message appears on the title (`LblLaunchBlocked`) and in Mission Control (`LblLaunchBlockedMC`): "Launch blocked: Coastal Standard has TWR 0.63 at Jupiter. It cannot lift off. Choose or build a rocket with TWR 1.00 or more. For example Titan Ultra." Blocked attempts change no game state; the message clears on mission/rocket change and on a valid launch. TWR >= 1.0 is allowed (below the recommended value still only warns).
- **Jupiter margin:** only the Jupiter Cloud Deck mission profile was retuned in `scripts/mission_catalog.gd` and `scripts/planet_catalog.gd`: apogee target 8,000 m (actual peak about 12.2 km), separation 300 m/s, Platform B at x = 2,200 m (was 3,400 m), timeout 750 s, ascent reserve 100,000 kg. Titan Ultra parts are unchanged (TWR at Jupiter 1.388, >= 1.3). Ship fuel left after landing: 11,184 kg -> 63,860 kg (21.3% of the 300 t tank); booster 205,902 kg; both SAFE_TOUCHDOWN in 153.5 s. `tests/planet_missions_checks.gd` now also requires at least 60,000 kg of ship fuel left on Jupiter. Earth baseline and the other 11 missions are unchanged.
- **Tests added:** `tests/menu_checks.gd` covers blocked Mission Control launch, blocked title Start button, blocked direct `start_mission()` and Enter/launch action, message clearing, and a valid Titan Ultra launch on Jupiter; `tests/planet_missions_checks.gd` adds the Jupiter fuel margin check.

### Full headless run (logs `/tmp/final3/`)

All 17 checks exit 0 with 0 `SCRIPT ERROR` lines: contracts `CONTRACTS PASS[]`, regression `REGRESSION PASS failures=[]`, edge_contracts `EDGE_CONTRACTS PASS failures=[]`, world_checks `WORLD_CHECKS PASS checks=76 failures=[]`, worlds_checks `WORLDS_CHECKS PASS checks=1007 failures=[]`, camera_checks `CAMERA_CHECKS PASS`, staging_checks `STAGING_CHECKS PASS failures=[]`, visual_checks `VISUAL_CHECKS PASS failures=[]`, planet_theme_checks `PLANET_THEME_CHECKS PASS failures=[]`, touch_checks `TOUCH_CHECKS PASS failures=[]`, builder_checks `BUILDER_CHECKS PASS failures=[]`, rocket_design_checks `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]`, profile_checks `PROFILE_CHECKS PASS failures=[]`, menu_checks `MENU_CHECKS PASS failures=[]`, scenario_sweep `SCENARIO_SWEEP PASS failures=[] scenarios=21`, test_inertia `TEST_INERTIA PASS failures=[]`, planet_missions_checks `PLANET_MISSIONS PASS passed=12/12 failures=[]`. Earth regression numbers are unchanged (`docs/regression_results.json`): booster 0.485–0.506 m, ship 0.335 m, vertical about -2.97 m/s, 234.3 s, both SAFE_TOUCHDOWN.

Jupiter row: `jupiter_clouds | Titan Ultra | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 153.5 s | ship fuel 63,860 kg | booster fuel 205,902 kg`. The other 11 mission rows are unchanged from the previous checkpoint.

### Browser verification on the live public URL (cloud Chromium, 16 December 2026, 1280 x 720)

- Preview site redeployed (fresh query `?v=6`): `index.pck` 298,932 bytes, `index.wasm.gz` 10,084,297 bytes, mobile head include present.
- Mission Control: selected Jupiter Cloud Deck with Coastal Standard. The compatibility line shows `TWR 0.63 — this rocket cannot lift off here. Build a stronger rocket.` Pressing LAUNCH SELECTED MISSION does not start the flight and shows the red blocked message above the buttons; Mission Control stays open. Mission brief shows the new 300 m/s / 12 km text.
- Back to Title, then Start Mission: stays on the title (Jupiter theme, rocket line red `TWR 0.63 at Jupiter`) and shows the same red blocked message above START MISSION.
- No console errors at load; only WebGL ReadPixels performance warnings caused by the screenshots.
- Screenshots: `docs/web-round2-mc.png`, `docs/web-round2-mc-blocked.png`, `docs/web-round2-title.png`, `docs/web-round2-title-blocked.png`.
- Valid launch with Titan Ultra on Jupiter, blocked Enter/launch action, message clearing and Earth baseline launch are covered headless in `tests/menu_checks.gd`; the 12-mission flight check lands Titan Ultra on Jupiter safely.

### Remaining gaps and unverified items

- Not verified on real hardware: touch input and performance on a phone, portrait rotation hint, audio balance, mouse camera feel, native rendering after the graphics pass, Mac performance.
- Moon High Hop still takes about 880 s of its 1000 s timeout.
- Production site not deployed (needs Anubhav's OK). Nothing is pushed to GitHub.
- Still out of scope: interplanetary transfer flights, orbital mechanics, curved Earth, wind, moving decks, articulated fin/flap or leg physics, multiplayer.

---

# Previous round — 16 December 2026 (dream round)

> Superseded for two items by round 2 above: weak-rocket launches are now blocked, and the Jupiter ship fuel margin is now about 63.9 t.

## Current verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live and public):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
The production site (`https://starship-flight-simulation-zgstmn.freebuff.site`) is not deployed yet. Local git commits only; nothing is pushed to GitHub.

### What shipped this round

- **Playable in a browser:** Godot 4.7.2 web export (single-threaded, Compatibility). `build/web` is packed into `build/site`: `index.wasm` (39,514,754 bytes) is stored gzipped as `index.wasm.gz` (10,084,297 bytes) because the host rejects files over 25 MiB; `site/worker.js` decompresses it with `DecompressionStream("gzip")`. Preview site redeployed on 16 December 2026 after all features landed. Steps in `docs/WEB_BUILD.md`.
- **Worlds:** `scripts/planet_catalog.gd` with 9 worlds (Mercury, Venus, Earth, Moon, Mars, Jupiter, Saturn, Uranus, Neptune); multi-world `scripts/atmosphere.gd` with Earth parity; `scripts/planet_theme.gd` tints launch site, platforms, ocean, sky and light. Each mission launches from the selected world's local launch site — this is not an interplanetary transfer flight.
- **Missions:** `scripts/mission_catalog.gd` with 12 missions (Earth 3, Moon 2, one each for the other 7 worlds), XP rewards 100–600, recommended preset rockets. Mission Control in `scripts/menu_controller.gd` (solar-system map, mission cards, planet facts, TWR compatibility warning, Build Rocket, Launch Selected Mission).
- **Rocket Builder:** `scripts/part_catalog.gd` (30 parts, 7 categories), `scripts/rocket_design.gd` (5 presets: Coastal Standard, Lunar Scout, Interplanetary Heavy, Cargo Hauler, Titan Ultra; save/load in `user://rockets.cfg`), `scripts/rocket_builder.gd` + `scenes/rocket_builder.tscn` (live stats, TWR/TWR-warning, 2D preview, Save Design, Use Rocket).
- **Profile:** `scripts/profile.gd` stores XP, rank, mission records/stamps, selected mission and selected rocket in `user://pilot_profile.cfg` (IndexedDB in web builds). Reload restores the selection.
- **Touch controls:** `scripts/touch_controls.gd` adds 15 on-screen buttons during flight in web builds; same game logic as the keyboard.
- **Graphics pass:** `assets/exhaust.gdshader`, `assets/ocean.gdshader`, `assets/atmosphere.gdshader`, `scripts/world_detail.gd`, `scripts/vehicle_visuals.gd`, `scripts/ocean_platform.gd`, `scripts/launch_site.gd`, `assets/vehicle_surface.gdshader`; planet-themed title scene.
- **Core integration:** `game_manager.gd`, `staging_manager.gd`, `flight_controller.gd`, `recovery_guidance.gd`, `hud_controller.gd`, `interface_style.gd`, `scenes/menu.tscn` use the selected mission, planet and rocket; per-mission guidance parameters.
- **Web page:** `export_presets.cfg` Web preset with mobile viewport meta and portrait "Rotate your phone" hint; `site/`, `site-manifest.json`, `site/local_test_server.py`.

### Headless verification (final run, logs in `/tmp/final2/`)

All 17 checks exit 0 with 0 `SCRIPT ERROR` lines:

| Check | Final line |
|---|---|
| `contracts.gd` | `CONTRACTS PASS[]` |
| `regression.gd` | `REGRESSION PASS failures=[]` |
| `edge_contracts.gd` | `EDGE_CONTRACTS PASS failures=[]` |
| `world_checks.gd` | `WORLD_CHECKS PASS checks=76 failures=[]` |
| `worlds_checks.gd` | `WORLDS_CHECKS PASS checks=1007 failures=[]` |
| `camera_checks.gd` | `CAMERA_CHECKS PASS` |
| `staging_checks.gd` | `STAGING_CHECKS PASS failures=[]` |
| `visual_checks.gd` | `VISUAL_CHECKS PASS failures=[]` |
| `planet_theme_checks.gd` | `PLANET_THEME_CHECKS PASS failures=[]` |
| `touch_checks.gd` | `TOUCH_CHECKS PASS failures=[]` |
| `builder_checks.gd` | `BUILDER_CHECKS PASS failures=[]` |
| `rocket_design_checks.gd` | `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]` |
| `profile_checks.gd` | `PROFILE_CHECKS PASS failures=[]` |
| `scenario_sweep.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5006` |
| `menu_checks.gd` | `MENU_CHECKS PASS failures=[]` |
| `test_inertia.gd` | `TEST_INERTIA PASS failures=[]` |
| `planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (run separately, about 70 s) |

Earth regression now: booster error about 0.49–0.51 m with about 432.2–432.3 t fuel left, ship error 0.335 m with 189.2 t left, vertical impact about −2.97 m/s, mission 234.3 s; both stages `SAFE_TOUCHDOWN` in all three trials. This is a small change from the earlier round (booster 0.023–0.254 m, ship 0.424 m) and is still well inside the safe contact limits. `docs/regression_results.json` holds this run. Older independent-recovery and failure-case checks live in `tests/regression.gd` and still pass.

### Planet missions (automatic flight, recommended rockets)

| Mission | Rocket | Booster | Ship | Time (s) |
|---|---|---|---|---|
| earth_coastal_01 | Coastal Standard | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 234.3 |
| earth_express | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 326.7 |
| earth_heavy_haul | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 209.0 |
| moon_touchdown | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 674.1 |
| moon_high_hop | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 879.6 |
| mercury_dash | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 430.0 |
| venus_descent | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 338.9 |
| mars_landing | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 411.7 |
| saturn_rings | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 240.2 |
| uranus_ice | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 237.0 |
| neptune_deep | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 245.3 |
| jupiter_clouds | Titan Ultra | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 223.2 |

Margins: Jupiter Cloud Deck leaves about 11 t of ship fuel (thin); Moon High Hop uses about 880 s of its 1000 s timeout; the other ten are comfortable. `tests/planet_missions_checks.gd` leaves a profile file; run it from a clean user profile.

### Browser verification on the live public URL (cloud Chromium, 16 December 2026)

- Page loaded fresh (`?v=5`); no console errors at load; title shows mission, world, rocket, TWR, XP, rank and completed count.
- Mission Control opened (M) with the 9-world map, mission cards and planet facts. Selecting Jupiter shows the red warning `TWR 0.63 — this rocket cannot lift off here. Build a stronger rocket.`
- Rocket Builder opened (button) with parts list, stats, warnings, presets, 2D preview and Save/Use/Close.
- Selecting the Jupiter Cloud Deck mission and reloading the page restored mission, world Jupiter, rocket and planet theme on the title (profile persistence through IndexedDB).
- Launching ran the mission with the touch-control overlay visible on the HUD.
- An 844 × 390 phone-landscape viewport rendered the title and results screens cleanly.
- Screenshots: `docs/web-dream-title.png`, `docs/web-dream-mc.png`, `docs/web-dream-builder.png`, `docs/web-dream-jupiter.png`, `docs/web-dream-restored.png`, `docs/web-dream-launch.png`, `docs/web-dream-phone-title.png`, `docs/web-dream-phone-results.png`.
- Edge case seen: launching with TWR below 1 (Jupiter Cloud Deck with Coastal Standard) is not blocked; the rocket fails quickly and the results screen only says `MISSION CONCLUDED` with `RECOVERY FAILED`.

### Remaining gaps and unverified items

- Not verified on real hardware: touch input on a physical phone, phone frame rate/performance, the portrait rotation hint on a real device, audio balance, mouse camera feel, native rendering/screenshots after the graphics pass, Mac performance. `docs/native_results.json` remains historical (30 October 2026).
- Weak-rocket launches (TWR < 1) should be blocked with a clear message or explained on the results screen.
- Titan Ultra has a thin ship-fuel margin on Jupiter; Moon High Hop is long (about 880 s).
- Production site is not deployed (needs Anubhav's OK). Nothing is pushed to GitHub.
- Still out of scope: interplanetary transfer flights, orbital mechanics, curved Earth, wind, moving decks, articulated fin/flap or leg physics, multiplayer.

---

# Previous round — 16 December 2026 (guidance, physics and verification pass)

## Current verified state (Linux headless VM, Godot 4.7.2)

Environment: official Godot 4.7.2 stable Linux x86_64 headless binary (`/tmp/godot/Godot_v4.7.2-stable_linux.x86_64`), checksum verified against the official SHA512-SUMS.txt. All results below are headless only. No native rendering, screenshots or Mac performance were measured in this pass.

Final verification run (all 10 checks exit 0, no warning/leak/script-error lines; details in `docs/FINAL_VERIFICATION.md`):
- `tests/contracts.gd`: `CONTRACTS PASS[]`, exit 0, no ObjectDB leak warning. The former 2-instance leak was an audio playback race (`AudioStreamWAV` / `AudioStreamPlaybackWAV`), fixed in `scripts/audio_manager.gd`.
- `tests/regression.gd`: `REGRESSION PASS failures=[]`, exit 0. Three missions from reset, both stages SAFE_TOUCHDOWN in every trial. Booster error 0.023–0.254 m with 427.93–428.05 t fuel left; ship error 0.424 m with 187.58 t left; vertical impact −0.902 to −0.917 m/s; mission 236.1 s. Independent booster and ship recoveries SAFE_TOUCHDOWN. Fuel-starved and unreachable cases fail honestly.
- `tests/edge_contracts.gd`: PASS. `tests/camera_checks.gd`: PASS. `tests/world_checks.gd`: PASS (76 checks). `tests/staging_checks.gd`: PASS. `tests/visual_checks.gd`: PASS. `test_inertia.gd`: PASS. `tests/scenario_sweep.gd`: PASS (21 scenarios, about 4.2 s wall; booster error up to about 3.07 m in tilted scenarios and 6.77 m in the low-fuel case, still SAFE_TOUCHDOWN with fuel above reserve; gimbal saturates in most nominal runs but stays clamped).
- `docs/regression_results.json` now holds the passing results of this run (the older failed-experiment data is replaced).

## Changes in this pass

- Actuator realism (review priority 2, third attempt, kept): bounded 8° engine gimbal thrust at the engine offset (lateral force ≤ T·sin 8°, no roll torque, no extra fuel); aero torque budget 60 MNm at 10 kPa scaled by dynamic pressure; RCS budget 10 MNm with at most 15 kg/s metered burn; allocation TVC → aero → RCS. Fixed roll-axis inertia misuse in `steer_towards()`. Report: `docs/actuator_attempts/attempt3_report.md`.
- Mass properties (review priority 3): mass distribution is a dry cylinder plus aft-filled propellant columns for Stack, Booster and Ship; `RigidBody3D.inertia` is set from that distribution and follows fuel drain; steering uses the matching transverse inertia instead of `mass·height²/12`.
- Guidance hardening: `reset_state()`, null/freed vehicle handling, immediate honest failure status, numeric guards.
- Staging guards: missing stack, freed vehicles and null guidance now fail explicitly instead of hanging.
- Camera: smooth roll near vertical, orbit camera ground clamp, frame-rate-independent look smoothing, enum-sized mode cycling, freed-target guard.
- Atmosphere: heating ramp continuous over 250–400 m/s with no hard 50 km cutoff. Launch site: deluge timer reset and null guards.
- HUD/menu: cinematic camera label sync, mute guard, integer-division warning, CLEARANCE label, recovery propellant validity guards.
- Visuals: null guards, shared nozzle material, cached visual node references instead of per-frame lookups.
- Audio: engine loop starts and stops on demand; players drained on exit, removing the shutdown leak warning.
- New checks: `tests/edge_contracts.gd`, `tests/camera_checks.gd`, `tests/world_checks.gd`, `tests/staging_checks.gd`, `tests/visual_checks.gd`, `tests/scenario_sweep.gd`; `test_inertia.gd` rewritten (old version ran in `_init` and hung); `tests/regression.gd` has null guards, bounded waits and explicit timeout failures.

## Remaining gaps and unverified items

- Cannot be verified in this VM: native rendering and screenshots, audio balance, mouse camera feel, visual layout at 1280 × 720 (the pause panel may overflow with nine rows), real Mac performance, prolonged manual flight with the new inertia and actuator model.
- `docs/native_results.json` (69.49 FPS average on Intel UHD 617, 30 October 2026) is historical and was not rerun.
- Actuator budgets (gimbal, aero, RCS) are game-scale fictional values, not engineering-grade.
- Export templates are still absent; no exported macOS app exists.
- Still out of scope: articulated fin/flap actuation, collision-accurate articulated legs, curved Earth/orbital mechanics, wind, moving decks, multiplayer, solar-system simulation.
- User requests refined graphics only after remaining fixes are complete; no graphics polish was done in this pass.

---

# Historical checkpoint — 30 October 2026 (superseded by the 16 December checkpoint above)

31 October actuator follow-up STOPPED at user's two-attempt limit. Attempt 1 bounded TVC/aero/RCS with solver inertia failed nominal OCEAN_IMPACT and independent CRASH (exit 1). Attempt 2 slower attitude rates/earlier braking failed to stage, then regression accessed null recovery_result at tests/regression.gd:63; hung test terminated. Previous flight_controller and recovery_guidance restored byte-for-byte against pre-attempt copies. Diagnostics and attempted source saved under docs/actuator_attempts/. At that time docs/regression_results.json contained FAILED attempt-1 results (superseded: the 16 December run restored passing results). No third attempt then and no graphics changes. Future work then required guidance/actuator co-design and a missing-vehicle guard in regression (both done on 16 December: see attempt3_report.md and tests/regression.gd). User requests refined graphics only after remaining fixes are complete.

31 October correction pass: shortest-arc quaternion tilt error with antiparallel fallback; manual SAS torque bounded and included in RCS demand; VFX/leg presentation moved to render callbacks; adversarial regression staging wait bounded. Contracts and full regression rerun successfully (logs /tmp/rocket-fixes-contracts.log and /tmp/rocket-fixes-regression.log). Contracts still reports two shutdown ObjectDB leaks. Quaternion control changes nominal landing precision to approximately 0.75–0.82 m, within safe deck contact; previous centimetre results no longer describe current guidance. Physical TVC/aero/RCS allocation, tank-distribution inertia and broader parameter sweeps remain unfinished. See REVIEW_2026-10-31.md for review scope.

Original brief: ORIGINAL_BRIEF.md. Godot 4.7.2, Compatibility renderer preserved. README.md now covers setup, controls, tuning, coordinate strategy, simplified physics, export and limitations.

Implemented: independent force/torque guidance, conserved staging fuel and point velocity, equal/opposite separation momentum, measured thrust-before-release, actual stable deck contacts, explicit failures, full reset, pause/ownership/focus fixes; no default linear damping, metered attitude-control propellant, mass and stack COM update. Camera framing/smoothing, visible exhaust and soft steam, shader panel seams/flush ship heatshield, shaped coastline/scenery, sky/stars, audio hookup, economy/balanced rendering, mute, HUD controls and telemetry collapse. Config resource: assets/default_mission.tres.

Latest final regression: /tmp/rocket-final-regression.log, docs/regression_results.json. All three reset missions passed: booster error .015–.045 m, vertical impact .91–.92 m/s, 426.3–426.4t remaining; ship error .0034m, .896m/s, 187.7t remaining. Independent recoveries, pause, camera switching, brief manual override/handback, focus clearing, fuel conservation, empty-fuel/unreachable failures passed. tests/contracts.gd also passed actual wrong-platform, hard-crash, ocean-impact cases, atmosphere continuity, keys and graphics settings.

Native verification complete: title, launch, booster landing, pause, controls and full mission-results screenshots inspected. Latest complete rendered mission matched final flight regression: both SAFE_TOUCHDOWN, booster error .045m with 426440kg, ship error .0034m with 187688kg. docs/native_results.json records forced native viewport average 69.49 FPS and per-frame FPS 10th percentile 43.48 on Intel UHD 617, Economy 1280x720 over 245.8 wall seconds. Includes capture stalls and brief concurrent validation; this is not an interactive desktop benchmark. The final rendered run predates only later visual gear/detail and minor UI/reset cleanup, not the validated flight dynamics.

Final startup checks: no script/shader errors. Abrupt --quit-after startup probes sometimes report two audio playback resources at shutdown; normal regression and native mission teardown completed without that warning. Native app discovery via CUA could not bind the Godot bundle, so mouse/keyboard UI automation remains unverified; screenshots are actual native OpenGL viewport renders. User should check mouse feel and audio balance. Last application launch leaves latest game on title screen.

Core automatic two-stage mission and regression complete. Remaining original-brief refinements: more realistic art, detailed gimbal/flap physics and collision-accurate articulated legs; documented in README rather than claimed complete. Local bounded coordinate model needs no origin shifting; orbital extensions require new architecture. Matching macOS export templates absent, so no exported app was produced. Start Game.command launches the source project with installed Godot.

Efficiency: narrow rg/reads; log full output on disk, inspect failures/summaries; reuse facts; retest only relevant changes. Continuation automation requested earlier but not yet created. Do not promise automatic limit-reset wakeups without a successful scheduler tool result.
