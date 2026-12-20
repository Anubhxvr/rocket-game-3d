# Round 34 state — 20 December 2026 (Space Agency building)

Base: `f3d614486feab750bce021f881aa3f95a2802332` (R33 push). Four step commits pushed to `main`; no production deploy. The Builder opens in `scenes/space_agency.tscn` with the existing `HangarEditor` (`scripts/hangar_editor.gd`) and `HangarScene` (`scripts/hangar_scene.gd`) hosted as the same nodes (no second editor path). `scripts/agency_set.gd` builds the procedural coast exterior and high-bay shell; High adds 20 draw calls, 748 primitives, 2 lights (1 shadowed; total scene shadow lights 2 with the existing sun), Low adds 9 draw calls, 88 primitives, 1 light (0 shadowed), no shaders or noise. `scripts/agency_flow.gd` handles first-open 1.6 s fly-in once per session, short fade after, tap-anywhere skip, reduced-motion path, mission board (steps 4/11/12 values and plain-word block reasons), safe-area insets, greyed LAUNCH that never starts a blocked flight, and hand-off to the existing preflight path; round 31 Builder button behaviour is kept. `scripts/menu_controller.gd` routes non-legacy Builder opens through the agency; `scripts/boot_controller.gd` loads `main.tscn` at the launch_site step so cold boot median is 3225.1 ms (R33 3259.6 ms), no agency preload and no new loading screen. Standalone scene load+instantiate 0.08 ms. New `tests/round34_agency_checks.gd` PASS 436 checks; required unchanged tests `round28` 192, `round32` 584, `round33` 756, `round14_ui_screens` 371, `round14f_real_layout` 4527, `round29_fixes` 300 all pass. Full suite result and device-only list in `docs/round34_results.json`.

# Round 16b part 2 state — 18 December 2026 (planet visuals wired into the game)

Base: `5e3cd2ef699ef0f35ed8dcb3101e00d218afdd93` (part 1, 47/47 green). 0 kr, offline, High look full. All six wiring items are built.

## Shipped in round 16b part 2

- **Title**: `TitleScene` builds `PlanetVisual` Earth on High/Balanced (scale `EARTH_RADIUS / radius_m`, title sun direction, tilt + spin). `EarthLimb` now uses `planet_surface.gdshader`. Atmosphere shell (`1.035 R`) and R15 cloud shell (`1.010 R`) stay at `EARTH_CENTER`; the cloud shell follows Earth tilt and spin. Low disables the title viewport, hides `TitleScene` and keeps the baked `UIBackdrop` plate. `set_active_backdrop_paused` and the loader hold are unchanged. Triangle count High about 14.5k (budget 25k).
- **Flight**: `GameManager._sync_planet_visual()` adds `World/PlanetVisual` for all 9 worlds on High/Balanced, centred at `(0, -radius_m, 0)` with scale `0.99997` so it sits below local launch terrain. Sun direction comes from `DirectionalSun`; spin advances on the active mission clock; Saturn/Uranus rings are built by `PlanetVisual`. Low frees the node and never builds a globe. `QualityTier.apply()` forwards tier changes. No cloud file was edited; `CloudSystem.attach_planet` stays the only owner of cloud shells.
- **Map**: new `scripts/planet_preview.gd` owns one shared lazy 256x256 `SubViewport`, reused for every world. Rate gate: 20 Hz High, 15 Hz Balanced, `UPDATE_ONCE`, disabled when hidden. Low creates zero SubViewports and draws the portrait atlas. Camera fit uses ring outer radius `x 1.06`; Saturn/Uranus ring fit is checked by test. Map preview rect stays inside the diagram at 844x390.
- **Cards**: new `scripts/planet_portrait_badge.gd` uses `assets/ui/planet_portraits.webp` (4x3 x 192 px) on Mission Control hero + world strip, Campaign group header + spine, and the Results card. Node names `R13HeroBadge`/`R13WorldBadge` are kept. `KitPlanetBadge`, `assets/ui/planets.png` and `tools/gen_planet_atlas.gd` are unchanged; HUD phase badge, Pause header, Preflight and title Continue card keep the old atlas.
- **Boot**: `BOOT_RESOURCES` (40 entries) adds `shaders/planet_surface.gdshader`, `shaders/planet_ring.gdshader`, Earth albedo/detail/night maps and the 27,578 B portrait atlas. Unused `assets/title_earth.gdshader` leaves the list (file kept). Other world maps stay lazy; first Earth map configure measured 0.33 ms headless, worst other world 7.5 ms.
- **Tests**: new `tests/round16b_wiring_checks.gd` `PASS checks=220 failures=0`. `tests/round16b_planet_checks.gd` boundary updated to allow wiring: `PASS checks=901`. `tests/round14e_startup_checks.gd` updated for the planet surface shader and boot list: `PASS checks=80`.

## Verification (round 16b part 2)

- Full suite: **48/48 scripts PASS** (47 in the sequential run incl. `round16b_wiring_checks`, plus `test_mission_simulation.gd` alone PASS). Only first-pass failure: `round3_checks` missing gitignored macOS zip; rebuilt headlessly `build/macos/AetherSpaceProgram.zip` 70,407,026 B and reran PASS. No timing reruns needed.
- Title visible time, headless Linux, one process per run: base `5e3cd2ef` 3582.1 / 3347.5 / 2970.4 ms (median 3347.5); wired 3187.8 / 3231.7 / 2934.4 / 3005.5 ms (median 3096.7). Not worse.
- Protected hashes, cloud hashes, old atlas/generator hash asserted in the new test. No physics, mission, preset, ladder, save, settings, cloud or unrelated UI change.
- Unverified/needs device: Metal compile of both planet shaders/title shells; real look of title Earth, flight globe and map preview at 844x390 on Mac/iPhone 17; High/Balanced/Low FPS and GPU cost; ring look and camera fit in flight on device; title/MC/map first-open visible hitch and launch time on device; Low baked backdrop/portrait on web/device. No screenshots (headless).

---

# Round 16b part 1 state — 18 December 2026 (planet visuals layer, standalone)

Base: `ecd188be7ad7aae5c672182ef1b4317297d0679c` (round 14e, 46/46 green). Branch: `freebuff/f2f2ab627c8a5f7e286195b4` -> push to `main` (Anubhxvr/rocket-game-3d). 0 kr, offline generated assets, High look, no scene/UI wiring.

## Shipped in round 16b part 1

- **Offline generator** `tools/render_planet_textures.py` (numpy 2.5.5 + Pillow 13.0.0, fixed seed per world, no downloads, no input images): 9 albedo maps 1024x512 WebP q85, 5 rocky detail maps 512x256, `earth_night.webp` 1024x512, `saturn_ring.webp` and `uranus_ring.webp` 512x32, `assets/planets/manifest.json` (bytes, sha256, dimensions, sorted paths, no timestamps), and `assets/ui/planet_portraits.webp` 768x576 (4x3 cells of 192 px, 9 filled, 3 empty).
- **Assets**: `assets/planets/` = 224,039 B total (maps 220,330 B + manifest), under the 3 MB cap. High = Balanced maps 220,330 B (caps 8.5 MB / 2.5 MB). Low loads only `planet_portraits.webp` 27,578 B (cap 0.6 MB; atlas cap 120 KB). Old `assets/ui/planets.png` kept unchanged at 1152x128. All new `.import` files committed.
- **Data** `scripts/planet_db.gd`: 9 rows with albedo/detail/night/ring paths, texture sizes and bytes per tier, tilt, real sidereal spin rate, longitude wrap, rim/atmosphere colour and strength, ring inner/outer ratios (Saturn 1.24-2.35 R, Uranus 1.6-2.0 R), shell delta from `CloudDB`, polar cap facts. Ids, radii and rim/atmosphere colours match `PlanetTheme` / `PlanetCatalog`.
- **Shaders** `shaders/planet_surface.gdshader` (albedo, detail micro-normal + roughness, sun terminator, rim/atmosphere, night lights, polar caps, ring shadow on planet) and `shaders/planet_ring.gdshader` (annulus texture, sun tint, planet shadow on ring). Both parse headless.
- **Builder** `scripts/planet_visual.gd`: `Node3D` with tilt/spin, sphere 96x48 High (9,408 tris) / 64x32 Balanced (4,224) / 32x16 Low (1,088), ring `ArrayMesh` annulus (128/96 segments High/Balanced, none on Low), `set_time(u)`, `set_tier(tier)`, `set_sun_dir(dir)`, `set_ring_shadow(on)`. No scene, UI, cloud file or `BOOT_RESOURCES` changed. Low keeps the baked backdrop decision for part 2.
- **Test** `tests/round16b_planet_checks.gd`: 12 groups, **PASS checks=911 failures=[]**, exit 0. Report in `docs/round16b_results.json`.

## Verification (round 16b part 1)

