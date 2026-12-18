# Round 16b part 2 work status — 18 December 2026 (planet visuals wired into the game)

Round 16b part 2 wires all six items on base `5e3cd2e`: title Earth, flight globe, shared map preview, portrait badges, tier handling and boot preload. New files: `scripts/planet_preview.gd`, `scripts/planet_portrait_badge.gd`, `tests/round16b_wiring_checks.gd`, `docs/round16b_wiring_results.json`. Edited: `scripts/title_scene.gd`, `scripts/boot_controller.gd`, `scripts/game_manager.gd`, `scripts/quality_tier.gd`, `scripts/menu_controller.gd`, `scripts/round14_flight_ui.gd`, `scripts/round13_ui.gd`, `tests/round14e_startup_checks.gd`, `tests/round16b_planet_checks.gd`, docs + README. No cloud, physics, mission, preset, ladder, save, settings or old-atlas file change.

Tests: `tests/round16b_wiring_checks.gd` **PASS checks=220 failures=0** (tier per screen, one shared SubViewport reused for 9 worlds, 20/15 Hz, rings, cloud hashes, portraits, Low baked paths, shader preload, old `planets.png` users, 844x390 fit). `round16b_planet_checks` PASS 901; `round14e_startup_checks` PASS 80. Full suite **48/48 PASS** (`round3_checks` rerun after headless macOS zip rebuild 70,407,026 B; `test_mission_simulation.gd` run alone). Title visible ms: base median 3347.5, wired median 3096.7. Unverified/needs device: Mac/iPhone 17 Metal compile, real look at 844x390, FPS, ring look/camera fit, title/MC/map first-open hitch and launch time, Low web/device.

---

# Round 16b part 1 work status — 18 December 2026 (planet visuals layer, standalone)

Round 16b part 1 builds standalone planet visuals for all 9 worlds: offline data, assets, shaders, builder and tests. Base `ecd188b`; 0 kr, offline generated assets, High look, no scene/UI wiring, no `BOOT_RESOURCES` change.

New files: `tools/render_planet_textures.py`, 17 maps + `assets/planets/manifest.json`, `assets/ui/planet_portraits.webp` (768x576, 4x3 x 192 px, 9 filled), new `.import` files, `scripts/planet_db.gd`, `shaders/planet_surface.gdshader`, `shaders/planet_ring.gdshader`, `scripts/planet_visual.gd`, `tests/round16b_planet_checks.gd`, `docs/round16b_results.json`; docs updated. No existing runtime script, scene, cloud file or test script edited.

Sizes: `assets/planets/` 224,039 B (maps 220,330 B + manifest), q85; atlas 27,578 B. High = Balanced loaded maps 220,330 B (caps 8.5 MB / 2.5 MB); Low atlas only 27,578 B (cap 0.6 MB). Old `assets/ui/planets.png` kept.

Tests: `tests/round16b_planet_checks.gd` **PASS checks=911 failures=[]** (12 groups; manifest hashes, caps, atlas, DB rows/reuse, rings, shader parse, tier meshes, ring mesh, builder API, determinism, offline/invariants). Existing **46/46 scripts PASS** (15 rerun after a cloud runner restart; `round3_checks` reran alone PASS after rebuilding the gitignored macOS zip 70,394,382 B). Total **47/47 green**. Unverified/needs device: Mac/iPhone 17 Metal compile, real look and frame cost, ring shadow visuals, screenshots; part 2 scene wiring not built.

---

# Round 14e work status — 17 December 2026 (startup and loading repair)

Round 14e fixes seven startup/loading defects from a read-only code review. Base `c5c7d20`; 0 kr, offline, High look full, no deploy. No look, token, physics, cloud drag, mission, preset, ladder, save or settings changes.

Changed: `scripts/boot_controller.gd` (launch-site failure poll + BOOT_RESOURCES cloud/title assets + hold loader until title frame), `scripts/loading_runner.gd` (paint frame before each blocking step), `scripts/menu_controller.gd` (four real launch step jobs, yield between jobs, state-driven poll), `scripts/game_manager.gd` (Enter delegates to `_on_launch_pressed()` on the title screen), `scripts/title_scene.gd` (external shaders + `set_active_backdrop_paused`), `scripts/cloud_overlay.gd` (no dry redraws), new `assets/title_earth.gdshader`, `assets/title_atmosphere.gdshader`, `assets/title_sun_halo.gdshader`, new `tests/round14e_startup_checks.gd`, `tests/menu_checks.gd` (wait for staged launch instead of fixed frames), docs + README.

Tests: new `tests/round14e_startup_checks.gd` **PASS checks=69 failures=0** (exit 0). Existing `round14c_loading_checks.gd` PASS checks=103. Full suite **all 46 scripts PASS** (45 existing + new); first 2-worker pass had timing/save-interference failures in 7 scripts, all reran alone PASS after the `menu_checks` wait update. Mac export zip rebuilt headlessly for `round3_checks` (68,372,157 B). Screenshots: not captured (headless). Unverified/needs device: real Mac/iPhone Metal title look, shader compile, first-frame hold, loader paint timing, touch and audio.

---

# Round 14d work status — 17 December 2026 (UI detail: Simple / Advanced)

Round 14d adds a saved UI detail setting (`Simple` default / `Advanced`) with one central helper, settings UI, label swaps and Advanced-only rows on flight HUD and orbit telemetry. Base `72f3e2a`; 0 kr, offline, High look full, no deploy. Physics, flight outcomes, missions and existing save data are identical in both modes.

New files: `scripts/ui_depth.gd`, `tests/round14d_ui_depth_checks.gd`, `docs/round14d_results.json`. Edited: `scenes/menu.tscn` (`UI DETAIL`, `○ Advanced`, `LblUiDetailHelp`), `scripts/menu_controller.gd` (Simple/Advanced texts, helper styling/tab, compact 844x390 settings layout), `scripts/hud_controller.gd` (HUD mode captions/toggle, `ProDetailBox` Advanced-only rows, neutral V/S, orbit detail values), `scripts/round14_flight_ui.gd` (DV caption, MapRound14 labels, human time), `scripts/orbit_map.gd` (Simple/Advanced labels, human time, phase angle/ejection angle, detail lines, Simple Speed change left definition, Advanced Ship dv), `scripts/settings_store.gd` (comment only), `scripts/help_content.gd` (shortcut label), docs + README. No existing test changed.

Design: `UiDepth.is_advanced()` reads existing `settings.cfg` v1 key `hud_mode` (`simple` / `pro`); settings version stays 1 and main save stays `VERSION = 3`. `UiDepth` provides `is_advanced()`, `label()`, `phase_lead_text()`, `definition()`, `human_time()`, `detail_visible()` and `apply_detail_row()` for future map/target card/docking. Simple HUD cluster stays at four primary numbers (Altitude, Speed, throttle, stage); Advanced adds exact terms and five detail rows (orbital period, eccentricity, inclination, time to node, heat when known). Simple orbit map includes the info line `Speed change left: How much faster or slower the ship can still go.` Protected files unchanged (RocketMath, ComboTable, 37 mission defs, 9 presets, 15 ladder steps, save `VERSION = 3`).

Tests: `tests/round14d_ui_depth_checks.gd` **PASS checks=158 failures=[]** (exit 0). Full suite **all 45 scripts PASS** (44 existing + new). First pass of new test failed 4 checks (compact helper autowrap height, HUD detail row widened Pro panel, missing Advanced map Ship dv); fixed layout/format and reran PASS. Initial 4-worker suite pass on the 2-core VM had two timing-only failures (`orbit_checks` map update 1.007/1.727 ms vs <1 ms; `round9_builder_checks` RocketMath best 0.1478 ms vs <0.1 ms) and `round3_checks` missed the gitignored local macOS zip; rebuilt zip headlessly, reran orbit, round3 and round9 alone PASS; `planet_missions_checks` and `test_mission_simulation` ran alone PASS after runner restart. Screenshots: not captured (headless). Unverified/needs device: real iPhone/Mac Metal look, real touch long-press feel, real frame time, browser layout outside headless test sizes.

---

# Round 16 work status — 17 December 2026 (complete: step 1 + R16c cloud drag gate and proof)

Round 16 adds local cloud decks (Layer 2), fly-through density/overlay, Engine-only low-pass + `cloud_rush.ogg`, cloud camera trauma, and R16c cloud drag in `FlightController`. Base `9567fb4`; step 1 shipped at `dc2e74e`; R16c built on that tip. 0 kr, offline generated assets, High look full, no deploy.

R16c changed: `scripts/cloud_db.gd` (drag constants, closed-form bound, k guard, environment gate, max-half lookup), `scripts/flight_controller.gd` (`cloud_drag_enabled` default true, flight-sim-only gate using `CloudDensity.sample`, opposite-velocity force `mass * k * 9.81 * density`, diagnostics and `_ready` k assert), `scripts/cloud_decks.gd` (`take_over_path` fallback path fix), `tests/round16_cloud_flight_checks.gd` (drag gate, protected hashes/counts, 37x9 plan, 3 full trial hops; 300 -> 703 checks), docs + README. No changes to `RocketMath`, `ComboTable`, presets, `MissionDefs`, ladder or save format.

R16c results: k=0.03; `dv_max = k * 9.81 * 2 * half_m / 300`; all 7 decks <= 15 m/s, worst Venus half 6 km = 11.772 m/s; guard k=0.06 gives 23.544 m/s > 15 and is rejected. 37 defs x 9 presets = 333 plan pairs, 0 differences. Three headless trial hops match with drag on/off: `earth_coastal_01` both `MISSION_COMPLETE`/booster+ship `SAFE_TOUCHDOWN` (drag on 6546 events, max density 0.718); `earth_orbit_01` both `MISSION_COMPLETE`/`SAFE_TOUCHDOWN`/`STABLE_ORBIT` (drag on 6896 events, max density 0.742; apo 100.61 vs 100.59 km, peri 99.91 vs 99.89 km); `moon_touchdown` both `SAFE_TOUCHDOWN` with 0 drag events (airless). k was not halved. Protected SHA-256 hashes asserted for RocketMath, ComboTable, RocketDesign, MissionDefs, CampaignLadder, SaveStore; counts 37 defs, 9 presets, 15 ladder steps, save VERSION 3.

Tests: `tests/round16_cloud_flight_checks.gd` **PASS checks=703 failures=[]** (exit 0, 436 s). Full suite **44/44 green on final code**: first pass 42/44 in 3112 s (only round13 and round14c failed from missing local asset `.import` files); restored imports with Godot `--import`, verified `default_bus_layout.tres` unchanged, reran both plus audio PASS. Per-run details and trial numbers in `docs/round16_results.json`.

Step 1 still included: puff atlas 47,598 B / half 15,860 B; 11 cloud WebP total 271,244 B <= 600 KB; `cloud_rush.ogg` 40,443 B 2.4 s seamless loop. Earth deck proxies High 3 groups/60 sprites, Balanced 2/46, Low merged 1/16; total 5/4/2 with shell layers; `draw_call_proxy()` stays shells-only (40 km 2/2/1). Density 0 outside decks, entry 0.05, whiteout start 0.15, caps 0.55/0.35/0.20, Low flat 0.20, droplets 16-32. Flight: fog 0.6/1.5 s, low-pass 18k->2.2k/0.25 s, rush 0.25/0.15/0, trauma 0.40*buffer, exit 0.8/1.5/<=1/<=1.2 s, wetness dries 0.05/s, reduced motion cloud trauma 0, Low one 2 px nudge. Low sun tint <=2 Hz; low-pass on Engine bus only; 6 buses and AudioManager 18 children unchanged. Step 1 existing expectation updates only: round15 l2/WebP count 9->11; audio 30->31 with cloud_rush loop; audio asset checker cloud loop.

Screenshots: **not captured** (headless dummy renderer, 0 PNGs). Unverified/needs device: real Metal/iPhone look/frame time, shader compile/fill rate, overlay/deck/droplet/streak/2 px nudge visuals, cloud drag feel, audio low-pass listening, macOS runtime, touch; no Intel Mac run yet (planned after 08:00).

---

# Round 14c work status — 17 December 2026

Round 14c adds a clean opaque Aether Space Program loading screen with real asset/work progress at app open (`scenes/boot.tscn` main scene) and before the first UI mission launch, moves the hidden 6,400-row ComboTable startup work to a worker thread, and instruments the startup path for the real Mac stall gate. 0 kr, offline, High look full, no deploy; physics, missions, presets, ladder, save format, clouds, `RocketMath` and `ComboTable` math/values are untouched.

New files: `scenes/boot.tscn`, `scripts/boot_controller.gd`, `scripts/loading_runner.gd`, `scripts/loading_screen.gd`, `scripts/loading_trace.gd`, `tests/round14c_loading_checks.gd`, `tools/measure_round14c_loading.gd`, `docs/round14c_results.json`. Edited: `project.godot` (boot main scene + `[boot] defer_audio_init=true`), `scripts/combo_table.gd` (`build_progress` only), `scripts/audio_manager.gd` (deferred init + threaded boot load + `ensure_loaded`), `scripts/game_manager.gd` (staged boot helpers + split mission start; sync `start_mission()` kept), `scripts/menu_controller.gd` (boot split, lazy Builder, staged UI launch with same gates), `scripts/title_scene.gd` (staged build), `scripts/rocket_builder.gd` (lazy-open Hangar preview name collision fix), docs + README. No existing test file changed.

Loading rule: progress only from real job fractions/done; no timer/frame progress, no minimum display time; instant steps finish immediately. Timeout only drives error view (TRY AGAIN retryable steps / QUIT). Boot jobs: systems, flight_data (worker thread; joins before menus/main; SHA-256 old = new `436b1a9b8219df9e04df7b2287770d54f045f97d8f4ca8a9ee8809f239bf3c54`), audio (30 threaded streams), assets (28 threaded resources), launch_site, launch_pad, menus, title_view. Staged UI launch passes existing base + mission gates before prepare/spawn/activate jobs.

Tests: new `tests/round14c_loading_checks.gd` fails on base `bf069c1` (`checks=6 failures=6`, exit 1) and passes on new code (`checks=103 failures=0`, exit 0). Full suite **43/43 PASS** on final code (details in `docs/round14c_results.json`); first pass had one lazy Builder-related Round 7 hangar name collision, fixed and rerun.

Measurements (headless Linux cloud, not Mac): cold combo build `78.8 ms` (job `82 ms`), warm cache `2.11 ms` (job `3 ms`); boot to title `4292.8 ms` cold / `3955.3 ms` warm; click to first flight frame `42.7 ms` cold / `29.3 ms` warm; loader first frame `8.9 / 10.9 ms`. Exact per-step cold/warm numbers and the phased Mac checklist are in `docs/round14c_results.json`.

Unverified/needs Mac: Metal pipeline compile time, real exported-Mac stall cause, loader look/fonts, window focus/restore, Gatekeeper first-launch/signing/notarization, real GPU hang. No cloud screenshots (headless dummy renderer).

---

# Round 14b work status — 17 December 2026

Round 14b repairs all 12 Round 13/14 UI screens (Title, Mission Control, Campaign, Results, Tech Tree, Builder, Preflight, Hangar, Flight HUD, Map, Pause, Help) at 844x390 and 1280x720 on base `f51d5d7`. Scope stayed repair-only: 0 kr, High look full, no deploy, no loading screen (next round), no changes to flight/orbital physics, save, missions, clouds, `RocketMath`/`ComboTable`, part stats, XP/ladder or audio.

Root causes fixed: legacy screens/controls showed through the new R13/R14 layers; mixed anchor/offset layouts and stray overlapping controls; Help reader width fed back from its own scroll size (1600000 px wide layout); compact panels exceeded 844x390; R14 HUD/Map did not render in a real mission; Map opened before staging fell back to the legacy minimap; Results medals stayed visible on desktop; MC planet-facts button was 44 px; Tech Tree header/detail controls collided. Sky seam cause: **not Round 15** — Round 14 `UIBackdrop` drew its additive `CloudBand` rotated -9 degrees over the opaque Earth plate and stayed visible in flight; it is now hidden whenever flight is active.

Files edited: `scripts/round13_ui.gd`, `scripts/round14_ui.gd`, `scripts/round14_flight_ui.gd`, `scripts/menu_controller.gd`, `scripts/rocket_builder.gd`, `scripts/help_screen.gd`, `scripts/hud_controller.gd`, `scripts/orbit_map.gd`, `scripts/touch_controls.gd`, `tools/capture_ui_screenshots.gd`, docs + README. New: `tests/round14b_ui_layout_checks.gd`, `docs/round14b_results.json`. No existing test file was edited; touch drawer map keeps the legacy minimap before staging (HUD toggle opens the orbit map with a display-only preview session; real session takes over at staging).

