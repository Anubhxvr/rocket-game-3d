# Final verification — 16 December 2026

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
