# Dream round roadmap — 16 December 2026

Goal: KSP-style rocket game. Fly to every planet, build your own rocket, more missions and content, better graphics, playable in a browser.

## Round 3 outcome — 16 December 2026 (UI refresh, identity, Mac renderer, export, saves)

- **Board:** helpers HUD, Touch, Menu and Identity/Export used `docs/AGENT_BOARD.md` in parallel; main was sole board writer and owned settings, GameManager integration, Low profiling, web build, browser checks, docs and final integration.
- **UI done:** Simple/Pro HUD (chosen in Pause → Settings, saved); one warning at a time in priority order (crash imminent, out of fuel, off course, low TWR, low fuel), amber then red, 2 Hz blink for 3 cycles then steady; 6 large thumb buttons (Throttle Up/Down, Stage 0.35 s hold, steering pad, Autopilot, Camera) + More drawer (Map, Warp, RCS/SAS, Lights, Help, Menu), min 88×88 units (44 pt), safe area from `DisplayServer.get_display_safe_area()`, layouts checked at 1565×720 and 1280×720; one-star title/Mission Control with collapsed planet facts; results with cause and exact next step; launch/stage/touchdown/blocked beats; first-flight hints shown once and replayable.
- **Identity/export done:** name `Aether Space Program`, custom save folder `AetherSpaceProgram`, `icon.png` 1024×1024 + `icon.icns`, macOS universal preset (bundle `com.aetherspaceprogram.game`, version 0.3.0, Import ETC2 ASTC, unsigned), zip `build/macos/AetherSpaceProgram.zip` 60,385,518 bytes (sha256 `0f744d5feb09f0a44bb71716fd473db1f73ad405cfc44e25598c4141ba1ca3e3`).
- **Renderer/saves done:** exactly 3 presets Low/Balanced/High; web lists Low/Balanced and defaults Low; native lists all 3 and defaults High; `rendering_method="mobile"`, `.web="gl_compatibility"`, no `.mobile` override; `renderer_label()` GL Compatibility on web / Mobile on native; startup log line `AETHER_RENDERER platform=... renderer=... driver=...` (web_ios checked first). One `user://settings.cfg` v1 with quality, hud_mode, master 80, music 70, sfx 80, mute, camera_shake, hints_seen; defaults on missing/bad/corrupt; saved on change and Pause close; Graphics/Audio/HUD/replay hints in Pause → Settings & More, graphics applied live.
- **Low profiling done:** cloud-browser Low toggles at 1280×720: baseline 279.84 ms/frame; sky off 192.77 (−87.07); ground off 155.96 (−123.88, dominant); clouds off 266.19 (−13.65); shadows off 269.47 (−10.37). Low now uses an analytic ground/sea/glint path (triangle waves, no noise, no `pow`) and keeps the 2-octave cloud shell; Balanced and High keep the full ground shader.
- **Verified:** all 23 headless runs pass (0 script/shader/parse errors; logs `/tmp/r3_final/`), including new `hud_checks`, `settings_checks`, `round3_checks`, updated `touch_checks`/`menu_checks`, and 12/12 planet missions with both stages `SAFE_TOUCHDOWN`. Live preview browser checks: title, flight Simple + hint, Pro HUD, Pause, Settings & More at 1280×720 and 844×390, 100/200 km Low photo shots; no console errors. Web Low title 3.77 fps (265.44 ms/frame), Balanced 3.27 fps (305.80 ms/frame); Low flight 8–9 fps at 844×390. Screenshots in `docs/screenshots/round3/`.
- **Unfinished / unverified:** no Mac or iPhone hardware in the VM, so High (Mobile/Metal) rendering, High FPS and High 100/200 km screenshots, real Mac/iPhone renderer log lines and a Finder/Dock icon screenshot are unverified. The Sites deploy backend returned `environment_not_found` from 21:40 UTC, so the final rebuild (wrapped Low path + small HUD/menu fixes) is not live; the live preview serves the round-3 UI build (`index.pck` md5 `3d186326345fde12bb26852ec227e893`). Low path browser re-measure is pending that deploy. Production not deployed.
- **Remaining next steps:** (1) deploy the final `build/site` when the Sites backend works and re-measure Low; (2) run High on a MacBook Air and iPhone 17 to verify Mobile/Metal, capture 100/200 km High screenshots and real FPS; (3) Anubhav plays the preview on laptop and phone and reports real FPS and feel; (4) production deploy waits for round 7.