- New test PASS 911 checks, exit 0, twice. Generator re-run in cache dir gives identical manifest and sha256 for all 17 maps and the atlas. Network token scan 0.
- Full existing suite: **46/46 existing scripts PASS** (31 before the cloud runner restart + 15 rerun after; `round3_checks` first failed only because the gitignored macOS zip was missing, rebuilt headlessly `build/macos/AetherSpaceProgram.zip` 70,394,382 B and reran PASS). Total with new test: **47/47 green**.
- Protected hashes unchanged (RocketMath, ComboTable, RocketDesign presets, MissionDefs, CampaignLadder, SaveStore); 37 missions, 9 presets, 15 ladder steps, save `VERSION = 3`, settings v1. No existing test script or runtime file edited.
- Unverified/needs device: no Mac/iPhone 17 landscape 844x390 run; no Metal shader compile, GPU cost or real frames; sunlit/rim/night/ring-shadow look and ring shadow visuals not viewed on a device; no screenshots (headless). Part 2 wiring stays for the next round.

---

# Round 14e state — 17 December 2026 (startup and loading repair)

Base: `c5c7d20bd2df08997bed08dee3b27958ebfe68a3` (round 14d done, 45/45 green). Branch: `freebuff/ecee4f71938c36091ea22ab5` -> push to `main` (Anubhxvr/rocket-game-3d). 0 kr, offline, High look full, no deploy, no look/token changes.

## Shipped in round 14e (7 code-level defects)

- **Enter uses the staged loader**: `GameManager._input` sends the launch action on the visible title screen to `MenuController._on_launch_pressed()`, so Enter runs the same staged launch path as the Launch button. `start_mission()` stays synchronous and unchanged for direct callers and tests.
- **Launch loader real progress**: `MenuController._start_launch_staged()` now has four real jobs with labels `Preparing launch`, `Loading mission world`, `Assembling rocket`, `Starting countdown`. Each job sets a completion flag polled by `_launch_poll_done()` instead of a stub. `LoadingRunner` is set with `yield_between_jobs = true`; it paints a frame before each blocking start callback (process frame, plus `RenderingServer.frame_post_draw` when not headless) and yields after each completed job.
- **Visible failure when main.tscn fails**: `BootController._start_launch_site()` records `_launch_site_error`/`_launch_site_ok` (load failure, instantiate failure, missing GameManager). The `launch_site` job polls `_poll_launch_site()`, which returns `ok = false` with the real reason, so the existing error screen shows instead of a blank screen.
- **Title shaders external**: three inline `Shader.new()` code strings in `scripts/title_scene.gd` moved to `assets/title_earth.gdshader`, `assets/title_atmosphere.gdshader`, `assets/title_sun_halo.gdshader` with identical shader code. `title_scene.gd` preloads them; boot loads them through `BOOT_RESOURCES`. `BootController._on_runner_finished` keeps the opaque loading screen visible through two process frames and `RenderingServer.frame_post_draw` (non-headless) before hiding it.
- **Boot assets for first flight**: `BOOT_RESOURCES` adds `assets/cloud_deck.gdshader`, `assets/cloud_deck_low.gdshader`, `assets/clouds/puff_atlas.webp`, `assets/clouds/puff_atlas_half.webp` and the three title shaders.
- **Title backdrop pause hook**: `TitleScene.set_active_backdrop_paused(paused)` added with `is_active_backdrop_paused()`. While paused it sets the SubViewport to `UPDATE_DISABLED` and stops processing; it resumes on close and keeps `visible` unchanged. `menu_controller.gd` already calls it.
- **CloudOverlay dry redraw skip**: `set_visual_state()` calls `queue_redraw()` only when a value changed; `_process()` skips redraws when whiteout, fog, droplets (in cloud) and reentry glow are inactive and rush streaks are off.
- **Untouched**: physics, cloud drag k, missions, presets, ladder, save format (`VERSION = 3`), settings version (1), UI look/tokens, cloud visuals, Simple/Advanced wording/layout, legacy UI layers, High look. Deferred: Intel 0.80 render-scale switch, satellite sprite change, 60 s boot timeout.

## Verification (round 14e)

- New `tests/round14e_startup_checks.gd`: `ROUND14E_STARTUP_CHECKS PASS checks=69 failures=0`, exit 0. Covers Enter taking the staged loader path, launch loader reporting at least two step labels and progress states, null-main returning `ok=false` and reaching the error screen, title pause hook toggling, title/cloud assets present in `BOOT_RESOURCES`, overlay dry redraw state, protected hashes/counts and settings/save versions. Details in `docs/round14e_results.json`.
- Existing `tests/round14c_loading_checks.gd` rechecked: `checks=103 failures=0`, exit 0.
- `tests/menu_checks.gd`: Mission Control launch wait changed from fixed `tick(3)` to waiting for `is_game_active` because the staged loader now yields painted frames per step; all assertions kept, reran PASS.
- Full suite: **all 46 scripts PASS** (45 existing + round 14e). First 2-worker pass had environment/timing/save-interference failures in `menu_checks` (fixed-frame wait), `orbit_checks`, `round9_builder_checks`, `round12_flight_safety_checks`, `round14b_ui_layout_checks`, `planet_missions_checks` and `test_mission_simulation`; all reran alone PASS after the `menu_checks` wait update. macOS export zip rebuilt headlessly for `round3_checks`: `build/macos/AetherSpaceProgram.zip` 68,372,157 B.
- Unverified/needs real device: no Mac/iPhone run; real Metal shader compile, actual first title frame, loader paint timing and frame cost, title look with external shaders, touch/audio, screenshots not captured (headless). No preview or production deploy.

---

# Round 14d state — 17 December 2026 (UI detail: Simple / Advanced)

Base: `72f3e2a4dcaccade3d606100b21004310bbc0eba` (R16c done, 44/44 green). Branch: `freebuff/4bc5e648754f5874a264c96b` -> push to `main` (Anubhxvr/rocket-game-3d). 0 kr, offline, High look full, no deploy.

## Shipped in round 14d

- **Central helper**: new `scripts/ui_depth.gd` (`class_name UiDepth`) with `is_advanced()`, `set_advanced()`, `mode_name()`, `mode_label()`, `label(key)`, `phase_lead_text(body, deg)`, `definition(key)`, `human_time(seconds)`, `detail_visible(available)` and `apply_detail_row(row, available)`. It stores `settings.cfg` v1 key `hud_mode` (`simple` / `pro`, where `pro` is Advanced), so old settings data loads unchanged and main save stays `VERSION = 3`. Physics, flight outcomes, missions and save data never read it.
- **Settings UI**: existing Pause > Settings screen now labels the row `UI DETAIL` with `○ Simple` / `○ Advanced` and the exact helper line `Simple uses plain words. Advanced shows exact orbit terms and more numbers.` Default Simple; choice persists across restarts. Compact layout fits 844x390 (helper is one line, no panel clip).
- **Label swaps (Simple -> Advanced)**: `Speed` -> `Surface speed`; `Speed around Earth` -> `Orbital speed`; `High point` -> `Apoapsis (Ap)`; `Low point` -> `Periapsis (Pe)`; `Speed change left` -> `Ship dv`; `Speed change needed` -> `Node dv`; `Speed vs target` -> `Relative velocity`; `Closest pass` -> `Time to closest approach`; `Next launch window` -> `Transfer window`; `Mars leads by 44 deg` -> `Phase angle / Ejection angle`. Applied to the flight HUD, MapRound14 data card/DV caption and orbit map readouts.
- **Advanced-only detail rows**: orbital period, eccentricity, inclination, time to node and heat when known. Shown in Advanced on the HUD (`ProDetailBox`, full-width small rows) and orbit map; hidden in Simple via `UiDepth.apply_detail_row`. Orbit map keeps existing `Ap`/`Pe` marker tokens for existing tests while info lines/cards use the new labels.
- **Simple rules**: flight HUD keeps at most six primary numbers (Simple cluster shows Altitude, Speed, throttle, stage), plain words, human time (`12s`, `4m 12s`, `1h 42m`, `38 d`), units on every readout, normal numbers neutral (V/S is neutral when near zero). Simple orbit map adds the info line `Speed change left: How much faster or slower the ship can still go.`
- **Usability**: settings panel and Advanced HUD panel fit 844x390, 1280x720 and 1565x720 with no overlap or clip; helper text is one line; HUD toggle shows `HUD: Simple` / `HUD: Advanced`; Help shortcut line reads `Switch UI detail Simple / Advanced`. High look untouched.
- **Protected files unchanged**: `RocketMath`, `ComboTable`, `RocketDesign` (9 presets), `MissionDefs` (37 defs), `CampaignLadder` (15 steps) and `SaveStore` (`VERSION = 3`) match R16 SHA-256 hashes.

## Verification (round 14d)

- New `tests/round14d_ui_depth_checks.gd` `PASS checks=158 failures=[]`, exit 0. Covers default Simple, persistence save/load, all label swaps and human time, definition, protected hashes/counts, settings UI + compact layouts at 844x390/1280x720/1565x720, Advanced-only rows hidden/shown on HUD and orbit map, and live `earth_orbit_01` readouts. Details in `docs/round14d_results.json`.
- Full suite: **all 45 scripts PASS** (44 existing + round 14d); no existing test was changed or weakened. Initial 4-worker pass on the 2-core VM had two timing-only failures (`orbit_checks` map update 1.007/1.727 ms vs <1 ms; `round9_builder_checks` RocketMath best 0.1478 ms vs <0.1 ms) and `round3_checks` missed the gitignored local macOS zip. Rebuilt the zip headlessly, reran orbit, round3 and round9 alone PASS; `planet_missions_checks` and `test_mission_simulation` ran alone PASS after the runner restart.
- Screenshots: not captured (headless Linux, no GPU). Unverified on real devices: iPhone 17 / Mac / Metal look, real touch long-press feel of the setting and info line, actual frame time, browser layout outside the headless viewport sizes, audio unchanged but not listened.

