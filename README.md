# Coastal Flight / 01

Native Godot 4.7.2 / GDScript, OpenGL Compatibility renderer, 1280 × 720. Open `project.godot` in Godot and press **F6 on scenes/main.tscn** or **F5**, then **Start Game**, choose a world name and control mode, and enter the space center. Press **Enter / Start Countdown** when ready. From this folder: `godot --path .`.

OpenGL is the default for editor, command-line and Finder launches. A short “Preparing launch effects…” screen prepares the HUD, exhaust, deluge and speech before the title screen accepts launch input; mission time and fuel remain unchanged. Mobile/Vulkan caused GPU fence timeouts and device-loss crashes on this Intel UHD 617 Mac. The existing altitude-driven sky works with OpenGL; the evaluated Zylann depth-based atmosphere addon is not installed and requires RenderingDevice. Open-source reuse candidates and constraints: `docs/OPEN_SOURCE_REUSE.md`.

The default mission launches, separates, recovers the booster on A, and returns the ship from suborbital spaceflight to B. Both stages keep simulating when offscreen. A mission takes about ten minutes. Success requires both assigned decks, safe impact speeds and attitude, and 0.75 seconds of stable physical contact. Confirmed vehicles are secured in place without repositioning.

## Controls

| Input | Action |
|---|---|
| Enter | World setup from title / start countdown at the pad |
| V / C | Select stage / cycle chase, orbit, tower, platform A/B, cinematic |
| G | Toggle automatic/manual ship control; booster recovery stays automatic |
| Space / X | Manual engine toggle / cut |
| J | Separate the manual stack after engine cutoff |
| Up / Down | Manual throttle in 5% increments |
| W/S, A/D, Q/E | Pitch, perpendicular tilt, axial rotation |
| T | Manual attitude assistance |
| O | Solar Atlas / return to flight (Esc also returns) |
| R / Escape | Full reset and launch / pause |
| Drag / wheel | Orbit / zoom in orbit camera |

Controls and telemetry-collapse buttons are on the HUD. Settings are available from the title and pause menus, with saved FPS limits, separate master/engine/effects/voice volumes, mute, camera shake, Economy/Balanced graphics and English/Swedish front-end menus. Flight telemetry and announcements remain English. Economy disables sun shadows and MSAA; Balanced enables them. Clouds remain visible in both modes. No volumetric lighting or real-time GI. Focus loss releases steering inputs. Camera selection never changes either vehicle's control mode.

Press **G** for manual flight, then hold **W/S**, **A/D** or **Q/E** to rotate the vehicle. With attitude assistance enabled (**T**), full stick targets about 17 degrees/second and releasing the keys brakes rotation; with assistance disabled, rotation persists after release. Powered steering uses engine gimbals; unpowered steering uses the same simplified attitude assistance model as autopilot, scaled to the vehicle's actual inertia and charged attitude-control fuel. The nozzle and plume follow the applied thrust direction. The launch clamps hold the rocket until liftoff.

Press **G** again to return the selected vehicle to autopilot from its current attitude and velocity. It can right a sideways or inverted vehicle when altitude, fuel and braking distance permit. This is a recovery attempt, not a guaranteed rescue from every location or trajectory; a completed crash or landing requires **R** to reset.

## Solar Atlas and flight presentation

Use **O** or the title-screen **Solar Atlas** button. Explore the Sun, eight mapped planets and fourteen selectable major moons; drag to orbit, scroll to zoom or pick a planet. **System Overview** shows planetary paths and an instanced asteroid belt. Time controls advance JPL approximate planetary positions independently of the paused mission. Earth has cloud/night layers; Saturn has rings. Change **Orbit Lab** altitude to compare ideal circular/escape speeds and orbital periods. Return restores the mission's previous pause and audio state.

Distances and sizes are compressed separately. Moon orbits and most moon surfaces are illustrative; the atlas is an exploration mode, not seamless interplanetary rocket travel. JPL's planetary fit is restricted to 1800–2050. Sources, license notices and follow-on physics references: [SOLAR_UPGRADE_REFERENCES.md](docs/SOLAR_UPGRADE_REFERENCES.md), [asset credits](assets/THIRD_PARTY.md).

