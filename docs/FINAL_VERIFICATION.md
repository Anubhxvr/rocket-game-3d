# Round 3 verification — 16 December 2026 (UI refresh, identity, Mac renderer, export, saves)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display, no Mac/iPhone. Full logs: `/tmp/r3_final/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root; `round2_checks.gd` ran with `--rendering-method gl_compatibility` and with the default Mobile renderer. User files in `~/.local/share/AetherSpaceProgram` (`settings.cfg`, `pilot_profile.cfg`, `rockets.cfg`) were cleared before each check.

## Headless checks

All 23 runs exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=84 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | HUD | `tests/hud_checks.gd` | 0 | `HUD_CHECKS PASS failures=[]` |
| 12 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 13 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 14 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 15 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 16 | Settings persistence | `tests/settings_checks.gd` | 0 | `SETTINGS_CHECKS PASS failures=[]` |
| 17 | Round 3 identity/export | `tests/round3_checks.gd` | 0 | `ROUND3_CHECKS PASS failures=[]` |
| 18 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5335` |
| 19 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 20 | Performance contracts | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 21 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |
| 22 | Round 2 checks (Compatibility) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 23 | Round 2 checks (Mobile) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |

After the final Low cloud-shell edit, `round2_checks.gd` (Compatibility) was rerun and passed.

## New round-3 checks

- `tests/hud_checks.gd`: Simple/Pro modes and saved choice, grouped Pro rows, one warning at a time with priority (crash imminent > out of fuel > off course > low TWR > low fuel), amber then red, 2 Hz blink for 3 cycles then steady, hints one at a time from state, fade, shown once via `hints_seen`, replay, beats for launch/stage/touchdown/blocked.
- `tests/touch_checks.gd`: 6 main buttons and More drawer 6 items, main 112×112 units, all targets ≥ 88×88 units, text ≥ 24 units, safe-area rectangle from `DisplayServer.get_display_safe_area()` recomputed on resize/rotation, Stage 0.35 s hold with ring, multi-touch by touch index, layouts at 1565×720 and 1280×720 with no overlap.
- `tests/settings_checks.gd`: defaults (quality low on web / high native, HUD simple, 80/70/80, unmuted, shake on, hints empty); change all → restart → restored; delete file → defaults; corrupt file → defaults; bad values → defaults; file without future keys still loads; clamping.
- `tests/round3_checks.gd`: project name, custom user dir, icon PNG 1024×1024, ICNS chunks and sizes, macOS preset universal/bundle ID/version/ETC2 ASTC/unsigned, exactly 3 tiers, web [Low, Balanced], native [Low, Balanced, High], defaults, renderer labels, renderer log lines (`web`, `web_ios`, `macos`, `ios`), settings file path/version.

## FPS per device and preset

| Device / preset | Title | In flight | Pause open |
|---|---|---|---|
| Web Low (cloud Chromium, 1280×720) | 3.77 fps / 265.44 ms/frame, 66 draws | 8–9 fps at 844×390 phone viewport (87 draws ascent, 70 pause) | 8 fps at 844×390; 3–4 fps at 1280×720 |
| Web Balanced (cloud Chromium, 1280×720) | 3.27 fps / 305.80 ms/frame, 90 draws | not measured | not measured |
| iPhone 17 High | not measured (no hardware) | not measured | not measured |
| Intel MacBook Air High | not measured (no hardware) | not measured | not measured |
| Intel MacBook Air Balanced | not measured (no hardware) | not measured | not measured |
| Intel MacBook Air Low | not measured (no hardware) | not measured | not measured |

Cloud-browser WebGL fragment throughput is software-like; these are not laptop or phone predictions. The 50–60 fps laptop and 30+ fps phone targets are not verified on real hardware.

## Low pass profiling (cloud Chromium, 1280×720, Low, one toggle at a time)

| Build | ms/frame | fps | Delta vs baseline |
|---|---|---|---|
| Low baseline | 279.84 | 3.57 | — |
| Sky off (`nobg=1`) | 192.77 | 5.19 | −87.07 ms |
| Ground off (`noground=1`) | 155.96 | 6.41 | −123.88 ms (dominant) |
| Clouds off (`noclouds=1`) | 266.19 | 3.76 | −13.65 ms |
| Shadows off (`noshadow=1`) | 269.47 | 3.71 | −10.37 ms |

Low now uses an analytic ground/sea/glint path (triangle waves, no noise, no `pow`) and keeps the 2-octave cloud shell; Balanced and High keep the full ground shader. The wrapped Low path was compiled and checked headlessly, but its browser re-measure could not be done because the preview deploy backend failed (below).

## Identity, export, renderer log, saves

- `project.godot`: name `Aether Space Program`; `use_custom_user_dir=true`; `custom_user_dir_name="AetherSpaceProgram"`; `icon=res://icon.png`; `macos_native_icon=res://icon.icns`; `rendering_method="mobile"`; `.web="gl_compatibility"`; no `.mobile` override; features `["4.7", "Mobile"]`.
- Icons: `icon.png` 1024×1024 (50,133 bytes); `icon.icns` 188,226 bytes with icp4/icp5/icp6/ic07–ic14 chunks.
- macOS preset: universal, bundle ID `com.aetherspaceprogram.game`, version 0.3.0, `icon.icns`, Import ETC2 ASTC on, unsigned. Exported `build/macos/AetherSpaceProgram.zip`: 60,385,518 bytes, sha256 `0f744d5feb09f0a44bb71716fd473db1f73ad405cfc44e25598c4141ba1ca3e3`; Info.plist checked inside the zip. Finder/Dock icon screenshot not possible without macOS.
- Renderer log lines (checked by `round3_checks`): web `AETHER_RENDERER platform=web renderer=GL Compatibility driver=OpenGL`; web on iPhone `platform=web_ios renderer=GL Compatibility driver=OpenGL`; Mac `platform=macos renderer=Mobile driver=Metal`; iPhone `platform=ios renderer=Mobile driver=Metal`. Real Mac/iPhone driver lines are unverified (no hardware).
- Save persistence: `SETTINGS_CHECKS PASS` (all keys restored after restart; delete/corrupt/bad values fall back to defaults; partial file loads).