---

# Round 16 state (complete: step 1 + R16c) — 17 December 2026 (Layer 2 decks, fly-through visuals/audio/shake, cloud drag gate)

Base: `9567fb428b0030b4251a89023ec98d15ef3dc762` (round 14c, 43/43 suite). Step 1 shipped on `main` at `dc2e74ea8ebafeaef1cd3cfc2c478d6fc5f375b1` (44/44 suite). R16c is built on that tip. Branch: `freebuff/aae69df04374bf29069a2790` -> push to `main` (Anubhxvr/rocket-game-3d). 0 kr, offline generated assets, High look full, no deploy.

## R16c shipped (cloud drag gate and regression proof)

- **Drag gate**: `scripts/flight_controller.gd` has `cloud_drag_enabled` (default true). Cloud drag runs only in flight-sim physics (`_apply_physics_forces`) and uses `CloudDensity.sample` with `cloud_sim_time`, speed and position. Gate: planet `surface_density > 0`, not `airless`, atmospheric density `rho > 0.01 * surface_density`, `deck_id != ""`, density `> 0`, speed `> 0.5 m/s`. Force is opposite velocity with magnitude `mass * k * 9.81 * density`; outside those gates it is exactly zero. Airless Moon/Mercury never get drag. `scripts/cloud_db.gd` holds `CLOUD_DRAG_K = 0.03`, reference speed 300 m/s, the 15 m/s limit, closed-form `cloud_drag_dv_max`, `cloud_drag_k_allowed`, the environment gate and max-half lookup. `FlightController._ready()` asserts the k guard.
- **Closed-form k bound**: `dv_max = k * 9.81 * 2 * half_m / 300` for every deck. All 7 decks pass `<= 15 m/s`: Venus orange_deck half 6 km = **11.772 m/s** (worst); Earth cumulus 1.962, stratus 0.883, altocumulus 1.570; Mars dust_ice_haze 5.886; Jupiter entry_haze 3.924; Saturn haze_deck 3.924. Guard `k = 0.06` on Venus gives **23.544 m/s > 15** and is rejected (`cloud_drag_k_allowed(0.06) = false`); k=0.03 is allowed.
- **Protected systems**: `RocketMath`, `ComboTable`, presets/`RocketDesign`, `MissionDefs`, `CampaignLadder` and save format were not edited. Tests assert SHA-256 hashes for `scripts/rocket_math.gd`, `scripts/combo_table.gd`, `scripts/rocket_design.gd`, `scripts/mission_defs.gd`, `scripts/campaign_ladder.gd`, `scripts/save_store.gd`, plus counts **37** defs, **9** presets, **15** ladder steps, save `VERSION = 3`.
- **Planning regression**: all **37 x 9 = 333** MissionDefs x preset plans evaluated with drag on and off: **0 differences** (code distribution: 0:104, 2:38, 3:2, 5:1, 9:96, 10:83, 11:9).
- **Three trial hops (full headless sims, drag off vs on)**: all have the **same outcome** and success true.
  - `earth_coastal_01`: `MISSION_COMPLETE`, booster `SAFE_TOUCHDOWN`, ship `SAFE_TOUCHDOWN`; drag off 0 events, drag on 6546 events (max density 0.718; stratus/cumulus/altocumulus). Errors off 1.30 m / 0.20 m vs on 1.72 m / 0.75 m; elapsed 418.7 s vs 420.9 s; frames 25368 vs 25503.
  - `earth_orbit_01`: `MISSION_COMPLETE`, booster `SAFE_TOUCHDOWN`, ship `STABLE_ORBIT`; drag off 0 events, drag on 6896 events (max density 0.742; stratus/cumulus/altocumulus). Apoapsis 100.61 vs 100.59 km; periapsis 99.91 vs 99.89 km; hold 2.5 s; frames 28645 vs 28946.
  - `moon_touchdown`: `MISSION_COMPLETE`, booster and ship `SAFE_TOUCHDOWN`; drag events 0 on both (airless); identical errors 3.83 m / 2.12 m, elapsed 511.8 s, frames 30947.
  - k was not halved because every outcome matched at k=0.03.
- **Atlas fallback fix**: `scripts/cloud_decks.gd` `load_texture()` now calls `take_over_path(path)` on fallback `ImageTexture`, so texture path assertions also work on a checkout without local `.import` files.
- **Tests**: `tests/round16_cloud_flight_checks.gd` adds the drag-gate, invariant/plan and 3-trial-hop groups with no existing assertion weakened. Final result: `ROUND16_CLOUD_FLIGHT_CHECKS PASS checks=703 failures=[]` (exit 0, 436 s). No other test file changed in R16c.

## Verification (final R16c)

- New test: **703 checks, 0 failures**, exit 0. Details in `/tmp/r16c_suite/round16_cloud_flight_checks.log` (not committed).
- Full suite: **44/44 green on final code**. First pass 42/44 in 3112 s; only `round13_ui_kit_checks.gd` and `round14c_loading_checks.gd` failed because local generated asset `.import` files were absent. Restored imports with Godot `--import`, verified `default_bus_layout.tres` unchanged, reran both (`38 s` and `10 s`) plus `audio.gd` (`35 s`) all PASS. Exact per-run results are in `docs/round16_results.json` (`suite`); logs in `/tmp/r16c_suite/` (not committed).

## Unverified / needs device

- No Mac/Intel Mac/iPhone 17 landscape 844x390 run; no GPU/Metal shader compile or fill-rate/FPS measurement. No screenshots or visual review of deck sprites, soft depth, Low merged deck, overlay, droplets, rush streaks, Low 2 px nudge or cloud drag feel. Real-device audio/low-pass listening, touch and cloud-drag feel were not tested. Intel Mac check machine is planned after 08:00. No preview/production deploy.

## Round 16 step 1 shipped (on `dc2e74e`)

- **Offline puff atlases**: `tools/render_cloud_textures.py` writes 4 soft top-lit RGBA puff variants into `puff_atlas.png` 1024x1024 and `puff_atlas_half.png` 512x512; `tools/encode_cloud_textures.gd` encodes lossy WebP q0.85 with limits 90 KB / 45 KB. Results: `puff_atlas.webp` 47,598 B, `puff_atlas_half.webp` 15,860 B; all 11 cloud WebP total **271,244 B** <= 600 KB; hashes match a fresh generator run.
- **Cloud data**: `scripts/cloud_db.gd` l2 true on High/Balanced/Low; Jupiter/Saturn entry decks at 4.0 km with `half_km` 2.0 recorded; Jupiter coverage/alpha 0.35, Saturn 0.30; Earth/Mars/Venus deck rows have `half_km` + `coverage`; deck fade/timing constants added. No new colour hex outside `cloud_db.gd`.
- **Layer 2 decks**: `scripts/cloud_decks.gd` seeded 64x64 km wrap tile, 4 km outer fade, per-world counts, one MultiMesh draw per deck group: Earth High 3 groups / 60 sprites (28+18+14), Balanced 2 / 46 (28+18), Low merged 1 / 16 (8+8, half atlas + low shader); other deck worlds 1/1/1; Moon/Mercury/Uranus/Neptune 0. `draw_call_proxy()` stays shells-only (Earth 2/2/1 at 40 km); new `deck_draw_proxy()` and `total_draw_proxy()` (Earth 5/4/2).
- **Shaders**: `assets/cloud_deck.gdshader` (Mobile High/Balanced) is unshaded, no depth write, no shadows, premultiplied alpha, soft depth via `hint_depth_texture`; `assets/cloud_deck_low.gdshader` (Low and all web Compatibility, selected by `use_low_shader`) has no depth/screen texture reads and hard distance fade. Low sun/deck tint applies through the existing 0.55 s cooldown (<=2 Hz).
- **Density + flight state**: `scripts/cloud_density.gd` is node-free and deterministic, returns density/deck_id/alt/wetness/whiteout/fog/trauma/audio/droplets/frost; density 0 outside decks, entry 0.05, whiteout starts 0.15, caps 0.55/0.35/0.20, Low flat 0.20, droplets 16-32. `scripts/cloud_flight.gd` timings: fog 0.6 over 1.5 s, Engine low-pass 18k->2.2k in 0.25 s, rush gain 0.25 High / 0.15 Balanced / 0 Low, trauma 0.40*buffer, exit whiteout 0.8 s / fog 1.5 s / audio <=1 s / trauma <=1.2 s, wetness dries 0.05/s, reduced motion cloud trauma 0.
- **Overlay**: `scripts/cloud_overlay.gd` draws whiteout and fog below HUD/contact flash, 16-32 droplets when in cloud, 8 High-only rush streaks with 0.4 s lifetime, and reentry glow over decks; GameManager places it under `UI` before `HUD`.
- **Audio + camera**: `tools/render_audio_fx.py` generates deterministic seamless stereo 48 kHz `assets/audio/cloud_rush.ogg` (40,443 B, 2.4 s, loop=true import); one low-pass on the Engine bus only (no new bus; 6-bus layout and AudioManager child count 18 kept); cloud rush uses one reserved SFX pool player on SFX. Camera has separate `cloud_trauma` and `effective_trauma() = max(contact, cloud)`, 3-7 Hz cloud buffet, reduced motion -> cloud trauma 0, Low -> one 2 px nudge only. Step 1 had no drag gate; R16c adds it above.
- **Existing expectation updates only as approved in step 1**: `tests/round15_cloud_core_checks.gd` l2 false->true and cloud WebP count 9->11; `tests/audio.gd` 30->31 with `cloud_rush.ogg` checked as a 1-5 s loop; `tools/check_audio_assets.py` validates the cloud loop. Nothing else weakened or deleted.
- **Step 1 verification (historical)**: `ROUND16_CLOUD_FLIGHT_CHECKS PASS checks=300 failures=[]`; base `9567fb4` test exited 1; full suite 44/44 on final step 1 code (first pass 43/44 in 2310 s, only `round3_checks` missing local macOS zip; rebuilt 68,359,418 B and reran PASS).

