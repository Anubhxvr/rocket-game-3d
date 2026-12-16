# Agent work plan — 16 December 2026

Goal: refine, add checks and find errors across the two-stage rocket project, without breaking the validated dual-recovery mission.

## Environment

- Godot 4.7.2 stable, Linux x86_64 headless binary: `/tmp/godot/Godot_v4.7.2-stable_linux.x86_64` (checksum verified against official SHA512-SUMS.txt).
- Validation commands (from repo root):
  - Contracts: `timeout 180 /tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --fixed-fps 60 --script tests/contracts.gd`
  - Regression: `timeout 900 /tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --fixed-fps 60 --disable-render-loop --script tests/regression.gd`
- Native rendering, screenshots, audio balance, mouse camera feel and Mac performance cannot be verified in this VM. Report them as not checked.

## Ground rules for every agent

- Edit only the files named in your task. Another agent may be editing other files at the same time.
- Small targeted diffs. Do not rewrite files. Do not commit or push.
- Keep the validated physics and landings working: run the listed checks after your change. If a check fails and the fix is not clearly in scope, revert your change and report it.
- Do not claim a result you did not observe. Put exact commands, exit codes and final log lines in your report.
- Respect existing conventions: Godot 4.7.2, Jolt, Compatibility renderer, SI units, fixed timestep, quaternion rotation, modular separation of game state / physics / guidance / rendering.

## Tasks

| # | Task | Owned files | Wave | Done when |
|---|---|---|---|---|
| 1 | Edge-case contracts: inverted and near-inverted attitude error, gimbal bounds, mass/inertia sanity | `tests/edge_contracts.gd`, `test_inertia.gd` | 1 | New test passes and does not modify gameplay code |
| 2 | Regression guards: missing-vehicle/null guards, bounded staging wait, clear failure reasons | `tests/regression.gd` | 1 | Regression runs to completion, pass or fail, never crashes on a null body |
| 3 | Shutdown leaks: diagnose the 2 ObjectDB instances leaked by contracts and fix the cause | `tests/contracts.gd`, `scripts/audio_manager.gd` | 1 | Contracts pass with no leak warning, or documented root cause if the leak is in engine/Jolt |
| 4 | HUD and menu audit: null guards, real simulation data, units, 1280x720 layout code, dead code | `scripts/hud_controller.gd`, `scripts/menu_controller.gd`, `scripts/interface_style.gd` | 1 | Contracts pass and scene loads headless without script errors |
| 5 | Camera audit: frame-rate independent smoothing, no flips at vertical, obstruction handling | `scripts/camera_controller.gd`, `tests/camera_checks.gd` | 1 | Camera check passes; contracts pass |
| 6 | World and config audit: atmosphere continuity, fixed platform targets, config wiring | `scripts/atmosphere.gd`, `scripts/ocean_platform.gd`, `scripts/launch_site.gd`, `scripts/mission_config.gd`, `tests/world_checks.gd` | 1 | World check and contracts pass |
| 7 | Visuals audit: exhaust/particle caps, cleanup, throttle response, physics/render separation | `scripts/vehicle_visuals.gd`, `scripts/world_detail.gd` | 2 | Contracts pass; no per-frame CPU particle count growth or leaks |
| 8 | Mass properties: replace scalar rod inertia with valid tank/dry axial inertia; update on fuel drain | `scripts/flight_controller.gd` (mass/inertia code only) | 2 | Inertia check passes; regression passes all three missions |
| 9 | Engine gimbal TVC: bounded gimbal thrust torque at engine offset, separate aero/RCS budgets, actuator fuel accounting, guidance co-design | `scripts/flight_controller.gd`, `scripts/recovery_guidance.gd` | 3 | Regression passes or change is reverted; attempt log saved |
| 10 | Staging audit: equal/opposite momentum, collision mask restore after 3 s, once-only separation | `scripts/staging_manager.gd`, `tests/staging_checks.gd` | 2 | Staging check and regression pass |
| 11 | Scenario sweep: initial attitude/rate offsets, fuel/thrust variation, actuator saturation, timestep sensitivity | `tests/scenario_sweep.gd` | 4 | Bounded sweep completes with a summary table |
| 12 | Guidance hardening: timeout/unreachable guards, reset determinism, reserve honesty | `scripts/recovery_guidance.gd` | 3 | Regression passes; adversarial cases still fail honestly |
| 13 | Render separation: move leftover presentation out of physics callbacks, keep leg state physical | `scripts/flight_controller.gd` (render callbacks only) | 3 | Regression passes; no physics state changed in `_process` |
| 14 | Docs sync: README, WORK_STATUS, REVIEW follow-up, this plan progress | `README.md`, `docs/WORK_STATUS.md`, `docs/AGENT_PLAN.md` | 4 | Docs match observed results; no unverified claims |
| 15 | Final verification: contracts, regression, new checks; record exact results | `docs/FINAL_VERIFICATION.md` (new) | 4 | Logs and exit codes recorded for every check |

## Waves

Planned waves: 1 = tasks 1–6; 2 = tasks 7, 8, 10; 3 = tasks 9, 12, 13; 4 = tasks 11, 14, 15.

## Progress log

- Setup: Godot 4.7.2 installed in `/tmp/godot`, checksum verified. Baseline before edits: contracts PASS with the 2-instance ObjectDB leak at exit; regression PASS (3 trials, 4-instance leak at exit).
- Actual execution order: wave 1 = tasks 1–6; wave 2 = tasks 7, 8, 10, 12; wave 3 = task 9; wave 4 = tasks 11, 13; wave 5 = tasks 14, 15 (in parallel).

