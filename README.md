# Coastal Flight / 01

Native Godot 4.7.2 / GDScript, Compatibility renderer, 1280 × 720. Open `project.godot` in Godot and press **F6 on scenes/main.tscn** or **F5**, then **Enter / Start Automatic Mission**. From this folder: `godot --path .`.

The default mission launches, separates, recovers the booster on A, and returns the ship from the stratosphere to B. Both stages keep simulating when offscreen. A mission takes about four minutes. Success requires both assigned decks, safe impact speeds and attitude, and 0.75 seconds of stable physical contact. Confirmed vehicles are secured in place without repositioning.

## Controls

| Input | Action |
|---|---|
| Enter | Launch automatic mission |
| V / C | Select stage / cycle chase, orbit, tower, platform A/B, cinematic |
| G | Toggle automatic/manual control of selected stage |
| Space / X | Manual engine toggle / cut |
| Up / Down | Manual throttle in 5% increments |
| W/S, A/D, Q/E | Pitch, perpendicular tilt, axial rotation |
| T | Manual attitude assistance |
| R / Escape | Full reset and launch / pause |
| Drag / wheel | Orbit / zoom in orbit camera |

Controls and telemetry-collapse buttons are on the HUD. Pause offers master/SFX volume, mute, camera shake, and Economy/Balanced graphics. Economy disables sun shadows, MSAA and cloud meshes; Balanced enables them. No volumetric lighting or real-time GI. Focus loss releases steering inputs. Camera selection never changes either vehicle's control mode.

## Configuration and physics

`assets/default_mission.tres` is an editable MissionConfig resource. Defaults: A **(900, 0, 60)**, B **(3500, 0, -60)**; deck tops **Y=2 m**. Targets use the deck method, including deck height. Positions are fixed for the entire flight. The launch mount top is Y=5 m. Separation is at 220 m/s upward speed (or configured altitude/fuel safety condition); ship cutoff targets an 18 km vacuum-predicted apogee, so drag reduces the actual peak.

Stage dry mass, engine thrust, Isp, drag areas and propellant settings are exported in vehicle scenes and `flight_controller.gd`. Stack fuel is 1,150,000 kg, of which 300,000 kg belongs to the upper stage. Only remaining booster fuel transfers at separation. Booster recovery uses an 18 MN cluster configured by staging; ship uses 13 MN. Guidance tuning is in `recovery_guidance.gd`; per-stage wrappers preserve independent phase, target, timer, fuel and result. The ship protects 100,000 kg during ascent. Physical fuel consumption is thrust/(Isp × standard gravity), plus metered attitude-control consumption; mass follows remaining propellant. Engines have finite throttle slew.

Godot integrates rigid bodies with altitude-dependent gravity and orientation-dependent drag. Engine thrust acts through the engine offset with a bounded 8° gimbal for pitch/yaw control (no roll torque, no extra fuel). Aerodynamic surfaces (budget 60 MNm at 10 kPa, scaled by dynamic pressure) and RCS (10 MNm, at most 15 kg/s propellant) have separate bounded torque budgets. Vehicle mass distribution is modelled as a dry cylinder plus aft-filled propellant columns, so rigid-body inertia follows that distribution and updates as fuel drains. Default engine gravity and damping are disabled to avoid duplicate forces. Staging inherits rigid-body point velocities about the current stack centre of mass, applies equal/opposite separation momentum, and suppresses collisions only between the separating pair for three seconds. Guidance requests bounded torque and throttle, never flight transforms or destination teleports. Belly descent is broadside drag followed by an upright flip and powered interception. Landing guidance uses current mass, velocity and thrust; contact classification retains pre-impact velocity.

These are **fictional game adaptations**: deep cluster throttling, strong bounded attitude assistance, game-scale gimbal/aero/RCS torque budgets, deployable visual landing supports, generous fixed offshore decks and securing a safely landed vehicle. Not an engineering-grade Starship simulator. Surface geometry is low-poly; panel seams and heat-shield detail use one shader rather than tile objects. Procedural sounds require no external licenses.

## Coordinates and atmosphere

One metre per unit; +Y is altitude above sea level, +X points offshore. Both vehicles, platforms, cameras and telemetry share a single local frame. The nominal trajectory stays within about 20 km altitude and a few km horizontally; standard single-precision Godot is adequate at this scale. **No origin shifts or distant-stage freezing are used.** Guidance rejects targets beyond 20 km error. Before extending to orbital distances, introduce a shared double-precision mission datum and coordinated origin shifting for *both* vehicles and fixed targets, with regression tests. A distant sky is separate from local collision geometry.