## Browser checks and screenshots

- Live preview (round-3 UI build, deployed 21:39 UTC, `index.pck` md5 `3d186326345fde12bb26852ec227e893`): title at 1280×720 and 844×390; flight Simple HUD + hint at 1280×720; Pro HUD; Pause; Settings & More at 1280×720 and 844×390; flight and Pause at 844×390; 100 km and 200 km photo shots on web Low. No console errors (only WebGL ReadPixels warnings from screenshots).
- Screenshots in `docs/screenshots/round3/`: `r3-title-1280x720-low.png`, `r3-title-844x390.png`, `r3-countdown-1280x720.png`, `r3-flight-simple-hint-1280x720.png`, `r3-flight-simple-1280x720.png`, `r3-flight-pro-1280x720.png`, `r3-pause-1280x720.png`, `r3-settings-1280x720.png`, `r3-settings-pro-selected-1280x720.png`, `title_844x390.png`, `flight_simple_844x390.png`, `pause_844x390.png`, `settings_844x390.png`, `earth_100km_low_web.png`, `earth_200km_low_web.png`.
- Final local web rebuild (`build/site/index.pck` 710,064 bytes, md5 `1c9b1344a77102245464990ea0d9dfdb`) is not live: the Sites deploy tool returned `environment_not_found` for every attempt from 21:40 UTC onward.

## Not verified in this VM

- High (Mobile/Metal) rendering on MacBook Air and iPhone 17; High screenshots at 100 km and 200 km; real High/Balanced/Low FPS on those devices; real startup renderer log lines on Mac/iPhone; Finder/Dock icon screenshot.
- Browser re-measure and 100/200 km screenshots after the wrapped Low ground path (preview deploy backend unavailable).
- Real phone touch/audio/mouse feel; 50–60 fps laptop and 30+ fps phone targets.
- Production deployment (not done; waits for round 7).

---

# Round 2 brief verification — 16 December 2026 (Aether Space Program: curved horizon, sky, themes, launch effects, tiers)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/r2_final/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root; `round2_checks.gd` ran twice, once with `--rendering-method gl_compatibility` and once with the default Forward+ renderer. User profile files were cleared before each check. All 20 runs finished in one loop in about 2.5 minutes.

## Headless checks