## Round 2 brief outcome — 16 December 2026 (Aether Space Program: make it look like a place)

- **Rename:** game title, window title, title-screen header, HTML title and docs now say **Aether Space Program**; repo paths and URLs stay `starship-flight-simulation...`; vehicle stage name "Starship" stays.
- **Curved horizon and Earth look done:** one curved ground/sea shader with exact sphere drop from each world's radius (raw local vertex bend, camera-following snapped ring grid 32×64 / 48×96 / 64×128), sea on +X, shaped coast, analytic ocean sky reflection (Fresnel F0 0.02, sun glint, thin shore foam, haze), analytic sphere-intersected cloud layer, sky keyed by altitude and sun angle (density `exp(-h/H)`, star fade, 0.5° sun disc with glow/sunset colour, thin limb, haze band). At 80 km Earth: horizon 1,012,798 m, grid radius 1,265,998 m (ratio 1.25), drop at 500 km 19,650.5 m.
- **Themes done:** 9 `PlanetTheme` resources (`assets/themes/*.tres`) hold radius, gravity, atmosphere top, scale height, sun angle, cloud and NASA-derived colour data; physics reads the same values (constants unchanged). Airless worlds: black starry sky, no clouds; gas giants: cloud tops, no solid surface.
- **Tiers done:** High (Forward+ Metal, Mac), Mobile (Mobile Metal, iPhone), Balanced (web laptop) and Low (web phone) in `scripts/quality_tier.gd`; shadow modes/atlases, AgX/Filmic, glow, radiance, ring grid, cloud octaves/cirrus, particle backend and plume detail follow the tier. Only rocket, pad and tower cast shadows; no SSR or volumetric fog. Pause menu offers Low/High (desktop), Low/Mobile (phone), Low/Balanced (web).
- **Launch effects done:** pad deluge steam + exhaust dust emitters (CPU on Low/Balanced, GPU on Mobile/High), one additive plume cone following throttle/gimbal, High inner cone + shock diamonds, one warm nozzle light, tower/pad materials and warm ground light.
- **Verified:** all 20 headless runs pass (18 existing checks + `round2_checks.gd` on Compatibility and Forward+), 0 script/shader/parse errors; all 12 missions pass with both stages SAFE_TOUCHDOWN. Cloud-browser title FPS at 1024×693: 8.08 fps Balanced before -> **4.22 fps Balanced / 4.63 fps Low** after (title draw calls 85 / 64; flight 97–146). Full Earth Coastal Flight / 01 mission flown in the browser to results: FULL MISSION SUCCESS, 387.9 s, booster SAFE_TOUCHDOWN 1.69 m / 61,214 kg, ship SAFE_TOUCHDOWN 0.59 m / 219,081 kg, 0 console errors. Screenshots: `docs/screenshots/round2/earth_{100m,5km,30km,80km}_balanced_gl_compatibility.png`, `docs/web-r4-*.png`. Preview redeployed; production not deployed; nothing pushed.
- **Remaining next steps:** (1) run High on a MacBook and Mobile on an iPhone 17 to verify native Metal rendering and measure real FPS (50–60 laptop / 30+ phone targets still unverified); (2) Anubhav plays the public link on laptop and phone and reports real FPS and feel; (3) deploy production and push when Anubhav says OK; (4) later: more parts/missions and, if wanted, real orbital transfer.

## Round 3 outcome — 16 December 2026 (make the game feel right: speed, camera, gimbal, staging)

