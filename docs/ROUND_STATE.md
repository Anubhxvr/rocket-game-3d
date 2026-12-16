# Round 4b state — 16 December 2026 (QA bug-fix round)

Base: `c808f0760b2ac95672c5c14428d42d14cdfb73d7` (round 4, audio rebuild, pushed).
Branch: `freebuff/41c87f7a24d36d56889b53ba` → pushed to `main` (Anubhxvr/rocket-game-3d).

## Rules kept this round

- Budget 0 kr: no paid assets, tools, accounts or services.
- Same chat, same repo; no new git repo, no force push, no history rewrite.
- Preview deploy NOT attempted (live preview belongs to another chat; production not deployed).
- Round 4 audio untouched: `scripts/audio_manager.gd`, `scripts/engine_rig.gd`, `scenes/engine_rig.tscn`, `default_bus_layout.tres`, `assets/audio/*`, `tests/audio.gd` and the round-4 sections of `docs/audio_results.json` were not changed. No audio code was edited in round 4b.
- Quality guard: look and audio kept; no feature cut to pass a test.
- Round 5 (orbit ascent, deorbit, reentry, map, warp) NOT started.

## Findings fixed (20/20, each with a test)

| ID | Fix | Main file:line | Test |
|----|-----|----------------|------|
| C1 | Manual landing gear: `deploy_legs(h < 150)` outside autopilot guard, edge-triggered | `scripts/recovery_guidance.gd:176-179` | `qa_round4b_checks` 12_C1_manual_touchdown |
| M1 | Input focus/modal guard; R only when active and unpaused | `scripts/game_manager.gd:534-578` | `qa_round4b_checks` 1_M1_builder_probe |
| M2 | Shared `LAUNCH_TWR_MIN = 1.05` in guard, countdown, menu, validate | `scripts/staging_manager.gd:12,257`, `scripts/game_manager.gd:139-159` | `qa_round4b_checks` 2_M2_twr_threshold |
| M3 | Complete stack failure results (cause, stage, elapsed, fuel) + cause line + stronger-rocket next step | `scripts/staging_manager.gd:180-216`, `scripts/game_manager.gd:889-945`, `scripts/menu_controller.gd:554-649` | `qa_round4b_checks` 3_M3_stack_failure |
| M4 | Independent stage visual scaling; legs in body space | `scripts/flight_controller.gd:315-353`, `scripts/vehicle_visuals.gd:103-112` | `qa_round4b_checks` 4_M4_heights |
| M5 | Livery/nose/fins applied to 3D stack, booster, ship | `scripts/vehicle_visuals.gd:6-112`, `assets/vehicle_surface.gdshader:4-20` | `qa_round4b_checks` 5_M5_design_visuals |
| M6 | Results freeze: pause tree, release input, hide HUD/touch, ignore shortcuts | `scripts/game_manager.gd:851-867`, `scripts/hud_controller.gd:211-218` | `qa_round4b_checks` 11_M6_results_freeze |
| M7 | Pro HUD hides SimpleCluster, content-sized panel inside viewport | `scripts/hud_controller.gd:184-209,992-1010` | `qa_round4b_checks` 6_M7_pro_hud + `hud_checks` |
| M8 | OFF COURSE only in FLIP_MANEUVER / LANDING_BURN / TERMINAL_TOUCHDOWN | `scripts/hud_controller.gd:325-339` | `qa_round4b_checks` 7_M8_off_course + `hud_checks` |
| m1 | MORE drawer below both buttons; outside tap closes without firing | `scripts/touch_controls.gd:452-458,639-650` | `qa_round4b_checks` 8_m1_m2_touch + `touch_checks` |
| m2 | STAGE not in manual-only dim list; no message overwrite | `scripts/touch_controls.gd:20,945-952` | `qa_round4b_checks` 8_m1_m2_touch + `touch_checks` |
| m3 | Help pauses active flight, closing resumes only if it paused | `scripts/menu_controller.gd:466-483` | `qa_round4b_checks` 10_... + `touch_checks` |
| m4 | Lights search from root (not sun/engine light), shared flag, reset on title/restart | `scripts/game_manager.gd:828-849`, `scripts/flight_controller.gd:530` | `qa_round4b_checks` 10_... |
| m5 | Music slider verified audible, mute works, persists (no code change) | `scripts/audio_manager.gd:232-254,655-686` | `qa_round4b_checks` 10_... |
| m6 | Esc closes topmost: Settings → Pause → resume | `scripts/menu_controller.gd:485-503` | `qa_round4b_checks` 9_m6_m7_escape |
| m7 | Esc closes builder and returns to opener (title or Mission Control) | `scripts/menu_controller.gd:811-824` | `qa_round4b_checks` 9_m6_m7_escape |
| m8 | Engine rig stops on pause, conclusion, return_to_menu (verified, no audio code change) | `scripts/game_manager.gd:211-222,868-871` | `qa_round4b_checks` m8_engine_rig_stop |
| m9 | Replay hints button text/meta reset in `_refresh_settings_ui()` | `scripts/menu_controller.gd:385-387` | `qa_round4b_checks` m9_replay_hints |
| m10 | No zero-fuel fail while contact_time > 0 and touchdown safe | `scripts/recovery_guidance.gd:159-167` | `qa_round4b_checks` 12_C1_manual_touchdown |
| m11 | `LaunchSite.stop_emitters()` on every conclusion path | `scripts/launch_site.gd:81-83`, `scripts/staging_manager.gd:204-213` | `qa_round4b_checks` 3_M3_stack_failure |

Full per-finding record: `docs/qa_fixes_results.json`.

## Test numbers (Linux headless VM, Godot 4.7.2)

- New: `tests/qa_round4b_checks.gd` — `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` (covers audit checks 1–12 and all 20 findings).
- Existing 24 headless runs: all exit 0, 0 failures.
  contracts, regression, edge_contracts, world_checks, worlds_checks, camera_checks, staging_checks, visual_checks, planet_theme_checks, touch_checks, hud_checks, builder_checks, rocket_design_checks (601), profile_checks, menu_checks, settings_checks, round3_checks, scenario_sweep (21), test_inertia, perf_checks, planet_missions_checks (12/12), round2_checks Mobile, round2_checks GL Compatibility, audio.gd fast.
- `tests/audio.gd` fast: `AUDIO_CHECKS PASS failures=[]`.
- `tests/audio.gd -- --full-mission` (real time): exit 0, `AUDIO_CHECKS PASS failures=[]`, duration 394.6 s, Master peak -6.02 dB, booster/ship SAFE_TOUCHDOWN, 0 new audio nodes. `docs/audio_results.json` kept byte-identical to round 4 (not overwritten).
- Updated existing tests: `tests/hud_checks.gd`, `tests/touch_checks.gd`, `tests/menu_checks.gd`, `tests/visual_checks.gd`, `tests/regression.gd` (unpause after results freeze before independent controller checks).

## Open items / unverified

- No iPhone 17 or Intel Mac hardware: real-device audio, FPS, touch feel and persistence not run.
- Preview deploy not attempted this round; live preview still serves round 3. Production not deployed.
- Real-speaker mix balance and synthesized asset taste not judged by ear.
- Round 5 (orbit ascent, deorbit, reentry, map, warp) not started.