All 20 runs exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=84 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 15 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=6111` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Performance contracts | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 18 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |
| 19 | Round 2 checks (Compatibility) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |
| 20 | Round 2 checks (Forward+) | `tests/round2_checks.gd` | 0 | `ROUND2_CHECKS PASS failures=[]` |

Round-2 check numbers: `ROUND2_HORIZON horizon_80km=1012798 grid_radius_80km=1265998 ratio=1.25 drop_500km=19650.5`; `ROUND2_COUNTS casters=30 bad_casters=0 ground_rings=64x128`.

## New behaviour checks (`tests/round2_checks.gd`, `tests/planet_theme_checks.gd`)

- Horizon formula: exact sphere drop from each theme radius, grid radius >= 1.2× horizon at 80 km (actual 1.25), raw local vertex bend (no `world_vertex_coords`), camera-following snapped ring grid, ring counts 32×64 / 48×96 / 64×128 by tier.
- 9 `PlanetTheme` resources: radius, gravity, atmosphere top, scale height, airless/gas-giant/ocean flags, sun elevation 25–35° for Earth (30°), sea on +X; physics overlay reads the same values and physics constants are unchanged.
- Airless worlds: stars always visible, no clouds; gas giants: cloud tops, no solid surface.
- Sky shader compiles on Compatibility and Forward+; density `exp(-h/H)`, star fade, sun disc 0.5° with positive `dot(EYEDIR, LIGHT0_DIRECTION)`, clouds analytic sphere intersection, no SSR/volumetric fog.
- Tiers: shadow modes/atlases (High PSSM 2×2048, Mobile PSSM 2×1024, Low/Balanced Orthogonal 1024), tonemap AgX (High/Mobile) vs Filmic (Low/Balanced), glow High/Mobile only, radiance 256/128/128/64, particle backend CPU (Low/Balanced) vs GPU (Mobile/High), plume inner cone + shock diamonds High only, only rocket/pad/tower cast shadows (30 casters, 0 bad).
- FPS/draw-call hooks (`AETHER_STATS`), photo mode, launch effects (two emitters, one plume cone, one nozzle light).

## Earth regression and planet missions

Earth regression unchanged: booster error 1.69 m / 61,214 kg; ship error 0.83 m (trial 1, 3) and 0.44 m (trial 2) / 218,754–219,342 kg; mission 387.9 s; both `SAFE_TOUCHDOWN` in all three trials. All 12 planet missions pass with both stages `SAFE_TOUCHDOWN` (table in the round-3 section below); Jupiter ship fuel 137,587 kg.

## Performance measurement (cloud browser, 1024 × 693)

- Method: fresh URL, wait 10.5 s + 2 s, count `requestAnimationFrame` for 5 s at the title screen; renderer `ANGLE (AMD, AMD Radeon RX 9060 XT (0x00007590) Direct3D11 vs_5_0 ps_5_0, D3D11)`.
- **Before (round-1 final build):** 8.08 fps Balanced (41 frames / 5,073.2 ms).
- **After (final build):** **Balanced 4.22 fps** (22 frames / 5,212 ms), **Low 4.63 fps** (24 frames / 5,181.1 ms). Title draw calls 85 Balanced / 64 Low; flight draw calls 146 (ignition), 114 (liftoff), 97–99 (ascent), 114 (results). 0 console errors.
- The cloud browser's WebGL fragment throughput is software-like; the richer curved ground, sky, clouds and shadows lowered the cloud-browser number from round 1. The 50–60 fps laptop target and 30+ fps phone target are NOT verified on real hardware.

## Web build and browser flight

- Final preview deploy `r2-aether-preview-20261216-e` (16 December 2026 20:13 UTC): `index.pck` 385,824 bytes (md5 `f23d4fd1442a2c379fa8edb9ad89306d`), `index.wasm.gz` 10,084,297 bytes, HTML title `Aether Space Program`, "Rotate your phone" head include present.
- **Full browser flight to touchdown (default Balanced):** Enter started Earth Coastal Flight / 01; screenshots at T+00:02 (pad/tower/HUD) and T+00:13 (liftoff, 546 m, plume visible); mission ran to the results screen: **FULL MISSION SUCCESS**, Coastal Flight / 01 · Earth, XP +100, Mission Duration 387.9 s, Booster `SAFE_TOUCHDOWN` error 1.69 m / 61,214 kg, Ship `SAFE_TOUCHDOWN` error 0.59 m / 219,081 kg (Vv −1.72 m/s, Vh 0.86 m/s), best landing error Booster 1.69 m · Ship 0.59 m. No console errors.
- Screenshots: `docs/screenshots/round2/earth_{100m,5km,30km,80km}_balanced_gl_compatibility.png` (photo mode, fixed sun/pitch, Balanced, Compatibility); `docs/web-r4-title.png`, `docs/web-r4-title-low.png`, `docs/web-r4-launch.png`, `docs/web-r4-liftoff.png`, `docs/web-r4-flight-1.png`, `docs/web-r4-flight-2.png`, `docs/web-r4-flight-3.png`, `docs/web-r4-results.png`.

## Not verified in this VM

- High (Forward+ Metal) and Mobile (Mobile Metal) rendering on a MacBook and iPhone 17; only headless protocol/table checks ran for those tiers.
- 50–60 fps on a real laptop and 30+ fps on a phone; phone touch input, audio balance, mouse feel, portrait hint on a real device.
- Production deployment (not done; needs Anubhav's OK). Nothing is pushed to GitHub.

---

# Round 3 verification — 16 December 2026 (speed, camera, gimbal, real staging/ascent)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/r3final/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root. User profile files were cleared before each check. All 18 checks ran in one loop in about 2.5 minutes.

## Headless checks

All 18 checks exit 0 and print no `SCRIPT ERROR`, `SHADER ERROR` or `Parse Error` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=78 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1058 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 15 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5890` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Performance contracts | `tests/perf_checks.gd` | 0 | `PERF_CHECKS PASS failures=[]` |
| 18 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

## New behaviour checks