---

# Round 14c state — 17 December 2026 (clean loading screen, real progress, startup stall work)

Base: `bf069c1062b3cde8b08ec2770203550df6ba3d44` (round 15 accepted on `main`). Branch: `freebuff/743c996ad0bcc16a8fd8b67f` -> push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 14c

- **Boot entry**: `scenes/boot.tscn` is the project main scene. It shows the opaque `LoadingScreen` first, then runs 8 real jobs through the shared `LoadingRunner`: systems, flight_data, audio, assets, launch_site, launch_pad, menus, title_view. Progress comes only from real job fractions/done; frames and timers never add progress; instant steps finish immediately. Timeout only drives the error view (exact step name, detail, TRY AGAIN for retryable steps, QUIT). No minimum display time. Reduced motion keeps a static orbit mark.
- **ComboTable worker**: the hidden 6,400-row build/cache read runs on a worker thread during boot; `build_progress` advances every 64 rows and boot joins the worker before any menu/main code runs. `build_progress` is the only change; math, values, cache format and rows are unchanged and byte-identical (old/new SHA-256 `436b1a9b8219df9e04df7b2287770d54f045f97d8f4ca8a9ee8809f239bf3c54`).
- **Audio**: `[boot] defer_audio_init=true` defers autoload init; boot loads 30 streams through threaded `ResourceLoader` with real progress; `ensure_loaded()` keeps direct/test callers working.
- **Lazy Builder**: the hidden Builder is no longer created at menu startup; `_ensure_builder()` creates it on first open. Fixed the lazy-open Hangar name collision (old preview rocket is removed from the viewport before `queue_free`).
- **Staged UI launch**: `MenuController._on_launch_pressed` checks the same base launch guard and mission capability gate first, then runs prepare/spawn/activate jobs under the opaque loading overlay with labels and trace marks. `GameManager.start_mission()` stays synchronous and unchanged for direct callers/tests/Enter. Title Continue, trial lock and blocked-launch behaviour are unchanged. Launch error retry re-runs the staged launch.
- **Protected systems untouched**: physics, missions, presets, ladder, save format, clouds, `RocketMath`, `ComboTable` math/values, existing tests. 0 kr, offline, High look full, no deploy, no cloud screenshots.

## Verification

- New `tests/round14c_loading_checks.gd`: old base `bf069c1` `checks=6 failures=6` exit 1; new code `checks=103 failures=0` exit 0. No existing test file was edited, weakened or deleted.
- Full suite: **43/43 PASS** (42 existing + round 14c; details in `docs/round14c_results.json`). First pass had one builder-related Round 7 failure (lazy Builder name collision); fixed and rerun on final code.
- Cloud measurements (`tools/measure_round14c_loading.gd`, headless Linux, not Mac): cold combo build `78.8 ms` (job `82 ms`), warm cache `2.11 ms` (job `3 ms`); boot to title `4292.8 ms` cold / `3955.3 ms` warm; click to first flight frame `42.7 ms` cold / `29.3 ms` warm. Full per-step numbers and the phased Mac checklist are in `docs/round14c_results.json`.

## Unverified / needs Mac

- Metal pipeline compile time; the real cause of the exported Mac startup stall; loader look and fonts; window focus/restore; Gatekeeper first launch/signing/notarization; real GPU hang/Metal watchdog. No cloud screenshots. Follow `mac_checklist` (after 08:00) in `docs/round14c_results.json` for the Mac gate.

---

# Round 14b state — 17 December 2026 (UI layout repair on all 12 screens)

Base: `f51d5d70fd0f1a26fa123b279becec91e6bbd7dd` (round 15 accepted on `main`). Branch: `freebuff/ff5199ba859f4248fd2c992d` -> push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 14b

- **Double layer killed**: Title/MC/Results/Campaign (R13) and Tech Tree/Builder/Preflight/Hangar/Pause/Help (R14) hide or reparent legacy controls under the new art layers; old node names and buttons remain for existing flows/tests.
- **Layout**: one method per overlay (full-rect preset then explicit pos/size), resize reflow, compact layouts fit 844x390, desktop fit 1280x720; Help reader width derived from HelpScreen width (no size feedback loop); no opposite-anchor warnings.
- **Sky seam**: Round 14 `UIBackdrop` additive `CloudBand` rotated -9 degrees over the opaque Earth plate; hidden in flight now. Not Round 15.
- **Flight/Map**: R14 HUD visible on real `earth_orbit_01` + Orbit Runner mission; `hud.toggle_orbit_map()` opens orbit map with a display-only preview session before staging (real OrbitalSession takes over at staging), hides R14 HUD while open and restores on close. Touch drawer map keeps legacy minimap pre-staging. Capture tool starts the mission, opens Map through HUD, keeps 12 screens x 3 sizes for non-headless Mac.
- **Not touched**: physics, save, missions, clouds, RocketMath/ComboTable, parts, XP/ladder, audio; no loading screen (next round); 0 kr, no deploy.

## Verification

- New `tests/round14b_ui_layout_checks.gd`: old code `checks=2066 failures=202` exit 1; new code `PASS checks=1990 failures=0`. No existing test file changed.
- Full suite: **42/42 PASS** (41 existing + round 14b, 1645 s total, 0 failures, 0 script errors; per-run logs `/tmp/r14b_suite/`).
- Screenshots: **not captured** (headless dummy renderer, 0 PNGs; 36 manifest entries say not captured).

## Unverified / needs Mac

- Real Mac non-headless look/font metrics/captures (12 screens x 3 sizes), real GPU cost, touch/haptics, post-staging map visual, web runtime, StoreKit/TestFlight. Loading screen not built yet.

---

# Round 15 state — 17 December 2026 (cloud core: orbital shells, sky cirrus, ground shadow)

Base: `bc2e4276528fbb93abfeae3ddc05ceff12da2484` (round 14 accepted on `main`). Branch: `freebuff/3766bc8f6d56524319adfbae` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 15

