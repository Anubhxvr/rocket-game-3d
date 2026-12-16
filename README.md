# Starship Flight Simulator (Coastal Flight / 01)

A KSP-style two-stage rocket game in Godot 4.7.2 / GDScript (Compatibility renderer, 1280 × 720). Build a rocket, pick a world and mission, launch, separate, and land the booster and the ship on their platforms.

## Play in a browser

**Public link (phone or laptop):** https://starship-flight-simulation-zgstmn-preview.freebuff.site

- Rotate your phone to landscape. The page shows a "Rotate your phone" hint in portrait.
- On a phone, large touch buttons appear during flight. On a laptop, use the keyboard (see Controls).
- Progress (XP, rank, completed missions, selected mission and rocket, saved designs) stays in the browser storage on that device.
- The production URL (`https://starship-flight-simulation-zgstmn.freebuff.site`) is not deployed yet.

**Run from source:** open `project.godot` in Godot and press **F6 on `scenes/main.tscn`** or **F5**, or run `godot --path .` from this folder. On macOS, `Start Game.command` launches the source project with the installed Godot.

## What is in the game

- **9 worlds** — Mercury, Venus, Earth, Moon, Mars, Jupiter, Saturn, Uranus and Neptune. Each has its own gravity, atmosphere (or vacuum), sky, ground, ocean, lighting and launch site.
- **12 missions** — Earth: Coastal Flight / 01 (default), Orbital Express, Heavy Haul. Moon: Lunar Touchdown, Lunar High Hop. One each for Mercury, Venus, Mars, Jupiter, Saturn, Uranus and Neptune. Rewards are 100–600 XP.
- **Mission Control** — a solar-system map with mission cards, planet facts, a rocket compatibility line (TWR at that world) and buttons to build a rocket or launch the selected mission.
- **Launch check** — a rocket with TWR below 1.00 on the selected world cannot launch. The title screen and Mission Control show a red message with the rocket name, TWR, world and the next step (choose or build a rocket with TWR 1.00 or more). TWR 1.00 or more is allowed; below the recommended value still only warns.
- **Rocket Builder** — 30 parts in 7 categories (booster engine, booster tank, ship engine, ship tank, nose, fins, livery). Live stats: wet/dry mass, thrust, TWR at the selected world, delta-v and height. Warnings show when a rocket cannot lift off or is weak for that world. Designs save to `user://rockets.cfg`.
- **5 presets** — Coastal Standard, Lunar Scout, Interplanetary Heavy, Cargo Hauler and Titan Ultra.
- **Profile** — XP, rank (starts at Cadet), completed missions and stamps, best results, selected mission and rocket. Stored in `user://pilot_profile.cfg` (IndexedDB in web builds). A page reload restores the selection.
- **Touch controls** — 15 on-screen buttons during flight in web builds.
- **Graphics pass** — new exhaust, ocean and atmosphere shaders, planet-themed launch sites and platforms, world detail and vehicle visuals. Economy mode still disables sun shadows, MSAA and cloud meshes; Balanced enables them.

**Scope note:** "Fly to every planet" means you pick a world and mission in Mission Control and launch from that world's local launch site with your rocket. Each mission ends with two platform recoveries on that world. There is no orbital transfer flight between planets and no orbital mechanics; worlds are game-scale local scenes, not a full solar-system simulation.

## Controls

### Menus

| Input | Action |
|---|---|
| Enter | Start the selected mission (title screen) |
| M / B | Open Mission Control / Rocket Builder (title screen) |
| Click / tap | Buttons, planet map, mission cards, parts list and presets |
| Escape | Back out of Mission Control, builder, controls or pause menu |

### Flight

| Input | Action |
|---|---|
| Enter | Launch automatic mission |
| V / C | Switch viewed vehicle after separation / cycle camera: Chase, Orbit, Tower, Platform A, Platform B, Cinematic |
| G | Toggle automatic / manual control of the selected stage |
| Space / X | Manual engine toggle / cut |
| Up / Down | Manual throttle in 5% steps |
| W/S, A/D, Q/E | Pitch, yaw, roll |
| T | Toggle SAS manual attitude assist |
| R / Escape | Restart mission / pause menu |
| Drag / wheel | Orbit / zoom in orbit camera |

Title screen: "Start Mission", "Mission Control", "Rocket Builder", "Controls & Keybindings", and an optional "Start with cinematic camera" checkbox. Results screen: "Fly Again [R]", "Mission Control", "Title".