- **Speed (`tests/perf_checks.gd`):** `PERF_COUNTS scenery_meshes=1 site_meshes=25 platform_a_meshes=13 platform_b_meshes=13`; no `SphereMesh` clouds, no `OmniLight3D` beacons, ocean plane >= 600 km, DelugeSteam <= 64 particles; phone -> Low (0), laptop -> Balanced (1); `OptQuality` labels; `LblFPS` updates only on change; hidden HUD makes no text writes and unchanged values make no extra writes; minimap bounds cover platforms at (120000, -40000) and (60000, -90000); Low = 0.70 scale, cheap sky/ocean `low_detail = 1.0`, clouds hidden, shadows + MSAA off; Balanced = 0.75 scale, `low_detail = 0.0`, clouds visible, shadows + MSAA off.
- **Camera (`tests/camera_checks.gd`):** near 0.5 / far 600,000; look-ahead 24 m; 1800 m/s horizontal chase max distance 111.02 m, max view angle 13.23 deg, settled offset error 0.0 m; 1749 m/s ascending max distance 111.02 m, angle 12.97 deg, settled error 0.001 m; 30 vs 120 fps after 3 s at 1800 m/s offset difference 0.0011 m; after staging `selected_vehicle == ship`, `tracked_vehicle == ship`; toggles go booster (0), ship (1), alternating. Mode cycle, orbit ground clamp, frame-rate settle and vertical roll sweep still pass.
- **Gimbal (`tests/visual_checks.gd`):** stack 7 gimbal pivots; full pitch and full yaw tilt bells, `Plume` and `ExhaustCore` by 8.0 deg on stack, booster and ship; 0.5/-0.5 command gives 4.0 deg on each axis; engine off gives 0.0 deg; zero command returns upright; axes distinct; exhaust core top stays on the mount.
- **Staging/ascent (`tests/staging_checks.gd`, `world_checks.gd`, `worlds_checks.gd`, `planet_missions_checks.gd`):** `separation_altitude` present on all missions/planets/MissionConfig; GameManager writes staging altitude and speed; stack tilt stays below 1 deg under 950 m and tilts after the pitch kick; separation only at or above the altitude and speed targets; booster cold-gas flip occurs near apogee with engine off and `rcs_activity` > 0.15, then the first post-staging ignition is BOOSTBACK_BURN; camera/ship selection after staging; Earth hop and orbital staging ranges below.

## Earth regression (`docs/regression_results.json`)

All 3 reset trials pass with both stages `SAFE_TOUCHDOWN` (`failures: []`). New baseline after the ascent/guidance rebuild:

| Vehicle | Error from centre (m) | Fuel left (kg) | Vertical (m/s) | Horizontal (m/s) | Mission time (s) |
|---|---|---|---|---|---|
| Booster (all trials) | 1.691 | 61,213.9 | -1.361 | 0.771 | 387.9 |
| Ship (trials 1, 3) | 0.833 | 218,754.5 | -1.803 | 0.755 | 387.9 |
| Ship (trial 2) | 0.443 | 219,341.7 | -1.673 | 0.922 | 387.9 |

Independent-recovery, pause, camera cycling, manual handback, fuel-starved and unreachable-target cases still pass.

## Planet missions (automatic flight, recommended rockets)

| Mission | World | Rocket | Staging | Booster | Ship | Time (s) |
|---|---|---|---|---|---|---|
| earth_coastal_01 | Earth | Coastal Standard | 31,375 m @ 900 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 387.9 |
| earth_express | Earth | Interplanetary Heavy | 68,000 m @ 1,831 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 630.2 |
| earth_heavy_haul | Earth | Interplanetary Heavy | 34,015 m @ 1,132 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 409.0 |
| moon_touchdown | Moon | Lunar Scout | 3,003 m @ 300 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 520.8 |
| moon_high_hop | Moon | Lunar Scout | 4,000 m @ 348 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 592.6 |
| mercury_dash | Mercury | Lunar Scout | 5,004 m @ 367 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 295.8 |
| venus_descent | Venus | Interplanetary Heavy | 8,003 m @ 437 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 252.9 |
| mars_landing | Mars | Lunar Scout | 5,003 m @ 366 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 287.8 |
| saturn_rings | Saturn | Interplanetary Heavy | 10,005 m @ 517 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 221.2 |
| uranus_ice | Uranus | Interplanetary Heavy | 10,006 m @ 538 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 245.2 |
| neptune_deep | Neptune | Interplanetary Heavy | 11,854 m @ 560 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 231.8 |
| jupiter_clouds | Jupiter | Titan Ultra | 6,007 m @ 485 m/s | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 133.3 |

Earth hops are in the 30–40 km / 900–1200 m/s range (31.4 km/900, 34.0 km/1,132); Earth orbital is in the 65–70 km / 1.6–2.0 km/s range (68.0 km/1,831). Jupiter ship fuel 137,587 kg (>= 60,000 kg check passes). Booster fuel/error rows are in `docs/WORK_STATUS.md`; cold-gas flip 8.3–12.3 s, peak rate 14.7 deg/s, RCS 0.20–1.00, engine off, starts near apogee (29.6–30.0 m/s vertical), then boostback burn.

## Performance measurement (cloud browser)