- **Design/contract docs**: `docs/design/clouds.md` is the attached Section 2 copied in full; `docs/AGENT_CONTRACT.md` records the standing rules (0 kr, offline assets, High full look, no deploy, protected systems, plan first, honest evidence, push gate).
- **Offline cloud textures** (`tools/render_cloud_textures.py` + `tools/encode_cloud_textures.gd`): pure Python deterministic seeded tileable value-noise fBm writes raw PNGs; Godot headless encodes lossy WebP with the existing `save_webp(dst, true, q)` q0.85 pattern (0.82/0.80 fallback allowed, not needed). 9 assets: seven 1024×512 `<world>_clouds_a.webp`, `earth_clouds_b.webp` 512×256, `sky_noise.webp` 256×256. Total **207,786 B** (budget 600 KB); largest map `jupiter_clouds_a.webp` 32,926 B (target ≤60 KB each). Exact bytes and SHA-256 for every asset are in `docs/round15_results.json`; a fresh generator run hashes identical to the checked-in assets.
- **Data** `scripts/cloud_db.gd` (data only, all 31 cloud colour hex literals): 9 world rows, tier layer table, R16 deck table, 64 km deck tile, 8–35 km shell fade, 25 km cirrus fade, 0.22 ground shadow, whiteout caps 0.55/0.35/0.20. Shells per the design update: Earth 2 (R×1.010, R×1.022), Mars 1 wispy, Venus/Jupiter/Saturn/Uranus/Neptune 1 thin shell (alpha ≤0.35), Moon/Mercury 0.
- **Layer 1 orbital shells** (`scripts/cloud_system.gd`, `assets/cloud_shell.gdshader`): 64×32 sphere meshes around the planet centre, unshaded, `cull_disabled`, `depth_draw_never`, no depth/screen reads; lit/terminator/night colours from `cloud_db.gd`; slow per-shell longitude scroll; altitude fade smoothstep 8–35 km; one sun direction from the scene `DirectionalSun` (`basis.z`, `light_color`), synced on planet setup and followed in `_process`. High: 2 shells + erosion detail; Balanced: 2 shells, base texture only; Low: 1 shell, base texture, no erosion, sun uniform throttled to 2 updates in 1 s (≤2 Hz). Seam signatures exact: `attach_planet(world_id, center, radius)`, `update_altitude(alt_m)`, `update_sun(sun_dir, sun_color)`, `set_tier(tier)`. Draw-call proxy on Earth at altitude: **2 / 2 / 1** High / Balanced / Low (0 at pad). Layer 2 decks are NOT built; seam + deck data wait for round 16.
- **Layer 0 sky cirrus** (`assets/atmosphere.gdshader`, `cloud_cirrus` uniform preserved): Earth only. High adds `render_mode use_half_res_pass` and evaluates 3-octave cirrus from the 256² `sky_noise.webp` R channel in the half-res sub-pass (`AT_HALF_RES_PASS`), merged with premultiplied `HALF_RES_COLOR`; Balanced (approved Q1) samples the baked G-channel cirrus once with no fBm; Low off. Fades out above 25 km. No depth/screen reads; existing sky-shader bytecode contracts kept. Web Compatibility ignores the half-res pass (documented unverified visually on device).
- **Layer 3 ground shadow** (`assets/ground.gdshader`, `scripts/curved_ground.gd`): High samples a 64 km tiled mask in world xz and multiplies ground albedo by `1 - 0.22 × mask`; Balanced uses one slow dark blob near the pad from `CurvedGround`; Low off. Jupiter has no L3 shadow; Earth/Mars/Venus use the mask.
- **Scene wiring** (`scenes/main.tscn`, `scripts/game_manager.gd`, `scripts/quality_tier.gd`): `CloudSystem` node under Main, bound by GameManager; `_atmosphere_planet_setup` calls `attach_planet`, `set_tier`, `update_sun` and `update_altitude(0)`; `_update_environment_atmosphere` calls `update_altitude(current_alt)` each physics tick; `QualityTier.apply` calls `set_tier`; export presets include `assets/clouds/*.webp`.
- **Title Earth shell** (`scripts/title_scene.gd`): one Earth shell at R×1.010 (48×24) on the title limb using the same `CloudSystem.make_shell_material("earth", 0)` and the existing title sun vector; title budget stays 7,538 triangles (≤25,000), 56 particles, 1 shadowed light, SSAO off.
- **Untouched**: flight physics, orbital physics, `RocketMath`, `ComboTable`, parts/presets, missions, ladder, XP table, save format, audio, UI tokens/screens. 0 kr, no network/paid assets, no deploy. No PNG screenshots written (headless dummy renderer); results JSON records `"not captured"` and an honest unverified list.

## Verification

- New `tests/round15_cloud_core_checks.gd`: `ROUND15_CLOUD_CORE_CHECKS PASS checks=569 failures=[]`. Player smoke in the same test: `ROUND15_PLAYER_SMOKE PASS start_alt=5m climbed_alt=40000m shell_fade=1.000 high_cirrus=1 balanced_cirrus=2 low_cirrus=0 proxy_high=2 proxy_balanced=2 proxy_low=1 returned_alt=5m returned_fade=0.000`.
- Full suite on this commit: **41 runs = 40 existing + round 15, ALL PASS** (1907.4 s; per-run summary in `docs/round15_results.json` `suite`). Extra `--rendering-method gl_compatibility` runs of `round2_checks.gd` and `round15_cloud_core_checks.gd` also PASS.
- `round3_checks` PASS after rebuilding the gitignored macOS zip headlessly: `build/macos/AetherSpaceProgram.zip` **68,127,406 B**.
- No screenshots: **no PNGs written**; `docs/round15_results.json` has `"screenshots": "not captured"`.

## Unverified / needs Mac

- Real Metal / iPhone 17 look, frame time and overdraw (half-res sky pass, shell fill rate, 64 km L3 mask); Compatibility ignores the half-res pass, so its visual result on device is unverified; sun/terminator colour tuning in linear space; title Earth shell appearance; web export runtime check. No preview/production deploy. Layer 2 billboard decks, whiteout, fly-through, puff atlas and round 16b planet spheres/rings are out of scope for this round.

---

# Round 14 state — 17 December 2026 (UI art direction 2: remaining screens + flight HUD instruments)

Base: `737e90a134dc7dd5a507acc4c1aed6000a3e64d5` (round 13 accepted on `main`). Branch: `freebuff/1eebced682d42e96db545459` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 14

- **New overlays** `scripts/round14_ui.gd` (Tech Tree, Preflight, Hangar, Pause, Help) and `scripts/round14_flight_ui.gd` (Flight HUD instruments + Map), built only on `UITokens` + the 14-element round 13 kit. `UITokens.SCRIM` added (black @ 0.45). Hooks only in `tech_tree_ui.gd`, `help_screen.gd`, `menu_controller.gd`, `rocket_builder.gd`, `hud_controller.gd`, `orbit_map.gd`; legacy nodes/ids/callbacks/texts stay.
- **Tech Tree**: header with 72 px violet XP RingGauge, `SectionHeader` "Tiers", tier headers with roman-numeral tile/name/"n / m unlocked" + violet/phosphor BarGauge, 1 px connector lines (2 px violet when both ends unlocked), 64 px thumbnail cards with 28 px state ring, cost chip or Unlocked check, lock icon for trial/full-game lock, HoverRim + lift on High, detail panel (desktop 280 px right column, phone 160 px bottom sheet) with 96 px thumbnail, H2 name, role, 3 stat deltas vs base part, Help ?, primary UNLOCK (N XP) disabled with a reason when XP is short; unlock celebration (280 ms node ring draw + High violet sweep + light Haptic, no confetti). Detail action/help use custom `TapAction` controls (not `Button`) so room 11B's 32-visible-button tree check stays intact.
- **Builder / Preflight + Hangar**: builder header gains `HANGAR` and `CHECK` 88 px buttons. Preflight overlay: mission card (40 px PlanetBadge, H2 title, step chip, OrbitDiagram, world conditions strip), rocket card with side-profile diagram from PartDef dimensions (stage bands, numbers, name, mass), 3-cell TelemetryStrip (Δv vs needed with requirement/reserve ticks, liftoff TWR ticks at 1.0/1.2, burn time), 5 PanelV2 flight-check rows (icon + short text + alert bar on blocking rows; short "FIX" opens the builder and the first missing/locked slot palette), disabled LAUNCH with reason chip, secondary EDIT, CLOSE. Rows come only from existing validation (`design.is_complete()`, `ProgressionScript.design_selectable`, TWR gate, delta-v, launch/mission block reasons). Hangar screen (`open_hangar`): framed stand with floor ring + gantry around the real 3D preview, top-left BACK chip, top-centre MISSION chip (opens Preflight), bottom-left 3-cell TelemetryStrip, bottom-right ENTER EDITOR (closes Hangar and opens the first missing slot), Flight check StateChip; editor is preserved and Hangar is entered explicitly (default builder flow unchanged for tests).
- **Flight HUD** (`HudRound14`, added to `hud_controller.gd`): 72 px solar throttle RingGauge ("THROTTLE 72 %"), delta-v BarGauge + mono value, altitude tape 44×120 (ticks every 100 m, centre mono value, max 8 Hz), 56 px attitude indicator (High only; tilt from vehicle orientation), phase chip top-centre with 20 px planet badge and 180 ms crossfade, stage pucks (active + next + STAGE label), fuel bar, top-right event toast (max 1, 2.4 s, 16 px slide) for MAX-Q / STAGE SEPARATION / ORBIT REACHED, sparkline High only, existing ? chip and Map chip kept. **Hooks**: `trigger_contact_flash(amber)` full-screen white/amber flash 0 → 0.35 → 0 over 140 ms with no gameplay trigger; `set_engine_heat(k, state)` / `hide_engine_heat()` driving a 96×12 BarGauge with ticks at 800 K / 1000 K, numeric K, NOMINAL/HOT/OVERHEAT/CRITICAL words and heat icon; heat module hidden by default (no engine temperature telemetry exists in the repo yet; reentry heat on FlightController is unrelated).
- **Map** (`MapRound14`, added to `orbit_map.gd`): large orbit diagram (left/desktop, top/phone) with body badge, ice orbit arc, dashed solar target, violet transfer, craft dot + 12-point trail, APO/PERI ticks; side data card with 6 telemetry cells (alt, speed, apo, peri, inc, next event countdown); 5 × 88 px warp pills (1×/10×/100×/1k×/10k×, active solar border) calling the existing session `set_warp`; 3-row legend; 1,000 km scale bar. Low: 10 Hz dot, no trail, no transfer animation.
- **Pause** overlay: `UITokens.SCRIM` (black @ 0.45), 360 px sheet (phone 360×300), H2 PAUSED, mission strip (badge + phase + T+), 5 icon rows aligned over the legacy PauseMenu buttons (clicks pass through; rows drawn from legacy button rects on desktop, compact 52 px visual rows inside the 300 px sheet while the legacy PauseMenu buttons remain the actual touch targets), 3 mode chips (warp, tier, reduced motion). SettingsPanel z-index raised so Settings still shows above it. Same on all tiers; Low/reduced: fade only.
- **Help**: category rail icons + active 2 px solar bar + 6 % tint, search icon, no-match category chips (legacy labels kept visible), numbered step dots + step chips, 96 px diagram inset, reader title legal highlight pulse (1.5 s High/Balanced, static 1 s Low/reduced), rail slide off on Low/reduced; existing search/behaviour kept. No "Open in flight" control exists in the repo and none was added.
- **Tier & reduced motion**: High has HoverRim/grain/sweep/sparkline/attitude/transfer animation; Balanced drops HoverRim/grain/sweep/attitude; Low drops HoverRim/grain/sweep/sparkline/attitude, uses flat Hangar plate + one light, static orbit diagram, static gauges, 10 Hz map dot/no trail, no extra toasts; reduced motion snaps phase/gauges, no sweeps/slides, static pulse.
- **Ambiguity note**: the brief says "remaining 8 screens" but lists 7 headings; this round covers those 7 screens plus the two passive hooks, and records the discrepancy in `docs/round14_results.json`.
- **Untouched**: flight physics, RocketMath, ComboTable, 30 part stats, mission defs, XP tables, audio, R6 visuals, save schema, trial cut, behaviour of the 4 round 13 screens. 0 kr, no network/paid assets, no deploy.