Tests: new `tests/round14b_ui_layout_checks.gd` fails on the old code (`ROUND14B_LAYOUT checks=2066 failures=202`, exit 1) and passes on the new code (`checks=1990 failures=0`). Full suite: **42/42 PASS** (41 existing + round 14b, 1645 s total, 0 failures, 0 script errors; per-run logs `/tmp/r14b_suite/`). No existing assertion was weakened or deleted; no legacy expectation needed updating.

Screenshots: **not captured** — headless has no renderer and 0 PNGs were written; all 36 entries in `docs/screenshots/round14/manifest.json` stay `"not captured: headless has no renderer"`. `tools/capture_ui_screenshots.gd` starts an earth_orbit_01 mission with Orbit Runner for `flight_hud`/`pause`, opens Map through `hud.toggle_orbit_map()` for `map`, and keeps the 12 screens x 3 sizes flow for a non-headless Mac run. Unverified: real Mac captures/look/font metrics, real GPU cost, device touch/haptics, real post-staging map session, web runtime.

---

# Round 15 work status — 17 December 2026

Round 15 adds the cloud core on accepted round 14 (`bc2e427`): 9-world cloud data, Layer 1 orbital shells, Layer 0 sky cirrus, Layer 3 ground shadow, and the title Earth shell. 0 kr, offline textures only, High look full, no deploy. No changes to flight/orbital physics, `RocketMath`, `ComboTable`, parts/presets, missions, ladder, XP table, save format, audio, or UI. Layer 2 billboard decks, whiteout, fly-through, puff atlas and round 16b planet spheres/rings are out of scope.

New files: `scripts/cloud_db.gd`, `scripts/cloud_system.gd`, `assets/cloud_shell.gdshader`, `assets/clouds/*.webp` (9), `tools/render_cloud_textures.py`, `tools/encode_cloud_textures.gd`, `tests/round15_cloud_core_checks.gd`, `docs/design/clouds.md`, `docs/AGENT_CONTRACT.md`, `docs/round15_results.json`. Edited: `assets/atmosphere.gdshader`, `assets/ground.gdshader`, `scripts/curved_ground.gd`, `scripts/game_manager.gd`, `scripts/quality_tier.gd`, `scripts/title_scene.gd`, `scenes/main.tscn`, `export_presets.cfg`, docs + README.

Assets: 9 WebP q0.85 files, total **207,786 B** ≤ 614,400 B budget; each 1024×512 map ≤32,926 B ≤ 61,440 B target; deterministic SHA-256 match against a fresh generator run (exact bytes/hashes in `docs/round15_results.json`).

Layers: High Earth draws 2 shells + detail erosion + half-res 3-octave sky cirrus + 64 km L3 shadow mask; Balanced draws 2 shells base texture + baked single-sample cirrus + one pad shadow blob; Low draws 1 shell base texture, no erosion, no cirrus, no L3, sun uniform ≤2 Hz. Jupiter L3 off; L0 cirrus Earth only; Moon/Mercury zero shells. Title budget 7,538 triangles with the Earth shell. Data has 31 cloud colour hex literals in `cloud_db.gd` and none in the other new cloud files.

Tests: `tests/round15_cloud_core_checks.gd` `ROUND15_CLOUD_CORE_CHECKS PASS checks=569 failures=[]`; player smoke `ROUND15_PLAYER_SMOKE PASS start_alt=5m climbed_alt=40000m shell_fade=1.000 high_cirrus=1 balanced_cirrus=2 low_cirrus=0 proxy_high=2 proxy_balanced=2 proxy_low=1 returned_alt=5m returned_fade=0.000`. Full suite **41/41 PASS** (40 existing + round 15, 1907.4 s); GL Compatibility-method extra runs of round2 and round15 PASS. `round3_checks` PASS after rebuilding untracked `build/macos/AetherSpaceProgram.zip` (68,127,406 B).

Screenshots: **no PNGs written**. Headless has no renderer; `docs/round15_results.json` records `"screenshots": "not captured"` and lists the unverified device checks (real Metal/iPhone look, GPU cost/fill rate, half-res sky visual on device, web runtime, colour tuning, title look).

---

# Round 14 work status — 17 December 2026

Round 14 extends the round 13 tokens + kit to the remaining screens (Tech Tree, Preflight, Hangar, Pause, Help, Flight HUD, Map) plus the passive contact-flash and engine-heat hooks on accepted round 13 (`737e90a`). 0 kr, no paid assets/network/deploy. No changes to flight physics, RocketMath/ComboTable, 30 part stats, mission defs, XP tables, audio, R6 visuals, save schema, trial cut, or the 4 round 13 screens' behaviour.

New files: `scripts/round14_ui.gd`, `scripts/round14_flight_ui.gd`, `tests/round14_ui_screens_checks.gd`, `tools/capture_ui_screenshots.gd`, `docs/round14_results.json`, `docs/screenshots/round14/manifest.json`. Edited: `scripts/ui_tokens.gd` (SCRIM), `scripts/tech_tree_ui.gd`, `scripts/help_screen.gd`, `scripts/menu_controller.gd`, `scripts/rocket_builder.gd`, `scripts/hud_controller.gd`, `scripts/orbit_map.gd`, docs + README. No existing test file changed.

Tests: `tests/round14_ui_screens_checks.gd` PASS (see `docs/round14_results.json`); full suite 39 existing + new = 40 runs, results in `tests/_logs/suite/round14_suite.json`; `round3_checks` needed the gitignored macOS export rebuilt headlessly (65,518,400 B).

Screenshots: NO PNGs written. Headless has no renderer, so `docs/screenshots/round14/manifest.json` records `"not captured: headless has no renderer"` for all 36 entries. `tools/capture_ui_screenshots.gd` captures all 12 screens × 3 sizes into `docs/screenshots/round14/` on a real renderer. The look is unverified until those frames exist.

Notes: the brief says "remaining 8 screens" but lists 7 headings; all 7 + the 2 hooks are covered and the discrepancy is recorded in the results JSON. Engine heat widget is hidden by default because no engine temperature telemetry exists yet; `set_engine_heat(k, state)` is the documented hook. Contact flash is exposed via `HUD.trigger_contact_flash(amber)` with no gameplay trigger. Tech Tree detail UNLOCK/? are custom `TapAction` Controls to keep room 11B's 32 visible buttons. Pause rows align to legacy PauseMenu buttons (desktop 88 px rows; phone 360×300 sheet with 52 px visual rows; legacy buttons remain actual touch targets). Flight check FIX opens the builder and the first missing/locked slot palette; mission rows come from existing validation only.

Open / unverified: real Metal/iPhone 17 look, font metrics, 11 px legibility, real GPU frame time, haptics, touch feel, real screenshots; StoreKit/TestFlight unchanged.

---

# Round 13 work status — 17 December 2026

Round 13 builds the "First Light — Instrument Grade" UI foundation on accepted round 12 (`9755c04`): one token file, 14 shared-kit elements, and Title / Mission Control / Campaign / Results rebuilt on them. 0 kr, no paid services/network/deploy. No changes to flight physics, RocketMath/ComboTable values, 30 part stats, mission defs, XP tables, audio, R6 visuals, save schema or trial cut. Other 8 screens, clouds, contact feedback, engine heat, 3D editor, new parts and Space Agency building stay out of scope.

New files: `scripts/ui_tokens.gd`, `scripts/ui_kit/` (14 kit scripts), `scripts/round13_ui.gd`, `assets/ui/planets.png`, `tools/gen_planet_atlas.gd`, `tools/capture_round13_screenshots.gd`, `tests/round13_ui_kit_checks.gd`, `docs/round13_results.json`, `docs/screenshots/round13/` (12 PNG + manifest). Edited: `scripts/menu_controller.gd` (Round 13 hooks, cleared/hidden campaign hint, hidden legacy duplicate labels), docs + README. No existing test file changed.

Tests: `ROUND13_UI_KIT_CHECKS PASS checks=941 failures=[]`; full suite 39 runs (38 existing + round13) ALL PASS (`tests/_logs/suite/final_summary.txt`); round3_checks needed the gitignored macOS export rebuilt headlessly (65,409,898 B) and reran PASS. Key existing runs unchanged: round7 PASS, round8 970, round10 2133, round11_ui_feel 918, round11b 1477, round12 1187, menu_checks PASS.

Screenshots: 12 captures attempted at 844×390, 1280×720, 1565×720 for Title, Mission Control, Campaign and Results. Headless dummy renderer exposes no viewport texture → 0 real captures; 12 flat blank single-colour placeholders written and labelled in `docs/screenshots/round13/manifest.json`. Do not claim a look for them.

Draw proxy (visible rects + kit nodes + backdrop): High Title 19 / MC 30 / Campaign 21 / Results 18 (UI budget 70); Balanced 9/24/20/16 (budget 55); Low 7/22/18/13 (budget 40); backdrop 8/7/5 within 12/8/5. Details and tier sets in `docs/round13_results.json`.

Open / unverified: real Mac Metal look, font metrics/11 px legibility, real iPhone look/touch feel, real GPU frame time, haptics, real screenshots, StoreKit/TestFlight. Round 14 can extend the kit to the other 8 screens.

---

# Round 12 work status — 17 December 2026

Round 12 makes flight survive failure and interruption on top of accepted round 11B (`07b1631`). No changes to flight physics, RocketMath/ComboTable values, 30 part stats, audio, R6 visuals, trial cut or XP table/node placement; 0 kr, no paid services/network/deploy.

New scripts: `scripts/flight_snapshot.gd`, `scripts/failure_cause.gd`. New test: `tests/round12_flight_safety_checks.gd`. New doc: `docs/round12_results.json`. Edited: `scripts/interplanetary_rules.gd` (I11 7700 / I12 7600 overrides), `scripts/campaign_ladder.gd` (briefs 7,700 / 7,600), `scripts/save_store.gd` (v3, active-flight slot, previous-good and progression-safe copies, failure streak, migration), `scripts/game_manager.gd` (flight tracking, checkpoints, autosave at phase start/staging/pause/focus/close, conclusion debrief, XP-once guard, retry from phase/launch, assist offer, save-and-exit, resume), `scripts/interplanetary_ui.gd` (docking/transfer autosave hooks), `scripts/menu_controller.gd` (resume cards on Title/MC, debrief controls, Pause safety row, layouts, compact rules, title wrap fix); tests updated `tests/round8_checks.gd`, `tests/round10_interplanetary_checks.gd`, `tests/round11b_content_checks.gd` for version 3 and retuned I11/I12.

I11/I12 retune: only mission requirement numbers changed. Exhaustive 6400-combo probe: 0 unreachable ladder steps; I11 feasible 22, best margin 5.49% (`jupiter_array, orbital_1800, vacuum_9, xl_1000, needle_nose, stub_fins, arctic_white`), min p_req 193,491.4 kg; I12 feasible 46, best margin 6.88% (`titan_cluster, orbital_1800, vacuum_9, xl_1000, needle_nose, stub_fins, arctic_white`), min p_req 187,487.4 kg. Old/new: I11 9900 → 7700 m/s, I12 8250 → 7600 m/s.

FlightSnapshot: plain dict version 1 with mission id, step, design, stage, vehicles (pos/vel/quat/ang vel/propellant/engine/docked/tanker), body/orbit, flags/objectives, time/warp, camera, active phase, pending result. Phases: `pad, ascent, max_q, staging, orbit_insertion, transfer_burn, coast, arrival, docking, landing`. Explicit maps hop (7), earth_orbit (7), m_mission (10), trial (7); all 31 existing map entries round-trip. Header `Resume: M04, coast, T+ 1:05`. Checkpoints at phase start, after staging, docking and transfer.

Failure debrief: `scripts/failure_cause.gd` 11 rules; 12-case matrix; title + sentence + key numbers + hint; primary `Retry from [phase]` uses last checkpoint at/before failure phase else launch; `Retry from launch`; no auto-skip/auto-retry; third consecutive failure at same mission+phase shows one offer (autopilot assist for ascent/staging/orbit_insertion/coast/landing, one targeted coach tip otherwise); success resets counter; counter persists; XP only on success and never twice on retry/restart/resume.

Save v3: `save.cfg` main, `save.cfg.prev` one previous good, `save.cfg.safe` progression-only (used only when main+prev unreadable; flight/failures cleared). Temp write then replace; corrupt main loads prev and backs up `save_bad_<n>`; both-bad keeps campaign/XP/unlocked nodes/entitlements and starts calm with no flight to resume. v1/v2 migrate to same v3 shape; v2 with no slot loads with no slot. Active slot header mission id, step, phase, T+; autosave at phase start, staging, docking, transfer, pause, focus loss and close. Title/MC `Resume: ...` card; Pause has `Save and exit` + `Retry from [phase]`; finish/abandon clears slot. 30-iteration interrupted-save loop with 23 kills, 0 errors.

Tests: new `tests/round12_flight_safety_checks.gd` `ROUND12_FLIGHT_SAFETY_CHECKS PASS checks=1187 failures=[]` (snapshot round-trip all phases, corrupt fallback, both-bad fallback, forced-kill loop, v1/v2 migration, XP once, 12-case failure matrix, third-failure offer once + reset, resume-card state/clear, layouts 3 sizes + 88 px, I11/I12 + full-ladder reachability). Updated R8 `checks=970`, R10 `checks=2133`, R11B `checks=1477`; `qa_round4b_checks` section 3 updated for the Round 12 debrief/retry buttons (stack failure details kept). Full suite 38 runs: ALL PASS (see `docs/FINAL_VERIFICATION.md`).

Unverified: real Mac Metal look/frame pacing, physical phone touch targets, real focus loss/close on Mac, real device audio/haptics, StoreKit entitlements/restore on device; no GPU screenshots, no preview/production deploy.

---

# Round 11B work status — 17 December 2026

Round 11B adds the 15-step campaign ladder and the 5-tier / 30-node XP tech tree on top of accepted round 11 (`30d9da8`). Free Flight, flight physics, RocketMath/ComboTable values, the 30 part stats, MissionDefs numbers, trial cut, audio, R6/R7/R11 UI tokens and motion are unchanged; 0 kr, no paid assets/accounts/network/deploy/release work.

New scripts: `scripts/campaign_ladder.gd`, `scripts/xp_rules.gd`, `scripts/tech_tree.gd`, `scripts/progression.gd`, `scripts/tech_tree_ui.gd`. New test: `tests/round11b_content_checks.gd`. New docs: `docs/round11b_results.json`. Edited: `scripts/content_db.gd` (49 missions, derived ladder-step/tech-node IDs, content version `r11b-content-1`), `scripts/save_store.gd` (v2 migration + ladder/XP/node APIs), `scripts/game_manager.gd` (progression sync, launch/mission gates, ladder result context), `scripts/rocket_builder.gd` (progression reasons + TREE link), `scripts/interplanetary_ui.gd` (completion hook, ladder Next, back-to-campaign signal), `scripts/interplanetary_rules.gd` (lazy entitlements load to break preload cycle; rules untouched), `scripts/menu_controller.gd` + `scenes/menu.tscn` (Campaign view on Title/MC, Tech Tree overlay on MC/Builder, Results ladder branch, Help routing, Esc order), `scripts/help_content.gd` (`campaign_ladder`, `tech_tree` articles + screen keys).

Ladder: 15 ordered steps `earth_coastal_01`, `earth_orbit_01`, `moon_touchdown`, then `I01`–`I12` (labels M01–M12), each with step number, title, world, one “Today you learn” line and a calm 2–4 sentence brief from real mission defs (no `!`, no unflown landing claims; I01–I12 briefs state arrivals resolve on rails). Campaign view grouped by world into 11 contiguous headings (Earth steps 1–2, Moon, Earth steps 4–5, Moon steps 6–7, Mars steps 8–9, Mercury, Venus, Jupiter, Saturn, Uranus, Neptune; single-step worlds plain, multi-step ranges). Cards show step, title, world, learn line, state Done · Replay / Next / Locked / Full game locked and best result if done. Done cards are replayable; a step opens only after the prior one is Done; trial steps 1–3 work with the existing free parts, steps 4–15 are full-game locked in trial. Title `CAMPAIGN` and Mission Control `CAMPAIGN`. Results show `Next: step N — title` for ladder completions, `Back to Campaign` when next is locked/final; non-ladder missions keep legacy Next Mission behavior; failed ladder runs show no ladder Next. Help `campaign_ladder` / `tech_tree` open from the new `?` buttons.