- **Board:** helpers Speed, Camera, Gimbal and Ascent used `docs/AGENT_BOARD.md` in parallel; main was sole board writer and owned docs, web export, preview deploy, browser checks and final integration.
- **Speed done:** merged scenery per material (1 cloud-layer mesh instead of 18 spheres; LaunchSite 25 meshes; platforms 13 meshes each), no OmniLights, 300 m detail cutoff, cheap Low sky/sea (`low_detail`), 0.70/0.75 3D render scale, sharp UI text, phone -> Low / laptop -> Balanced defaults, pause FPS label, cached HUD writes, hidden-HUD skip, dynamic minimap bounds to 250 km platforms, ocean plane 600 km square. Shadows and MSAA are off on both presets after profiling; Balanced keeps 0.75 scale, clouds and full sky/sea.
- **Camera done:** feed-forward follow, faster catch-up, 24 m look-ahead, near/far 0.5 m / 600 km; stays on the ship after staging; V switches to booster only when chosen. Measured at 1800 m/s: max distance 111 m, max view angle 13.2 deg, settled offset 0.0 m, 30 vs 120 fps difference 0.0011 m.
- **Gimbal done:** all engine bells on pivots; bells, `Plume` and `ExhaustCore` tilt up to 8.0 deg with the steering command on stack, booster and ship; zero tilt with engine off.
- **Staging/ascent done:** `separation_altitude` in mission/planet data; straight up below 1 km, pitch kick, prograde gravity turn; staging when altitude AND speed targets are met; Earth hops 31.4 km/900 m/s and 34.0 km/1,132 m/s, Earth orbital 68.0 km/1,831 m/s; booster cold-gas flip at the top of the arc (engine off, RCS 0.20–1.00, 14.7 deg/s peak) then boostback; ship stays selected after staging; Platform B moved downrange; new `orbital_1800` tank and 46 MN Titan cluster for orbital ascents.
- **Verified:** all 18 headless checks pass (exit 0, no script/shader errors; logs `/tmp/r3final/`); all 12 missions pass with both stages SAFE_TOUCHDOWN. Cloud-browser title FPS at 1024 x 693: 6.29 -> 8.08 fps (Balanced); Low 9.96 fps in a probe build. The 50–60 fps laptop and 30+ fps phone targets are NOT verified in the cloud browser (its WebGL fragment work is software-like). Browser flight check showed the ship-first camera after staging, V -> booster -> ship, pause FPS 8 and Graphics: Balanced; screenshots `docs/web-r3-*.png`. Preview site redeployed; production not deployed; nothing pushed.
- **Remaining next steps:** (1) Anubhav plays the public link on his laptop and phone and reports real FPS and feel (camera, gimbal, booster flip, staging); (2) if more speed is needed, cut 3D fill cost further (for example flat sky or lower-detail site materials) based on his hardware numbers; (3) deploy production and push when Anubhav says OK; (4) later: more parts/missions and, if wanted, real orbital transfer.

## Round 2 outcome — 16 December 2026 (launch block + Jupiter margin)

- **Shared board:** `docs/AGENT_BOARD.md` created and rules added to `AGENTS.md` for every future round (helpers read the board, add short dated entries, send requests through the main agent; main keeps it current; never two helpers edit the same file at once).
- **Launch block done:** TWR < 1.00 on the selected world now blocks launches in `GameManager.start_mission()` / `restart_mission()` (title Start, Enter/launch action, Mission Control launch, restart) with a red message on the title screen and Mission Control. TWR >= 1.00 is allowed; below recommended still only warns. Tests in `tests/menu_checks.gd`.
- **Jupiter margin done:** Jupiter Cloud Deck mission profile retuned (apogee target 8,000 m, separation 300 m/s, Platform B at x = 2,200 m, timeout 750 s). Titan Ultra unchanged (TWR at Jupiter 1.388). Ship fuel left on Jupiter: 11,184 kg -> 63,860 kg (21.3% of 300 t); both stages SAFE_TOUCHDOWN in 153.5 s. `tests/planet_missions_checks.gd` now requires at least 60,000 kg ship fuel left on Jupiter.
- **Verified:** all 17 headless checks pass (exit 0, no script errors; logs `/tmp/final3/`), all 12 missions pass, Earth baseline unchanged. Preview site redeployed and checked in browser: blocked message shows on Mission Control and the title screen (`docs/web-round2-*.png`).
- **Remaining next steps:** (1) Anubhav plays the public link on a phone and laptop and gives feedback; (2) test on a real phone (touch feel, audio, performance); (3) deploy production and push to GitHub when Anubhav says OK; (4) later: more parts/missions and, if wanted, real orbital transfer (needs shared double-precision datum and origin shifting for both vehicles and fixed targets). Moon High Hop still takes about 880 s of its 1000 s timeout.