## Verification

- New `tests/round14_ui_screens_checks.gd`: see `docs/round14_results.json` (screens at 844×390/1280×720/1565×720, tiers, reduced motion, tokens/hex, copy, unlock flow, HUD sample telemetry/tape/throttle/phase/stage/toast/contact flash, heat four states, map trail/warp/Low/High, flight-check rows).
- Full suite: 40 runs = 39 existing + round14, results in `tests/_logs/suite/round14_suite.json` and `docs/FINAL_VERIFICATION.md`.
- Screenshots: headless dummy renderer → **no PNGs written**; `docs/screenshots/round14/manifest.json` records `"not captured: headless has no renderer"` for all 36 screen/size entries. `tools/capture_ui_screenshots.gd` captures all 12 screens × 3 sizes on a real Mac/iPhone renderer in one run.

## Unverified / needs Mac

- Real Metal / iPhone 17 look, font metrics (11 px legibility), frame time on device, haptics feel, touch feel, real screenshots. Headless layouts simulate sizes only. No preview/production deploy.

---

# Round 13 state — 17 December 2026 (First Light — Instrument Grade UI foundation)

Base: `9755c040e678cfea144ad8f1ba93cfc45eb50303` (round 12 accepted on `main`). Branch: `freebuff/292a44c884ae062cf4669d8b` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 13

- **Token file** `scripts/ui_tokens.gd` (`UITokens`): every colour, type role/size, tracking, spacing/touch, shape/stroke/focus, shadow, motion token (incl. reduced-motion 90–100 ms and 95 ms ValueRoll crossfade), state map and tier budget/flag set. Hub screens and kit read only from here.
- **Shared kit** `scripts/ui_kit/` (14 classes): `KitIcon` (24 px, 34 glyphs), `KitTelemetryStrip`, `KitRingGauge`, `KitBarGauge`, `KitSparkline`, `KitPlanetBadge` + `assets/ui/planets.png` (9×128 atlas, generated by `tools/gen_planet_atlas.gd`), `KitOrbitDiagram`, `KitSectionHeader`, `KitStateChip`, `KitValueRoll`, `KitHoverRim`, `KitPanelV2`, `KitDividerDiamond`, `KitStagePuck`.
- **Hub screens rebuilt** in `scripts/round13_ui.gd` on top of existing `MenuController` nodes (hooks in `scripts/menu_controller.gd` only; no scene files replaced): Title (lockup, Continue card, Resume card, 2 secondary rows, telemetry strip, status line), Mission Control (rank + 72 px XP ring, version chip, hero ActiveMissionCard on PanelV2, Campaign progress header + 15 pips, 4 hub cards, horizontal 9-world strip with PlanetBadge 88×88 targets, actions Builder / Fly / BRIEF, hidden legacy RocketPanel), Campaign (progress header, world group badges + legacy headings, spine, kit card overlay for Done/Next/Locked/Full game locked with info button, `STEP INDEX` overlay, hint hidden/cleared), Results (verdict banner PanelV2, headline stat, 4-cell telemetry + bars, sparklines, XP ValueRoll + violet bar, 3 mastery rings, BRIEF + SHARE · soon, legacy debrief fields and buttons kept, sequence alpha extended).
- **Tiers / reduced motion**: Low 0 HoverRim/grain/sweep, 2 satellites, flat panels, no sparkline/diagram animation/value roll, static pips; Balanced no HoverRim/grain/sweep, 4 satellites, sparkline + value roll; High all (grain, inner shadow, HoverRim, sweep, altitude + speed sparkline, cloud band). Reduced motion: no sweeps, no roll/ring tween, 95 ms crossfade. HoverRim only on High.
- **Legacy compatibility**: existing node paths/ids/callbacks/texts kept; legacy duplicate labels hidden visually but populated; campaign card `.text` intact behind the art overlay; no existing test changed. `LblCampaignHint` cleared and hidden. New population/resume route through existing callbacks.
- **Out of scope / untouched**: other 8 screens, clouds, contact feedback, engine heat, 3D editor, new parts, Space Agency building; physics, RocketMath, ComboTable values, 30 part stats, mission defs, XP tables, audio, R6 visuals, save schema, trial cut. 0 kr, no network/paid assets, no deploy.

## Verification

- New `tests/round13_ui_kit_checks.gd`: `ROUND13_UI_KIT_CHECKS PASS checks=941 failures=[]` (tokens exact values, no hex literals outside tokens, 14 kit elements instantiate/draw at 3 sizes, 4 screens at 844×390/1280×720/1565×720 with no visible overlap and ≥88 px targets, tier sets, reduced motion, copy check, chip/panel state maps, draw proxy budgets, round 12 results fields, resume card shows/routes, atlas size).
- Full suite: **39 runs = 38 existing + round13, all PASS** (`tests/_logs/suite/final_summary.txt`). Only first-pass failure: `round3_checks` missing gitignored `build/macos/AetherSpaceProgram.zip`; exported headlessly (65,409,898 B) and reran PASS. R8 970, R10 2133, R11B 1477, R12 1187, R13 941.
- Screenshots: 12 PNGs written under `docs/screenshots/round13/` (Title, Mission Control, Campaign, Results × 3 sizes) but the headless dummy renderer gave **no viewport texture: all 12 are blank single-colour placeholders and 0 are real captures**. Manifest records this; real look unverified.
- Results: `docs/round13_results.json`.

## Unverified / needs Mac

- Real macOS Metal look and font metrics (11 px legibility), real iPhone 17 look and touch feel, frame time on real GPU, haptics, real screenshots (only blank placeholders in headless), StoreKit entitlements/TestFlight. Headless layouts simulate sizes only. No preview/production deploy.

---

# Round 12 state — 17 December 2026 (flight safety, failure debrief, Save v3)

Base: `07b16311342e27278e6f014c8ac0242b3b7244af` (round 11B, verified on `main`). Branch: `freebuff/346a3f2261c86dc8b6ff14eb` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 12

- **Ladder reachability fixed (I11/I12 retune only)** — `scripts/interplanetary_rules.gd` `DV_BUDGET_OVERRIDES`: I11 9900 → 7700 m/s, I12 8250 → 7600 m/s; `scripts/campaign_ladder.gd` briefs quote 7,700 / 7,600. Exhaustive 6400-combo probe (5×5×4×4×4×4, livery `arctic_white`, 0 kg payload, all 30 nodes): **0 unreachable ladder steps**; I11 22 feasible, best margin 5.49% (`jupiter_array, orbital_1800, vacuum_9, xl_1000, needle_nose, stub_fins, arctic_white`), min p_req 193,491.4 kg; I12 46 feasible, best margin 6.88% (`titan_cluster, orbital_1800, vacuum_9, xl_1000, needle_nose, stub_fins, arctic_white`), min p_req 187,487.4 kg. Physics, RocketMath, ComboTable values, 30 part stats, other missions and MissionDefs numbers unchanged. Evidence in `docs/round12_results.json` (`retuned_steps`, `probe`); `docs/round11b_results.json` regenerated.
- **FlightSnapshot (`scripts/flight_snapshot.gd`)** — one plain data dict (version 1): mission id, step, design, stage, vehicles (position/velocity/quaternion/angular velocity/propellant/engine/docked/tanker flags), body/orbit, flags/objectives, time/warp, camera, active phase, pending result. Named phases `pad, ascent, max_q, staging, orbit_insertion, transfer_burn, coast, arrival, docking, landing`; explicit maps: hop `[pad, ascent, max_q, staging, coast, arrival, landing]`, earth_orbit `[pad, ascent, max_q, staging, orbit_insertion, coast, landing]`, m_mission `[pad, ascent, max_q, staging, orbit_insertion, transfer_burn, coast, arrival, docking, landing]`, trial `[pad, ascent, max_q, staging, transfer_burn, coast, landing]`. Round-trip verified for all 31 phase entries that exist across the four maps. Header text `Resume: M04, coast, T+ 1:05` (Ixx shown as Mxx).
- **Failure debrief (`scripts/failure_cause.gd`)** — one fixed table, 11 rules (`crew_loss, time_limit, launch_failure, heat_failure, missed_capture, out_of_fuel, impact_speed, landing_failure, off_course, recovery_failed, flight_failure`) returning title + one plain sentence + key numbers + one hint. 12-case failure matrix. Results shows cause line `title — sentence`, numbers, hint, primary `Retry from [phase]` (last checkpoint at/before failure phase, else launch), `Retry from launch`, no auto-skip/auto-retry; after 3rd consecutive failure at the same mission + phase one offer appears (autopilot assist for `ascent, staging, orbit_insertion, coast, landing`; one targeted coach tip for `pad, max_q, transfer_burn, arrival, docking`). Success resets the streak; streak persists in save; XP only on success and never paid twice on retry/restart/resume.
- **Save v3 (`scripts/save_store.gd`)** — top-level `VERSION = 3`; v1 and v2 migrate to the same v3 shape with no data loss; v2 without a slot loads with no slot. Files: `save.cfg` main, `save.cfg.prev` one previous good copy, `save.cfg.safe` progression-only copy (XP/unlocked nodes/entitlements, flight and failure streak cleared) used only when main and prev are both unreadable; both-bad start is calm and has no flight to resume. Active-flight slot `{header, snapshot, checkpoints, saved_at}` with header mission id, step, phase, T+; autosave at phase start, staging, docking, transfer, pause, focus loss and close (hooks in `GameManager` and `InterplanetaryUI`). Temp-write-then-replace; corrupt main loads `prev` and backs up `save_bad_<n>`; interrupted-save loop 30 iterations / 23 injected kills, 0 errors. Title + Mission Control show a `Resume: ...` card (88 px) when a saved flight is not finished; Resume restores exact snapshot including pending result; Pause has `Save and exit` and `Retry from [phase]`; finish/abandon clears the slot. Pause wire-through uses existing `BtnRestart`/`BtnMissionControlPause` as the two safety buttons.
- **UI** — resume cards on Title/MC, failure debrief labels/buttons, Pause safety row; title mission cards word-wrap (min width fixed so title panel fits 1280/1565); compact layout hides title mission cards while a resume card is visible and hides pause helper lines. 88 px targets verified at 844×390, 1280×720, 1565×720 (see `ui.layouts` in JSON; MC right column and results height at 844×390 have pre-existing min-size overflow, new controls sit at x≥0/y≥0 with height 88). Existing High look, R7/R11 tokens/motion, Help-only instructions respected.

