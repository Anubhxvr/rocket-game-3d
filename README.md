# Aether Space Program (Coastal Flight / 01)

A KSP-style two-stage rocket game in Godot 4.7.2 / GDScript (1280 × 720). Build a rocket, pick a world and mission, launch, separate, and land the booster and the ship on their platforms. The repo folder and preview URL keep the old `starship-flight-simulation` name; the game title is **Aether Space Program**.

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
- **Title and Mission Control** — one main action per screen: START MISSION is the only bright button on the title; the active planet and active mission are the largest text. Planet facts are collapsed behind a FACTS button to one short line for the active planet. Mission Control has the same active marks, a solar-system map, mission cards, a rocket compatibility line (TWR at that world) and buttons to build a rocket or launch the selected mission.
- **Launch check** — a rocket with TWR below 1.00 on the selected world cannot launch. The title screen and Mission Control show a red message with the rocket name, TWR, world and the next step (choose or build a rocket with TWR 1.00 or more). TWR 1.00 or more is allowed; below the recommended value still only warns.
- **Rocket Builder** — 30 parts in 7 categories (booster engine, booster tank, ship engine, ship tank, nose, fins, livery). Live stats: wet/dry mass, thrust, TWR at the selected world, delta-v and height. Warnings show when a rocket cannot lift off or is weak for that world. Designs save to `user://rockets.cfg`.
- **5 presets** — Coastal Standard, Lunar Scout, Interplanetary Heavy, Cargo Hauler and Titan Ultra.
- **Profile** — XP, rank (starts at Cadet), completed missions and stamps, best results, selected mission and rocket. Stored in `user://pilot_profile.cfg` (IndexedDB in web builds). A page reload restores the selection.
- **Touch controls** — 6 large thumb buttons during flight: lower-left Throttle Up, Throttle Down and Stage (0.35 s hold with a ring), lower-right steering pad, Autopilot and Camera above it, Pause top-right. A small More strip opens a 6-item drawer (Map, Warp, RCS/SAS, Lights, Help, Menu). Main targets are 112×112 units, minimum 88×88 units (44 pt); the layout reads the device safe area and is checked at 1565×720 units (iPhone 17 landscape), 874×390 / 844×390 phone points and 1280×720.
- **HUD, hints, feedback and results** — Simple HUD (objective, big altitude and speed, throttle, stage) or Pro HUD (Flight, Vehicle and Orbit groups, updated only on change), chosen in Pause → Settings and saved. One warning at a time in priority order (crash imminent, out of fuel, off course, low TWR, low fuel), amber then red, blinking at 2 Hz for 3 cycles then steady. First-flight hints (steer, throttle, stage) show one at a time from game state, fade after ~3 s, never pause, and replay from Settings. Short accent beats mark launch, stage separation, touchdown and a blocked launch. The results screen gives success or fail, the cause with numbers, and one exact next step (next mission, a stronger rocket, or retry).
- **Graphics and speed** — three quality presets in `scripts/quality_tier.gd`, all inside the same renderer. **High** is the full look (native default on iPhone and Mac; Mobile renderer: 100% 3D scale, 64×128 ground grid, 4-octave clouds + cirrus, PSSM 2 × 2048 shadows, AgX, glow, MSAA 2x, GPU particles, inner plume cone + shock diamonds, 256 radiance). **Balanced** (web default; web lists Low and Balanced only): 0.75 scale, 32×64 grid, 2-octave clouds, Orthogonal 1024 shadows, Filmic, no glow, CPU particles, 128 radiance, sky reflection. **Low** (default on web): 0.70 scale, 64 radiance, colour ambient, reflection off, plus a cheaper Low-only ground pass. `project.godot` uses the **Mobile** renderer natively (`rendering_method = "mobile"`) and **GL Compatibility** on web (`rendering_method.web = "gl_compatibility"`); "Mobile" is a renderer name, never a quality level. Only the rocket, pad mount and tower cast shadows; no SSR or volumetric fog on any preset. Pause → Settings lists Low/Balanced on web and Low/Balanced/High on native, with one line each and an active mark; changes apply live without restarting the flight. HUD text and redraws run only when values change; the minimap scales to the far platforms.
- **Saves** — one file `user://settings.cfg` (version 1, custom user folder `AetherSpaceProgram`) stores quality, HUD mode, master/music/effects volumes, mute, camera shake and hints seen. Defaults: 80% / 70% / 80%, unmuted, shake on, HUD Simple. Bad or missing keys fall back to defaults; the file is saved on every change and when Pause closes.
- **Place, not a plane** — curved ground/sea mesh (`scripts/curved_ground.gd`, `assets/ground.gdshader`) with exact sphere drop from each world's radius, camera-following snapped ring grid, analytic ocean sky reflection (Fresnel F0 0.02, sun glint, shore foam), and an analytic sphere-intersected cloud layer. Sky (`assets/atmosphere.gdshader`) is keyed by altitude and sun angle: density `exp(-h/H)`, stars fade in as density drops (always visible on airless worlds), 0.5° sun disc with glow and sunset colour, thin bright limb and pale haze band. Launch site sits on the coast with sea on +X and the sun 30° up; launch effects use two particle emitters (pad steam + exhaust dust), one additive plume cone following throttle/gimbal (High adds inner cone and shock diamonds) and one warm nozzle light. Each of the 9 worlds has a `PlanetTheme` resource in `assets/themes/` holding radius, gravity, atmosphere top, scale height and NASA-derived colours; physics reads the same values. Gas giants are cloud-top worlds with no solid surface; airless worlds have black starry skies and no clouds.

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