## Outcome — waves A, B and C complete (dream round)

**Public play link (preview site):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
The production site is not deployed yet. Local commits only; nothing pushed to GitHub.

- **Wave A — done:** `scripts/planet_catalog.gd` (9 worlds), `scripts/mission_catalog.gd` (12 missions), multi-world `scripts/atmosphere.gd` (Earth parity kept), `scripts/part_catalog.gd` (30 parts, 7 categories), `scripts/rocket_design.gd` (5 presets, save/load), `scripts/profile.gd`, `scripts/planet_theme.gd`, `scripts/touch_controls.gd`, graphics pass (`world_detail.gd`, `vehicle_visuals.gd`, `exhaust.gdshader`, `ocean.gdshader`, `atmosphere.gdshader`, `ocean_platform.gd`, `launch_site.gd`, `vehicle_surface.gdshader`), new tests `worlds_checks`, `rocket_design_checks`, `profile_checks`, `planet_theme_checks`, `touch_checks`.
- **Wave B — done:** core integration in `game_manager.gd`, `staging_manager.gd`, `flight_controller.gd`, `recovery_guidance.gd`, `hud_controller.gd` (mission/planet/rocket selection, per-mission guidance parameters, configurable mass/inertia/heights, profile records); `scripts/rocket_builder.gd` + `scenes/rocket_builder.tscn` + `tests/builder_checks.gd`; Mission Control and results flow in `scripts/menu_controller.gd` + `scenes/menu.tscn` + `tests/menu_checks.gd`.
- **Wave C — done:** `tests/planet_missions_checks.gd` passes 12/12 missions in automatic flight with recommended rockets, all `SAFE_TOUCHDOWN` for both stages; full headless suite passes (17 checks, exit 0, no script errors); web build re-exported and preview site redeployed; browser checks on the live public URL passed (title, Mission Control, builder, Jupiter TWR warning, reload restore, launch with touch controls, 844 × 390 phone-landscape title/results); docs updated. Screenshots: `docs/web-dream-*.png`.

### Remaining next steps

1. Anubhav plays the public link on a phone and laptop and gives feedback (touch feel, audio, performance, camera).
2. Block launches with TWR below 1 (or show a clear reason on the results screen). The menu warns already, but the mission still starts and fails quickly.
3. ~~Widen the thin margins~~ Done in round 2 above: Jupiter now leaves about 63.9 t ship fuel with Titan Ultra. Moon High Hop still takes about 880 s of its 1000 s timeout.
4. Deploy the production site when Anubhav says OK; push the local commits to GitHub when he says so.
5. Later: more parts and missions, then real orbital transfer (needs shared double-precision datum and origin shifting for both vehicles and fixed targets) if wanted.

The contracts below are kept as reference; every one is implemented in the files named above.

## Status at round start

- Web export works. Site: https://starship-flight-simulation-zgstmn-preview.freebuff.site (Sites preview environment, public).
- Existing checks: contracts, regression, edge_contracts, test_inertia, world_checks, camera_checks, staging_checks, visual_checks, scenario_sweep all pass.
- Baseline Earth mission must keep working exactly (or within existing tolerances) after every change.

## Shared contracts (do not change key names or signatures without telling the parent)

### 1. PlanetCatalog — `scripts/planet_catalog.gd` (class_name PlanetCatalog)

- `static func get_ids() -> Array` — order: `["mercury","venus","earth","moon","mars","jupiter","saturn","uranus","neptune"]`.
- `static func get_planet(id: String) -> Dictionary` — returns a copy. Unknown id returns Earth.
- `static func has_planet(id: String) -> bool`.

Planet dictionary keys (all required):