## Verification

- New `tests/round12_flight_safety_checks.gd`: `ROUND12_FLIGHT_SAFETY_CHECKS PASS checks=1187 failures=[]` (also writes `docs/round12_results.json`).
- Updated expectations for retune/version: R8 `checks=970`, R10 `checks=2133`, R11B `checks=1477`; R11B reachability now reports I11/I12 feasible.
- Full suite (37 existing runs + round12 = 38 runs): ALL 38 PASS (first pass fixed `round3_checks` missing gitignored macOS zip by rebuilding it, and updated `qa_round4b_checks` old failure-screen assertions for the R12 debrief; both reran PASS). See `docs/FINAL_VERIFICATION.md` (logs `tests/_logs/suite/final_summary.txt`).
- Docs: `docs/round12_results.json`, `docs/round11b_results.json`, `docs/round8_results.json`, `docs/round10_results.json`, `docs/ROUND_STATE.md`, `docs/WORK_STATUS.md`, `docs/FINAL_VERIFICATION.md`, `docs/AGENT_BOARD.md`, `README.md`.

## Unverified / needs Mac

- Real macOS Metal window look, shaders and frame pacing; physical phone touch targets (844×390 simulated headless); real focus loss/close app on Mac (notification code paths and crash hooks are covered headlessly); real device audio/haptics; StoreKit entitlements and receipt restore on a real device. No preview/production deploy; 0 kr.

---

# Round 11B state — 17 December 2026 (campaign ladder + XP tech tree)

Base: `30d9da81a1f54838fbecf9d83fa9725748dc1f87` (round 11, verified on `main`). Branch: `freebuff/41c87f7a24d36d56889b53ba` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 11B

- **15-step campaign ladder** — new `scripts/campaign_ladder.gd`: `earth_coastal_01`, `earth_orbit_01`, `moon_touchdown`, then `I01`–`I12` (labels M01–M12). Every step has number, title, world, one “Today you learn” line and a calm 2–4 sentence brief written from real mission defs; no `!`, no unflown landing claims. Campaign view inside Mission Control grouped by world (11 contiguous groups: Earth 1–2, Moon, Earth 4–5, Moon 6–7, Mars 8–9, Mercury, Venus, Jupiter, Saturn, Uranus, Neptune); cards show step, title, world, learn line, state (Done · Replay / Next / Locked / Full game locked) and best result if done. Done cards replay. Steps open only after the prior step is Done. Trial steps 1–3 work with the existing 15 free parts; steps 4–15 show `Full game locked` in trial (and cannot open). Free Flight unchanged. Reachable from Title `CAMPAIGN` and Mission Control `CAMPAIGN`. Results show `Next: step N — title` for ladder completions, or `Back to Campaign` when the next step is locked/final; non-ladder missions keep legacy `NEXT MISSION`/`next_mission`; failed ladder runs do not show ladder Next. New Help articles `campaign_ladder` and `tech_tree`.
- **XP tech tree** — new `scripts/xp_rules.gd` (both XP tables: `STEP_XP` and `TIER_DEFS` node costs) + `scripts/tech_tree.gd` + `scripts/tech_tree_ui.gd`. Five named tiers: First Flight (8 free), Orbital Class (7 free), Heavy Lift (5 × 300 XP), Deep Space (5 × 400 XP), Flagship Finish (5 × 500 XP). Exactly the 30 design part IDs once each; tiers 1–2 = the 15 trial-free IDs unlocked from start; tiers 3–5 = 15 paid nodes (total 6000 XP); `stainless` alias is not a node. Step XP: Earth 300/350/450; I01 450, I02 450, I03–I09 500, I10 600, I11 700, I12 700 = 7500 total = 125% of paid cost. XP only on first-time ladder completion; replays 0. Unlock is explicit (never automatic on XP gain). Ownership (`scripts/entitlements.gd`) and progression (`scripts/progression.gd`) are separate: a part/design/preset is selectable only if owned AND unlocked. Trial earns and keeps XP for steps 1–3; purchase preserves XP, unlocked nodes and ladder progress. Owned-but-not-unlocked parts/presets/saves show calm `Not unlocked yet` (vs trial `Locked in full game`) and cannot launch; no silent swaps. Tree opens from Mission Control `TREE` and Builder `TREE`; shows tier headers, 30 nodes with existing part thumbnails, name, cost, state (Unlocked / Can unlock / Not enough XP / Full game locked); existing First Light style/backdrop/Motion/reduce-motion; 32 buttons (30 nodes + help/back), ≥88 px targets, layouts verified at 844×390, 1280×720, 1565×720 (2/3/3 columns).
- **SaveStore v2** — `scripts/save_store.gd` top-level `VERSION = 2` with `xp`, `unlocked_nodes`, derived `spent_xp` and `ladder` progress. `migrate(1, data)` / on-disk v1 migration marks completed ladder missions done and grants their first-time ladder XP once (idempotent; existing v2-shaped dicts are not double-granted); garbage/unknown IDs skipped calmly; `save.cfg` v1 readable, `rockets.cfg` and `settings.cfg` v1 intact. Aliases `unlocked_node_ids` / `ladder_progress` sanitized. `SaveStore.dev_unlock_all_nodes()` is the explicit dev/test helper for old dev-full tests (full ownership alone no longer unlocks paid nodes).
- **ContentDB / wiring** — `scripts/content_db.gd` knows 49 mission IDs (+I01–I12, normalized `mission_kind`), derives 15 ladder-step IDs and 30 tech-node IDs from the new scripts; content version `r11b-content-1`. `scripts/game_manager.gd` syncs progression, gates launch/mission parts with calm reasons and attaches ladder XP result context. `scripts/rocket_builder.gd` progression gating + `TREE` link. `scripts/interplanetary_ui.gd` records completion once, ladder Next label/press, `back_to_campaign_requested`; `scripts/interplanetary_rules.gd` lazy entitlements load breaks a preload cycle (rules unchanged). `scripts/menu_controller.gd` + `scenes/menu.tscn` campaign view, tree overlay, Title/MC entries, Results ladder branch and Esc order. `scripts/help_content.gd` new Reference articles + screen keys.
- **Reachability audit (honest blocker)** — `docs/round11b_results.json` has the full table for steps 4–15 via the real `InterplanetaryRules.plan` check at payload 0 kg with the concrete cheapest-first affordable paid-node set from prior cumulative XP only. Steps 4–13 (`I01`–`I10`) are feasible with the trial-free Orbit Runner combo `["titan_cluster","orbital_1800","vacuum_9","long_600","needle_nose","delta_fins","arctic_white"]` (0 paid cost). Steps 14 (`I11` Uranus Orbiter) and 15 (`I12` Neptune Flyby) are unreachable under the accepted R10 mission numbers: exhaustive probe of all 6400 physical combos (5 booster engines × 5 booster tanks × 4 ship engines × 4 ship tanks × 4 noses × 4 fins; livery fixed `arctic_white`) at 0 kg with all 30 nodes unlocked found **0 feasible** plans for both. Max full-refuel ship dv is 8528.8 m/s (combo `raptor_cluster,scout_400,vacuum_9,xl_1000,needle_nose,stub_fins`); I11 requires 10395 m/s and I12 8662.5 m/s. Minimum `p_req` with the 1000 t ship tank is 1687.2 t (I11) / 1038.6 t (I12), both above 1000 t. Mission numbers, physics, RocketMath/ComboTable values and part stats were not changed per brief; JSON records `hard_requirement_satisfied: false` with `working_combo: null` and evidence for steps 14–15. Decision needed in a later round to make these two flyable.