| Area | Controls |
|---|---|
| Lower left | THR +, THR −, STAGE (hold 0.35 s to separate) |
| Lower right | STEER pad (drag, multi-touch by touch index), AUTOPILOT, CAMERA |
| Top right | PAUSE, MORE |
| More drawer | MAP, WARP (1x/2x/4x), RCS/SAS, LIGHTS, HELP, MENU |

Touch buttons use custom Controls that read the touch index, so two thumbs work together. They call the same game logic as the keyboard; keyboard and mouse still work. Pause offers Resume, Restart, Settings & More (Graphics, Audio: Master/Music/Effects/Mute, HUD Simple/Pro, Camera shake, Replay first-flight hints), View Controls and Mission Control / Quit to Title, plus an FPS and render-stats line. Focus loss releases steering inputs.

## Mission rules and physics

The default Earth mission is `earth_coastal_01` from `scripts/mission_catalog.gd`; `assets/default_mission.tres` still holds the MissionConfig resource. Earth defaults: Platform A **(900, 0, 60)**, Platform B **(45,000, 0, -60)**, deck tops **Y = 2 m**, launch mount top Y = 5 m, separation above **30 km and 900 m/s**, ship cutoff targets a **65 km** vacuum-predicted apogee, mission time about **388 s**. The stack climbs straight up below 1 km, makes a small pitch kick (6–12° per mission) and then follows prograde (gravity turn). It separates only when both the separation altitude and speed are reached. Earth hops (`earth_coastal_01`, `earth_heavy_haul`) stage at 30–40 km and 900–1200 m/s; Earth orbital (`earth_express`) stages at 65–70 km and 1.6–2.0 km/s. After separation the camera and HUD stay on the ship; press V to view the booster. The booster coasts to the top of the arc, does a slow RCS-only cold-gas flip with the engine off, then a boostback burn and landing on Platform A. Engine bells and the exhaust plume visibly tilt with the gimbal command (up to 8°) on the stack, booster and ship. Success requires both assigned decks, safe impact speeds and attitude, and 0.75 s of stable physical contact. Confirmed vehicles are secured in place without repositioning. Each planet and mission overrides apogee, separation altitude/speed, platforms, fuel and timeouts (see `scripts/planet_catalog.gd` and `scripts/mission_catalog.gd`).