### Touch buttons (web builds, during flight)

| Group | Buttons |
|---|---|
| Steering | ROLL L / ROLL R, PITCH UP / PITCH DN, YAW L / YAW R |
| Engine | THR + / THR −, ENGINE |
| Actions | CAMERA, VEHICLE, AUTOPILOT, SAS, PAUSE, RESTART |

Touch buttons call the same game logic as the keyboard. HUD "Controls" and "Telemetry" collapse buttons still work. Pause offers master/SFX volume, mute, camera shake, and Economy/Balanced graphics. Focus loss releases steering inputs.

## Mission rules and physics

The default Earth mission is `earth_coastal_01` from `scripts/mission_catalog.gd`; `assets/default_mission.tres` still holds the MissionConfig resource. Earth defaults: Platform A **(900, 0, 60)**, Platform B **(3500, 0, -60)**, deck tops **Y = 2 m**, launch mount top Y = 5 m, separation at 220 m/s upward speed, ship cutoff targets an 18 km vacuum-predicted apogee, mission time about 234 s. Success requires both assigned decks, safe impact speeds and attitude, and 0.75 s of stable physical contact. Confirmed vehicles are secured in place without repositioning. Each planet and mission overrides apogee, separation speed, platforms, fuel and timeouts (see `scripts/planet_catalog.gd` and `scripts/mission_catalog.gd`).

Stage dry mass, thrust, Isp, drag areas and propellant come from the selected rocket design when a mission starts; with no design selected, the Coastal Standard preset matches the original Earth baseline (stack dry 300,000 kg = booster 200,000 + ship 100,000; booster propellant 850,000 kg; ship propellant 300,000 kg; booster thrust 18 MN; ship thrust 13 MN; stack thrust 22.5 MN; Isp 330 s; stack height 120 m; booster 70 m; ship 50 m). Only remaining booster fuel transfers at separation. Mass distribution is a dry cylinder plus aft-filled propellant columns; rigid-body inertia follows that distribution and updates as fuel drains. Guidance is in `recovery_guidance.gd`, tuned per mission; per-stage wrappers keep independent phase, target, timer, fuel and result. The ship protects 100,000 kg of fuel for ascent cutoff while that reserve fits the current mission. Physical fuel use is thrust/(Isp × standard gravity) plus metered attitude-control consumption. Engines have finite throttle slew and a bounded 8° gimbal (no roll torque, no extra fuel). Aero torque budget is 60 MNm at 10 kPa scaled by dynamic pressure; RCS budget is 10 MNm with at most 15 kg/s metered burn. Default gravity and damping are disabled on the rigid bodies to avoid duplicate forces.

These are **fictional game adaptations**: deep cluster throttling, strong bounded attitude assistance, game-scale torque budgets, deployable visual landing supports, generous fixed offshore decks and securing a safely landed vehicle. Not an engineering-grade simulator.

## Worlds, rocket builder, profile

- **Worlds:** `scripts/planet_catalog.gd` holds 9 worlds (surface gravity, radius, density, scale height, pressure, sky/ambient/sun colours, ground/ocean colours, gas-giant flag, difficulty, platforms, apogee, separation speed, fuel, timeout, recommended TWR, XP). `scripts/atmosphere.gd` applies the active world's density, pressure, gravity, sky and heating; Earth behaviour is unchanged from the earlier verification round. Airless worlds have a near-black sky with stars at all altitudes. `scripts/planet_theme.gd` tints the title scene, launch site, platforms, ocean and light.
- **Missions:** `scripts/mission_catalog.gd` holds 12 missions and recommended preset rockets. Recommended rockets passed every mission in automatic flight (see Verification).
- **Rocket Builder:** `scripts/part_catalog.gd` (30 parts, 7 categories), `scripts/rocket_design.gd` (Resource + presets + save/load/delete in `user://rockets.cfg`), `scripts/rocket_builder.gd` + `scenes/rocket_builder.tscn` (UI, 2D preview, live stats and warnings, Save Design, Use Rocket). "Use Rocket" applies and selects the design.
- **Profile:** `scripts/profile.gd` stores XP, rank, mission records, stamps, selected mission and selected rocket in `user://pilot_profile.cfg`.
- **GameManager API:** `select_mission`, `get_selected_mission`, `get_selected_planet`, `set_rocket_design`, `get_rocket_design`, `return_to_menu`, `restore_saved_selection`; existing `start_mission`, `restart_mission`, `toggle_pause` use the selected mission and rocket.

