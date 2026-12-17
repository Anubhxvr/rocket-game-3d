# Round 7 state — 17 December 2026 (UI/UX redesign and First Light)

Base: `231a1bb` (round 6, verified on `main`). Branch: `freebuff/41c87f7a24d36d56889b53ba` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 7

- **Design system** — `scripts/interface_style.gd`: 14 palette tokens (void/base/glass 0.80/panel/raised/hairline/ivory/sand/muted/solar/ember/phosphor/caution/alert/sky), brief type scale with local OFL Space Grotesk (display), Inter (body), JetBrains Mono (numbers) in `assets/fonts/`, motion tokens 0/100/180/280/450/900/1300/2000 ms, theme/styleboxes and code-drawn icons.
- **Title / First Light** — `scripts/title_scene.gd`: procedural Earth limb, sun and stars; 5,234 triangles (budget 25,000), 56 particles (budget 60), 1 shadowed light, no SSAO; camera crane 2.5% over 24 s, ignite push 1.2 s +28%; title fade 900 ms. `scenes/menu.tscn` + `scripts/menu_controller.gd`: Continue/New, mission cards with target/vehicle/best/locked, Mission Control active mission + single primary FLY + secondary BUILDER, calm copy.
- **HUD** — `scripts/hud_controller.gd`: phone Simple layout from 874x402 reference (top bar 62/8/750/40; altitude 62/60 compact; alert 502/56/310/44; navball 120 pt at 437/318; stage/map/warp chips 740/112/72, 756/220/56, 756/284/56), desktop top bar h=40, altitude y=96 num_xl 52, alert 16/88/360/48, stage stack and telemetry card x=width−296 y=88/300 w=280 (fixed 298 px overflow), navball 180, bottom row y=height−124, map 16/height−290/280/150; Pro hides Simple; phone Pro clips top-left. 8 hints <=90 chars with active mission target (100 km earth_orbit_01), skippable, replay clears seen state, Pro hides by default.
- **Touch** — `scripts/touch_controls.gd`: First Light restyle, phone 874x402 layout with 62/21/8 safe areas and >=88 px targets, 6-item MORE drawer clear of MORE (outside tap closes), Lights toggle, Help pauses, haptics hooks.
- **Hangar** — `scripts/rocket_builder.gd`: one clear Builder entry from title/Mission Control; Hangar 3D preview in SubViewport using `rocket_stack.tscn` + `VehicleVisuals.build/apply_tier` (same visuals as flight), stack/parts/livery/nose/fins, 31 part buttons, no part stat/RocketMath/ComboTable changes; Esc closes to opener (QA m7 final fix with R9 note).
- **Pause/settings** — Audio/Video/Controls/Accessibility tabs; Master/Music/Effects/Mute + Haptics/Test (`scripts/haptics.gd`, `settings_store.gd` haptics/reduce_motion); pause freezes flight; Settings returns to Pause; Esc from Pause→Settings returns to Pause. Six buses and −0.3 dB limiter unchanged; no Ambience bus.
- **Map skin** — `scripts/orbit_map.gd`: First Light palette/fonts only; 22 R5 controls/labels, warp ladder, physics and auto-stop unchanged.
- **Results** — outcome card, both-vehicle rule, 2.5 s hold, results freeze, ~3.2 s sequence (reduce motion skips it), stats and Replay/Next, no exclamation marks, math unchanged.
- **Docs/screenshots** — `docs/ui_results.json` (pass, layout checks, QA fixes, null FPS per device/tier, screenshots, notes); 14 PNGs in `docs/screenshots/round7/` from `tools/render_round7_screenshots.py`, offline numpy review mock-ups marked `OFFLINE RENDER - NO GPU CAPTURE`, not Godot captures.

## Verification numbers

- `tests/round7_ui_checks.gd`: `ROUND7_UI_CHECKS PASS failures=[]` (10 sections: design tokens, title budget/fade, Mission Control, settings/audio/limiter, results sequence, Hangar preview/Esc, phone+desktop HUD layouts, QA M7/m1/m3/m4/m6/m7/m9, map skin).
- `tests/hud_checks.gd` PASS; `tests/touch_checks.gd` PASS; `tests/menu_checks.gd` PASS; `tests/builder_checks.gd` PASS; `tests/settings_checks.gd` PASS; `tests/round2_checks.gd` PASS on Mobile and GL Compatibility; `tests/round3_checks.gd` PASS; `tests/qa_round4b_checks.gd` PASS 14/14; `tests/round6_visuals_checks.gd` PASS 841; `tests/rocket_spec_checks.gd` PASS 374; `tests/rocket_design_checks.gd` PASS 654; `tests/flight_numbers_checks.gd` PASS 208; `tests/orbit_checks.gd` PASS 98 (3 runs); `tests/orbit_return_checks.gd` PASS 41; `tests/orbit_math_checks.gd` PASS 68; `tests/orbit_session_checks.gd` PASS 74; `tests/world_checks.gd` PASS 84; `tests/worlds_checks.gd` PASS 1078; contracts, edge_contracts, profile, staging, camera, planet_theme, visual, perf, audio, scenario_sweep 21/21, regression PASS; planet_missions `PLANET_MISSIONS PASS passed=12/12 failures=[]`.

## Unverified / open

- No display/Xvfb/browser/GPU/Metal in VM: real iPhone 17/Mac GPU FPS, Metal compile, real-device touch/haptics, audio sync, real-device look and real-device glass/blur are unmeasured; all FPS fields are null.
- Screenshots are offline review mock-ups, not Godot framebuffer captures.
- No preview deploy and no production deploy.
