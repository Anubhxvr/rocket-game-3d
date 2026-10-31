# Local bug fixes and graphics refinement — 31 October 2026

Preserved Godot 4.7.2, Jolt, Compatibility rendering, fixed physics stepping and the two-stage mission. Changes are local; the cloud checkpoint 03f3fb0 was not found on GitHub. Equivalent reported manual-control and regression-guard fixes were implemented and tested locally. No remote commits were overwritten.

## Reliability

- Manual steering and SAS now share one saturated world-space torque request; RCS fuel follows the resultant request. Resolved recoveries cannot issue manual RCS commands.
- Autopilot torque uses Jolt's current world-space inertia tensor instead of one transverse rod value for every axis. Off-nominal 30 Hz testing exposed unstable roll damping in the previous model; the corrected model passes all six envelope cases. Tensor API: https://docs.godotengine.org/en/stable/classes/class_rigidbody3d.html#class-rigidbody3d-method-get-inverse-inertia-tensor
- Terminal guidance holds near 12 m if lateral error or speed is excessive rather than descending into an unsafe lateral contact. Landing success requires at least 95% gear extension.
- Regression preserves a failure report and exits when staging produces no recovery vehicles rather than dereferencing null vehicles. Existing staging waits remain bounded.
- Orbit dragging releases on focus loss and camera cycling. Separation cleanup uses weak references and an owner-bound callback so resetting or destroying a mission before its timer expires cannot capture freed stages.
- Engine audio playback starts only when audible/active, stops while inactive or muted, and releases all audio-player streams on teardown. Idle contract runs no longer report the previous AudioStreamWAV/playback leaks. A separate active-playback reproducer showed accelerated shutdown also needs 100 ms of nonblocking frame yields to let the real-time audio thread retire playback; this removed its four retained objects. Test runners now share that teardown helper.

## Rendering

- Animated ocean normals, distance-filtered ripples, shallow-water tint and coastal foam; no water displacement or changed collision surface.
- Procedural grass/sand materials, connected dune mesh, warm sunlight and light distance haze. Dunes meet the coastal strip at a shared edge instead of overlapping a second land surface.
- Shared instanced lattice tower replaces the solid tower block; one MultiMesh draws its supports and braces.
- Revised steel weld seams, staggered heat-shield tile shading, perforated grid fins, additive exhaust and painted deck rings/crosshairs.
- No external assets, dependencies, renderer migration or per-particle script update loops.

## Validation

- Contracts PASS: quaternion edge cases, combined torque/fuel bounds, resolved-recovery RCS, focus release, graphics switches, real wrong-platform/hard/ocean contacts, stowed and partially deployed gear. Detailed log: validation/refinement-contracts.log.
- Recovery envelope PASS: both stages at 30/60/120 Hz with 5-degree initial tilt, initial angular/horizontal rates, +/-10% propellant and -10%/+5% thrust. Six SAFE_TOUCHDOWN results; centre errors 0.329–0.698 m. Results: recovery_envelope_results.json; log: validation/refinement-envelope.log. This samples recoverable descent starts, not every possible manual trajectory.
- Staging lifecycle PASS: reset immediately after separation, then destroy a separated mission before its cleanup timer expires; no freed-capture errors or shutdown leaks. Log: validation/refinement-staging-lifecycle.log.
- Full nominal/reset regression PASS: three missions, both independent stage recoveries, pause/reset/focus/camera behavior, fuel conservation and failure paths. Nominal centre errors 0.583–0.716 m and vertical contact speed approximately 0.91 m/s. Final rerun after audio-teardown and timer-lifecycle corrections passed with no logged errors or shutdown leaks. Log: validation/refinement-regression.log.
- Native rendered mission PASS: both SAFE_TOUCHDOWN, 0.583 m booster / 0.716 m ship error. Inspected launch, landed booster and results captures; no script/shader errors in the native log. Forced viewport rendering: 61.98 FPS average / 47.62 FPS per-frame 10th percentile, Intel UHD 617, Economy 1280x720, 248.5 seconds. Includes capture stalls and concurrent validation; not a controlled performance comparison.
- Final short native capture PASS: shared-edge terrain, current shaders and teardown helper render without logged errors; inspected launch capture.

## Remaining scope

Autopilot authority remains a bounded fictional angular-acceleration model. Full thrust-vector/aerodynamic/RCS allocation, moving-tank mass distributions and articulated collision-aware legs remain larger follow-ups. Existing gear meshes/collision model, fixed decks and local flat-Earth coordinates remain simplified. Native mouse feel and subjective audio balance still require human assessment.

A focused source patch against this turn's local starting files is saved in REFINEMENT_2026-10-31.patch. Existing game source is untracked in an unborn local Git branch; no commit or cloud synchronization is implied.