| Key | Type | Meaning |
|---|---|---|
| `id`, `name`, `subtitle`, `description` | String | display text |
| `facts` | Array[String] | 3 short facts |
| `surface_gravity` | float | m/s^2 at datum |
| `radius_m` | float | body radius for inverse-square gravity |
| `surface_density` | float | kg/m^3 at datum (0.0 for airless) |
| `scale_height` | float | m (exponential atmosphere) |
| `surface_pressure` | float | Pa at datum (0.0 for airless) |
| `atmosphere_top` | float | m, altitude where sky palette reaches space |
| `sky_top`, `sky_horizon`, `sky_ground` | Color | datum sky palette |
| `ambient_color` | Color | environment ambient tint |
| `sun_energy` | float | directional light energy |
| `ground_color`, `ocean_color` | Color | scenery/sea tint |
| `is_gas_giant` | bool | cloud-deck world |
| `difficulty` | String | Easy / Moderate / Hard / Extreme / Legendary |
| `accent` | Color | UI accent |
| `platform_a`, `platform_b` | Vector3 | deck target positions (Y includes 2 m deck) |
| `apogee` | float | target ship apogee, m |
| `separation_speed` | float | m/s staging trigger |
| `ship_ascent_reserve` | float | kg fuel kept for ship ascent cutoff |
| `recovery_timeout` | float | s |
| `ship_propellant` | float | kg capacity of the upper-stage tank |
| `recommended_twr` | float | minimum launch TWR (local gravity) |
| `xp_reward` | int | XP for first completion |

Earth values must equal the current baseline: gravity 9.80665, radius 6371000, density 1.225, scale height 7500, pressure 101325, atmosphere_top 50000, platforms (900,2,60) and (3500,2,-60), apogee 18000, separation_speed 220, ship_ascent_reserve 100000, recovery_timeout 650, ship_propellant 300000.

### 2. MissionCatalog — `scripts/mission_catalog.gd` (class_name MissionCatalog)

- `static func get_ids() -> Array`
- `static func get_default_id() -> String` ("earth_coastal_01")
- `static func get_mission(id: String) -> Dictionary`
- `static func get_missions_for_planet(planet_id: String) -> Array`

Mission dictionary keys: `id`, `name`, `planet_id`, `description`, `brief`, `difficulty`, `reward_xp`, `ship_apogee`, `separation_speed`, `ship_ascent_reserve`, `recovery_timeout`, `ship_propellant`, `platform_a`, `platform_b` (Vector3). One primary mission per planet plus at least two extra Earth/Moon variants.

### 3. Atmosphere — `scripts/atmosphere.gd`

Keep all existing static functions and Earth behaviour. Add:

- `static var active_planet_id: String = "earth"`
- `static func set_active_planet(id: String) -> void`
- `static func get_active_planet() -> Dictionary`
- `static func reset_to_earth() -> void`

Density, pressure, gravity, sky parameters and heating use the active planet. Airless worlds use near-black sky with stars at all altitudes.

### 4. PartCatalog — `scripts/part_catalog.gd` (class_name PartCatalog)

Categories: `booster_engine`, `booster_tank`, `ship_engine`, `ship_tank`, `nose`, `fins`, `livery`.

- `static func get_categories() -> Array`
- `static func get_parts(category: String) -> Array`
- `static func get_part(category: String, id: String) -> Dictionary`
- `static func get_part_ids(category: String) -> Array`
- `static func get_default_id(category: String) -> String`

Part keys: `id`, `name`, `category`, `description`, `mass_kg`, `color`. Engines add `thrust_n`, `isp_s`. Tanks add `propellant_kg`, `length_m`. Nose/fins add `length_m` / `mass_kg`. Livery adds `primary_color`, `secondary_color`. At least 4 choices for engines and tanks, 3+ for nose, fins and livery.

### 5. RocketDesign — `scripts/rocket_design.gd` (class_name RocketDesign, extends Resource)

Exported part-id fields: `design_name`, `booster_engine_id`, `booster_tank_id`, `ship_engine_id`, `ship_tank_id`, `nose_id`, `fins_id`, `livery_id`.

Methods: `booster_propellant_kg()`, `ship_propellant_kg()`, `stack_propellant_kg()`, `booster_dry_mass_kg()`, `ship_dry_mass_kg()`, `stack_dry_mass_kg()`, `booster_thrust_n()`, `ship_thrust_n()`, `stack_thrust_n()`, `specific_impulse_s()`, `booster_height_m()`, `ship_height_m()`, `stack_height_m()`, `stack_wet_mass_kg()`, `twr(gravity: float) -> float`, `stack_delta_v() -> float`, `booster_delta_v() -> float`, `ship_delta_v() -> float`, `validate(gravity: float) -> Array[String]`.