- Browser: cloud Chromium, 1024 x 693, dpr 1, renderer string `ANGLE (AMD, AMD Radeon RX 9060 XT (0x00007590) Direct3D11 vs_5_0 ps_5_0, D3D11)`. Method: clear browser cache, load the preview URL fresh, wait 10.5 s + 2 s, count `requestAnimationFrame` frames for 5 s at the title screen.
- **Before:** 32 frames / 5,088.7 ms = **6.29 fps** (`?r3=before`).
- **After:** 41 frames / 5,073.2 ms = **8.08 fps** (`?r3=after&final=1`, default Balanced, shadows/MSAA off, 0.75 scale, full sky/sea, clouds).
- Probe build measurements (same browser/viewport): Low title 9.96 fps; cheap-shader 0.75 probe 9.23 fps; Balanced without shadows/MSAA 8.44 fps; Balanced default (shadows + MSAA) 4.7 fps. In-flight early rAF count 7.51 fps; pause FPS label read 8. Raw WebGL benchmarks in the same browser: simple full-screen gradient or 4-sin shader 60 fps, 400 small draw calls 60 fps, 24-iteration sin/cos/pow full-screen shader 12.65 fps. The cloud browser's fragment throughput is software-like, so 50–60 fps was not reached there; the laptop and phone targets remain unverified on real hardware.

## Web build and public browser verification

- Preview redeployed on 16 December 2026 after round 3: `index.wasm` 39,514,754 bytes, `index.pck` 317,572 bytes, `build/site/index.wasm.gz` 10,084,297 bytes, mobile head include present.
- Cloud Chromium at 1024 x 693, fresh query `?r3=after&final=1`: title loaded and defaulted to `Graphics: Balanced`; Enter started the Earth mission with HUD and touch controls; at T+01:11 the stack was at 19.25 km / 641.7 m/s in the gravity turn with the camera centered; at T+02:15 the top bar showed `TRACKING: SHIP`, `SECO AND COAST`, 60.04 km (camera stayed on ship after staging); V switched to `TRACKING: BOOSTER` (`COAST TO APOGEE`) and back to the ship; pause showed `FPS: 8`, `Graphics: Balanced`. No console errors; only WebGL ReadPixels warnings from screenshots.
- Screenshots: `docs/web-r3-title-final.png`, `docs/web-r3-pause-final.png`, `docs/web-r3-flight-early.png`, `docs/web-r3-flight-mid.png`, `docs/web-r3-flight-staged.png`, `docs/web-r3-flight-booster-view.png`, `docs/web-r3-flight-ship-view.png`.
- Not done in the browser: full flight to landing (covered headless for all 12 missions), phone viewport, touch-device testing, Low-preset click-through on the final build (covered headless and in an earlier probe build).

## Not verified in this VM