XP / tech tree: `scripts/xp_rules.gd` holds both tables. Tiers: First Flight (8 free), Orbital Class (7 free), Heavy Lift (5 × 300 XP), Deep Space (5 × 400 XP), Flagship Finish (5 × 500 XP); exactly 30 design part IDs once each, tiers 1–2 = the 15 trial-free IDs unlocked from start, tiers 3–5 = 15 paid nodes totalling 6000 XP; `stainless` alias is not a node. Step XP: Earth 300/350/450; I01 450, I02 450, I03–I09 500, I10 600, I11 700, I12 700 = 7500 total = exactly 125% of 6000 paid cost. XP is awarded only on first-time ladder completion; replays award 0. Unlock is an explicit per-node action, never automatic. `scripts/progression.gd` keeps ownership (`Entitlements`) separate from progression: selectable only if owned AND unlocked. Trial earns and keeps XP steps 1–3; purchase preserves XP/nodes/ladder. Owned-but-not-unlocked parts/designs/presets show calm `Not unlocked yet` (trial says `Locked in full game`), cannot launch and are never silently swapped. Tree overlay (`scripts/tech_tree_ui.gd`) opens from Mission Control `TREE` or Builder `TREE`, uses existing part thumbnails, name, cost and states Unlocked / Can unlock · N XP / Not enough XP · N XP / Full game locked; existing style/backdrop/Motion/reduce-motion; 32 visible buttons (30 nodes + help/back), ≥88 px targets, 5 tiers, 2/3/3 grid columns at 844×390, 1280×720, 1565×720 (measured in JSON).

SaveStore v2: top-level `VERSION = 2`, fields `xp`, `unlocked_nodes`, derived `spent_xp`, `ladder`. `migrate(1, data)` and on-disk v1 load mark completed ladder missions done and grant their first-time ladder XP once (idempotent; no double grant), skip unknown/garbage IDs calmly, keep selected mission/hints/timestamps, sanitize aliases; `save.cfg` v1 readable, `rockets.cfg` and `settings.cfg` v1 preserved. `SaveStore.dev_unlock_all_nodes()` is the explicit dev/test helper; full ownership alone no longer unlocks paid nodes (new test asserts this). Old dev-full tests updated accordingly: R8 `checks=970` (was 921), R9 `checks=3299` (was 3293), R10 `checks=2131`, plus explicit dev-node setup in menu/builder/R7/R11/regression/planet_missions/round6_visuals/qa_round4b/visual/hud/touch/staging/audio tests. Assertions weakened: none; mission count/source counts/content version/SaveStore version updated for the genuine 49-mission/v2 content.

Reachability audit (`docs/round11b_results.json`): each step 4–15 has prior cumulative XP, cheapest-first concrete affordable paid-node set (3 nodes at step 4 up to all 15 by step 14/15), free Orbit Runner combo at 0 kg payload and real `InterplanetaryRules.plan` result. Steps 4–13 (`I01`–`I10`) are feasible with the free Orbit Runner combo and all 30 nodes eventually affordable; paid spend 6000 of 7500 XP at end. Steps 14 (`I11` Uranus Orbiter) and 15 (`I12` Neptune Flyby) are **not** reachable under accepted R10 mission numbers: exhaustive 6400-combo probe (5×5×4×4×4×4, livery fixed `arctic_white`, payload 0 kg, all 30 nodes) found 0 feasible plans for each; max full-refuel ship dv 8528.8 m/s (`raptor_cluster,scout_400,vacuum_9,xl_1000,needle_nose,stub_fins`) < required 10395 m/s (I11) / 8662.5 m/s (I12); min `p_req` with the 1000 t tank 1687.2 t (I11) / 1038.6 t (I12) > 1000 t. Mission numbers, physics and part stats were not changed per brief. JSON records `hard_requirement_satisfied: false`, `working_combo: null`, reason and exhaustive evidence for steps 14–15; this is a disclosed blocker needing Anubhav's decision in a later round, not faked.

Tests: new `tests/round11b_content_checks.gd` `ROUND11B_CONTENT_CHECKS PASS checks=1471 failures=[]` (content validation, SaveStore v1→v2 migration/disk/rockets.cfg/replay-XP, trial/full ownership vs progression, calm reasons, tree layouts 844×390/1280×720/1565×720 with min 88 px and 30 thumbnails, campaign/title/MC/Builder UI flow, Results ladder Next/Back, Interplanetary Results Next label, Help articles, reachability audit). Full R1–11 suite all 37 runs PASS in `/tmp/r11suite/final_summary.txt` (0 failures), including updated R8/R9/R10/R11, menu/builder, planet_missions 12/12, scenario_sweep 21/21, regression, orbit 98/41, flight numbers 208, round2 Mobile+GL, audio, staging. Details in `docs/FINAL_VERIFICATION.md`.

Unverified: real Mac/iPhone look, FPS/GPU ms/draw calls, real pointer/touch feel and haptics, device font metrics for new campaign/tree layouts, Safari/WKWebView export, StoreKit/TestFlight (unchanged); no GPU screenshots, no preview or production deploy. Steps 14–15 reachability blocker above.

---

# Round 11 work status — 17 December 2026

Round 11 is the UI feel pass. It adds a baked blurred Earth backdrop with slow satellites/rocket and tier-aware parallax; a reusable motion helper with touch ripple, press/hover/card/panel/tab/HUD recipes and a reduced-motion switch; one data-driven Help screen replacing scattered instructions; and builder part previews (30 offline thumbnails, info card, ghost placement).

New scripts: `scripts/motion.gd`, `scripts/ui_backdrop.gd`, `scripts/help_content.gd`, `scripts/help_screen.gd`, `scripts/ghost_service.gd`. New assets/tools: `assets/ui/earth_backdrop.webp` (1920x1080, 15,804 B), `assets/ui/earth_backdrop_phone.webp` (1748x804, 10,664 B), `assets/ui/earth_backdrop_high.webp` (2560x1440, 23,036 B), `assets/ui/parts/*.png` (31: 30 design ids + `stainless`, 256x256 RGBA), `tools/render_ui_backdrop.py`, `tools/encode_ui_images.gd`, `tools/render_round11_thumbnails.py`, `tools/render_round11_screenshots.py`. New review screenshots: `docs/screenshots/round11/` (title, main menu, builder card + ghost, Help; offline numpy renders stamped “OFFLINE RENDER - NO GPU CAPTURE”, not device captures). Future scratch-build plan: `docs/round11_future_build_plan.md` (PartDef / RocketDesign v2 / RocketAssembler / BuildRules / BuildCommands documented; GhostService shipped).

Backdrop numbers: plate scale 1.07; drift 8 px / 60 s; satellites 4 at 52/68/78/44 s, angles 8/-12/14/-6°, 1 Hz alpha beacon; rocket period 32 s; far ±2.6 px, near ±8 px, touch ±4 px, smoothing `1 - exp(-6*delta)`; Low = 2 satellites at 30 fps + no parallax + base plate, Balanced = all 4 + base plate, High = 4 + cloud-glow band + high-res plate; draw calls 5/7/8 ≤ 12. Plate paused for sheets, Help, pause, results, settings, interplanetary, compact palette, builder Help and focus loss. Builder own backdrop dim 0.64 so the ship reads. No runtime screen-blur shader.

Motion numbers: tokens 100/180/280/450/900 ms; hover 1.04 + 6% 140 ms; press 0.95 + 8% 70 ms; release 1.03 → 1.0 180 ms BACK; card lift -4 px / solar 40% / 160 in / 120 out; card entry 14 px / 240 ms / stagger 40 ms (max 7) / CUBIC OUT; panel slide 28 px + fade 240 / backdrop 160 / out 180; tabs 200 / 140; HUD pulse 1.08 / 180, bars 220; alert slide 16 px / 200 ms; selection pop 1.15 / 180 ms BACK; ripple 1.2x / 250 ms clipped rounded. Reduced motion turns slides/rises/bounces into 110 ms fades (90-120 range), snaps scales, stops drift/parallax, keeps slight press tint. One tween per node; pivot updated on resize. Touch ripple triggered on button_down; haptics on part select/place and menu cards.

Help: 18 articles across exactly five categories. Quick Start has 4 one-sentence steps (Pick a rocket, Check the pad, Ignite and stage, Reach orbit); Controls has keyboard + touch tables; Flight covers throttle, staging, map view, time warp, landing; Building covers presets, part preview, ghost placement, stages; Reference covers alert colors, symbols, units. Search filters title/keywords/body, empty result shows “No match” + category list; topic chips show under Quick Start. Reachable from title `?`, Mission Control `?`, Pause `HELP`, Settings `OPEN HELP`, HUD `?`, HUD hint `?`, builder `?`, part card `?`; pauses sim + backdrop while open; Esc closes Help first.

Builder: all 30 design parts have 256x256 transparent PNG thumbnails (plus `stainless` alias); runtime fallback captured once per missing id and cached, no per-card SubViewport. Info card desktop 260x208, phone 520x140 bottom over palette; thumbnail pad 96 px, name 17 pt, one-line role, 2-4 stats with bars + mono values, `PLACE`, `?`. Ghost under `Preview/Ghost`: alpha solar 0.45, emission/rim 0.6, shadows off, no scripts/collisions/physics; valid solar rim, invalid alert rim + `PLACE` disabled; connector highlight + stage badge; consecutive placements advance through the build order and land on the right slots.

Tests: new `tests/round11_ui_feel_checks.gd` (`ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=880 failures=[]` in the final run). Full R1–10 suite + round 11 green; details and exact logs in `docs/FINAL_VERIFICATION.md` and `docs/round11_results.json`. `tests/round7_ui_checks.gd` export assertion widened to `include_filter="assets/fonts/*.ttf` prefix so UI assets can be appended; font inclusion still asserted there and in round 11.

Unverified: real Mac/iPhone look, GPU ms/FPS/draw-call measurements, real pointer/touch feel and haptics, 3D hangar preview readability behind the dim plate on device, real device font metrics for card/Help layouts, Safari/WKWebView export, StoreKit/TestFlight (unchanged). No preview or production deploy.

Previous rounds: see `docs/ROUND_STATE.md` (round 10 state archived in git history), `docs/FINAL_VERIFICATION.md`, `docs/round10_results.json`, `docs/round9_results.json`.

---

# Round 10 work status — 17 December 2026