Density/pressure decay exponentially with a 7.5 km scale height; gravity follows inverse-square distance from a 6,371 km Earth radius. Troposphere/stratosphere boundaries are approximately 12/50 km. Sky shading changes continuously, with stars in distant direction coordinates and a fixed Sun. Lower-atmosphere cloud meshes are optional. The default mission reaches the stratosphere, not space. Heating telemetry uses density and speed; slow flight does not trigger a forced plasma show.

## Verification

- `godot --headless --path . --fixed-fps 60 --disable-render-loop --script tests/regression.gd`: three complete missions from reset, independent stage recoveries, fuel conservation, stable contact, engine shutdown, pause, camera switching/offscreen guidance, brief manual handback, focus clearing, fuel-starved and unreachable targets. Writes `docs/regression_results.json`.
- `godot --headless --path . --fixed-fps 60 --script tests/contracts.gd`: actual wrong-platform/crash/ocean contacts, atmosphere boundary continuity, named keys and graphics workload switches.
- `godot --headless --path . --fixed-fps 60 --script tests/edge_contracts.gd`: attitude error at inversion and near-inversion, small-angle accuracy, mass/inertia sanity per vehicle, touchdown threshold flags.
- `godot --headless --path . --fixed-fps 60 --script tests/camera_checks.gd`: camera mode cycling, above-ground orbit clamp, smooth roll near vertical, frame-rate-independent smoothing, view switching.
- `godot --headless --path . --fixed-fps 60 --script tests/world_checks.gd`: atmosphere density/pressure/sky continuity at 12/50 km, heating ramp continuity, gravity, platform deck targets, config defaults, launch-site reset.
- `godot --headless --path . --fixed-fps 60 --script tests/staging_checks.gd`: fuel split, point-velocity inheritance, separation momentum, 3 s collision-suppression restore, once-only staging, reset.
- `godot --headless --path . --fixed-fps 60 --script tests/visual_checks.gd`: visual node attachment, particle caps and emitter state, leg visuals follow physical extension, scenery node counts stable.
- `godot --headless --path . --fixed-fps 60 --disable-render-loop --script tests/scenario_sweep.gd`: 21 bounded recovery scenarios (tilt ±10°, angular rates ±0.2 rad/s, inverted ship flips, low fuel and starvation, thrust ±10%, 45° saturation, 60 vs 120 Hz).
- `godot --headless --path . --script test_inertia.gd`: prints and checks inverse inertia for the stack.
- `godot --path . --disable-render-loop --script tests/native_mission.gd`: rendered complete mission, native screenshots and `docs/native_results.json`. This explicitly draws the native OpenGL viewport so an obscured macOS window cannot suppress capture. It measures forced viewport draw rate, not interactive desktop responsiveness or a hardware-independent guarantee.
- `godot --path . --script tests/visual_capture.gd`: short title/launch visual capture.

The headless checks above were run on Linux with the official Godot 4.7.2 headless binary (16 December 2026). See `docs/FINAL_VERIFICATION.md` and `docs/WORK_STATUS.md` for the recorded results.

Historical native measurement (30 October 2026; not rerun after the December physics changes): forced viewport rendering on Intel UHD 617 reached **69.49 FPS average**, 43.48 FPS at the 10th percentile of per-frame FPS, Economy at 1280 × 720 over 245.8 seconds; includes screenshot stalls and brief concurrent validation. Both native recoveries passed then. Headless successes alone do not prove native presentation. A human playthrough remains useful to check the current build: audio balance, prolonged manual maneuvers, mouse-camera feel and comfort at larger window sizes.

## Export and limitations

Matching export templates were not present during inspection. In Godot, choose **Editor → Manage Export Templates**, install the templates matching 4.7.2, then **Project → Export → Add macOS**, choose the Intel/x86_64-compatible architecture and export locally. Signing/notarization is needed for normal distribution; this project does not contain signing credentials. The source project runs without export templates.

The terrain and clouds are stylized, not photorealistic; ground collision is deliberately simple around the launch complex. No Earth curvature, orbital mechanics, wind, moving decks, collision-accurate articulated landing legs, multiplayer or solar-system simulation. Automatic handback cannot rescue every manually created trajectory; failures are explicit. Current craft use a bounded 8° engine gimbal model and game-scale aero/RCS torque budgets rather than articulated fin/flap actuation or an engineering-grade TVC model.

Later milestones: tune aerodynamic forces and articulated gear; add a curved Earth and orbital frames; validate orbital insertion/deorbit; then a Moon transfer with multiple gravity fields and, finally, broader solar-system navigation. Keep the dual-recovery regression suite throughout.

For a Finder launch, double-click `Start Game.command`; it uses the installed Godot executable. Native captures in `docs/` are generated from the game's viewport, not artwork mockups. No separate macOS export has been produced.
