# Actuator attempt 3 — bounded gimbal TVC with independent aero/RCS budgets

Date: 16 December 2026. Status: **KEPT** — regression, contracts and edge contracts pass.

Files changed: `scripts/flight_controller.gd` only. `scripts/recovery_guidance.gd` was not changed: the new actuator model follows the existing guidance commands, so no tuning or gate change was needed.

## Why attempts 1 and 2 failed

- Attempt 1 replaced the tuned attitude loop with `kp <= 0.3`, `kd <= 0.8` and made every non-TVC torque come from a 450 kNm budget. The vehicle then had almost no attitude authority when the engine was off (belly-flop entry, aero descent, ship flip), so it never reoriented and hit the ocean. Both stages ended `OCEAN_IMPACT` at 96.3 s with almost all fuel left.
- Attempt 2 slowed the attitude rates further and did not reach staging; the regression then crashed on a null body (since guarded in `tests/regression.gd`).
- Root cause shared by both: the existing guidance was tuned around angular accelerations up to 0.45–1.0 rad/s², while the old actuator constants (450 kNm) are three orders of magnitude below the ~40–170 MNm those commands request. A single small torque budget cannot fly this fictional 400–1,450 t vehicle.

## What attempt 3 does

`_apply_physics_forces(delta)` now calls `_apply_actuators(delta)`. Guidance and manual sticks produce one body-frame torque request, allocated in order to three independent bounded actuators.

### 1. Engine thrust and thrust-vector control (TVC)

- Thrust magnitude `T = max_thrust * current_throttle` while burning with propellant.
- Gimbal deflection is a vector in the body XZ plane, bounded to `gimbal_range_deg` (8°): lateral force `F_lat <= T * sin(range)`. Total thrust magnitude is preserved: axial force is `sqrt(T^2 - |F_lat|^2)`.
- Engine acts at local `(0, -L, 0)` with `L = max(center_of_mass.y, 1 m)` (engines at local y = 0, COM above origin). Equivalent application: central force `(fx, axial, fz)` plus torque `(-L*fz, 0, L*fx)`. TVC therefore acts on pitch/yaw only; it cannot produce roll.
- `gimbal_pitch` / `gimbal_yaw` (-1..1) are the normalized deflection components; the actual deflection angle is `asin(|F_lat| / T) <= gimbal_range_deg`.
- No extra propellant is charged for gimbal deflection.

### 2. Aerodynamic control surfaces (flaps / grid fins)

- Torque budget `aero_limit = aero_control_authority * clamp(dynamic_pressure / aero_reference_pressure, 0, 1)`.
- New defaults: `aero_control_authority = 60,000,000 Nm` at `aero_reference_pressure = 10,000 Pa` (previously an unused 450,000 Nm figure). Authority is zero in vacuum, grows with dynamic pressure, and is capped.
- Spends no propellant.

### 3. Reaction control system (RCS)

- Torque budget `rcs_torque = 10,000,000 Nm` (previously 450,000 Nm).
- Handles roll and any residual torque after TVC and aero.
- `rcs_activity = min(1, |request| / rcs_torque)`; propellant burn is `rcs_activity * rcs_fuel_rate * delta` (15 kg/s at full budget). No burn when the request is zero.

### Attitude controller and a roll-axis bug fix

- `steer_towards()` still computes `cross * kp - angular_velocity * kd`, limited to `0.45 + 0.55 * rho / 1.225` rad/s², and now stores a body-frame torque request instead of applying torque directly.
- Torque is converted with the solver inertia tensor per axis: transverse inertia for pitch/yaw and axial inertia for roll. Previously the single transverse value was used on all axes. The axial inertia is ~100× smaller, so roll damping was over-gained by ~100×. This produced a sustained roll limit cycle during stack ascent (±0.94 rad/s about the long axis, ~1,155 MNm of spurious roll torque demand orders of magnitude above the lateral demand). With per-axis inertia the stack ascent uses no RCS at all and max gimbal deflection is 0.30 (2.4°).
- Manual mode uses the same allocator: sticks request `Vector3(cmd_pitch, cmd_roll*0.5, cmd_yaw) * rcs_torque`; SAS holds use `(-angular_velocity * mass * 50).limit_length(rcs_torque)` as a body request. `gimbal_pitch` / `gimbal_yaw` stay normalized telemetry/actuator state.

## Budgets and saturation during the nominal mission (usage probe)

| Phase | Frames | Max gimbal norm | Gimbal saturated frames | RCS active frames |
|---|---|---|---|---|
| Stack ascent | 1897 | 0.300 | 0 | 0 |
| Booster boostback | 1214 | 1.000 | 681 | 795 |
| Ship stage-2 ascent | 1118 | 1.000 | 9 | 0 |
| Ship SECO coast | 2558 | 1.000 | 1074 | 240 |
| Booster aero descent | 1025 | 1.000 | 2 | 190 |
| Booster landing burn | 3766 | 1.000 | 233 | 63 |
| Ship belly-flop entry | 5578 | 1.000 | 2 | 587 |
| Ship flip maneuver | 116 | 0.000 | 0 | 89 |
| Ship landing burn | 2570 | 1.000 | 105 | 0 |

Gimbal saturation means torque was capped by `L * T * sin(8°)`; no value exceeds 1.0. Ship flip uses aero (about 41.5 MNm available at q ≈ 6.5 kPa) plus a little RCS.

## Validation (all exit 0, no script errors or leak warnings)

- `timeout 180 /tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --fixed-fps 60 --script tests/contracts.gd` → `CONTRACTS PASS[]`
- `timeout 120 /tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --fixed-fps 60 --script tests/edge_contracts.gd` → `EDGE_CONTRACTS PASS failures=[]`
- `timeout 900 /tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --fixed-fps 60 --disable-render-loop --script tests/regression.gd` → `REGRESSION PASS failures=[]`, `Independent Booster: SAFE_TOUCHDOWN`, `Independent Ship: SAFE_TOUCHDOWN`
- Also passed after the change: `tests/visual_checks.gd`, `tests/staging_checks.gd`, `tests/world_checks.gd`, `tests/camera_checks.gd`, `test_inertia.gd`.
- Actuator probe (`/tmp/actuator_probe.gd`, not committed): manual steering with engine off gives `rcs_activity = 0.6` and 9.0 kg/s RCS burn with zero gimbal movement; manual +pitch with engine burning gives 1.73° gimbal deflection and zero RCS use; a 60° autopilot error saturates the gimbal at exactly 8.0°.

### Regression landing results (3 trials, same values in each)

| Stage | Result | Error (m) | Vertical speed (m/s) | Fuel remaining (kg) |
|---|---|---|---|---|
| Booster | SAFE_TOUCHDOWN | 0.023 / 0.254 / 0.023 | -0.915 / -0.917 / -0.915 | 428,045 / 427,934 / 428,045 |
| Ship | SAFE_TOUCHDOWN | 0.424 | -0.902 | 187,580 |

Before this change: booster error 0.586–0.621 m and 426.5–426.6 t; ship error 0.756 m and 187.6 t. Mission time 236.1 s (was 236.9 s). Adversarial fuel-starved and unreachable cases still fail honestly.

## Limits and notes

- The aero and RCS torque budgets are game-scale fictional values chosen from the measured torque demand of this fictional 1,450 t stack; real RCS would be far weaker. They are bounded, independent and documented, but they are not an engineering model.
- Gain values in `recovery_guidance.gd` were not changed. Attitude-rate demand limits (0.45–1.0 rad/s²) are unchanged and now saturate only when the actuators cannot deliver them.
- Headless checks only: native rendering, manual-flying feel and performance were not checked here.