Round 10 adds the interplanetary refuelling campaign layer for M01–M12. New `scripts/interplanetary_rules.gd` owns the pure rules: 12 missions I01–I12 (labels M01–M12) in campaign order M01, M02, M03, M05, M06, M07, M04, M09, M08, M10, M11, M12; M01 maps to existing `earth_orbit_01` (100 km kept) and M02 is a 2-day coast return with the same orbit dv budget; M03/M04 Moon Orbit/Landing (propulsive), M05/M06 Mars Orbit/Landing (aerocapture / direct EDL), M07 Mercury Flyby only, M08 Venus Orbit (propulsive only), M09 Jupiter Flyby, M10 Saturn Flyby + uncrewed Titan lander beat, M11 Uranus Orbiter high ellipse + probe, M12 Neptune Flyby; M11/M12 carry `Simulation extrapolation`; new missions use 200 km LEO metadata and no orbit/flight physics changed. Plan numbers come only from RocketMath + ComboTable + MissionDefs on real ship/tanker designs: `p_req` with RocketMath reserve and boil-off, deficit, real tanker delivery, `n = max(1, ceil(1.05 × deficit / delivery))`, cap 20; calm texts `Needs more than 20 tankers`, `Cannot reach orbit with this rocket`, `Tank too small: need X t, ship holds Y t`; tutorial n = 1 full transfer/return; LOX 78.26 % / CH4 21.74 %; boil-off active 0.05 %/day default, passive 0.50 %/day, outer 0 (RocketMath's own 2 % value unchanged); docking gates 10 km, auto 0.10 m/s / 0.08 m / 1.0° / 30 s, manual 0.05–0.15 m/s / 0.20 m / 3.0° / 1.5 s hold / 60–120 s window, hard dock 2 s, bounce >0.35 m/s or >6° (+1–2 h retry, no damage), damage >0.50 m/s or >10° (tanker replaced +1 tanker +6 d; crewed fails mission), abort to 50 m hold, port states Ready / Soft capture / Hard dock / Damaged; transfer target cap, reserve floor, excess vent, ETA, log format; seeded failures; warp ladder 1…10,000,000 with no-warp zones and burn max 10; arrival cards and flown/on-rails reporting.

New `scripts/fleet_campaign.gd` runs the campaign: crew launch to LEO, tankers at 6-day cadence, rendezvous/auto or manual docking, transfer (auto 5× or manual 0.5/1.0/2.0 t/s, warp 1/5/10/25, START/STOP/VENT), undock, next tanker, departure only when propellant ≥ `p_req` (never silently burns reserve), cruise, arrival, results. Payload 100 t default loads in LEO after refuelling (launch payload 0) with 0 kg toggle. Seeded deterministic failures: launch 2 % (5 % if spacing < 6 d; spare +1 tanker +6 d); transfer leak/freeze 2 % (10 % if manual 2.0 t/s held > 30 s; 5–20 t loss, rate halved); boil-off overrun advice; no life-support/radiation random failures. Checkpoints save after transfer, departure and arrival and retry restores the last pre-arrival checkpoint. **All 12 campaign arrivals resolve on rails and say so on their arrival cards/results (`flown: no · resolved on rails`); flown arrivals: none. No unflown landing is claimed as flown. Existing R5 Earth–Moon flight/orbit code is untouched.**

New `scripts/interplanetary_ui.gd` overlay opens from Mission Control `BtnInterplanetary`: mission list with class/dv/transit/window/realism/lock reason; Fleet view with ship cards (role, location, state, propellant bar with reserve band, docked link, Manage / Undock / Transfer / Launch next), header stats (Tankers, Delivered, Crewed ship propellant, Boil-off, Next tanker, Window); phone tabs Fleet / Dock / Fuel / Plan and Mac 2-column with shortcuts; Dock panel with readouts, reticle, auto/manual, closing/lateral/angle controls, hold and abort; Fuel panel with receiver/donor values, pump, warp, ETA, START/STOP/VENT, event log and add-tanker cost in time and propellant; Plan panel with target/arrival/window/dv/burn/needed/on-board/margin, payload toggle, autopilot toggle (default on, manual optional), Plan/Execute burn, add-tanker and calm infeasible text; Timeline Skip/Hold/Abort; Results fields and Retry / Next / Mission list. `scripts/menu_controller.gd` adds the entry button, modal/Esc handling and layout forwarding. R7 First Light tokens reused; calm copy, no exclamation marks; all visible targets ≥ 88 px at 844×390, 1280×720, 1565×720.

`scripts/save_store.gd` keeps top-level `VERSION = 1` (R8 checks assert it) and adds independent `fleet_version = 1`, `fleet` campaign state, v0/legacy migration and calm unknown mission/design/part skipping; trial→full carry-over kept. No part stats, RocketMath/ComboTable values, existing MissionDefs numbers, flight/orbit physics, audio, R6 visual tuning or R7 design tokens changed; no campaign ladder/XP/share codes/codex/photo mode built.

`tests/round10_interplanetary_checks.gd`: `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2131 failures=[]` (formula rows for 3 designs × 12 missions × 100 t/0 kg in `docs/round10_results.json`). Highlights: Orbit Runner M03 100 t `p_req 404.23 t`, n = 10; M05 0 kg `p_req 350.97 t`, n = 8; Heavy M03 `Tank too small: need 350.9 t, ship holds 300.0 t`; Orbit Runner + Heavy tanker n = 17; Tanker XL `Cannot reach orbit with this rocket`; Orbit Runner + Tanker XL tanker `Needs more than 20 tankers`; transfer log `T-01 transferred 38.5 t (30.1 LOX + 8.4 CH4); reserve 31.2 t`; pump ETA 200/100/50 s, auto 5× 20 s; leak seed 11 loss 15.8 t; active boil-off loss 49.99 / 4,877.06 / 39,346.93 t over 1/100/1,000 days, passive 498.75 / 39,346.93 / 99,326.21 t, outer 0; M05 active cruise boil-off 34.98 t remaining 30.0 t, M09 outer 0.00 t with 9 tankers; seeded 1,000-roll counts (seed 42) launch 26/59 and transfer 14/97; launch days 6.0/12.0/18.0; trial 1 unlocked / 11 locked, full 12; save transfer/departure/arrival restored same fleet; UI layouts 844×390, 1280×720, 1565×720 with 0 overlap, 0 label overflow, all buttons ≥ 88 px. Full R1–9 suite re-run: all PASS (see `docs/FINAL_VERIFICATION.md`). Docs: `docs/round10_results.json`, `ROUND_STATE.md`, `FINAL_VERIFICATION.md`, `AGENT_BOARD.md`, `README.md`. No existing assertions weakened; `tests/round7_ui_checks.gd` gains 14 checks for the export font fix.

Post-round 10 export font fix (17 Dec): Mac export packed only imported `.fontdata`, so `InterfaceStyle._load_font`'s direct `load_dynamic_font("res://assets/fonts/*.ttf")` failed there. Fixed in `scripts/interface_style.gd` by loading via `ResourceLoader.load(path)` first (imported font/remap resource) and keeping raw `load_dynamic_font` as fallback; `export_presets.cfg` Web and macOS presets add `include_filter="assets/fonts/*.ttf"` as a non-resource fallback. `tests/round7_ui_checks.gd` adds 14 checks: ResourceLoader path in loader source, include_filter in presets, and non-null font family, glyph support and cache for all 3 fonts; `ROUND7_UI_CHECKS PASS failures=[]`. Exported Mac/iPhone app runtime font rendering is still unverified in this Linux VM.

Unverified: real touch feel and physical target comfort on iPhone 17; real frame rate and 3D visual look on iPhone 17 and Intel Air; no GPU screenshots; FPS unmeasured; real StoreKit/TestFlight/App Store Connect unchanged; Esc/typing on physical hardware keyboard beyond headless checks; all 12 interplanetary arrivals are on rails (no flown landing). No preview deploy, no production deploy; 0 kr.

---

# Round 9 work status — 17 December 2026

Round 9 replaced the old part-dropdown builder with the touch-first stack builder (`scripts/rocket_builder.gd`): full-screen landscape three zones (part palette, live rocket stack with slots + true-size diagram + R6 HangarPreview, flight numbers panel); compact bottom-sheet palette at 844x390; all tap targets at least 88x88 px. All 7 slots use one ordered stack; tapping a slot opens its palette and tapping a part places/replaces it; incomplete stacks say what is missing. Live numbers use `RocketMath.evaluate` (avg 0.0725 ms, best 0.0694 ms): wet/dry/propellant split, launch thrust, exact stage rows, total ideal Δv (100 t / 0 kg), to-orbit green/red, payload toggle. 9 world chips use exact capability reasons; mission list uses `evaluate_mission_combo` reasons with check/cross; interplanetary panel appears at code 5. All 9 presets load; editing marks Custom; saves go through R8 SaveStore (`save.cfg`, mirrored to `rockets.cfg`); unknown old ids skip calmly. Trial keeps exact 15/15 split and 108 combos; desktop-size flight uses real parts/livery/nose/fins and RocketMath row masses/Isp/thrusts; HUD handles 1–4 stages; Esc closes palette then builder to the exact opener; typing in the name field is safe. No part stats, RocketMath/ComboTable values, MissionDefs numbers, physics/orbit, audio, R6 visuals or R7 tokens changed; no campaign/XP/share/photo/codex/challenges/interplanetary flight.

`tests/round9_builder_checks.gd`: `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3275 failures=[]`; 6,400 combos expressible through slots in 4,682 ms; 9 presets + 20 random combos match ComboTable rows; 27 world capability checks + 111 mission rows; trial 15/15, 15 refusals, 108 combos, Orbit Runner orbit ok; saves round-trip/restart/legacy/ghost skipped/preset protected; layout 844x390, 1280x720, 1565x720 (36/68/68 buttons, min target 88 px, 0 overflow); flight smoke `Round9 Coastal Custom` on `earth_coastal_01` full success, 25,368 frames, staged 32,945 m / 900 m/s, both SAFE_TOUCHDOWN, 418.7 s. Full R1–8 suite re-run: all PASS, including planet_missions 12/12, scenario_sweep 21/21, regression, orbit_checks 98 (3 runs), orbit_return 41, orbit_math 68, orbit_session 74, round8 921, round7, builder, menu, rocket_design 654, flight_numbers 208, round6_visuals 841, rocket_spec 374, round2 Mobile + GL Compatibility, audio. Docs: `docs/round9_results.json`, `ROUND_STATE.md`, `FINAL_VERIFICATION.md`, `AGENT_BOARD.md`, `README.md`. No existing assertions weakened.

Unverified: real touch feel and physical target comfort on iPhone 17; real 3D preview look and frame rate on iPhone 17 and Intel Air; FPS unmeasured; no GPU screenshots; StoreKit/TestFlight unchanged unverified; full 6,400-combo UI refresh frame pacing on device. No preview deploy, no production deploy.

---

# Round 8 work status — 17 December 2026

Round 8 shipped infrastructure only: `scripts/content_db.gd` (30 parts / 9 worlds / 37 missions / 9 presets, content version + hash), `scripts/save_store.gd` (`user://save.cfg` v1, migration, corrupt backup `save_bad_<n>`, legacy import, trial→full carry-over), `scripts/entitlements.gd` (single ownership service, dev switch default false, 15-of-30 trial cut, Earth/Moon + 3 trial missions), `scripts/store_service.gd` (NullStore/MockStore, product `com.aetherspaceprogram.fullunlock`, bundle `com.aetherspaceprogram.game`, 13-test matrix) and isolated `scripts/apple_store.gd` (iOS StoreKit guard, safe NullStore fallback). Wired into GameManager/MenuController/RocketBuilder/SettingsStore with calm locked markers; `settings.cfg` v1 and `rockets.cfg` remain readable. No store screens, ladder, XP tree or other content features; no math/stat/RocketMath/ComboTable/audio/R6 visuals/R7 token changes.

`tests/round8_checks.gd`: `ROUND8_CHECKS PASS checks=921 failures=[] matrix=13`. Full R1–7 suite re-run: all PASS, including `round7_ui_checks`, `hud_checks`, `touch_checks`, `menu_checks`, `builder_checks`, `settings_checks`, `round2_checks` (Mobile + GL Compatibility), `round3_checks`, `qa_round4b_checks` 14/14, `round6_visuals_checks` 841, `rocket_spec_checks` 374, `rocket_design_checks` 654, `flight_numbers_checks` 208, `orbit_checks` 98 (3 runs), `orbit_return_checks` 41, `orbit_math_checks` 68, `orbit_session_checks` 74, `world_checks` 84, `worlds_checks` 1078, `contracts`, `edge_contracts`, `profile_checks`, `staging_checks`, `camera_checks`, `planet_theme_checks`, `visual_checks`, `perf_checks`, `audio`, `scenario_sweep` 21/21, `regression`, and `planet_missions` `PLANET_MISSIONS PASS passed=12/12 failures=[]`.

Trial cut measured: 15 free / 15 locked; 108 trial buildable physical combos, 27 reach Earth orbit, max LEO payload 34,781.1 kg vs 39,645.7 kg full; Orbit Runner free and reaches orbit; Lunar Scout free and works on Moon. Docs: `docs/round8_results.json`, `docs/AGENT_BOARD.md`, `docs/ROUND_STATE.md`, `docs/FINAL_VERIFICATION.md`, `README.md`.

Unverified: real StoreKit 2 purchase/restore on device, TestFlight, App Store Connect product setup, sandbox/receipt validation, real-device behaviour; web browser runtime re-check (NullStore is unit-tested headlessly). No preview deploy, no production deploy.

---

# Round 7 work status — 17 December 2026

Round 7 shipped: First Light design system, procedural title scene, mission control, Simple/Pro HUD layouts, touch controls, Hangar 3D preview via VehicleVisuals, pause/settings tabs with Haptics/Test, map skin, 8 onboarding hints, results redesign, calm copy, and QA fixes M7/m1/m3/m4/m6/m7/m9. Headless R1-6 tests plus `tests/round7_ui_checks.gd` pass (see `docs/FINAL_VERIFICATION.md` and `docs/ui_results.json`). `planet_missions` `PLANET_MISSIONS PASS passed=12/12 failures=[]`. No preview or production deploy.

Unverified: real-device FPS, Metal compile, real-device touch/haptics, audio sync, real-device look. Screenshots are offline numpy review mock-ups marked `OFFLINE RENDER - NO GPU CAPTURE`, not Godot captures. FPS fields are null.

---

# Round 6 work status — 17 December 2026

Round 6 shipped: per-engine overlapping plumes, engine underside detail, Raptor meshes, rocket silhouette/materials, landing legs, Max-Q collar + camera shake, staging/pad effects, booster entry burn, ship belly plasma + flap glow, plasma trail and touchdown dust; QA M4 seam heights and QA M5 livery/nose/fins in 3D pass. All R1–5b tests plus new Round 6 checks pass headless (see `docs/FINAL_VERIFICATION.md` and `docs/visuals_results.json`). No preview/production deploy; no browser/iPhone/Mac hardware.

Unverified: real-device FPS, Metal compile, fill-rate/thermal, real-device High look, haptics and audio sync. Screenshots are offline numpy software renders marked `OFFLINE RENDER - NO GPU CAPTURE`, not Godot captures.

---

# Round 5b work status — 17 December 2026

Round 5b shipped: corrected 30-ID catalog + RocketMath + ComboTable v2 (6,400 rows, 408 B, catalog hash 7668225855351651724), 37 MissionDefs, 9 corrected presets (Orbital Clipper removed), 5% reserve staging, builder/menu surfaces, docs JSON and tests. All headless checks pass (see `docs/FINAL_VERIFICATION.md` and `docs/flight_numbers_results.json`). No preview/production deploy; no browser/iPhone/Mac hardware.

Remaining note: tanker histogram from locked formula totals 935 combos in bins 8..20 vs spec 6.5's 1,104; preset tanker counts match exactly. Awaiting Anubhav decision on whether to change the formula or the spec histogram.

---

# Working checkpoint — 16 December 2026 (round 5: orbital flight, map, warp, nodes, transfers)

## Round 5 — current state (on top of round 4b `30467b1`)

- **Default mission** is now `earth_orbit_01` (Earth–Moon orbital mode, 100 km circular orbit). The 12 existing landing missions stay `twin_landing` and keep their old values.
- **Model:** `scripts/orbit_math.gd` (separate float64 state, elliptic/hyperbolic Kepler, SOI radius, patched-conic trace with max 3 SOI patches then `prediction_stops`, predicted atmosphere/impact/SOI events); `scripts/time_warp.gd` (seven analytic warp steps up to 1,000,000×, physics 1×/2×/4× substeps, stops at event−10 s or node burn start, >4× rejected under thrust/atmosphere, entry 1×); `scripts/orbital_session.gd` (orbital ascent, nodes, circularize, deorbit, finite burns, transfer/capture, deorbit→30 km entry handoff).
- **Bodies:** Earth and Moon fields live in the PlanetTheme table only (Earth R 6,371,000 m, μ 3.980484e14, atmosphere 50 km / 7,500 m scale height; Moon R 1,737,400 m, μ 4.890065e12, airless, parent Earth, orbit 384,400,000 m, matching period). No atmosphere entry or drag on the Moon.
- **Flight:** `StagingManager` orbit path with orbital pitch schedule, automatic boosting reserve staging, OrbitalSession attach, frozen ship until handoff, both-final check + 2.5 s hold + outcome fields; `GameManager` orbit warp/deorbit/circularize/transfer/plan, entry handoff to the Jolt ship at 30 km and orbit results freeze.
- **2D map:** `scripts/orbit_map.gd` Control canvas (not a 3D viewport) with primary, Moon + SOI circle/radius, live orbit, Apo/Peri, predicted events, node + dashed predicted conic, transfer path/SOI markers; Simple/Pro tiers; 22 buttons ≥88×88 at 844×390 and 1280×720; pan/zoom/+/−/Centre/Back; measured CPU cost 0.43 ms/frame (844×390) and 0.63 ms/frame (1280×720).
- **Outcome card/menu:** orbit results name both vehicles (Booster SAFE_TOUCHDOWN Platform A / Starship STABLE ORBIT Apo/Peri or SAFE_TOUCHDOWN Platform B, or failure cause), 2.5 s hold, results freeze; HUD orbit telemetry + HH:MM:SS timer; touch More > MAP opens the orbital map.
- **Preset:** Orbital Clipper from new parts: stack wet 4,171.2 t, TWR 2.93, stack Δv 6,726.7 m/s (booster 5,899.8 + ship 9,650.8); 3 fresh real ascents reached STABLE_ORBIT at Apo 100.56 km / Peri 99.92 km with 80,095 kg left; full return flew deorbit → entry → belly-flop → flip → landing burn → SAFE_TOUCHDOWN Platform B (0.91 m) with booster SAFE_TOUCHDOWN Platform A (0.95 m).
- **Verification:** `orbit_math_checks` PASS 68/68, `orbit_session_checks` PASS 74/74, `orbit_checks` PASS 98/98 (3 fresh runs), `orbit_return_checks` PASS 41/41; all R1–4b tests pass (planet missions 12/12 twin-landing; regression 3 trials; qa_round4b 14/14 sections; audio fast PASS). Numbers in `docs/orbit_results.json`; state in `docs/ROUND_STATE.md`.
- **Not verified:** device FPS per tier/device, browser/iPhone/Mac rendered look and touch feel, rendered screenshots for this round. No preview/production deploy. Round 5b not started.

---

# Round 4b checkpoint — 16 December 2026 (QA bug-fix round)

## Verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live):** https://starship-flight-simulation-zgstmn-preview.freebuff.site — still serves the round-3 build. Round 4b did NOT attempt a preview deploy (rule for this round). Production not deployed. Round-4 audio rebuild is intact: no audio script, scene, bus layout, asset, `tests/audio.gd` or round-4 section of `docs/audio_results.json` was changed.

### What changed this round (all 20 QA findings, each with a test)

- **C1 / m10 manual landing:** `scripts/recovery_guidance.gd` deploys legs at h < 150 m outside the autopilot guard (edge-triggered) and does not fail on zero fuel while `contact_time > 0`, legs deployed and touchdown conditions safe. Manual Booster descent reaches `SAFE_TOUCHDOWN`.
- **M1 input guard:** `scripts/game_manager.gd` ignores flight shortcuts while a LineEdit/TextEdit has focus or any modal overlay is open; R restarts only during an active unpaused mission.
- **M2 shared TWR:** `StagingManager.LAUNCH_TWR_MIN = 1.05` used by `GameManager.launch_block_reason_for()`, countdown, menu severe threshold and `RocketDesign.validate()`; blocked message states 1.05.
- **M3 failure reporting:** `StagingManager._stack_failure_results()` + `_conclude()` give every failure path cause, stage/vehicle, elapsed time and remaining fuel; `GameManager._on_mission_concluded()` handles stack-only failures; results show the Stack failure line, cause line and stronger-rocket next step (`FLY AGAIN`).
- **M4 heights:** `FlightController._apply_geometry_scaling()` scales/positions BoosterSection and ShipSection independently (seam == booster height); `VehicleVisuals.build()` reparents LandingLegs into body space.
- **M5 design visuals:** `FlightController.configure_visual_design()` + `VehicleVisuals.build()` apply livery primary/secondary colours (new shader uniforms, baseline stainless kept), nose mesh and fin/flap size/colour to Stack, Booster and Ship.
- **M6 results freeze:** `GameManager.results_active` pauses the tree, releases held input/steering, hides HUD/touch layer and blocks flight shortcuts; restart/return clears it.
- **M7 Pro HUD:** SimpleCluster hidden in Pro; Pro panel sized from real font metrics and clamped inside the viewport at 1280×720 and 1565×720.
- **M8 OFF COURSE:** only in FLIP_MANEUVER, LANDING_BURN and TERMINAL_TOUCHDOWN; suppressed in ascent/boostback/coast/entry/aero descent.
- **m1–m11:** MORE drawer below both top-right buttons + outside-tap close; STAGE not dimmed under autopilot and no message overwrite; Help pauses/resumes; Lights searches from root excluding sun/engine light and resets on title/restart; Music slider verified audible/mute/persist (no code change); Esc closes topmost overlay (Settings → Pause → resume); Esc closes builder back to its opener; engine rig stop verified on pause/conclusion/return_to_menu (no audio code change); replay hints text/meta reset in `_refresh_settings_ui()`; pad emitters stopped on every conclusion via `LaunchSite.stop_emitters()`.

### Verification numbers

- New `tests/qa_round4b_checks.gd`: `QA_ROUND4B_CHECKS PASS failures=0 sections=14 failed_sections=[]` (audit checks 1–12).
- All 24 existing headless runs exit 0, 0 failures: contracts, regression, edge_contracts, world (84), worlds (1058), camera, staging, visual, planet_theme, touch, hud, builder, rocket_design (601), profile, menu, settings, round3, scenario_sweep (21, wall 5697 ms), test_inertia, perf, planet_missions (12/12), round2_checks Mobile, round2_checks GL Compatibility, audio.gd fast (`AUDIO_CHECKS PASS failures=[]`).
- Full-mission audio run: see `docs/FINAL_VERIFICATION.md`.
- Per-finding record: `docs/qa_fixes_results.json`; compact state: `docs/ROUND_STATE.md`.

### Unverified / open

- No iPhone 17 or Intel Mac hardware: real-device audio, FPS, touch feel and persistence not run.
- Preview deploy not attempted this round; live preview still round 3. Production not deployed.
- Real-speaker mix balance and synthesized asset taste not judged by ear.
- Round 5 shipped after this round; see the Round 5 section at the top of this file.

---

# Working checkpoint — 16 December 2026 (round 4: audio rebuild)

## Verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live):** https://starship-flight-simulation-zgstmn-preview.freebuff.site — still serves the round-3 build (`index.pck` 707,968 bytes, md5 `3d186326345fde12bb26852ec227e893`). The round-4 preview deploy was attempted once and refused with `site_deployed_from_another_chat`: the live preview was last deployed from chat "GitHub Repo Code Visibility Question" (id 42422cf2-20dd-4e61-b28a-49ef83e3821d). It was not replaced without Anubhav's explicit OK. Production not deployed. The round-4 build is ready in `build/site` (`index.pck` 3,850,824 bytes, md5 `d182c0b693dadcc2cc4dc299261ca44c`, `index.wasm.gz` 10,084,297 bytes, `index.html` 6,035 bytes).

### What changed this round

- **Mixer (`default_bus_layout.tres`):** Master + Music, SFX, Engine, UI, Voice (children send to Master); base trims 0 / -9 / -3 / -3 / -8 / -2 dB; Master last effect `AudioEffectHardLimiter` ceiling -0.3 dB, release 0.15 s. `audio/general/ios/session_category=0` kept.
- **Settings (`scripts/settings_store.gd`):** Master/Music/Effects 0-100 % → dB with `linear_to_db`; Effects trims SFX, Engine, UI and Voice together; Mute; round-3 keys stay valid; bad values fall back to defaults; save via `user://settings.cfg.tmp` + rename (web persistence).
- **Event layer (`scripts/audio_manager.gd`, autoload `Audio`):** 26-row table (name → streams, bus, base dB, pitch range, max voices, cooldown): `ui.tap`, `ui.toggle`, `ui.back`, `ui.deny` (UI, 30 ms, max 4), `warn.new` (UI, once per new top warning), `engine.ignite`, `engine.shutdown`, `engine.loop` (3 layers), `rcs.puff` (0.14 s, ±3 %, 70 ms, max 4), `clamps.release`, `stage.separate`, `legs.deploy`, `touchdown.booster`, `touchdown.ship`, and 12 voice rows with captions (THREE, TWO, ONE, IGNITION, LIFTOFF, STAGE SEPARATION, BOOSTER LANDED, SHIP LANDED, ORBIT REACHED, DEORBIT BURN, SUCCESS, FAILURE). Fixed pools (UI 4, SFX 8 / 6 on Low, Engine FX 2, Voice 1); no nodes created per event; voice queue max 1 (newest replaces queued); Music and Engine -3 dB while a line plays; Pause offsets Music -6 dB, Engine/SFX/Voice silent, UI unchanged; web unlock on first input, visibility suspend/resume, `window.__aetherAudioState` for checks. `legs.deploy` fires once on the `legs_deployed` false→true edge; `ship_landed` only on landing missions; `success`/`failure` only on mission conclusion.
- **Engine rig (`scenes/engine_rig.tscn`, `scripts/engine_rig.gd`):** one scene + script shared by booster and ship; only the viewed vehicle is audible; 3 stereo PCM WAV loops (low = throttle always; mid = throttle × pressure; high = throttle × pressure, strongest near ground; vacuum and Moon = low only); pressure from `Atmosphere.get_pressure` and the active planet row; `engine.ignite` + 0.20 s fade-in; 80 ms gain smoothing; 0.25 s fade-out and stop on cutoff/landing/reset/results; Pause pauses the rig; pitch ±6 %; 100 ms crossfade when V switches the viewed vehicle; layer trims -1.5 / -4.5 / -7.5 dB.
- **Music (`assets/audio/music_title.ogg`, `music_flight.ogg`):** stereo OGG Vorbis loops, loop offset 0; title → flight fade 1.2 s at Launch, return 0.8 s; web starts only after first tap/click; failed load logs and stays silent.
- **Callouts:** original comms-tone + caption fallback (no TTS at 0 kr); captions always shown with the same words; credits in `docs/AUDIO_CREDITS.md`.
- **Assets (`tools/generate_audio.py`, `tools/check_audio_assets.py`):** 30 original files, 3,035,291 bytes = 2.895 MB (music 1.004 MB); loops stereo PCM WAV Loop Forward, seam 0.0000 %, DC < 0.00004; one-shots mono; `engine_shutdown.wav` 0.260 s.
- **Tests (`tests/audio.gd`):** fast run and real-time full-mission run both `AUDIO_CHECKS PASS failures=[]`; results in `docs/audio_results.json`.
- **Docs/deliverables:** `docs/AUDIO_CREDITS.md`, `docs/audio_results.json`, `docs/screenshots/round4/` (title, Pause → Audio at 1280×720 and 844×390, launch caption), `docs/recordings/round4_{launch,staging,landing}_18s.ogg` (offline preview mixes, not gameplay captures).

### Full headless run (logs `/tmp/r4_final/`)

All 24 runs exit 0 with 0 `SCRIPT ERROR` / `SHADER ERROR` / `Parse Error` lines: round3, contracts, edge_contracts, camera, staging, touch, hud, menu, settings, profile, perf, visual, planet_theme, world (84), worlds (1058), builder, rocket_design (601), inertia, round2_checks (Compatibility), round2_checks (Mobile), regression, scenario_sweep (21, wall 5817 ms), audio.gd (fast), planet_missions (12/12, both stages SAFE_TOUCHDOWN). Full-mission audio run (real time 394.6 s): `AUDIO_CHECKS PASS failures=[]`, Master peak -4.91 dB, 0 new audio nodes. `build/macos/AetherSpaceProgram.zip` rebuilt for round3_checks: 63,091,117 bytes, sha256 `9aca4fe7f229c1e538665d3886ee8d1fe8842477af8bc83d7a5e63d3338bf7d1` (not tracked, same as round 3).

### Key audio numbers

- Sea-level full-throttle Engine peak -6.61 dB (target -10..-3); throttle 0 after 0.5 s -200 dB; vacuum mid/high -80 dB (75.5 / 72.5 dB below sea); Moon mid/high -80 dB; Pause +0.3 s -200 dB (Music -6, SFX -80, UI 0); landing -200 dB; reset -200 dB; limiter stress Master peak -0.52 dB.
- Event storm: 200 `ui.tap` in 1006 ms → 34 plays, max 2 voices, 0 new nodes; 100 `rcs.puff` in 1000 ms → 15 plays, min gap 70 ms.
- Full mission per-bus peaks/RMS: `docs/audio_results.json` (`mission.phases` pre-fader, `mission.post_fader_phases` post-fader).
- Web Low launch 1280×720: 323.52 ms/frame (3.09 fps) audio on vs 334.59 ms/frame (2.99 fps) all muted; difference -11.07 ms/frame, below noise (not measurable).
- FPS: web Low measured only; iPhone 17 High and Mac Intel Air High/Balanced/Low not measured (no hardware).

### Remaining gaps and unverified items

- Preview deploy refused (`site_deployed_from_another_chat`); public preview still round 3. Needs Anubhav's OK to replace from this chat (or deploy from chat "GitHub Repo Code Visibility Question").
- iPhone 17 (High): Ring/Silent, call/Siri interruption and resume, background/foreground, speaker/headphones, real FPS and audio cost — not run.
- Mac Intel Air: relaunch persistence, output-device change, Pause, real FPS and audio cost — not run.
- Bluetooth latency; real-speaker mix balance and loudness comfort; taste/quality of synthesized assets and comms-tone callouts.
- Real gameplay recordings (no capture tool); offline preview mixes only.

---

# Working checkpoint — 16 December 2026 (round 3: UI refresh, identity, Mac renderer, export, saves)

## Verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
Production site not deployed. The live preview serves the round-3 UI build deployed at 21:39 UTC (`index.pck` 707,968 bytes, md5 `3d186326345fde12bb26852ec227e893`). A later rebuild with the final Low ground path and small HUD/menu fixes is in `build/site` (`index.pck` 710,064 bytes, md5 `1c9b1344a77102245464990ea0d9dfdb`), but the Sites deploy tool returned `environment_not_found` for every attempt from 21:40 UTC onward, so that rebuild is not live yet.

### What changed this round

Helpers used `docs/AGENT_BOARD.md` (main was the only board writer): HUD, Touch, Menu and Identity/Export ran in parallel; main integrated, profiled Low, rebuilt the web export, ran browser checks and wrote docs.

- **HUD (`scripts/hud_controller.gd`, `scenes/hud.tscn`, `tests/hud_checks.gd`):** Simple mode (objective, big altitude/speed, throttle, stage) and Pro mode (Flight / Vehicle / Orbit groups, values written only on change), chosen in Pause → Settings and saved. One warning at a time in priority order (crash imminent, out of fuel, off course, low TWR, low fuel), amber then red, 2 Hz blink for 3 cycles then steady, icon plus text. First-flight hints (steer, throttle, stage) show one at a time from game state, fade after ~3 s, never pause, are stored in `hints_seen` and replay from Settings. Short accent beats for launch, stage separation, touchdown and blocked launch.
- **Touch (`scripts/touch_controls.gd`, `tests/touch_checks.gd`):** 6 large thumb buttons (lower-left Throttle Up, Throttle Down, Stage with 0.35 s hold ring; lower-right steering pad, Autopilot, Camera above it; Pause top-right) plus More drawer (Map, Warp 1x/2x/4x, RCS/SAS, Lights, Help, Menu). Main buttons 112×112 units, minimum 88×88 units (44 pt), text ≥ 24 units; custom Controls read touch index for two-thumb multi-touch. Safe area comes from `DisplayServer.get_display_safe_area()` in device pixels converted to units, recomputed on resize/rotation, with a debug overlay. Layout checks pass at 1565×720 and 1280×720 (inside safe area, no overlap).
- **Title, Mission Control, results (`scripts/menu_controller.gd`, `scenes/menu.tscn`, `tests/menu_checks.gd`):** one star per screen (START MISSION is the only bright button on the title; active planet and mission are the largest text; active marks in Mission Control); planet facts collapsed to one short line plus FACTS button; results screen shows success/fail, cause with numbers and one exact next step (next mission, stronger rocket on low TWR, retry otherwise); Pause → Settings & More has Graphics rows (platform tiers only, one line each, active mark, live apply), Audio Master/Music/Effects/Mute, HUD Simple/Pro, Camera shake, Replay first-flight hints; saves on change and when Pause closes.
- **Identity and export:** `project.godot` name `Aether Space Program`, `use_custom_user_dir=true`, `custom_user_dir_name="AetherSpaceProgram"`, `icon=res://icon.png`, `macos_native_icon=res://icon.icns`, `rendering_method="mobile"`, `.web="gl_compatibility"`, no `.mobile` override, features `["4.7", "Mobile"]`. New `icon.png` 1024×1024 (50,133 bytes) and `icon.icns` 188,226 bytes (icp4/icp5/icp6/ic07–ic14). `export_presets.cfg` macOS universal preset: bundle `com.aetherspaceprogram.game`, version 0.3.0, `icon.icns`, Import ETC2 ASTC on, unsigned. Exported `build/macos/AetherSpaceProgram.zip` 60,385,518 bytes, sha256 `0f744d5feb09f0a44bb71716fd473db1f73ad405cfc44e25598c4141ba1ca3e3`; Info.plist inside the zip checked (bundle id, version, icon).
- **Renderer map (`scripts/quality_tier.gd`):** exactly 3 presets Low/Balanced/High. Web lists Low/Balanced and defaults Low; native (iPhone and Mac) lists Low/Balanced/High and defaults High. High = full look (64×128 grid, 4-octave clouds + cirrus, PSSM 2×2048, AgX, glow, MSAA 2x, GPU particles, inner cone + shock diamonds, 256 radiance, 1.0 scale); Balanced = 0.75 scale, 32×64, 2-octave clouds, Orthogonal 1024, Filmic, no glow, CPU particles, 128 radiance, sky reflection; Low = 0.70 scale, 64 radiance, colour ambient, reflection off, plus cheaper Low-only ground pass. `renderer_label()` = GL Compatibility on web, Mobile on native. Startup log line: `AETHER_RENDERER platform=<tag> renderer=<GL Compatibility|Mobile> driver=<OpenGL|Metal|Vulkan>`; `web_ios` is checked before `mobile`.
- **Settings (`scripts/settings_store.gd`):** one `user://settings.cfg` (ConfigFile, `version=1`): quality, hud_mode, master 80, music 70, sfx 80, mute false, camera_shake true, hints_seen []. Missing/bad keys and corrupt files fall back to defaults; values clamp; saved on change and when Pause closes. `tests/settings_checks.gd` covers change-all → restart → restored, delete → defaults, corrupt → defaults, partial file without future keys.
- **GameManager integration:** settings load and audio apply, renderer log once, beats for launch/staging/touchdown/blocked, `request_stage()`, `cycle_time_warp()` / `set_time_warp_index()` (1x/2x/4x), `toggle_lights()`, extended result context, time scale reset on results/menu; `AudioManager.music_volume`.
- **Low profiling and Low path (`assets/ground.gdshader`):** cloud-browser Low pass toggles at 1280×720, one at a time (6 s rAF each, wait 10.5 s + 2 s): baseline 279.84 ms/frame (3.57 fps); sky off (`nobg=1`) 192.77 ms (−87.07); ground off (`noground=1`) 155.96 ms (−123.88, dominant); clouds off (`noclouds=1`) 266.19 ms (−13.65); shadows off (`noshadow=1`) 269.47 ms (−10.37). Low now takes an analytic ground/sea/glint path (triangle waves, no noise, no `pow`) and keeps the same 2-octave cloud shell; Balanced and High keep the full ground shader. The Low path compiles in headless checks, but its browser re-measure and screenshots could not be taken because the preview deploy backend failed (see above).

### Full headless run (logs `/tmp/r3_final/`)

All 23 runs exit 0 with 0 `SCRIPT ERROR` / `SHADER ERROR` / `Parse Error` lines: contracts `CONTRACTS PASS[]`, regression `REGRESSION PASS failures=[]`, edge_contracts `EDGE_CONTRACTS PASS failures=[]`, world_checks `WORLD_CHECKS PASS checks=84 failures=[]`, worlds_checks `WORLDS_CHECKS PASS checks=1058 failures=[]`, camera_checks `CAMERA_CHECKS PASS`, staging_checks `STAGING_CHECKS PASS failures=[]`, visual_checks `VISUAL_CHECKS PASS failures=[]`, planet_theme_checks `PLANET_THEME_CHECKS PASS failures=[]`, touch_checks `TOUCH_CHECKS PASS failures=[]`, hud_checks `HUD_CHECKS PASS failures=[]`, builder_checks `BUILDER_CHECKS PASS failures=[]`, rocket_design_checks `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]`, profile_checks `PROFILE_CHECKS PASS failures=[]`, menu_checks `MENU_CHECKS PASS failures=[]`, settings_checks `SETTINGS_CHECKS PASS failures=[]`, round3_checks `ROUND3_CHECKS PASS failures=[]`, scenario_sweep `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5335`, test_inertia `TEST_INERTIA PASS failures=[]`, perf_checks `PERF_CHECKS PASS failures=[]`, planet_missions_checks `PLANET_MISSIONS PASS passed=12/12 failures=[]`, round2_checks (Compatibility) `ROUND2_CHECKS PASS failures=[]`, round2_checks (Mobile) `ROUND2_CHECKS PASS failures=[]`. After the final Low cloud-shell edit, `round2_checks` (Compatibility) was rerun and passed.

### FPS per device and preset (cloud Chromium, 1280×720 unless noted)

| Device / preset | Title | In flight | Pause open | Source |
|---|---|---|---|---|
| Web Low (cloud browser) | 3.77 fps / 265.44 ms/frame, 66 draws | 8–9 fps at 844×390 phone viewport (87 draws ascent, 70 pause) | 8 fps at 844×390; 3–4 fps at 1280×720 | measured on live build (before wrapped Low path) |
| Web Balanced (cloud browser) | 3.27 fps / 305.80 ms/frame, 90 draws | not measured this round | not measured this round | measured on live build |
| iPhone 17 High | not measured | not measured | not measured | no iPhone hardware in VM |
| Intel MacBook Air High | not measured | not measured | not measured | no Mac hardware/display in VM |
| Intel MacBook Air Balanced | not measured | not measured | not measured | no Mac hardware/display in VM |
| Intel MacBook Air Low | not measured | not measured | not measured | no Mac hardware/display in VM |

Cloud-browser WebGL fragment throughput is software-like; these numbers are not a laptop or phone prediction. The 50–60 fps laptop target and 30+ fps phone target remain unverified on real hardware.

### Browser checks and screenshots (live preview build)

- Title at 1280×720 and 844×390: AETHER SPACE PROGRAM header, active mission COASTAL FLIGHT / 01 and EARTH, one bright START MISSION button, collapsed planet line, secondary Mission Control / Rocket Builder / Controls buttons; no console errors.
- Flight at 1280×720: Simple HUD cluster (objective, 447 m, 75.1 m/s, THROTTLE 100%, STAGE: STACK), status strip, 6 thumb buttons + More, hint `Hold STAGE to separate`; Pro HUD shows FLIGHT / VEHICLE / ORBIT groups; Pause and Settings & More open; Graphics rows show Low/Balanced with active mark; Audio sliders and mute; HUD Simple/Pro; Camera shake; Replay hints.
- Flight at 844×390: same 6 thumb buttons and HUD cluster fit; Pause and Settings & More fit; no overlap.
- Screenshots in `docs/screenshots/round3/`: `r3-title-1280x720-low.png`, `r3-title-844x390.png`, `r3-countdown-1280x720.png`, `r3-flight-simple-hint-1280x720.png`, `r3-flight-simple-1280x720.png`, `r3-flight-pro-1280x720.png`, `r3-pause-1280x720.png`, `r3-settings-1280x720.png`, `r3-settings-pro-selected-1280x720.png`, `title_844x390.png`, `flight_simple_844x390.png`, `pause_844x390.png`, `settings_844x390.png`, `earth_100km_low_web.png`, `earth_200km_low_web.png`.

### Remaining gaps and unverified items

- No Mac or iPhone hardware/display in this VM: High (Mobile/Metal) rendering, High screenshots at 100 km and 200 km, real High/Balanced/Low FPS on the Intel Air and iPhone 17, the Mac/iPhone startup log line on real hardware, and a Finder/Dock icon screenshot are unverified. Only the log-line strings and tier tables are checked headlessly.
- Preview deploy backend returned `environment_not_found` from 21:40 UTC; the final web rebuild (wrapped Low ground path, cloud shell kept, Pro label width, render stats label, quality row descriptions) is not live. The live preview still serves the round-3 UI build (md5 `3d186326345fde12bb26852ec227e893`).
- Low ground path browser re-measure and 100/200 km Low screenshots after that path are pending the preview deploy; existing 100/200 km Low screenshots are from the live build before the wrapped path.
- Real phone touch/audio/mouse feel and the 50–60 fps laptop / 30+ fps phone targets remain unverified.
- Production site not deployed (waits for round 7).

---

# Previous round — 16 December 2026 (round 2 brief: Aether Space Program, make it look like a place)

## Verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live, redeployed 16 December 2026 20:13 UTC):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
Production site not deployed; local commit only, nothing pushed to GitHub. Repo folder and preview URL keep the old `starship-flight-simulation` name; the game title is **Aether Space Program**.

### What changed this round

Helpers used `docs/AGENT_BOARD.md` (main was the only board writer): Ground, Sky, Themes, SiteFX and PlumeFX ran in parallel; main integrated, built the tiers/photo mode, exported and deployed the web build, ran browser checks and wrote docs.

- **Rename:** window title, title-screen header (`scenes/menu.tscn`), HTML `<title>`, `project.godot` name and README now say **Aether Space Program**. Vehicle stage name "Starship" in results/parts is unchanged; repo paths and URLs are unchanged.
- **Curved ground (`assets/ground.gdshader`, `scripts/curved_ground.gd`):** one mesh/shader for sea, coast, land, foam and cloud overlay. Vertex bend uses raw local `VERTEX.xz` only (no `world_vertex_coords`), exact sphere drop `d2/(R+sqrt(max(R*R-d2,0)))`; node follows the camera xz snapped to 16 m; ring grid 32×64 (Low/Balanced), 48×96 (Mobile), 64×128 (High). At 80 km Earth: horizon 1,012,798 m, grid radius 1,265,998 m (ratio 1.25), drop at 500 km 19,650.5 m. Sea on +X, coast shaped near the pad with macro bays/headlands farther out; analytic ocean sky reflection (Fresnel F0 0.02, sun glint, thin shore foam, aerial haze); ground/sea cast no shadows.
- **Sky (`assets/atmosphere.gdshader`):** keyed by altitude and sun angle; density `exp(-h/H)`, stars fade as density drops (always visible on airless worlds), 0.5° sun disc with glow and sunset colour, thin bright limb and pale haze band; analytic sphere-intersected cloud layer (2–4 octaves by tier, fade at horizon, cirrus High only). Compiles on Compatibility and Forward+.
- **Themes (`scripts/planet_theme.gd`, `assets/themes/*.tres`, `scripts/planet_catalog.gd`):** one `PlanetTheme` resource per world (9) holding radius, gravity, atmosphere top, scale height, sun angle, cloud and colour data; physics reads the same values (constants unchanged). Earth sun 30° up, sea on +X. Airless worlds: black starry sky, no clouds. Gas giants: banded cloud tops, no solid surface.
- **Tiers (`scripts/quality_tier.gd`, `project.godot`):** High (Forward+, Mac): PSSM 2×2048, AgX, glow, radiance 256, 64×128 rings, 4-octave clouds + cirrus, GPU particles, inner plume cone + shock diamonds. Mobile (Mobile, iPhone): PSSM 2×1024, AgX, glow, radiance 128, 48×96, 3 octaves, GPU particles. Balanced (web laptop, Compatibility): Orthogonal 1024, Filmic, radiance 128, 0.75 scale, 32×64, 3 octaves, CPU particles. Low (web phone): Orthogonal 1024, Filmic, radiance 64 + colour ambient, reflection off, 0.70 scale, 32×64, 2 octaves, CPU particles. Only rocket, pad mount and tower cast shadows (30 casters, 0 bad); no SSR or volumetric fog on any tier. Pause menu options: Low/High (desktop), Low/Mobile (phone), Low/Balanced (web). `max_physics_steps_per_frame=16` keeps web sim real-time at low fps.
- **Launch effects (`scripts/launch_site.gd`, `scripts/world_detail.gd`, `scripts/vehicle_visuals.gd`, `scripts/flight_controller.gd`, `assets/exhaust.gdshader`):** two emitters (pad deluge steam + exhaust dust), CPU particles on Low/Balanced and GPU particles on Mobile/High; one additive plume cone following throttle and gimbal; High adds inner cone and shock diamonds; one warm nozzle light; tower/pad materials and warm ground light.
- **Photo/debug hooks:** `?photo=1&alt=<m>&tier=<low|balanced|mobile|high>` (web) or `--photo=1 --alt=...` (native) places a fixed camera (yaw −16°, pitch −6°, x=26, z=190) on Earth and hides UI; `?stats=1` prints `AETHER_STATS tier=... renderer=... fps=... draws=... alt=... active=... photo=...` in the window title. Other query params (`noshadow`, `noclouds`, `noground`, `noworld`, `rings`, `nocast`, `nolights`, `noparticles`, `norocket`, `nosite`, `noplats`, `nohills`, `noui`, `nobg`, `skymode`) are profiling helpers.

### Full headless run (logs `/tmp/r2_final/`)

All 20 runs exit 0 with 0 `SCRIPT ERROR` / `SHADER ERROR` / `Parse Error` lines: contracts `CONTRACTS PASS[]`, regression `REGRESSION PASS failures=[]`, edge_contracts `EDGE_CONTRACTS PASS failures=[]`, world_checks `WORLD_CHECKS PASS checks=84 failures=[]`, worlds_checks `WORLDS_CHECKS PASS checks=1058 failures=[]`, camera_checks `CAMERA_CHECKS PASS`, staging_checks `STAGING_CHECKS PASS failures=[]`, visual_checks `VISUAL_CHECKS PASS failures=[]`, planet_theme_checks `PLANET_THEME_CHECKS PASS failures=[]`, touch_checks `TOUCH_CHECKS PASS failures=[]`, builder_checks `BUILDER_CHECKS PASS failures=[]`, rocket_design_checks `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]`, profile_checks `PROFILE_CHECKS PASS failures=[]`, menu_checks `MENU_CHECKS PASS failures=[]`, scenario_sweep `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=6111`, test_inertia `TEST_INERTIA PASS failures=[]`, perf_checks `PERF_CHECKS PASS failures=[]`, planet_missions_checks `PLANET_MISSIONS PASS passed=12/12 failures=[]`, round2_checks (Compatibility) `ROUND2_CHECKS PASS failures=[]`, round2_checks (Forward+) `ROUND2_CHECKS PASS failures=[]`.

Round-2 check output: `ROUND2_HORIZON horizon_80km=1012798 grid_radius_80km=1265998 ratio=1.25 drop_500km=19650.5`; `ROUND2_COUNTS casters=30 bad_casters=0 ground_rings=64x128`.

Earth regression unchanged: booster error 1.69 m, fuel 61,214 kg; ship error 0.83 / 0.44 m, fuel 218,754–219,342 kg; mission 387.9 s; both `SAFE_TOUCHDOWN` in all three trials. All 12 planet missions unchanged from the round-3 table below (both stages `SAFE_TOUCHDOWN`; Jupiter ship fuel 137,587 kg).

### Browser verification and FPS (cloud Chromium, 1024 × 693, 16 December 2026)

- Final preview deploy `r2-aether-preview-20261216-e`: `index.pck` 385,824 bytes (md5 `f23d4fd1442a2c379fa8edb9ad89306d`), `index.wasm.gz` 10,084,297 bytes, HTML title `Aether Space Program`, "Rotate your phone" head include present.
- **FPS before (round-1 final build, same method):** 8.08 fps Balanced (41 frames / 5,073.2 ms) at the title screen.
- **FPS after (final build, fresh URL, wait 10.5 s + 2 s, 5 s rAF):** **Balanced 4.22 fps** (22 frames / 5,212 ms), **Low 4.63 fps** (24 frames / 5,181.1 ms). Title draw calls: 85 Balanced, 64 Low. In flight: 146 at ignition, 114 at liftoff, 97–99 in ascent, 114 on results. Renderer `ANGLE (AMD, AMD Radeon RX 9060 XT (0x00007590) Direct3D11 vs_5_0 ps_5_0, D3D11)`. 0 console errors.
- The drop from round 1 is the cost of the richer curved ground, sky, clouds and shadows on the cloud browser's software-like WebGL fragment path. The 50–60 fps laptop target and 30+ fps phone target are NOT verified on real hardware.
- **Browser flight to touchdown (default Balanced):** Enter started Earth Coastal Flight / 01; ignition/liftoff screenshots show the pad, tower, plume and HUD; the mission ran to the results screen: **FULL MISSION SUCCESS**, Coastal Flight / 01 · Earth, XP +100, Mission Duration 387.9 s, Booster `SAFE_TOUCHDOWN` error 1.69 m / 61,214 kg, Ship `SAFE_TOUCHDOWN` error 0.59 m / 219,081 kg (Vv −1.72 m/s, Vh 0.86 m/s), best landing error Booster 1.69 m · Ship 0.59 m. No console errors.
- Screenshots: `docs/screenshots/round2/earth_100m_balanced_gl_compatibility.png`, `earth_5km_...`, `earth_30km_...`, `earth_80km_...` (photo mode, Balanced, Compatibility, 1024 × 693, fixed sun/pitch); `docs/web-r4-title.png`, `docs/web-r4-title-low.png`, `docs/web-r4-launch.png`, `docs/web-r4-liftoff.png`, `docs/web-r4-flight-1.png`, `docs/web-r4-flight-2.png`, `docs/web-r4-flight-3.png`, `docs/web-r4-results.png`.

### Remaining gaps and unverified items

- High (Forward+ Metal) and Mobile (Mobile Metal) tiers could not be rendered in this VM (no display, no Mac/iPhone); only headless protocol/table checks ran. Real laptop 50–60 fps and phone 30+ fps are unverified; phone touch/audio/mouse feel remain unverified.
- Production site not deployed (needs Anubhav's OK). Nothing is pushed to GitHub.
- Still out of scope: interplanetary transfer flights, true orbital mechanics, wind, moving decks, articulated fin/flap or leg physics, multiplayer.

---

# Previous round — 16 December 2026 (round 3: make the game feel right)

## Verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live, redeployed 16 December 2026):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
Production site not deployed; local commits only, nothing pushed to GitHub.

### What changed this round

Helpers used `docs/AGENT_BOARD.md` (main was the only board writer): Speed, Camera, Gimbal and Ascent ran in parallel; main integrated, profiled the web build, updated docs and verified.

- **Speed:** scenery merged per material (`Scenery` = 1 flat cloud layer mesh instead of 18 cloud spheres; LaunchSite 25 meshes total; platforms 13 meshes each), rocks/bushes past 300 m dropped, dynamic `OmniLight3D` beacons replaced by emissive meshes (0 point lights), DelugeSteam 96 -> 48 particles, ocean plane 100,000 -> 600,000 m square. `low_detail` shader uniform for cheap Low sky/sea. 3D render scale 0.70 (Low) / 0.75 (Balanced) with native-resolution UI text. `OptQuality` labels `Graphics: Low (fast)` / `Graphics: Balanced`; phone defaults to Low, laptop to Balanced (`TouchControls.is_phone_device()`, `MenuController.default_quality_index(is_phone)`); pause menu FPS label `LblFPS` (updates only when the integer changes). HUD text/bar writes are cached (`HUDController.text_updates`), hidden HUD skips work, navball/map redraw only when changed, minimap bounds dynamic (`get_map_bounds()`) to cover platforms up to 250 km; TouchControls `_process` early-outs. After profiling, main also turned shadows and MSAA off on both presets (they cost ~2x on the cloud browser), kept Balanced at 0.75 scale + clouds + full sky/sea shaders, kept Low at 0.70 + cheap sky/sea + no clouds, and branched the detailed sky shader (star hash only when visible, sun `pow` only near the Sun).
- **Camera:** frame-rate independent follow with position feed-forward, `smooth_speed` 12, `look_smooth_speed` 18, velocity look-ahead 0.12 s capped at 24 m, near/far 0.5 m / 600,000 m. At 1800 m/s: max camera-to-vehicle distance 111 m, max view angle 13.2 deg, settled offset error 0.0 m, 30 vs 120 fps offset difference 0.0011 m. After staging the HUD/camera stay on the ship; V switches ship -> booster -> ship.
- **Gimbal:** `vehicle_visuals.gd` wraps every bell in a top-mounted `GimbalPivot_*` (stack 7 bells, booster 3, ship 3); `flight_controller.gd` tilts the bell pivots, `Plume` and `ExhaustCore` with `gimbal_pitch/yaw` up to 8.0 deg; 0.5/-0.5 command gives 4.0 deg per axis; engine off gives 0.0 deg. Public `gimbal_pitch/yaw`, `gimbal_range_deg`, `rcs_activity` kept.
- **Real staging and ascent:** `separation_altitude` added to MissionConfig, all 12 missions and 9 planets, plus `pitch_kick_deg`; GameManager writes `staging_manager.staging_altitude/speed`; stack climbs straight up below 1 km (max tilt < 1 deg below 950 m), makes a 6–8 deg pitch kick, then follows prograde; separation requires altitude >= separation_altitude AND speed >= separation_speed. Earth hops stage at 31.4 km / 900 m/s (`earth_coastal_01`) and 34.0 km / 1,132 m/s (`earth_heavy_haul`); Earth orbital (`earth_express`) at 68.0 km / 1,831 m/s. Platform B moved downrange (45 km / 75 km / 40 km for Earth; main scene default 45 km). Booster: separation clearance, coast to apogee, RCS-only cold-gas flip (engine off, 8.3–12.3 s, peak 14.7 deg/s, RCS 0.20–1.00, starts at 29.6–30.0 m/s vertical speed), then boostback burn, entry trim and landing; no hard engine turn at 6 km. Ship: ascent/coast/entry/landing to Platform B. Rocket/parts: `orbital_1800` tank (2,100 t propellant, 112 m) and `titan_cluster` 46 MN; Interplanetary Heavy uses `orbital_1800` + `standard_300`; Jolt velocity limit raised at runtime and the pad stack respawned in `start_mission()` so the 500 m/s cap no longer clips orbital ascents. GameManager `_on_staging_occurred` selects the ship and targets the camera on the ship.
- **Tests:** new `tests/perf_checks.gd`; camera checks (high-speed chase, look-ahead, far plane, ship-first staging), visual checks (gimbal tilt on stack/booster/ship), mission/world checks (separation altitude/speed, Earth ranges, no tilt below 1 km, cold-gas flip + boostback), contracts/perf quality expectations updated for the fast Balanced preset. Regression frame caps raised for longer flights; `docs/regression_results.json` now holds the round-3 Earth baseline.

### Full headless run (logs `/tmp/r3final/`)

All 18 checks exit 0 with 0 `SCRIPT ERROR` / `SHADER ERROR` / `Parse Error` lines: contracts `CONTRACTS PASS[]`, regression `REGRESSION PASS failures=[]`, edge_contracts `EDGE_CONTRACTS PASS failures=[]`, world_checks `WORLD_CHECKS PASS checks=78 failures=[]`, worlds_checks `WORLDS_CHECKS PASS checks=1058 failures=[]`, camera_checks `CAMERA_CHECKS PASS`, staging_checks `STAGING_CHECKS PASS failures=[]`, visual_checks `VISUAL_CHECKS PASS failures=[]`, planet_theme_checks `PLANET_THEME_CHECKS PASS failures=[]`, touch_checks `TOUCH_CHECKS PASS failures=[]`, builder_checks `BUILDER_CHECKS PASS failures=[]`, rocket_design_checks `ROCKET_DESIGN_CHECKS PASS checks=601 failures=[]`, profile_checks `PROFILE_CHECKS PASS failures=[]`, menu_checks `MENU_CHECKS PASS failures=[]`, scenario_sweep `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5890`, test_inertia `TEST_INERTIA PASS failures=[]`, perf_checks `PERF_CHECKS PASS failures=[]` (`PERF_COUNTS scenery_meshes=1 site_meshes=25 platform_a_meshes=13 platform_b_meshes=13`), planet_missions_checks `PLANET_MISSIONS PASS passed=12/12 failures=[]`.

Earth regression: booster error 1.69 m, fuel 61,214 kg; ship error 0.83 / 0.44 m, fuel 218,755–219,342 kg; vertical about -1.36 (booster) / -1.67 to -1.80 (ship) m/s; mission 387.9 s; both `SAFE_TOUCHDOWN` in all three trials.

### Planet missions (automatic flight, recommended rockets)

| Mission | Rocket | Staging | Booster result / err / fuel | Ship result / err / fuel | Time (s) |
|---|---|---|---|---|---|
| earth_coastal_01 | Coastal Standard | 31,375 m @ 900 m/s | SAFE / 1.69 m / 61,214 kg | SAFE / 0.83 m / 218,754 kg | 387.9 |
| earth_express | Interplanetary Heavy | 68,000 m @ 1,831 m/s | SAFE / 1.79 m / 63,216 kg | SAFE / 1.34 m / 64,642 kg | 630.2 |
| earth_heavy_haul | Interplanetary Heavy | 34,015 m @ 1,132 m/s | SAFE / 3.76 m / 326,741 kg | SAFE / 1.55 m / 218,931 kg | 409.0 |
| moon_touchdown | Lunar Scout | 3,003 m @ 300 m/s | SAFE / 3.85 m / 266,254 kg | SAFE / 2.56 m / 119,452 kg | 520.8 |
| moon_high_hop | Lunar Scout | 4,000 m @ 348 m/s | SAFE / 3.84 m / 249,320 kg | SAFE / 2.92 m / 116,148 kg | 592.6 |
| mercury_dash | Lunar Scout | 5,004 m @ 367 m/s | SAFE / 2.96 m / 220,222 kg | SAFE / 3.02 m / 112,434 kg | 295.8 |
| venus_descent | Interplanetary Heavy | 8,003 m @ 437 m/s | SAFE / 3.03 m / 934,928 kg | SAFE / 1.55 m / 233,920 kg | 252.9 |
| mars_landing | Lunar Scout | 5,003 m @ 366 m/s | SAFE / 2.64 m / 220,518 kg | SAFE / 2.98 m / 116,622 kg | 287.8 |
| saturn_rings | Interplanetary Heavy | 10,005 m @ 517 m/s | SAFE / 2.74 m / 720,174 kg | SAFE / 1.85 m / 213,162 kg | 221.2 |
| uranus_ice | Interplanetary Heavy | 10,006 m @ 538 m/s | SAFE / 2.07 m / 816,941 kg | SAFE / 1.84 m / 231,594 kg | 245.2 |
| neptune_deep | Interplanetary Heavy | 11,854 m @ 560 m/s | SAFE / 1.62 m / 667,903 kg | SAFE / 1.07 m / 227,800 kg | 231.8 |
| jupiter_clouds | Titan Ultra | 6,007 m @ 485 m/s | SAFE / 2.72 m / 154,914 kg | SAFE / 2.08 m / 137,587 kg | 133.3 |

Jupiter ship fuel 137,587 kg (>= 60,000 kg check passes). Booster cold-gas flip: 8.3–12.3 s, peak 14.7 deg/s, RCS activity 0.20–1.00, engine off, starts near apogee (29.6–30.0 m/s vertical).

### Browser verification and FPS (cloud Chromium, 1024 x 693, 16 December 2026)

- Preview site redeployed after round 3 (fresh query `?r3=after&final=1`): `index.wasm` 39,514,754 bytes, `index.pck` 317,572 bytes, `index.wasm.gz` 10,084,297 bytes.
- **FPS before:** 6.29 fps (32 frames / 5,088.7 ms) at the title screen, 1024 x 693, cache cleared, loaded `?r3=before`, waited 10.5 s + 2 s, counted `requestAnimationFrame` for 5 s. Renderer reported `ANGLE (AMD, AMD Radeon RX 9060 XT (0x00007590) Direct3D11 vs_5_0 ps_5_0, D3D11)`.
- **FPS after:** 8.08 fps (41 frames / 5,073.2 ms), same method and viewport on the final build, title screen, default Balanced. In the probe build Low title measured 9.96 fps. In flight the pause menu FPS label read 8, and an rAF count in early flight gave 7.51 fps.
- The cloud browser's WebGL fragment throughput is far below a real GPU: in the same browser a simple full-screen shader and 400 small draw calls run at 60 fps, but a 24-iteration sin/cos/pow full-screen test shader runs at only 12.65 fps. Probe builds showed shadows + MSAA + detailed shaders made Balanced 4.7 fps; turning shadows/MSAA off brought Balanced (full shaders) to 8.44 fps, and the cheap-shader 0.75 probe to 9.23 fps. The 50–60 fps laptop target and 30+ fps phone target were NOT measured; real laptop/phone performance is still unverified.
- Flight check: Enter started the Earth mission (HUD and touch controls visible). At T+01:11 the stack was at 19.25 km, 641.7 m/s, tilted in the gravity turn with the camera centered. At T+02:15 the top bar showed `TRACKING: SHIP`, `SECO AND COAST`, 60.04 km — the HUD/camera stayed on the ship after staging. V switched to `TRACKING: BOOSTER` (`COAST TO APOGEE`) and V again returned to the ship. Pause showed `FPS: 8`, `Graphics: Balanced`. No console errors; only WebGL ReadPixels performance warnings from screenshots.
- Screenshots: `docs/web-r3-title-final.png`, `docs/web-r3-pause-final.png`, `docs/web-r3-flight-early.png`, `docs/web-r3-flight-mid.png`, `docs/web-r3-flight-staged.png`, `docs/web-r3-flight-booster-view.png`, `docs/web-r3-flight-ship-view.png`. Browser flight was not flown to landing; the 12-mission landing results above are from headless runs.

### Remaining gaps and unverified items

- 50–60 fps on a real laptop and 30+ fps on a phone are not verified; the cloud browser only reached 8.08 fps (Balanced) / 9.96 fps (Low) at the title screen. Real GPU performance, phone frame rate, touch input, portrait hint, audio balance and mouse feel still need a human check.
- Production site not deployed (needs Anubhav's OK). Nothing is pushed to GitHub.
- Still out of scope: interplanetary transfer flights, true orbital mechanics, curved Earth, wind, moving decks, articulated fin/flap or leg physics, multiplayer.

---

# Previous round — 16 December 2026 (round 2: launch block + Jupiter margin)

## Verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live, redeployed 16 December 2026):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
Production site not deployed; local commits only, nothing pushed to GitHub.

### What changed this round

- **Shared helper board:** `docs/AGENT_BOARD.md` created; rules added to `AGENTS.md` (read the board before a task, short dated entries, REQUEST/answer loop through the main agent, main agent keeps the board current, never two helpers edit the same file at once).
- **Launch block:** `scripts/game_manager.gd` adds `get_launch_block_reason()` and `can_launch_selected()`. `start_mission()` and `restart_mission()` return bool and refuse to start when the selected rocket's TWR at the selected mission's world is below 1.0. The title Start button, Enter/launch action, Mission Control LAUNCH SELECTED MISSION and restart all go through the guard. A red wrapped message appears on the title (`LblLaunchBlocked`) and in Mission Control (`LblLaunchBlockedMC`): "Launch blocked: Coastal Standard has TWR 0.63 at Jupiter. It cannot lift off. Choose or build a rocket with TWR 1.00 or more. For example Titan Ultra." Blocked attempts change no game state; the message clears on mission/rocket change and on a valid launch. TWR >= 1.0 is allowed (below the recommended value still only warns).
- **Jupiter margin:** only the Jupiter Cloud Deck mission profile was retuned in `scripts/mission_catalog.gd` and `scripts/planet_catalog.gd`: apogee target 8,000 m (actual peak about 12.2 km), separation 300 m/s, Platform B at x = 2,200 m (was 3,400 m), timeout 750 s, ascent reserve 100,000 kg. Titan Ultra parts are unchanged (TWR at Jupiter 1.388, >= 1.3). Ship fuel left after landing: 11,184 kg -> 63,860 kg (21.3% of the 300 t tank); booster 205,902 kg; both SAFE_TOUCHDOWN in 153.5 s. `tests/planet_missions_checks.gd` now also requires at least 60,000 kg of ship fuel left on Jupiter. Earth baseline and the other 11 missions are unchanged.
- **Tests added:** `tests/menu_checks.gd` covers blocked Mission Control launch, blocked title Start button, blocked direct `start_mission()` and Enter/launch action, message clearing, and a valid Titan Ultra launch on Jupiter; `tests/planet_missions_checks.gd` adds the Jupiter fuel margin check.

### Full headless run (logs `/tmp/final3/`)

All 17 checks exit 0 with 0 `SCRIPT ERROR` lines: contracts `CONTRACTS PASS[]`, regression `REGRESSION PASS failures=[]`, edge_contracts `EDGE_CONTRACTS PASS failures=[]`, world_checks `WORLD_CHECKS PASS checks=76 failures=[]`, worlds_checks `WORLDS_CHECKS PASS checks=1007 failures=[]`, camera_checks `CAMERA_CHECKS PASS`, staging_checks `STAGING_CHECKS PASS failures=[]`, visual_checks `VISUAL_CHECKS PASS failures=[]`, planet_theme_checks `PLANET_THEME_CHECKS PASS failures=[]`, touch_checks `TOUCH_CHECKS PASS failures=[]`, builder_checks `BUILDER_CHECKS PASS failures=[]`, rocket_design_checks `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]`, profile_checks `PROFILE_CHECKS PASS failures=[]`, menu_checks `MENU_CHECKS PASS failures=[]`, scenario_sweep `SCENARIO_SWEEP PASS failures=[] scenarios=21`, test_inertia `TEST_INERTIA PASS failures=[]`, planet_missions_checks `PLANET_MISSIONS PASS passed=12/12 failures=[]`. Earth regression numbers are unchanged (`docs/regression_results.json`): booster 0.485–0.506 m, ship 0.335 m, vertical about -2.97 m/s, 234.3 s, both SAFE_TOUCHDOWN.

Jupiter row: `jupiter_clouds | Titan Ultra | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 153.5 s | ship fuel 63,860 kg | booster fuel 205,902 kg`. The other 11 mission rows are unchanged from the previous checkpoint.

### Browser verification on the live public URL (cloud Chromium, 16 December 2026, 1280 x 720)

- Preview site redeployed (fresh query `?v=6`): `index.pck` 298,932 bytes, `index.wasm.gz` 10,084,297 bytes, mobile head include present.
- Mission Control: selected Jupiter Cloud Deck with Coastal Standard. The compatibility line shows `TWR 0.63 — this rocket cannot lift off here. Build a stronger rocket.` Pressing LAUNCH SELECTED MISSION does not start the flight and shows the red blocked message above the buttons; Mission Control stays open. Mission brief shows the new 300 m/s / 12 km text.
- Back to Title, then Start Mission: stays on the title (Jupiter theme, rocket line red `TWR 0.63 at Jupiter`) and shows the same red blocked message above START MISSION.
- No console errors at load; only WebGL ReadPixels performance warnings caused by the screenshots.
- Screenshots: `docs/web-round2-mc.png`, `docs/web-round2-mc-blocked.png`, `docs/web-round2-title.png`, `docs/web-round2-title-blocked.png`.
- Valid launch with Titan Ultra on Jupiter, blocked Enter/launch action, message clearing and Earth baseline launch are covered headless in `tests/menu_checks.gd`; the 12-mission flight check lands Titan Ultra on Jupiter safely.

### Remaining gaps and unverified items

- Not verified on real hardware: touch input and performance on a phone, portrait rotation hint, audio balance, mouse camera feel, native rendering after the graphics pass, Mac performance.
- Moon High Hop still takes about 880 s of its 1000 s timeout.
- Production site not deployed (needs Anubhav's OK). Nothing is pushed to GitHub.
- Still out of scope: interplanetary transfer flights, orbital mechanics, curved Earth, wind, moving decks, articulated fin/flap or leg physics, multiplayer.

---

# Previous round — 16 December 2026 (dream round)

> Superseded for two items by round 2 above: weak-rocket launches are now blocked, and the Jupiter ship fuel margin is now about 63.9 t.

## Current verified state (Linux headless VM, Godot 4.7.2)

**Public play link (preview site, live and public):** https://starship-flight-simulation-zgstmn-preview.freebuff.site
The production site (`https://starship-flight-simulation-zgstmn.freebuff.site`) is not deployed yet. Local git commits only; nothing is pushed to GitHub.

### What shipped this round

- **Playable in a browser:** Godot 4.7.2 web export (single-threaded, Compatibility). `build/web` is packed into `build/site`: `index.wasm` (39,514,754 bytes) is stored gzipped as `index.wasm.gz` (10,084,297 bytes) because the host rejects files over 25 MiB; `site/worker.js` decompresses it with `DecompressionStream("gzip")`. Preview site redeployed on 16 December 2026 after all features landed. Steps in `docs/WEB_BUILD.md`.
- **Worlds:** `scripts/planet_catalog.gd` with 9 worlds (Mercury, Venus, Earth, Moon, Mars, Jupiter, Saturn, Uranus, Neptune); multi-world `scripts/atmosphere.gd` with Earth parity; `scripts/planet_theme.gd` tints launch site, platforms, ocean, sky and light. Each mission launches from the selected world's local launch site — this is not an interplanetary transfer flight.
- **Missions:** `scripts/mission_catalog.gd` with 12 missions (Earth 3, Moon 2, one each for the other 7 worlds), XP rewards 100–600, recommended preset rockets. Mission Control in `scripts/menu_controller.gd` (solar-system map, mission cards, planet facts, TWR compatibility warning, Build Rocket, Launch Selected Mission).
- **Rocket Builder:** `scripts/part_catalog.gd` (30 parts, 7 categories), `scripts/rocket_design.gd` (5 presets: Coastal Standard, Lunar Scout, Interplanetary Heavy, Cargo Hauler, Titan Ultra; save/load in `user://rockets.cfg`), `scripts/rocket_builder.gd` + `scenes/rocket_builder.tscn` (live stats, TWR/TWR-warning, 2D preview, Save Design, Use Rocket).
- **Profile:** `scripts/profile.gd` stores XP, rank, mission records/stamps, selected mission and selected rocket in `user://pilot_profile.cfg` (IndexedDB in web builds). Reload restores the selection.
- **Touch controls:** `scripts/touch_controls.gd` adds 15 on-screen buttons during flight in web builds; same game logic as the keyboard.
- **Graphics pass:** `assets/exhaust.gdshader`, `assets/ocean.gdshader`, `assets/atmosphere.gdshader`, `scripts/world_detail.gd`, `scripts/vehicle_visuals.gd`, `scripts/ocean_platform.gd`, `scripts/launch_site.gd`, `assets/vehicle_surface.gdshader`; planet-themed title scene.
- **Core integration:** `game_manager.gd`, `staging_manager.gd`, `flight_controller.gd`, `recovery_guidance.gd`, `hud_controller.gd`, `interface_style.gd`, `scenes/menu.tscn` use the selected mission, planet and rocket; per-mission guidance parameters.
- **Web page:** `export_presets.cfg` Web preset with mobile viewport meta and portrait "Rotate your phone" hint; `site/`, `site-manifest.json`, `site/local_test_server.py`.

### Headless verification (final run, logs in `/tmp/final2/`)

All 17 checks exit 0 with 0 `SCRIPT ERROR` lines:

| Check | Final line |
|---|---|
| `contracts.gd` | `CONTRACTS PASS[]` |
| `regression.gd` | `REGRESSION PASS failures=[]` |
| `edge_contracts.gd` | `EDGE_CONTRACTS PASS failures=[]` |
| `world_checks.gd` | `WORLD_CHECKS PASS checks=76 failures=[]` |
| `worlds_checks.gd` | `WORLDS_CHECKS PASS checks=1007 failures=[]` |
| `camera_checks.gd` | `CAMERA_CHECKS PASS` |
| `staging_checks.gd` | `STAGING_CHECKS PASS failures=[]` |
| `visual_checks.gd` | `VISUAL_CHECKS PASS failures=[]` |
| `planet_theme_checks.gd` | `PLANET_THEME_CHECKS PASS failures=[]` |
| `touch_checks.gd` | `TOUCH_CHECKS PASS failures=[]` |
| `builder_checks.gd` | `BUILDER_CHECKS PASS failures=[]` |
| `rocket_design_checks.gd` | `ROCKET_DESIGN_CHECKS PASS checks=586 failures=[]` |
| `profile_checks.gd` | `PROFILE_CHECKS PASS failures=[]` |
| `scenario_sweep.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21 wall_ms=5006` |
| `menu_checks.gd` | `MENU_CHECKS PASS failures=[]` |
| `test_inertia.gd` | `TEST_INERTIA PASS failures=[]` |
| `planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (run separately, about 70 s) |

Earth regression now: booster error about 0.49–0.51 m with about 432.2–432.3 t fuel left, ship error 0.335 m with 189.2 t left, vertical impact about −2.97 m/s, mission 234.3 s; both stages `SAFE_TOUCHDOWN` in all three trials. This is a small change from the earlier round (booster 0.023–0.254 m, ship 0.424 m) and is still well inside the safe contact limits. `docs/regression_results.json` holds this run. Older independent-recovery and failure-case checks live in `tests/regression.gd` and still pass.

### Planet missions (automatic flight, recommended rockets)

| Mission | Rocket | Booster | Ship | Time (s) |
|---|---|---|---|---|
| earth_coastal_01 | Coastal Standard | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 234.3 |
| earth_express | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 326.7 |
| earth_heavy_haul | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 209.0 |
| moon_touchdown | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 674.1 |
| moon_high_hop | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 879.6 |
| mercury_dash | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 430.0 |
| venus_descent | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 338.9 |
| mars_landing | Lunar Scout | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 411.7 |
| saturn_rings | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 240.2 |
| uranus_ice | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 237.0 |
| neptune_deep | Interplanetary Heavy | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 245.3 |
| jupiter_clouds | Titan Ultra | SAFE_TOUCHDOWN | SAFE_TOUCHDOWN | 223.2 |

Margins: Jupiter Cloud Deck leaves about 11 t of ship fuel (thin); Moon High Hop uses about 880 s of its 1000 s timeout; the other ten are comfortable. `tests/planet_missions_checks.gd` leaves a profile file; run it from a clean user profile.

### Browser verification on the live public URL (cloud Chromium, 16 December 2026)

- Page loaded fresh (`?v=5`); no console errors at load; title shows mission, world, rocket, TWR, XP, rank and completed count.
- Mission Control opened (M) with the 9-world map, mission cards and planet facts. Selecting Jupiter shows the red warning `TWR 0.63 — this rocket cannot lift off here. Build a stronger rocket.`
- Rocket Builder opened (button) with parts list, stats, warnings, presets, 2D preview and Save/Use/Close.
- Selecting the Jupiter Cloud Deck mission and reloading the page restored mission, world Jupiter, rocket and planet theme on the title (profile persistence through IndexedDB).
- Launching ran the mission with the touch-control overlay visible on the HUD.
- An 844 × 390 phone-landscape viewport rendered the title and results screens cleanly.
- Screenshots: `docs/web-dream-title.png`, `docs/web-dream-mc.png`, `docs/web-dream-builder.png`, `docs/web-dream-jupiter.png`, `docs/web-dream-restored.png`, `docs/web-dream-launch.png`, `docs/web-dream-phone-title.png`, `docs/web-dream-phone-results.png`.
- Edge case seen: launching with TWR below 1 (Jupiter Cloud Deck with Coastal Standard) is not blocked; the rocket fails quickly and the results screen only says `MISSION CONCLUDED` with `RECOVERY FAILED`.

### Remaining gaps and unverified items

- Not verified on real hardware: touch input on a physical phone, phone frame rate/performance, the portrait rotation hint on a real device, audio balance, mouse camera feel, native rendering/screenshots after the graphics pass, Mac performance. `docs/native_results.json` remains historical (30 October 2026).
- Weak-rocket launches (TWR < 1) should be blocked with a clear message or explained on the results screen.
- Titan Ultra has a thin ship-fuel margin on Jupiter; Moon High Hop is long (about 880 s).
- Production site is not deployed (needs Anubhav's OK). Nothing is pushed to GitHub.
- Still out of scope: interplanetary transfer flights, orbital mechanics, curved Earth, wind, moving decks, articulated fin/flap or leg physics, multiplayer.

---

# Previous round — 16 December 2026 (guidance, physics and verification pass)

## Current verified state (Linux headless VM, Godot 4.7.2)

Environment: official Godot 4.7.2 stable Linux x86_64 headless binary (`/tmp/godot/Godot_v4.7.2-stable_linux.x86_64`), checksum verified against the official SHA512-SUMS.txt. All results below are headless only. No native rendering, screenshots or Mac performance were measured in this pass.

Final verification run (all 10 checks exit 0, no warning/leak/script-error lines; details in `docs/FINAL_VERIFICATION.md`):
- `tests/contracts.gd`: `CONTRACTS PASS[]`, exit 0, no ObjectDB leak warning. The former 2-instance leak was an audio playback race (`AudioStreamWAV` / `AudioStreamPlaybackWAV`), fixed in `scripts/audio_manager.gd`.
- `tests/regression.gd`: `REGRESSION PASS failures=[]`, exit 0. Three missions from reset, both stages SAFE_TOUCHDOWN in every trial. Booster error 0.023–0.254 m with 427.93–428.05 t fuel left; ship error 0.424 m with 187.58 t left; vertical impact −0.902 to −0.917 m/s; mission 236.1 s. Independent booster and ship recoveries SAFE_TOUCHDOWN. Fuel-starved and unreachable cases fail honestly.
- `tests/edge_contracts.gd`: PASS. `tests/camera_checks.gd`: PASS. `tests/world_checks.gd`: PASS (76 checks). `tests/staging_checks.gd`: PASS. `tests/visual_checks.gd`: PASS. `test_inertia.gd`: PASS. `tests/scenario_sweep.gd`: PASS (21 scenarios, about 4.2 s wall; booster error up to about 3.07 m in tilted scenarios and 6.77 m in the low-fuel case, still SAFE_TOUCHDOWN with fuel above reserve; gimbal saturates in most nominal runs but stays clamped).
- `docs/regression_results.json` now holds the passing results of this run (the older failed-experiment data is replaced).

## Changes in this pass

- Actuator realism (review priority 2, third attempt, kept): bounded 8° engine gimbal thrust at the engine offset (lateral force ≤ T·sin 8°, no roll torque, no extra fuel); aero torque budget 60 MNm at 10 kPa scaled by dynamic pressure; RCS budget 10 MNm with at most 15 kg/s metered burn; allocation TVC → aero → RCS. Fixed roll-axis inertia misuse in `steer_towards()`. Report: `docs/actuator_attempts/attempt3_report.md`.
- Mass properties (review priority 3): mass distribution is a dry cylinder plus aft-filled propellant columns for Stack, Booster and Ship; `RigidBody3D.inertia` is set from that distribution and follows fuel drain; steering uses the matching transverse inertia instead of `mass·height²/12`.
- Guidance hardening: `reset_state()`, null/freed vehicle handling, immediate honest failure status, numeric guards.
- Staging guards: missing stack, freed vehicles and null guidance now fail explicitly instead of hanging.
- Camera: smooth roll near vertical, orbit camera ground clamp, frame-rate-independent look smoothing, enum-sized mode cycling, freed-target guard.
- Atmosphere: heating ramp continuous over 250–400 m/s with no hard 50 km cutoff. Launch site: deluge timer reset and null guards.
- HUD/menu: cinematic camera label sync, mute guard, integer-division warning, CLEARANCE label, recovery propellant validity guards.
- Visuals: null guards, shared nozzle material, cached visual node references instead of per-frame lookups.
- Audio: engine loop starts and stops on demand; players drained on exit, removing the shutdown leak warning.
- New checks: `tests/edge_contracts.gd`, `tests/camera_checks.gd`, `tests/world_checks.gd`, `tests/staging_checks.gd`, `tests/visual_checks.gd`, `tests/scenario_sweep.gd`; `test_inertia.gd` rewritten (old version ran in `_init` and hung); `tests/regression.gd` has null guards, bounded waits and explicit timeout failures.

## Remaining gaps and unverified items

- Cannot be verified in this VM: native rendering and screenshots, audio balance, mouse camera feel, visual layout at 1280 × 720 (the pause panel may overflow with nine rows), real Mac performance, prolonged manual flight with the new inertia and actuator model.
- `docs/native_results.json` (69.49 FPS average on Intel UHD 617, 30 October 2026) is historical and was not rerun.
- Actuator budgets (gimbal, aero, RCS) are game-scale fictional values, not engineering-grade.
- Export templates are still absent; no exported macOS app exists.
- Still out of scope: articulated fin/flap actuation, collision-accurate articulated legs, curved Earth/orbital mechanics, wind, moving decks, multiplayer, solar-system simulation.
- User requests refined graphics only after remaining fixes are complete; no graphics polish was done in this pass.

---

# Historical checkpoint — 30 October 2026 (superseded by the 16 December checkpoint above)

31 October actuator follow-up STOPPED at user's two-attempt limit. Attempt 1 bounded TVC/aero/RCS with solver inertia failed nominal OCEAN_IMPACT and independent CRASH (exit 1). Attempt 2 slower attitude rates/earlier braking failed to stage, then regression accessed null recovery_result at tests/regression.gd:63; hung test terminated. Previous flight_controller and recovery_guidance restored byte-for-byte against pre-attempt copies. Diagnostics and attempted source saved under docs/actuator_attempts/. At that time docs/regression_results.json contained FAILED attempt-1 results (superseded: the 16 December run restored passing results). No third attempt then and no graphics changes. Future work then required guidance/actuator co-design and a missing-vehicle guard in regression (both done on 16 December: see attempt3_report.md and tests/regression.gd). User requests refined graphics only after remaining fixes are complete.

31 October correction pass: shortest-arc quaternion tilt error with antiparallel fallback; manual SAS torque bounded and included in RCS demand; VFX/leg presentation moved to render callbacks; adversarial regression staging wait bounded. Contracts and full regression rerun successfully (logs /tmp/rocket-fixes-contracts.log and /tmp/rocket-fixes-regression.log). Contracts still reports two shutdown ObjectDB leaks. Quaternion control changes nominal landing precision to approximately 0.75–0.82 m, within safe deck contact; previous centimetre results no longer describe current guidance. Physical TVC/aero/RCS allocation, tank-distribution inertia and broader parameter sweeps remain unfinished. See REVIEW_2026-10-31.md for review scope.

Original brief: ORIGINAL_BRIEF.md. Godot 4.7.2, Compatibility renderer preserved. README.md now covers setup, controls, tuning, coordinate strategy, simplified physics, export and limitations.

Implemented: independent force/torque guidance, conserved staging fuel and point velocity, equal/opposite separation momentum, measured thrust-before-release, actual stable deck contacts, explicit failures, full reset, pause/ownership/focus fixes; no default linear damping, metered attitude-control propellant, mass and stack COM update. Camera framing/smoothing, visible exhaust and soft steam, shader panel seams/flush ship heatshield, shaped coastline/scenery, sky/stars, audio hookup, economy/balanced rendering, mute, HUD controls and telemetry collapse. Config resource: assets/default_mission.tres.

Latest final regression: /tmp/rocket-final-regression.log, docs/regression_results.json. All three reset missions passed: booster error .015–.045 m, vertical impact .91–.92 m/s, 426.3–426.4t remaining; ship error .0034m, .896m/s, 187.7t remaining. Independent recoveries, pause, camera switching, brief manual override/handback, focus clearing, fuel conservation, empty-fuel/unreachable failures passed. tests/contracts.gd also passed actual wrong-platform, hard-crash, ocean-impact cases, atmosphere continuity, keys and graphics settings.

Native verification complete: title, launch, booster landing, pause, controls and full mission-results screenshots inspected. Latest complete rendered mission matched final flight regression: both SAFE_TOUCHDOWN, booster error .045m with 426440kg, ship error .0034m with 187688kg. docs/native_results.json records forced native viewport average 69.49 FPS and per-frame FPS 10th percentile 43.48 on Intel UHD 617, Economy 1280x720 over 245.8 wall seconds. Includes capture stalls and brief concurrent validation; this is not an interactive desktop benchmark. The final rendered run predates only later visual gear/detail and minor UI/reset cleanup, not the validated flight dynamics.

Final startup checks: no script/shader errors. Abrupt --quit-after startup probes sometimes report two audio playback resources at shutdown; normal regression and native mission teardown completed without that warning. Native app discovery via CUA could not bind the Godot bundle, so mouse/keyboard UI automation remains unverified; screenshots are actual native OpenGL viewport renders. User should check mouse feel and audio balance. Last application launch leaves latest game on title screen.

Core automatic two-stage mission and regression complete. Remaining original-brief refinements: more realistic art, detailed gimbal/flap physics and collision-accurate articulated legs; documented in README rather than claimed complete. Local bounded coordinate model needs no origin shifting; orbital extensions require new architecture. Matching macOS export templates absent, so no exported app was produced. Start Game.command launches the source project with installed Godot.

Efficiency: narrow rg/reads; log full output on disk, inspect failures/summaries; reuse facts; retest only relevant changes. Continuation automation requested earlier but not yet created. Do not promise automatic limit-reset wakeups without a successful scheduler tool result.