Stage dry mass, thrust, Isp, drag areas and propellant come from the selected rocket design when a mission starts; with no design selected, the Coastal Standard preset matches the original Earth baseline (stack dry 300,000 kg = booster 200,000 + ship 100,000; booster propellant 850,000 kg; ship propellant 300,000 kg; booster thrust 18 MN; ship thrust 13 MN; stack thrust 22.5 MN; Isp 330 s; stack height 120 m; booster 70 m; ship 50 m). Only remaining booster fuel transfers at separation. Mass distribution is a dry cylinder plus aft-filled propellant columns; rigid-body inertia follows that distribution and updates as fuel drains. Camera follow is frame-rate independent with position feed-forward, faster catch-up and a 24 m velocity look-ahead; near/far planes are 0.5 m / 600 km. Guidance is in `recovery_guidance.gd`, tuned per mission; per-stage wrappers keep independent phase, target, timer, fuel and result. The ship protects 100,000 kg of fuel for ascent cutoff while that reserve fits the current mission. Physical fuel use is thrust/(Isp × standard gravity) plus metered attitude-control consumption. Engines have finite throttle slew and a bounded 8° gimbal (no roll torque, no extra fuel). Aero torque budget is 60 MNm at 10 kPa scaled by dynamic pressure; RCS budget is 10 MNm with at most 15 kg/s metered burn. Default gravity and damping are disabled on the rigid bodies to avoid duplicate forces.

These are **fictional game adaptations**: deep cluster throttling, strong bounded attitude assistance, game-scale torque budgets, deployable visual landing supports, generous fixed offshore decks and securing a safely landed vehicle. Not an engineering-grade simulator.

## Worlds, rocket builder, profile

- **Worlds:** `scripts/planet_catalog.gd` holds 9 worlds (surface gravity, radius, density, scale height, pressure, sky/ambient/sun colours, ground/ocean colours, gas-giant flag, difficulty, platforms, apogee, separation altitude/speed, fuel, timeout, recommended TWR, XP) and overlays radius/gravity/density/scale height/atmosphere top from `assets/themes/<id>.tres` (`scripts/planet_theme.gd` Resource). `scripts/atmosphere.gd` applies the active world's density, pressure, gravity, sky and heating; Earth physics is unchanged. `PlanetTheme.apply()` drives the curved ground, sky, sun, ambient light, platforms and scenery materials for the title scene and flight.
- **Missions:** `scripts/mission_catalog.gd` holds 12 missions and recommended preset rockets. Recommended rockets passed every mission in automatic flight (see Verification).
- **Rocket Builder:** `scripts/part_catalog.gd` (30 parts, 7 categories), `scripts/rocket_design.gd` (Resource + presets + save/load/delete in `user://rockets.cfg`), `scripts/rocket_builder.gd` + `scenes/rocket_builder.tscn` (UI, 2D preview, live stats and warnings, Save Design, Use Rocket). "Use Rocket" applies and selects the design.
- **Profile:** `scripts/profile.gd` stores XP, rank, mission records, stamps, selected mission and selected rocket in `user://pilot_profile.cfg`.
- **GameManager API:** `select_mission`, `get_selected_mission`, `get_selected_planet`, `set_rocket_design`, `get_rocket_design`, `return_to_menu`, `restore_saved_selection`; existing `start_mission`, `restart_mission`, `toggle_pause` use the selected mission and rocket.

## Verification

Headless checks (Linux, official Godot 4.7.2 binary, 16 December 2026). Run with `--headless --path . --fixed-fps 60 --script tests/<name>.gd`; `regression` and `scenario_sweep` add `--disable-render-loop`; `test_inertia.gd` is at the repo root.