The engine now uses a crossfaded NASA STS-131 launch recording with restrained throttle pitch and smooth level changes. Dynamic pressure drives a separate buffet sound and subtle shake; transonic flow produces a vapor cone, while supersonic nose-on flight produces a refractive compression shell. High-Q telemetry turns amber; the Max Q callout occurs after the measured pressure peak falls. Condensation assumes moisture and the shells are visual approximations, not CFD. The ship has an ogive nose, swept flaps, thermal tiles, hull details and six engine bells.

## Configuration and physics

`assets/default_mission.tres` is an editable MissionConfig resource. Defaults: A **(900, 0, 60)**, B **(3500, 0, -60)**; deck tops **Y=2 m**. Targets use the deck method, including deck height. Positions are fixed for the entire flight. The launch mount top is Y=5 m. Separation is at 220 m/s upward speed (or configured altitude/fuel safety condition); ship cutoff targets an 135 km predicted apogee vacuum-predicted apogee, so drag reduces the actual peak.

Stage dry mass, engine thrust, Isp, drag areas and propellant settings are exported in vehicle scenes and `flight_controller.gd`. Stack fuel is 1,150,000 kg: 650,000 kg booster and 500,000 kg isolated upper-stage methalox. Both use CH4/LOX at an illustrative 3.6 oxidizer/fuel mass ratio. The HUD shows each stage and component separately. Only remaining booster fuel transfers at separation. Booster recovery uses an 18 MN cluster configured by staging; ship uses 13 MN. Guidance tuning is in `recovery_guidance.gd`; per-stage wrappers preserve independent phase, target, timer, fuel and result. The ship protects 90,000 kg during ascent and uses an illustrative 375 s upper-stage Isp. Physical fuel consumption is thrust/(Isp × standard gravity), plus metered attitude-control consumption; mass follows remaining propellant. Engines have finite throttle slew.

Godot integrates rigid bodies with gimbaled thrust with explicit engine-offset torque, altitude-dependent gravity and orientation-dependent drag. Default engine gravity and damping are disabled to avoid duplicate forces. Staging inherits rigid-body point velocities about the current stack centre of mass, applies equal/opposite separation momentum, and suppresses collisions only between the separating pair for three seconds. Guidance requests bounded angular acceleration and throttle, converts acceleration through Jolt's current world-space inertia tensor, and never writes flight transforms or destination teleports. Near the deck it holds altitude until lateral interception is safe; success requires extended supports and stable contact. Belly descent is broadside drag followed by an upright flip and powered interception. Landing guidance uses current mass, velocity and thrust; contact classification retains pre-impact velocity.

These are **fictional game adaptations**: deep cluster throttling, strong bounded attitude assistance, deployable visual landing supports, generous fixed offshore decks and securing a safely landed vehicle. Not an engineering-grade Starship simulator. Surface geometry is low-poly; welds, heat-shield tiles, grid-fin perforations and deck markings use shaders rather than individual detail objects. Ocean shading includes filtered animated normals, coastal foam and shallow-water tint; shared instanced tower beams and connected procedural dunes keep scene cost bounded. Procedural sounds require no external licenses.

## Coordinates and atmosphere

One metre per unit; +Y is altitude above sea level, +X points offshore. Both vehicles, platforms, cameras and telemetry share a single local frame. The nominal trajectory stays within about 20 km altitude and a few km horizontally; standard single-precision Godot is adequate at this scale. **No origin shifts or distant-stage freezing are used.** Guidance rejects targets beyond 20 km error. Before extending to orbital distances, introduce a shared double-precision mission datum and coordinated origin shifting for *both* vehicles and fixed targets, with regression tests. A distant sky is separate from local collision geometry.

Density and pressure follow dry-air standard-atmosphere lapse layers through roughly 86 km geometric altitude, using geopotential height and the ideal-gas relation. A continuous isothermal extension above that is a game approximation; local Mach there is only indicative. Gravity follows inverse-square distance from a 6,371 km Earth radius. Artistic sky transitions are approximately 12/50 km, with stars in distant direction coordinates and a fixed Sun. Lower-atmosphere cloud meshes are optional. The default mission reaches roughly 142 km. Heating telemetry uses density and speed; slow flight does not trigger a forced plasma show.

