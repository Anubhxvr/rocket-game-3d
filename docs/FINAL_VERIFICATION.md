# Dream-round verification — 16 December 2026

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