## Verification

Headless checks (Linux, official Godot 4.7.2 binary, 16 December 2026). Run with `--headless --path . --fixed-fps 60 --script tests/<name>.gd`; `regression` and `scenario_sweep` add `--disable-render-loop`; `test_inertia.gd` is at the repo root.

Final round-2 run (16 December 2026) — all 17 checks exit 0, no `SCRIPT ERROR` lines:

- Existing checks still pass: `tests/contracts.gd`, `tests/regression.gd` (three reset missions; both stages `SAFE_TOUCHDOWN`), `tests/edge_contracts.gd`, `tests/camera_checks.gd`, `tests/world_checks.gd` (76 checks), `tests/staging_checks.gd`, `tests/visual_checks.gd`, `tests/scenario_sweep.gd` (21 scenarios), `test_inertia.gd`.
- New checks: `tests/worlds_checks.gd` (1007 checks: 9 worlds, 12 missions, atmosphere profiles, catalogs), `tests/rocket_design_checks.gd` (586 checks: parts, presets, stats, validation, save/load), `tests/profile_checks.gd`, `tests/planet_theme_checks.gd`, `tests/touch_checks.gd` (touch buttons drive the same logic, visibility, focus loss), `tests/builder_checks.gd`, `tests/menu_checks.gd` (Mission Control, planet map, TWR warnings, builder flow, results, and the round-2 launch block on the title screen and Mission Control), `tests/planet_missions_checks.gd` (all 12 missions complete in automatic flight with both stages `SAFE_TOUCHDOWN`; Jupiter must also land with at least 60,000 kg of ship fuel; about 70 s, run separately from a clean profile).
- `tests/native_mission.gd` (rendered complete native mission, `docs/native_results.json`) and `tests/visual_capture.gd` (native title/launch capture) need a display and were not rerun; `docs/native_results.json` remains historical data from 30 October 2026.

See `docs/FINAL_VERIFICATION.md` and `docs/WORK_STATUS.md` for the full result tables and logs. Browser checks on the live public URL (Chromium, 16 December 2026) covered the title, Mission Control, Rocket Builder, Jupiter TWR warning, reload restore, launch with touch controls, and a 844 × 390 phone-landscape title and results screen (`docs/web-dream-*.png`). Round-2 browser checks on the redeployed preview showed the blocked-launch message on Mission Control (Jupiter + Coastal Standard) and on the title screen, with no flight started (`docs/web-round2-*.png`). A human playthrough on a real phone and laptop is still useful for audio balance, touch feel, prolonged manual flight and performance.

## Web export and hosting

The Godot Web preset in `export_presets.cfg` builds a single-threaded Compatibility export into `build/web` (excludes tests, docs, build and site). Because the host rejects files over 25 MiB, `build/site` stores `index.wasm` gzipped as `index.wasm.gz`; `site/worker.js` decompresses it with `DecompressionStream("gzip")` when `/index.wasm` is requested. Exact export, pack and deploy steps are in `docs/WEB_BUILD.md`. The preview site is deployed and public; the production environment is not deployed yet. No native macOS export has been produced (no signing credentials; native export templates are not set up). Web builds use the single-threaded template and work without SharedArrayBuffer headers.

## Limitations and next steps

- No orbital mechanics, interplanetary transfer, curved Earth, wind, moving decks, multiplayer or engineering-grade aerodynamics/actuation. Each planet mission is a local launch-and-recover flight in that world's environment.
- Launching with TWR below 1.00 is blocked with a clear message on the title screen and Mission Control (title Start button, Enter/launch action, Mission Control launch and restart). TWR 1.00 or more is allowed; below the recommended value still only warns.
- Jupiter Cloud Deck with Titan Ultra now lands with about 63.9 t of ship fuel left (about 21% of the 300 t tank) after the mission profile retune (8 km apogee target, 300 m/s separation, closer Platform B). Moon High Hop takes about 880 s of its 1000 s timeout.
- Not verified on real hardware: touch input and performance on a phone, portrait rotation hint, audio balance, mouse camera feel, native rendering after the graphics pass, and Mac performance.
- Later milestones: add real touch and phone testing, deploy production with Anubhav's OK, then consider orbital transfers (needs a shared double-precision datum and origin shifting for both vehicles and targets) and more content.