## Verification

- `godot --headless --path . --fixed-fps 60 --disable-render-loop --script tests/regression.gd`: three complete missions from reset, independent stage recoveries, fuel conservation, stable contact, engine shutdown, pause, camera switching/offscreen guidance, brief manual handback, focus clearing, fuel-starved and unreachable targets. Writes `docs/regression_results.json`.
- `godot --headless --path . --fixed-fps 60 --disable-render-loop --script tests/manual_attitude.gd`: 18 powered/unpowered steering cases across all three vehicles and axes; SAS braking/coasting; 12 sideways/inverted G handbacks at 30/60/120 Hz from 4 km altitude. Writes `docs/validation/manual-attitude.json`.
- `godot --path . --disable-render-loop --script tests/manual_native.gd`: real-time native powered pitch and release braking, with a rendered capture. Writes `docs/validation/manual-native.json` and `.png`; this is a controlled steering fixture, not a complete mission.
- `godot --headless --path . --fixed-fps 60 --disable-render-loop --script tests/solar_upgrade.gd`: Kepler residuals, planetary bounds/reference position, orbital speed, aerodynamic regimes, atlas selection/time/pause/audio restoration and engine/buffet mute behavior.
- `godot --path . --fixed-fps 60 --disable-render-loop --script tests/solar_capture.gd`: native title, condensation/compression and planet/overview presentation fixtures in `docs/validation/solar-*.png`.
- `godot --headless --path . --fixed-fps 120 --script tests/contracts.gd`: torque/fuel bounds, attitude/focus handling, deployed-gear requirements, wrong-platform/crash/ocean contacts, atmosphere continuity, keys and graphics switches.
- `godot --headless --path . --fixed-fps 120 --disable-render-loop --script tests/recovery_envelope.gd`: six varied descent starts across 30/60/120 Hz, +/-10% propellant and -10%/+5% thrust; writes `docs/recovery_envelope_results.json`.
- `godot --headless --path . --fixed-fps 120 --disable-render-loop --script tests/staging_lifecycle.gd`: restart/destroy during pending separation cleanup; catches freed timer captures.
- `godot --path . --disable-render-loop --script tests/native_mission.gd`: rendered complete mission, native screenshots and `docs/native_results.json`. This explicitly draws the native OpenGL viewport so an obscured macOS window cannot suppress capture. It measures forced viewport draw rate, not interactive desktop responsiveness or a hardware-independent guarantee.
- `godot --path . --script tests/visual_capture.gd`: short title/launch visual capture.
- `godot --path . --disable-render-loop --script tests/launch_stability.gd`: two real-time native launches including reset, with countdown/ascent maximum frame intervals in `docs/validation/launch-stability.json`. Run without `--fixed-fps` and without competing benchmarks.

Previous refinement-build native forced viewport rendering on Intel UHD 617: **61.98 FPS average**, 47.62 FPS at the 10th percentile of per-frame FPS, Economy at 1280 × 720 over 248.5 seconds; includes screenshot stalls and concurrent headless validation. This is a new rendering workload, not a controlled before/after benchmark. Both native recoveries passed on that earlier build. The spaceflight build has separate headless mission and native thermal/render validation; its full-flight performance has not been rebenchmarked. See `docs/WORK_STATUS.md` for the current verification state. Headless successes alone do not prove native presentation. A human playthrough remains useful for audio balance, prolonged manual maneuvers, mouse-camera feel and comfort at larger window sizes.

## Export and limitations

Matching export templates were not present during inspection. In Godot, choose **Editor → Manage Export Templates**, install the templates matching 4.7.2, then **Project → Export → Add macOS**, choose the Intel/x86_64-compatible architecture and export locally. Signing/notarization is needed for normal distribution; this project does not contain signing credentials. The source project runs without export templates.

The terrain and clouds are stylized, not photorealistic; ground collision is deliberately simple around the launch complex. The coastal mission still uses a local flat frame and suborbital guidance. The Earth orbit expedition profile below uses a separate shared inertial datum and a local landing handoff. It has no wind, moving decks, collision-accurate articulated landing legs, multiplayer or landable solar-system campaign. Automatic handback cannot rescue every manually created trajectory; failures are explicit. Engine gimbals have bounded angle, servo slew and thrust-vector reaction, with residual simplified stability assistance. Detailed aerodynamic actuator allocation remains unfinished. Thermal/plume models are game approximations, not CFD or an engineering-grade TPS model.