## Verification

- New `tests/round11b_content_checks.gd`: `ROUND11B_CONTENT_CHECKS PASS checks=1471 failures=[]` (also writes `docs/round11b_results.json`).
- Updated accepted tests: R8 `checks=970`, R9 `checks=3299`, R10 `checks=2131`, R7/R11/menu/builder and old dev-full setups updated for SaveStore v2 + explicit node unlocks; full R1–11 suite all 37 runs PASS. See `docs/FINAL_VERIFICATION.md`.
- Docs: `docs/round11b_results.json`, `docs/ROUND_STATE.md`, `docs/WORK_STATUS.md`, `docs/FINAL_VERIFICATION.md`, `docs/AGENT_BOARD.md`, `README.md`.

## Unverified / needs Mac

- Real macOS/iPhone GPU look, actual FPS/GPU ms and draw calls, real pointer/touch feel and haptics, device font metrics for campaign cards/tree nodes, Safari/WKWebView export, StoreKit/TestFlight (unchanged); real touch/device check of the Campaign view and TREE overlay layouts. No preview/production deploy, 0 kr, no paid assets/accounts/network. Steps 14–15 reachability blocker above needs an Anubhav decision in a later round.

---

# Round 11 state — 17 December 2026 (UI feel pass: backdrop, motion, Help, part previews)

Base: `c582b4b98d8d1d65e799a1c3d4db3d4ac86839aa` (round 10, verified on `main`). Branch: `freebuff/41c87f7a24d36d56889b53ba` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 11

- **Baked Earth backdrop** — new `scripts/ui_backdrop.gd` (`UIBackdrop`) and offline generator `tools/render_ui_backdrop.py` + `tools/encode_ui_images.gd`. No runtime screen-blur shader; plate is baked/blurred offline at quality 85 WebP: `assets/ui/earth_backdrop.webp` 1920x1080 15,804 B, `assets/ui/earth_backdrop_phone.webp` 1748x804 (874:402 crop) 10,664 B, `assets/ui/earth_backdrop_high.webp` 2560x1440 23,036 B (all under 250 KB). Layers: plate scaled 1.07 with 8 px drift over 60 s, radial dawn glow, 4 satellite sprites on 52/68/78/44 s paths at 8°/-12°/14°/-6° with 1 Hz alpha-only beacons, rocket silhouette rising every 32 s, additive cloud-glow band + high-res plate only on High. Far layer ±2.6 px, near ±8 px, touch drag ±4 px, pointer smoothing `lerp(cur, target, 1 - exp(-6 * delta))`. Low: no parallax, 2 satellites at 30 fps updates, base plate, cloud band off; Balanced: 4 satellites, base plate; High: high-res plate + cloud band. Backdrop draw calls 5/7/8 (budget 12). Drift pauses for sheets, Help, pause, results, settings, interplanetary, compact palette, builder Help and focus loss. Builder uses its own dimmed copy (dim 0.64, Background alpha 0.18) so the 3D ship stays readable. Used on title, Mission Control, builder/hangar and behind pause/results/Help sheets.
- **Motion system** — new `scripts/motion.gd` (`class_name Motion`): tokens 100/180/280/450/900 ms; hover 1.04 + brighten 6% 140 ms QUAD/OUT; press 0.95 + darken 8% 70 ms; release 1.03→1.0 180 ms BACK; card lift -4 px + solar 40% border 160/120 ms; card entry rise 14 px 240 ms stagger 40 ms max 7 CUBIC/OUT; panel slide 28 px + fade 240 ms, backdrop 160 ms, out 180 ms; tab pill 200 ms + content fade 140 ms; HUD pulse 1.08 180 ms + bars 220 ms; alert slide 16 px 200 ms; selection pop 1.15 180 ms BACK; rounded clipped ripple 1.2x 250 ms. One tween per node (kills previous), pivot updated on resize, visuals animated on the control itself (no container size animation). Wired to menu/title/pause/settings/mission cards/planet buttons, builder buttons/part cards/slot selection/preview pop/card/Help, HUD buttons/hints/banners/values/bars, and Help buttons/chips/steps. `Settings > Accessibility > Reduce motion` (default off) syncs `Motion.reduced`: slides/rises/bounces become 110 ms fades (clamped 90-120), scales snap, backdrop drift/parallax stop, press keeps a slight tint.
- **Help / instructions** — new `scripts/help_content.gd` (one data array of 18 articles, schema `{id, category, title, steps[], diagram, keywords[]}`) and `scripts/help_screen.gd` (data-driven search, topic chips under Quick Start, desktop category column, compact sliding tab pill, table rows for Controls/Reference, diagram callouts, step cards, "No match" + category list). Categories exactly Quick Start (4 one-sentence steps: Pick a rocket, Check the pad, Ignite and stage, Reach orbit), Controls (touch + keyboard tables), Flight (throttle, staging, map view, time warp, landing), Building (presets, part preview, ghost placement, stages), Reference (alert colors, symbols, units). Reachable from Title `?`, Mission Control `?`, Pause `HELP`, Settings `OPEN HELP`, HUD `?`, builder `?`, part card `?`, and the HUD hint `?`. Help pauses the active simulation and backdrop; Esc closes Help before builder/pause. Scattered tutorial copy removed from title/controls/builder/HUD hints (old Controls paragraph hidden/cleared; HUD hints are short labels with exact-article links; builder hint/tooltips cleared). Existing test-mandated short result/blocker lines stay short status lines. All screen/hint ids resolve to Help articles.
- **Builder part previews** — 31 PNG thumbnails in `assets/ui/parts/` (all 30 design parts + `stainless` alias), 256x256 RGBA transparent, generated offline by `tools/render_round11_thumbnails.py`; runtime `ResourceLoader` + raw `Image.load` with one cached fallback per missing part id, no live SubViewport per card. Part info card 260x208 desktop / 520x140 phone bottom over palette: thumbnail 96 px pad, ivory 17 pt name, one-line sand role, 2-4 stats with bars + mono numbers, primary `PLACE`, `?` Help; disabled and alert when invalid. Ghost preview `Ghost` node under stack `Preview` via new `scripts/ghost_service.gd`: alpha solar hologram 0.45, emission/rim 0.6, shadows off, no scripts/collisions/physics, valid rim solar, invalid alert rim, connector highlight + stage badge; consecutive Place taps walk build order (booster_engine → booster_tank → ship_engine → ship_tank → nose → fins → livery) and land on the right slot nodes; 180 ms selection pop on placement.
- **Future scratch-built rockets (step 6)** — `GhostService` pure helpers + overlay shipped. `PartDef / RocketDesign v2 / RocketAssembler / BuildRules / BuildCommands` documented only in `docs/round11_future_build_plan.md` (the slot-id `RocketDesign`, save format and flight numbers stay untouched).
- **Export / fonts** — `export_presets.cfg` Web + macOS include raw fonts and UI assets: `include_filter="assets/fonts/*.ttf,assets/ui/*.webp,assets/ui/parts/*.png"`; `InterfaceStyle` ResourceLoader font path fix from round 10 kept.
- **Tests / screenshots / docs** — new `tests/round11_ui_feel_checks.gd`; headless offline review screenshots in `docs/screenshots/round11/` (`title_1280x720.png`, `main_menu_1280x720.png`, `builder_card_ghost_1280x720.png`, `help_1280x720.png`, generated by `tools/render_round11_screenshots.py`, stamped OFFLINE RENDER - NO GPU CAPTURE, using the real backdrop + real thumbnails). `tests/round7_ui_checks.gd` export check widened from exact `include_filter="assets/fonts/*.ttf"` to prefix `include_filter="assets/fonts/*.ttf` so appended UI assets are allowed while fonts remain asserted; round 11 checks both presets include fonts + UI assets.

## Verification

- `tests/round11_ui_feel_checks.gd`: `ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=880 failures=[]`.
- Full suite: 36 tests PASS in `/tmp/r11suite/final_summary.txt` (0 failures), including round 7 UI, round 8 (921 checks), round 9 builder (3293 checks), round 10 interplanetary (2131 checks), planet missions 12/12, scenario sweep 21/21, regression, orbit 98/41/74/68, flight numbers 208, builder and menu. `menu_checks` and `builder_checks` were rerun after the last small wiring edits and passed. See `docs/FINAL_VERIFICATION.md`.

## Unverified / needs Mac

- Real macOS/iPhone GPU look, actual FPS/GPU ms and draw-call count, hover feel with trackpad/mouse, real touch ripple/haptics, real High plate sharpness on iPhone 17 and Intel Air tier switch, actual font rendering of the new 17 pt card names and Help tables, Safari/WKWebView export, App Store/StoreKit (unchanged from round 10). Screenshots are software mock-ups, not device captures.