Final round-3 run (16 December 2026) — all 23 runs exit 0, no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` lines (logs `/tmp/r3_final/`): 21 check scripts plus `round2_checks.gd` on Compatibility and Mobile. New checks: `tests/hud_checks.gd` (Simple/Pro modes, warning priority and blink/steady timing, hints once/fade/replay, beats), `tests/touch_checks.gd` (6 main buttons and More drawer, target sizes >= 88 units, safe-area rectangle, Stage hold ring, layouts at 1565×720 and 1280×720, multi-touch), `tests/settings_checks.gd` (all keys saved and restored after restart, missing/corrupt/bad values fall back to defaults, forward-compatible file), `tests/round3_checks.gd` (locked name, custom save folder, icon PNG 1024 and ICNS chunks, bundle ID and macOS preset, three tiers and renderer map, renderer log lines). Existing checks updated for the new UI and 3 presets: `CONTRACTS`, `MENU_CHECKS`, `TOUCH_CHECKS`, `PERF_CHECKS`, `ROUND2_CHECKS` all pass; `PLANET_MISSIONS` passes 12/12 with both stages `SAFE_TOUCHDOWN`.

Round-3 browser and export facts: web Low title 3.77 fps (265.4 ms/frame) on the live build before the wrapped Low ground path; web Balanced title 3.27 fps (305.8 ms/frame); web flight draws 52–66, 8–9 fps in the 844×390 phone viewport. The Low ground path compiles and passes headless checks, but its browser re-measure is pending because the Sites deploy backend returned `environment_not_found` from 21:40 UTC (the live preview serves the earlier round-3 UI build, md5 `3d186326345fde12bb26852ec227e893`). Cloud-browser Low pass profiling at 1280×720 (one toggle at a time): baseline 279.8 ms/frame; sky off 192.8 ms (−87.1); ground off 156.0 ms (−123.9, dominant); clouds off 266.2 ms (−13.6); shadows off 269.5 ms (−10.4). Low now uses an analytic Low-only ground/sea/glint path with no noise, cloud shell or `pow`; Balanced and High keep the full ground shader. macOS universal export: `build/macos/AetherSpaceProgram.zip`, bundle `com.aetherspaceprogram.game`, version 0.3.0, 60,385,518 bytes (sha256 `0f744d5feb09f0a44bb71716fd473db1f73ad405cfc44e25598c4141ba1ca3e3`), unsigned. Save persistence: `SETTINGS_CHECKS PASS`. Renderer log line: `AETHER_RENDERER platform=web renderer=GL Compatibility driver=OpenGL` on web; `platform=macos renderer=Mobile driver=Metal` on Mac; `platform=ios renderer=Mobile driver=Metal` on iPhone; `platform=web_ios renderer=GL Compatibility driver=OpenGL` in a web build on iPhone. Screenshots: `docs/screenshots/round3/r3-title-1280x720-low.png`, `r3-title-844x390.png`, `r3-flight-simple-hint-1280x720.png`, `r3-flight-simple-1280x720.png`, `r3-flight-pro-1280x720.png`, `r3-pause-1280x720.png`, `r3-settings-1280x720.png`, `settings_844x390.png`, `flight_simple_844x390.png`, `pause_844x390.png`, `earth_100km_low_web.png`, `earth_200km_low_web.png`. High on Mac/iPhone could not be rendered in this VM (no display, no Mac/iPhone); High FPS and High screenshots remain unverified.

Round-2-brief run (16 December 2026) — all 20 runs exit 0, no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` lines (logs `/tmp/r2_final/`):

- Existing 18 checks still pass: `tests/contracts.gd`, `tests/regression.gd` (three reset missions; both stages `SAFE_TOUCHDOWN`), `tests/edge_contracts.gd`, `tests/world_checks.gd` (84 checks), `tests/worlds_checks.gd` (1058 checks), `tests/camera_checks.gd`, `tests/staging_checks.gd`, `tests/visual_checks.gd`, `tests/planet_theme_checks.gd`, `tests/touch_checks.gd`, `tests/builder_checks.gd`, `tests/rocket_design_checks.gd` (601 checks), `tests/profile_checks.gd`, `tests/menu_checks.gd`, `tests/scenario_sweep.gd` (21 scenarios), `test_inertia.gd`, `tests/perf_checks.gd`, `tests/planet_missions_checks.gd` (`passed=12/12`, all missions both stages `SAFE_TOUCHDOWN`, Jupiter ship fuel 137,587 kg).
- New `tests/round2_checks.gd` passes on both Compatibility (`--rendering-method gl_compatibility`) and Forward+: horizon formula, 9 themes, airless stars, sky shader compiles on Compatibility, grid radius >= 1.2× horizon at 80 km (`horizon_80km=1012798`, `grid_radius_80km=1265998`, ratio 1.25), sun sign, shadow casters (30 casters, 0 bad), tier tables, cloud/particle/plume contracts, FPS/draw-call hooks. `tests/planet_theme_checks.gd` now covers all 9 `PlanetTheme` resources.
- `tests/native_mission.gd` and `tests/visual_capture.gd` need a display and were not rerun; `docs/native_results.json` remains historical data from 30 October 2026.