Later milestones: tune aerodynamic forces and articulated gear; add a curved Earth and orbital frames; validate orbital insertion/deorbit; then a Moon transfer with multiple gravity fields and, finally, broader solar-system navigation. Keep the dual-recovery regression suite throughout.

For a Finder launch, double-click `Start Game.command`; it uses the installed Godot executable. Native captures in `docs/` are generated from the game's viewport, not artwork mockups. No separate macOS export has been produced.

## Spaceflight and reentry update

The normal two-stage mission now targets a 135 km predicted apogee; the validated trajectory peaks near 142 km and takes about 10 minutes. Camera range, altitude-dependent haze, atmospheric layer labels and a large distant terrain/ocean backdrop support the higher flight. Jolt's speed limit is explicitly 12 km/s instead of its 500 m/s default.

The title screen also offers **Reentry Lab**: a destructive 7.5 km/s vertical thermal test at 90 km, running at half speed. This is not an orbital trajectory or a landing challenge. Observe plasma, heat glow and persistent plate darkening; press R to return to the normal mission. Slower suborbital flight does not receive a forced orbital plasma effect. Steel darkening is a procedural appearance driven by accumulated thermal exposure, not material ablation.

System speech announces countdown, liftoff, separation, belly flop, flip/burn and touchdown. Pause offers a Flight announcer toggle; mute also stops speech. An installed English system voice is required and was detected on this Mac.

Additional checks: `tests/space_systems.gd` checks fuel isolation, gimbal limits, engine speed cap and thermal persistence; `tests/thermal_flight.gd` runs a real destructive entry and reset; `tests/thermal_native.gd` captures actual plasma and heat-damaged material from that flight. `tests/space_capture.gd` is a synthetic material/sky preview fixture and must not be used as trajectory evidence. Current evidence and limits: `docs/SPACE_FLIGHT_2026-10-31.md`.

## GitHub research integration

[14 reviewed GitHub references, licenses and integration roadmap](docs/GITHUB_REFERENCES.md), with [pinned revisions](docs/references/github_manifest.json). RocketPy's atmosphere relationships informed the layered air model; its MIT notice is retained. The HUD now shows temperature-based Mach, current/peak dynamic pressure, current TWR, ideal remaining stage delta-v and a vertical vacuum coast-top estimate. Hover tooltips explain the estimates. Isolated upper-stage fuel cannot contribute to stack delta-v; the displayed ideal value includes landing reserve and excludes losses. Peak Q covers the current body's lifetime. These instruments do not command guidance.

`godot --headless --path . --fixed-fps 120 --script tests/atmosphere_instruments.gd` verifies tabulated atmosphere values, continuity, high-altitude decay, independent instrument cases and live HUD fuel isolation. Integration validation logs are `docs/validation/github-*.log`. After repeated native Mobile/Vulkan crashes on this Intel Mac, OpenGL became the project default; launch stability evidence is in `docs/validation/launch-stability.*`.


## Worlds, fleet and individual engines

**Start Game** opens Sol/default world setup. Choose automatic or manual flight; entering the space center leaves the stack on its clamps until you start the countdown. The tower has a physical countdown display. In manual flight, cut engines with X and separate with J. The upper stage remains manual, while the booster recovers automatically; after booster touchdown its camera hands back to the ship.

The HUD starts with basic altitude, speed, throttle and fuel; **Advanced telemetry** reveals pressure, Mach, tank components, TWR and delta-v. **Recovery / engines** changes the right panel. The 33 engine buttons isolate actual stack/booster thrust, fuel flow and instanced plumes; the ship has six. Inner 13 booster and three ship nozzles gimbal; outer bells/plumes stay fixed. Off-center shutdown creates a physical moment. Ratings and deep throttling remain game adaptations; 33 visual engines do not certify real Raptor performance. High Q prompts a throttle reduction.