Static: `default_design() -> RocketDesign`, `presets() -> Array[RocketDesign]` (Coastal Standard, Lunar Scout, Interplanetary Heavy, Titan Ultra and more), `from_dict(d) -> RocketDesign`, `to_dict()`, `save_design(design) -> bool`, `load_saved_designs() -> Array`, `delete_saved_design(name: String) -> bool`. Saved file: `user://rockets.cfg`.

Baseline defaults must match: booster dry 200000 kg, ship dry 100000 kg, stack dry 300000 kg, booster propellant 850000 kg, ship propellant 300000 kg, stack propellant 1150000 kg, booster thrust 18 MN, ship thrust 13 MN, stack thrust 22.5 MN, Isp 330 s, stack height 120 m, booster height 70 m, ship height 50 m.

### 6. Profile — `scripts/profile.gd` (class_name Profile)

Static persistence in `user://pilot_profile.cfg`: `get_data()`, `save_data(d)`, `record_mission(mission_id, planet_id, success, booster_success, ship_success, elapsed, booster_error, ship_error, xp_reward) -> Dictionary`, `get_mission_record(mission_id) -> Dictionary`, `is_completed(mission_id) -> bool`, `get_completed_count() -> int`, `get_total_xp() -> int`, `get_rank() -> String`, `reset_profile() -> void`, `get_selected_mission_id() -> String`, `set_selected_mission_id(id) -> void`, `get_selected_rocket_name() -> String`, `set_selected_rocket_name(name) -> void`.

### 7. PlanetTheme — `scripts/planet_theme.gd` (class_name PlanetTheme)

`static func apply(planet: Dictionary, world_node: Node3D, environment_world: WorldEnvironment, directional_sun: DirectionalLight3D) -> void` — tints scenery, ocean, platforms, ambient light and sun from the planet dictionary. Safe on the title screen and inside tests.

### 8. GameManager API (added by core integration)

- `select_mission(mission_id: String) -> bool`
- `get_selected_mission_id() -> String`, `get_selected_mission() -> Dictionary`, `get_selected_planet() -> Dictionary`
- `set_rocket_design(design) -> void` (RocketDesign or null for default), `get_rocket_design() -> RocketDesign`
- `return_to_menu() -> void`
- Existing `start_mission()`, `restart_mission()`, `toggle_pause()` keep working and use the selected mission and rocket.
- Signals: `mission_changed(mission_id)`, `rocket_changed(design)`, `menu_entered()`.

### 9. RocketBuilder — `scripts/rocket_builder.gd`, `scenes/rocket_builder.tscn`

`class_name RocketBuilder extends Control`, `signal closed`, `func setup(game_manager: Node) -> void`, `func open_builder() -> void`, `func close_builder() -> void`. On "Use Rocket" it calls `game_manager.set_rocket_design(design)` when available, saves to `user://rockets.cfg`, and emits `closed`.

### 10. MenuController

Keeps all existing node paths and methods. Adds: Mission Control screen (planet list / solar map, mission cards, planet facts, build rocket and launch buttons), Rocket Builder button and overlay, results screen with planet/mission name, XP and stamps. Uses GameManager and Profile APIs through `has_method` guards so headless checks never crash.

## Waves

- Wave A: worlds (planet/mission catalog + atmosphere), parts model, profile, graphics theme, touch controls.
- Wave B: core integration (game_manager, staging, flight, guidance), then builder UI + menu flow in parallel.
- Wave C: planet mission verification and tuning, final checks, docs, web re-export and redeploy.

## Rules for every agent

- Edit only your owned files. Other agents work in parallel.
- Do not commit or push. Do not touch `build/`, `site/`, `site-manifest.json` or `export_presets.cfg` (parent owns web export).
- Run the listed checks, with exact commands and exit codes. Never claim an unverified result.
- Godot 4.7.2 headless: `/tmp/godot/Godot_v4.7.2-stable_linux.x86_64`.