| # | Outcome | Evidence |
|---|---|---|
| 1 | Done. `tests/edge_contracts.gd` added; `test_inertia.gd` rewritten (old version ran in `_init` and hung). | `EDGE_CONTRACTS PASS failures=[]` exit 0; `TEST_INERTIA PASS` exit 0. Solver transverse inertia differs from a solid-cylinder estimate by about 6% (Booster) and 13% (Stack). |
| 2 | Done. `tests/regression.gd`: null/freed guards, bounded waits, explicit timeout failures; assertions unchanged. | `REGRESSION PASS failures=[]` exit 0. Guard paths are only reachable on failure, so they were not exercised by the nominal pass. |
| 3 | Done. Leak cause: audio playback race (`AudioStreamWAV`, `AudioStreamPlaybackWAV`). `scripts/audio_manager.gd` starts/stops the engine loop on demand and drains players in `_exit_tree()`. | Contracts `CONTRACTS PASS[]` exit 0, leak warning gone (3 runs). |
| 4 | Done. `hud_controller.gd`, `menu_controller.gd`: cinematic camera label sync, mute guard, integer-division warning, CLEARANCE label, recovery propellant validity guards. `interface_style.gd` unchanged. | Contracts PASS; headless startup has no script errors. Pause-panel overflow at 1280 × 720 is visually unverified. |
| 5 | Done. `camera_controller.gd`: smooth roll near vertical, orbit ground clamp, frame-rate-independent look smoothing, enum-sized mode cycling, freed-target guard. `tests/camera_checks.gd` added. | `CAMERA_CHECKS PASS` exit 0; contracts PASS. The old controller failed the same check. |
| 6 | Done. `atmosphere.gd` heating ramp continuous over 250–400 m/s with no 50 km cutoff; `launch_site.gd` deluge timer reset and null guards. `tests/world_checks.gd` added (76 checks). | `WORLD_CHECKS PASS checks=76` exit 0; contracts PASS. |
| 7 | Done. `vehicle_visuals.gd`, `world_detail.gd`: null guards and shared nozzle material. `tests/visual_checks.gd` added. | `VISUAL_CHECKS PASS failures=[]` exit 0; contracts PASS; headless startup has no script errors. |
| 8 | Done. `flight_controller.gd`: dry cylinder + aft-filled propellant column mass model; `RigidBody3D.inertia` set from the distribution and updated as fuel drains; `steer_towards()` uses matching transverse inertia. | `EDGE_CONTRACTS PASS`; `REGRESSION PASS failures=[]` (booster 0.59–0.62 m, ship 0.756 m, all SAFE_TOUCHDOWN); contracts PASS. |
| 9 | Done and kept. Bounded 8° engine gimbal thrust at engine offset (lateral force ≤ T·sin 8°, no roll torque, no extra fuel), aero budget 60 MNm at 10 kPa scaled by dynamic pressure, RCS 10 MNm with at most 15 kg/s metered burn; fixed roll-axis inertia misuse in `steer_towards()`. Report: `docs/actuator_attempts/attempt3_report.md`. | `REGRESSION PASS failures=[]` exit 0 (booster 0.023–0.254 m, ship 0.424 m); contracts and edge contracts PASS; other check scripts also passed. `recovery_guidance.gd` needed no change. |
| 10 | Done. `staging_manager.gd`: guards for missing stack, freed vehicles and null guidance; explicit failure instead of hang. `tests/staging_checks.gd` added. | `STAGING_CHECKS PASS failures=[]` exit 0; contracts PASS; regression PASS. |
| 11 | Done. `tests/scenario_sweep.gd` added: 21 bounded scenarios. | `SCENARIO_SWEEP PASS failures=[] scenarios=21` exit 0 (about 4.5 s wall). Tilted scenarios reach about 3.07 m booster error; gimbal saturates in most nominal runs but stays clamped; starvation fails honestly; 60 vs 120 Hz difference ≤ 0.238 m. One transient Jolt job-system warning appeared once in an early run. |
| 12 | Done. `recovery_guidance.gd`: `reset_state()`, null/freed vehicle handling, immediate honest failure status (`FUEL_EXHAUSTED`, `UNREACHABLE`, `NO_VEHICLE`), numeric guards. | Contracts PASS; regression PASS with adversarial cases failing honestly; `/tmp/guid_probe.gd` PASS. |
| 13 | Done. `flight_controller.gd`: visual node references (exhaust core, RCS jets, legs) cached in `_ready()` after the visual build; no per-frame lookups; no physics change. | `VISUAL_CHECKS PASS`; contracts PASS; `REGRESSION PASS failures=[]` with the same landing numbers as task 9. |
| 14 | Done. `README.md`, `docs/WORK_STATUS.md` and this plan synced to the observed results. | Documents only; no code change. |
| 15 | Done. Ran every check (contracts, regression, edge contracts, inertia, world, camera, staging, visuals, scenario sweep, startup smoke) and recorded commands, exit codes, times, final lines and landing tables in `docs/FINAL_VERIFICATION.md`. | All 10 checks exit 0; no warning, leak or script-error lines. Final regression: `REGRESSION PASS failures=[]`, booster 0.023–0.254 m, ship 0.424 m; `SCENARIO_SWEEP PASS failures=[] scenarios=21`. |

Remaining unverified items (cannot be checked in this Linux headless VM): native rendering and screenshots, audio balance, mouse camera feel, visual layout at 1280 × 720, real Mac performance, manual-flight feel with the new inertia and actuator model. `docs/native_results.json` is historical (30 October 2026) and was not rerun. Export templates are still absent.