Pause offers a new launch that clears the fleet, or one retaining separated vehicles. **Fleet** distinguishes View only from Take control and can delete a landed/crashed craft to clear its collider. An unseparated stack cannot be retained as an independent launch. The landing decks retain their physical occupancy; preserving a craft is not a guarantee of a collision-free next recovery.

Named worlds save atomically under Godot's `user://worlds/`, on pause, return to menu, window close and every 30 simulated seconds. Resume uses the same world name in setup. Saves contain the current local fleet, mass/fuel, position/velocity/quaternion, guidance progress, engine isolation and thermal state. Creating a world with an existing save name is refused. Settings live separately in `user://player_settings.cfg`. The training fixture is unsaved; the Earth orbit expedition saves its shared epoch, frame, global craft and local landing state.

## Orbital operations — separate playable fixture

Choose **Orbital Operations / Seeded LEO** from the menu. Two independently propagated spacecraft start in an explicitly seeded 200 km Earth orbit. This does **not** demonstrate launch insertion or connect the coastal flight to orbit. Position and velocity use double scalars in an inertial SI frame; render subtraction occurs before conversion to float vectors. Earth/clouds use the existing credited maps.

- W/S adjust main throttle; Space toggles it and X cuts it. Arrows rotate pitch/yaw, Q/E roll. I/K, J/L and U/O translate using RCS in body axes. This differs from the coastal flight bindings shown in its controls panel.
- G enables a limited **proximity** pilot from the nearby training target; this is not a general orbit-matching or interplanetary autopilot. H opens belly hatches; a nearby target opens its matching hatches. Capture requires aligned, open ports, low angular rates, less than 0.15 m/s relative speed and less than 0.6 m port gap. Hull overlap fails explicitly.
- Once docked, receive/send/stop fuel transfer, respecting both tank capacities. Undocking applies equal/opposite release momentum and inhibits immediate recapture. The constraint is a simplified non-spinning fixture, not a full articulated magnetic/contact model.
- 1/10/100/1000× warp uses universal-variable two-body coasting. Burns, RCS, rotation, proximity and atmospheric-intercept paths prevent warp; a predicted close encounter stops it. The fixture has no reentry/landing implementation; leaving its orbital envelope requires a reset.
- View other craft changes the camera without granting flight control; Take control enables inputs. Planet view shows actual and target orbit paths. Escape returns to the previous mission/pause state.

The campaign systems are implemented and undergoing integrated validation. A single continuous, fully fueled pad → Mars → Earth acceptance run remains **unfinished**. Requirements and dependency order are preserved in [CAMPAIGN_SPEC.md](docs/CAMPAIGN_SPEC.md) and [WORK_STATUS.md](docs/WORK_STATUS.md).

Additional verification:

- `tests/mission_frontend.gd`: world setup, manual cutoff/separation, 33-engine thrust/fuel, ownership, settings round trip.
- `tests/fleet_world.gd` and `tests/fleet_resume_flight.gd`: save/load, retained launches, view/control, terminal deletion, malformed-save rejection and a full dual recovery after restoring an in-flight save.
- `tests/mission_frontend_native.gd`: rendered title/settings/setup/pad/ignition/ascent/Fleet/pause/return captures.
- `tests/orbital_mechanics.gd`: energy/angular momentum, circular/eccentric/escape/reverse/long coasts, Mars gravity, render precision and 12 offline poliastro comparison cases. `python3 tools/orbit_reference.py` regenerates the comparison JSON using the inspected MIT reference, with no installed Python packages.
- `tests/orbital_operations.gd`: autonomous proximity docking, fuel transfer bounds/conservation, undock, capture rejection, collisions, fuel-starved attitude coasting and encounter warp gates.
- `tests/orbital_view.gd`: headless integration or native orbital view/docking captures and pause restoration.
- `tests/orbital_ascent.gd`: the **numerical ascent model**, now also used by the Earth expedition, using an explicitly larger 3.4 Mt booster / 1.2 Mt upper-stage configuration, 74.25/15 MN thrust, central gravity, rotating atmosphere/drag, fuel/reserves and conserved separation impulse. It reaches approximately 200 km LEO. `tests/earth_campaign.gd` verifies its playable integration, global booster entry/local recovery and save/load. The coastal profile keeps its original configuration.