- 50–60 fps on a real laptop and 30+ fps on a phone; phone frame rate, touch input on a physical phone, portrait hint on a real device.
- Audio balance and sound output; mouse orbit feel; prolonged manual flight.
- Native OpenGL rendering/screenshots after the graphics pass; `docs/native_results.json` remains historical data from 30 October 2026.
- Mac performance; native macOS export (not produced).
- Production deployment (not done; needs Anubhav's OK). Nothing is pushed to GitHub.

---

# Round 2 verification — 16 December 2026 (launch block + Jupiter margin)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/final3/*.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root. User profile files were cleared before the run.

## Headless checks

All 17 checks exit 0 and print no `SCRIPT ERROR` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=76 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1007 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 15 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=4453` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

Checks 1–16 ran in one loop; check 17 ran separately (about 70 s) after clearing the user profile. New this round: `tests/menu_checks.gd` adds the launch-block checks (Mission Control launch, title Start button, direct `start_mission()`, Enter/launch action, message clearing, valid Titan Ultra launch, Earth baseline); `tests/planet_missions_checks.gd` adds a Jupiter ship fuel check (at least 60,000 kg left after SAFE_TOUCHDOWN).

## Launch block

- Rule: selected rocket TWR at the selected mission's world below 1.0 blocks the launch; 1.0 or more is allowed (below the recommended value still warns only).
- Guard: `GameManager.get_launch_block_reason()`, `can_launch_selected()`, `start_mission() -> bool`, `restart_mission() -> bool`. Covers title Start button, Enter/launch action, Mission Control LAUNCH SELECTED MISSION and restart.
- Message (red, wrapped): `Launch blocked: Coastal Standard has TWR 0.63 at Jupiter. It cannot lift off. Choose or build a rocket with TWR 1.00 or more. For example Titan Ultra.` Shown on the title (`LblLaunchBlocked`) and in Mission Control (`LblLaunchBlockedMC`); blocks change no game state; clears on mission/rocket change and valid launch.

## Jupiter Cloud Deck margin (`jupiter_clouds`, Titan Ultra)

| Item | Before | After |
|---|---|---|
| Apogee target | 25,000 m | 8,000 m (actual peak about 12.2 km) |
| Separation speed | 240 m/s | 300 m/s |
| Platform B x | 3,400 m | 2,200 m |
| Recovery timeout | 900 s | 750 s |
| Ship fuel left | 11,184 kg | 63,860 kg (21.3% of the 300 t tank) |
| Booster fuel left | 339,925 kg | 205,902 kg |
| Mission time | 223.2 s | 153.5 s |
| Result | SAFE_TOUCHDOWN / SAFE_TOUCHDOWN | SAFE_TOUCHDOWN / SAFE_TOUCHDOWN |

Titan Ultra parts are unchanged: `jupiter_array`, `heavy_1300`, `titan_ship`, `standard_300`, `needle_nose`, `delta_fins`, `gilded`. TWR at Jupiter is 1.388 (>= 1.3), `validate(24.79)` is empty. All 12 missions pass with recommended rockets; Earth Coastal baseline is unchanged (booster 0.485–0.506 m, ship 0.335 m, vertical about -2.97 m/s, 234.3 s, both SAFE_TOUCHDOWN).

## Web build and public browser verification

- Preview redeployed on 16 December 2026 (fresh query `?v=6`): `index.wasm` 39,514,754 bytes, `index.pck` 298,932 bytes, `build/site/index.wasm.gz` 10,084,297 bytes, mobile head include present.
- Cloud Chromium at 1280 x 720: Mission Control with Jupiter + Coastal Standard shows the red `Launch blocked: ...` message after pressing LAUNCH SELECTED MISSION; the game does not start and Mission Control stays open. Back on the title, Start Mission stays on the title (Jupiter theme, red `TWR 0.63 at Jupiter`) and shows the same message. No console errors at load; only WebGL ReadPixels performance warnings caused by screenshots.
- Screenshots: `docs/web-round2-mc.png`, `docs/web-round2-mc-blocked.png`, `docs/web-round2-title.png`, `docs/web-round2-title-blocked.png`.

## Not verified in this VM

- Touch input on a physical phone, phone frame rate/performance, and the portrait rotation hint on a real device.
- Audio balance and sound output; mouse orbit feel; prolonged manual flight.
- Native OpenGL rendering/screenshots after the graphics and planet-theme pass; `docs/native_results.json` remains historical data from 30 October 2026.
- Mac performance; native macOS export (not produced).
- Production deployment (not done; needs Anubhav's OK). Nothing is pushed to GitHub.

---

# Dream-round verification — 16 December 2026 (superseded for the launch block and Jupiter margin by round 2 above)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display. Full logs: `/tmp/final2/*.log`, summary `/tmp/final2/summary.txt`, planet mission log `/tmp/final2/planet_missions_checks.log`. Commands run from the repo root with `--headless --path . --fixed-fps 60`; `regression.gd` and `scenario_sweep.gd` also use `--disable-render-loop`; `test_inertia.gd` is at the repo root.

## Headless checks

All 17 checks exit 0 and print no `SCRIPT ERROR` line.

| # | Check | Script | Exit | Final line |
|---|---|---|---|---|
| 1 | Contracts | `tests/contracts.gd` | 0 | `CONTRACTS PASS[]` |
| 2 | Regression | `tests/regression.gd` | 0 | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `tests/edge_contracts.gd` | 0 | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | World checks | `tests/world_checks.gd` | 0 | `WORLD_CHECKS PASS checks=76 failures=[]` |
| 5 | Worlds and missions | `tests/worlds_checks.gd` | 0 | `WORLDS_CHECKS PASS checks=1007 failures=[]` |
| 6 | Camera checks | `tests/camera_checks.gd` | 0 | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `tests/staging_checks.gd` | 0 | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `tests/visual_checks.gd` | 0 | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Planet theme | `tests/planet_theme_checks.gd` | 0 | `PLANET_THEME_CHECKS PASS failures=[]` |
| 10 | Touch controls | `tests/touch_checks.gd` | 0 | `TOUCH_CHECKS PASS failures=[]` |
| 11 | Rocket builder | `tests/builder_checks.gd` | 0 | `BUILDER_CHECKS PASS failures=[]` |
| 12 | Rocket design and parts | `tests/rocket_design_checks.gd` | 0 | `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]` |
| 13 | Profile | `tests/profile_checks.gd` | 0 | `PROFILE_CHECKS PASS failures=[]` |
| 14 | Scenario sweep | `tests/scenario_sweep.gd` | 0 | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5006` |
| 15 | Menu and Mission Control | `tests/menu_checks.gd` | 0 | `MENU_CHECKS PASS failures=[]` |
| 16 | Inertia | `test_inertia.gd` | 0 | `TEST_INERTIA PASS failures=[]` |
| 17 | Planet missions | `tests/planet_missions_checks.gd` | 0 | `PLANET_MISSIONS PASS passed=12/12 failures=[]` |

`tests/planet_missions_checks.gd` was run separately (about 70 s) after clearing the user profile (`pilot_profile.cfg`, `rockets.cfg`). Checks 1–16 ran in one loop.

## Earth regression (`docs/regression_results.json`)

All 3 reset trials pass with both stages `SAFE_TOUCHDOWN` (`failures: []`). New baseline after the guidance retune:

| Vehicle | Error from centre (m) | Fuel left (kg) | Vertical (m/s) | Horizontal (m/s) | Mission time (s) |
|---|---|---|---|---|---|
| Booster (trials 1, 3) | 0.506 | 432,312.2 | −2.969 | 0.112 | 234.3 |
| Booster (trial 2) | 0.485 | 432,187.7 | −2.982 | 0.137 | 234.3 |
| Ship (all trials) | 0.335 | 189,247.1 | −2.966 | 0.068 | 234.3 |

This differs slightly from the earlier round (booster 0.023–0.254 m, ship 0.424 m, vertical about −0.91 m/s) and stays inside the safe contact limits. Independent-recovery, pause, camera, manual handback, fuel-starved and unreachable-target cases are still part of `tests/regression.gd` and pass.

## Planet missions (automatic flight, recommended rockets)

| Mission | World | Rocket | Booster | Ship | Time (s) |
|---|---|---|---|---|---|
| earth_coastal_01 | Earth | Coastal Standard | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 234.3 |
| earth_express | Earth | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 326.7 |
| earth_heavy_haul | Earth | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 209.0 |
| moon_touchdown | Moon | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 674.1 |
| moon_high_hop | Moon | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 879.6 |
| mercury_dash | Mercury | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 430.0 |
| venus_descent | Venus | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 338.9 |
| mars_landing | Mars | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 411.7 |
| saturn_rings | Saturn | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 240.2 |
| uranus_ice | Uranus | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 237.0 |
| neptune_deep | Neptune | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 245.3 |
| jupiter_clouds | Jupiter | Titan Ultra | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 223.2 |

Margins: Jupiter Cloud Deck with Titan Ultra leaves about 11 t of ship fuel (thin). Moon High Hop uses about 880 s of its 1000 s timeout. The other ten have comfortable margins.

## Web build and public browser verification

- Export: Godot 4.7.2 Web preset, single-threaded, Compatibility; `build/web/index.wasm` 39,514,754 bytes, `build/web/index.pck` 296,468 bytes; `build/site/index.wasm.gz` 10,084,297 bytes; `site/worker.js` decompresses the wasm. The preview site was redeployed on 16 December 2026 and the new game was loaded fresh in Chromium.
- Public URL: https://starship-flight-simulation-zgstmn-preview.freebuff.site (production URL not deployed).
- Title screen (new UI: mission, world, rocket, TWR, XP, rank, completed count), Mission Control (9-world map, mission cards, planet facts, build/launch buttons), Rocket Builder (parts, stats, presets, preview, save/use/close) rendered correctly.
- Jupiter selection shows the red compatibility warning: `TWR 0.63 — this rocket cannot lift off here. Build a stronger rocket.`
- Selecting Jupiter Cloud Deck, then reloading the page, restored mission, world Jupiter, rocket and planet theme (profile persistence).
- Launching ran the mission; the HUD showed the touch-control overlay. An 844 × 390 phone-landscape viewport rendered the title and results screens cleanly.
- No console errors at load. Screenshots: `docs/web-dream-title.png`, `docs/web-dream-mc.png`, `docs/web-dream-builder.png`, `docs/web-dream-jupiter.png`, `docs/web-dream-restored.png`, `docs/web-dream-launch.png`, `docs/web-dream-phone-title.png`, `docs/web-dream-phone-results.png`.
- Edge case: launching with TWR < 1 is not blocked. The rocket fails quickly and the results screen only says `MISSION CONCLUDED` / `RECOVERY FAILED`.

## Not verified in this VM

- Touch input on a physical phone, phone frame rate/performance, and the portrait rotation hint on a real device.
- Audio balance and sound output; mouse orbit feel; prolonged manual flight.
- Native OpenGL rendering/screenshots after the graphics and planet-theme pass; `docs/native_results.json` remains historical data from 30 October 2026.
- Mac performance; native macOS export (not produced).
- Production deployment (not done; needs Anubhav's OK).

---

# Previous round verification — 16 December 2026 (guidance, physics and verification pass)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), 2 vCPU, 3 GB RAM, no display.
Binary: `/tmp/godot/Godot_v4.7.2-stable_linux.x86_64` (SHA-512 checked against the official SHA512-SUMS.txt).
All commands run from the repo root. Full logs: `/tmp/final-checks/*.log`.

## Results

| # | Check | Command arguments | Exit | Time | Final line |
|---|---|---|---|---|---|
| 1 | Contracts | `--headless --fixed-fps 60 --script tests/contracts.gd` | 0 | <1 s | `CONTRACTS PASS[]` |
| 2 | Regression | `--headless --fixed-fps 60 --disable-render-loop --script tests/regression.gd` | 0 | 13 s | `REGRESSION PASS failures=[]` |
| 3 | Edge contracts | `--headless --fixed-fps 60 --script tests/edge_contracts.gd` | 0 | <1 s | `EDGE_CONTRACTS PASS failures=[]` |
| 4 | Inertia | `--headless --fixed-fps 60 --script test_inertia.gd` | 0 | <1 s | `TEST_INERTIA PASS failures=[]` |
| 5 | World checks | `--headless --fixed-fps 60 --script tests/world_checks.gd` | 0 | 1 s | `WORLD_CHECKS PASS checks=76 failures=[]` |
| 6 | Camera checks | `--headless --fixed-fps 60 --script tests/camera_checks.gd` | 0 | <1 s | `CAMERA_CHECKS PASS` |
| 7 | Staging checks | `--headless --fixed-fps 60 --script tests/staging_checks.gd` | 0 | 1 s | `STAGING_CHECKS PASS failures=[]` |
| 8 | Visual checks | `--headless --fixed-fps 60 --script tests/visual_checks.gd` | 0 | <1 s | `VISUAL_CHECKS PASS failures=[]` |
| 9 | Scenario sweep | `--headless --fixed-fps 60 --disable-render-loop --script tests/scenario_sweep.gd` | 0 | 5 s | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=4169` |
| 10 | Startup smoke | `--headless --quit-after 120` | 0 | 1 s | engine banner only, no script errors |

Each command was wrapped in the plan's `timeout` bound (180/900/120/60/120/120/180/120/300/60 s).
No check printed a `WARNING`, `ERROR`, `Leaked`/`leaked` or `SCRIPT ERROR` line. The two earlier ObjectDB leak warnings (contracts 2, regression 4) did not appear. The startup smoke log contains only the container notice `libfontconfig.so.1: cannot open shared object file` and the engine banner; that notice comes from the VM, not the project.

## Regression landing results (docs/regression_results.json)

All 3 reset trials and both independent recoveries passed. `failures: []`.

| Trial | Vehicle | Result | Error from centre (m) | Fuel left (kg) | Vertical (m/s) | Horizontal (m/s) | Mission time (s) |
|---|---|---|---|---|---|---|---|
| 1 | Booster | SAFE_TOUCHDOWN | 0.023 | 428,045.3 | −0.915 | 0.266 | 236.1 |
| 1 | Ship | SAFE_TOUCHDOWN | 0.424 | 187,580.0 | −0.902 | 0.001 | 236.1 |
| 2 | Booster | SAFE_TOUCHDOWN | 0.254 | 427,933.7 | −0.917 | 0.260 | 236.1 |
| 2 | Ship | SAFE_TOUCHDOWN | 0.424 | 187,580.0 | −0.902 | 0.001 | 236.1 |
| 3 | Booster | SAFE_TOUCHDOWN | 0.023 | 428,045.3 | −0.915 | 0.266 | 236.1 |
| 3 | Ship | SAFE_TOUCHDOWN | 0.424 | 187,580.0 | −0.902 | 0.001 | 236.1 |

Independent Booster recovery: SAFE_TOUCHDOWN. Independent Ship recovery: SAFE_TOUCHDOWN.
Adversarial fuel-starved and unreachable-target cases still fail honestly.

## Scenario sweep (21 scenarios)

- Tilt offsets ±10° (4), rate offsets ±0.2 rad/s (4), inverted and near-inverted ship flips (2), high-fuel baselines (2), low fuel above reserve (2), starvation (2), thrust 90%/110% (2), 45° large initial error with gimbal saturation (1), 120 Hz timestep pair (2): all 21 PASS.
- Booster high-fuel error 2.753 m at 60 Hz vs 2.515 m at 120 Hz (difference 0.238 m). Ship 0.406 m vs 0.409 m (difference 0.004 m).
- Low-fuel booster landed at 6.768 m error with 42.6 t left above its 35 t reserve; ship 0.158 m with 46.3 t left.
- Starvation cases ended `FUEL_EXHAUSTED` with `is_touchdown=false`.
- Gimbal demand stayed within [-1, 1] in every scenario; nominal runs hit full saturation (clamped at 1.000).

## Not verified in this VM

- Native OpenGL rendering, screenshots, sky/star/particle appearance and shader output (no display).
- Audio balance and sound output.
- Mouse orbit feel, keyboard interaction and HUD/menu visual layout at 1280x720 or larger windows.
- Frame rate and performance on the 2018 Intel MacBook Air; docs/native_results.json remains historical data from 30 October 2026 and was not rerun.
- Manual-flight feel after the new gimbal/aero/RCS actuator model.
- The failure-guard branches of tests/regression.gd (missing/freed bodies, staging or mission timeouts) — only reachable when something breaks.
- The scenario sweep printed one transient `Jolt Physics job system exceeded the maximum number of jobs` warning in the author's first run; it did not recur in the final verification run.
