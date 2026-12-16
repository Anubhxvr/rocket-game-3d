# Working checkpoint — 16 December 2026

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