## Earth–Mars expedition

In **Start Game → Mission**, choose **Earth orbit expedition / 200 km LEO**. Enter the existing space center and start the countdown. This profile carries 3.4 Mt booster / 1.2 Mt upper-stage propellant and uses 74.25/15 MN thrust. It flies from the pad into central-gravity flight, separates, inserts into a real Earth orbit and recovers the booster downrange. The ship's orbital view uses that same spacecraft state; it creates no seeded tanker or fabricated orbital velocity. Both stages continue simulating while offscreen. Near the ground, booster state is converted into the existing Jolt landing controller and physical deck contact.

The global flight uses double scalar positions/velocities, a shared epoch and an Earth-fixed `SurfaceFrame` adapter. Ascent and atmospheric booster entry currently use rate-assisted attitude and simplified drag; the global attitude model is not a complete torque/actuator simulation. Local Jolt recovery keeps the existing gimbal/rigid-body/contact model. Frame changes move the shared world and retained local bodies together; inertial orbital states remain unchanged. Saving uses full JSON precision, validates campaign data before replacement, and restores the frame before local bodies. Global proxies and their old landing guidance remain disabled to prevent duplicate gravity, thrust or fuel integration.

The pause menu's **Orbital flight view** returns to the flown upper stage; Escape returns to local booster view. A retained launch waits until the prior booster has entered the local recovery frame. Delete an old landed booster through Fleet to clear the same recovery deck for a later launch. Multiple launched ships coast independently and their fuel is retained. Automatic rendezvous performs finite plane matching, phasing, proximity approach and magnetic docking. Fuel transfer conserves mass; undocking preserves a saved recapture cooldown. Manual RCS and guidance remain available.

**Plan Mars Transfer** in the campaign orbital view searches approximate departure windows and shows transit time, Earth injection, powered Mars orbit capture and ideal fuel needs including a 100 t landing reserve. It uses double-precision JPL-fit planetary states and a zero-revolution Lambert solver, independently checked against the retained MIT poliastro reference and by propagation to the moving Mars endpoint. Confirming the plan starts finite departure, interplanetary corrections, sphere-of-influence transitions and powered capture. Earth return uses the same planner. Time warp stops for burns and encounter boundaries. Departure requires actual propellant; the planner never refills a ship.

Checks added in this continuation: `tests/surface_frame.gd`, `tests/earth_campaign.gd` (add `-- --repeat` for two retained real launches), `tests/earth_campaign_native.gd`, `tests/lambert.gd` and `tests/solar_navigation.gd`. Captures are `docs/validation/expedition-*.png`. Native captures use accelerated fixed physics plus selected forced draws; they do not measure interactive frame rate.

Mars landing scans procedural terrain for slope and clearance, flies atmospheric entry and a propulsive approach, then uses Jolt for touchdown. The hatch and rail deploy a six-wheel electric rover. An optional carried plant consumes finite water and solar energy to produce methane/oxygen; it tracks storage, battery, production and ship transfer. Secure the rover before surface time warp. Ramp retraction precedes a metered Mars ascent. A full surface tank reaches low Mars orbit with roughly 320 t remaining; returning to Earth requires additional orbital tanker fuel. Payloads are single-use inventory and do not regenerate on relanding.

Earth return searches for land overflight using the Earth texture, preserves heating/scorch state and completes a physical landing. Terrain is procedural rather than registered elevation data. Global entry and ascent use assisted attitude, approximate aerodynamics and patched-conic navigation; they are not engineering-grade 6DOF flight prediction. Local terrain scan is a simulated clearance camera, not computer vision. Bases remain associated with their owning ship; deleting that ship also deletes its outposts.

Validation covers actual retained Earth launches/docking, Earth–Mars and Mars–Earth finite navigation, physical landings, rover/ISRU/ascent, inclined Mars rendezvous, thermal persistence and save/resume. Interplanetary tests currently use explicit orbital fuel fixtures; these do not prove delivery of all required tankers. The repeated actual-launch tanker test and continuous full-journey acceptance remain in progress. See [WORK_STATUS.md](docs/WORK_STATUS.md) for current evidence and limitations.