See `docs/FINAL_VERIFICATION.md` and `docs/WORK_STATUS.md` for the full result tables and logs. Round-2-brief browser checks on the live public URL (cloud Chromium, 1024 × 693, default Balanced): title-screen FPS was 8.08 fps before (round-1 final build) and **4.22 fps Balanced / 4.63 fps Low** after (22 frames / 5,212 ms and 24 frames / 5,181.1 ms; title draw calls 85 Balanced, 64 Low). The drop from round 1 comes from the richer curved ground, sky, clouds and shadows; the cloud browser's WebGL fragment work is software-like, so the 50–60 fps laptop target is not verified there. A full Earth Coastal Flight / 01 mission was flown in the browser to the results screen: **FULL MISSION SUCCESS**, 387.9 s, booster `SAFE_TOUCHDOWN` error 1.69 m / 61,214 kg, ship `SAFE_TOUCHDOWN` error 0.59 m / 219,081 kg, XP +100, no console errors. Screenshots: `docs/web-r4-*.png`, `docs/screenshots/round2/earth_{100m,5km,30km,80km}_balanced_gl_compatibility.png`. High (Forward+ Metal) and Mobile (Mobile Metal) tiers could not be rendered in this VM and remain unverified until run on a Mac and an iPhone.

## Web export and hosting

The Godot Web preset in `export_presets.cfg` builds a single-threaded Compatibility export into `build/web` (excludes tests, docs, build and site). Because the host rejects files over 25 MiB, `build/site` stores `index.wasm` gzipped as `index.wasm.gz`; `site/worker.js` decompresses it with `DecompressionStream("gzip")` when `/index.wasm` is requested. Exact export, pack and deploy steps are in `docs/WEB_BUILD.md`. The preview site is deployed and public; the production environment is not deployed yet. A macOS **universal** export preset is committed in `export_presets.cfg` (bundle ID `com.aetherspaceprogram.game`, version 0.3.0, `icon.icns`, **Import ETC2 ASTC** on, unsigned; signing secrets stay out of the repo). The exported zip is `build/macos/AetherSpaceProgram.zip` (60,385,518 bytes); Info.plist was checked inside the zip. A Finder/Dock icon screenshot needs macOS and was not taken here. Web builds use the single-threaded template and work without SharedArrayBuffer headers.

## Limitations and next steps

- No orbital mechanics, interplanetary transfer, wind, moving decks, multiplayer or engineering-grade aerodynamics/actuation. Each planet mission is a local launch-and-recover flight in that world's environment. The curved ground is a visual sphere patch (exact drop formula) over the same local physics coordinates; it is not an orbital simulation.
- Launching with TWR below 1.00 is blocked with a clear message on the title screen and Mission Control (title Start button, Enter/launch action, Mission Control launch and restart). TWR 1.00 or more is allowed; below the recommended value still only warns.
- Jupiter Cloud Deck with Titan Ultra lands with about 137.6 t of ship fuel left (45.9% of the 300 t tank) after the round-3 ascent retune (6 km / 350 m/s separation target, Platform B at 2.2 km). Moon High Hop takes about 593 s of its 1000 s timeout; Earth Coastal takes about 388 s of its 900 s timeout.
- Performance: measured on the cloud browser only (title 1024 × 693: 8.08 fps Balanced before this round -> 4.22 fps Balanced / 4.63 fps Low after; draw calls 85 / 64 at title, 97–146 in flight). Target 50–60 fps on a laptop and 30+ fps on a phone is not verified; High and Mobile tiers, phone frame rate, touch input, portrait rotation hint, audio balance, mouse camera feel and Mac/iPhone rendering remain unverified. The cloud browser's WebGL fragment throughput is far below a normal GPU, so the absolute cloud numbers are not a laptop prediction.
- Later milestones: add real touch and phone testing, deploy production with Anubhav's OK, then consider orbital transfers (needs a shared double-precision datum and origin shifting for both vehicles and targets) and more content.
