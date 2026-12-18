# Round 16b part 2 verification — 18 December 2026 (planet visuals wired into the game)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), numpy 2.5.5, Pillow 13.0.0, no GPU/display, no Metal, no Mac/iPhone. Base `5e3cd2ef699ef0f35ed8dcb3101e00d218afdd93`. 0 kr, offline, High look full. Logs: `/tmp/r16b_suite2/` (not committed).

| Check | Result |
|---|---|
| `tests/round16b_wiring_checks.gd` | `ROUND16B_WIRING_CHECKS PASS checks=220 failures=0`, exit 0 (ran 4 times) |
| `tests/round16b_planet_checks.gd` | `ROUND16B_PLANET_CHECKS PASS checks=901 failures=[]`, exit 0 (boundary updated for wiring) |
| `tests/round14e_startup_checks.gd` | `ROUND14E_STARTUP_CHECKS PASS checks=80 failures=0`, exit 0 |
| Full suite | **48/48 scripts PASS**: 47 in one sequential run + `test_mission_simulation.gd` alone; `round3_checks` first failed only on the missing gitignored macOS zip, rebuilt 70,407,026 B and rerun PASS |
| Title visible time (ms) | Base 3582.1 / 3347.5 / 2970.4 (median 3347.5); wired 3187.8 / 3231.7 / 2934.4 / 3005.5 (median 3096.7) |
| Map preview | One 256x256 SubViewport reused for all 9 worlds; 20 Hz High, 15 Hz Balanced, 0 SubViewports Low; Saturn/Uranus ring fits camera |
| First map open | Portrait atlas in `BOOT_RESOURCES` (27,578 B); other-world maps stay lazy; Earth configure 0.33 ms, worst world 7.5 ms headless |
| Protected | Protected and cloud SHA-256 hashes unchanged; old `planets.png`, `gen_planet_atlas.gd`, `KitPlanetBadge` unchanged; 37 missions, 9 presets, 15 ladder steps, save v3, settings v1 |
| macOS export zip | `build/macos/AetherSpaceProgram.zip` 70,407,026 B (headless rebuild for `round3_checks`, gitignored/not committed) |

## Round 16b part 2 notes

- Title High/Balanced use `PlanetVisual` Earth; Low hides the 3D title and keeps the baked backdrop. Atmosphere and cloud shells share `EARTH_CENTER` with `1.035 R` and `1.010 R` radii.
- Flight globe lives at `World/PlanetVisual`, not under `CloudSystem`; Low removes it. Map Low draws portraits and creates no 3D preview.
- New portraits on Mission Control, Campaign and Results; HUD, Pause, Preflight and title Continue keep old `planets.png`.
- Not verified on device: Metal shader compile, real look/title/MC/map first-open hitch and launch time, High/Balanced/Low FPS, ring look in flight, 844x390 look, Low web/device; no screenshots (headless).

---

# Round 16b part 1 verification — 18 December 2026 (planet visuals layer, standalone)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), numpy 2.5.5, Pillow 13.0.0, no GPU/display, no Metal, no Mac/iPhone. Base `ecd188be7ad7aae5c672182ef1b4317297d0679c`. 0 kr, offline, High look, no scene/UI wiring, no `BOOT_RESOURCES` change. Logs: `/tmp/r16b_suite/` and `/tmp/r16b_new.log` (not committed).

| Check | Result |
|---|---|
| `tests/round16b_planet_checks.gd` | `ROUND16B_PLANET_CHECKS PASS checks=911 failures=[]`, exit 0 (12 groups, ran twice) |
| Asset sizes | `assets/planets/` 224,039 B (maps 220,330 B + manifest), under 3 MB; atlas 27,578 B |
| Tier loads | High = Balanced 220,330 B (caps 8.5 MB / 2.5 MB); Low 27,578 B atlas only (cap 0.6 MB; atlas cap 120 KB) |
| Determinism | Fresh generator run gives identical `manifest.json`, all 17 map sha256 and atlas sha256 |
| Offline | Generator uses numpy + Pillow only; 0 network tokens; no input images |
| Shader parse | `planet_surface.gdshader` and `planet_ring.gdshader` load/parse headless; materials instantiate |
| Existing suite | **46/46 existing scripts PASS** (45 first pass + `round3_checks` rerun alone after rebuilding the missing gitignored macOS zip); total **47/47 green** |
| Protected invariants | 6 file SHA-256 hashes unchanged; 37 mission defs, 9 presets, 15 ladder steps, save `VERSION = 3`, settings v1; old `planets.png` kept |
| macOS export zip | `build/macos/AetherSpaceProgram.zip` 70,394,382 B (headless rebuild for `round3_checks`) |

## Round 16b part 1 notes

- 17 maps: 9 albedo 1024x512, 5 rocky detail 512x256, Earth night 1024x512, Saturn and Uranus ring strips 512x32; WebP q85. Portrait atlas `assets/ui/planet_portraits.webp` 768x576, 4x3 x 192 px, 9 filled and 3 empty, q85.
- `PlanetVisual` sphere triangles: High 96x48 = 9,408; Balanced 64x32 = 4,224; Low 32x16 = 1,088 (Godot SphereMesh cap rows included). Ring annulus: 128 segments High, 96 Balanced, none Low.
- Cloud runner restarted during the background suite after 31 tests; the remaining 15 were rerun from the missing list. No test was edited or weakened.
- Unverified/needs device: no Mac/iPhone 17 landscape 844x390 run, no Metal shader compile, no GPU cost or frame time, no visual review of sunlit/rim/night/polar/ring-shadow or ring shadow on device, no screenshots (headless). Part 2 wires title, flight, orbit view, map and mission cards; Low keeps the baked backdrop.

---

# Round 14e verification — 17 December 2026 (startup and loading repair)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no Metal, no macOS runtime, no iPhone. 0 kr, offline, High look full, no deploy. Base `c5c7d20`.

| Check | Result |
|---|---|
| `tests/round14e_startup_checks.gd` | `ROUND14E_STARTUP_CHECKS PASS checks=69 failures=0`, exit 0 |
| `tests/round14c_loading_checks.gd` | `ROUND14C_LOADING checks=103 failures=0`, exit 0 |
| `tests/menu_checks.gd` | `MENU_CHECKS PASS failures=[]`, exit 0 (launch wait updated for yielded loader frames) |
| Protected invariants | 6 file SHA-256 hashes unchanged; 37 mission defs, 9 presets, 15 ladder steps, save `VERSION = 3`, settings version 1 |
| BOOT_RESOURCES | cloud deck/low shaders, puff atlases and title shaders present and loaded |
| Full suite | **all 46 scripts PASS** (45 existing + round 14e); first 2-worker pass had interference/timing failures in 7 scripts, all reran alone PASS after the `menu_checks` wait update |
| macOS export zip | rebuilt headlessly for `round3_checks`: `build/macos/AetherSpaceProgram.zip` 68,372,157 B |

## Round 14e notes

- Seven fixes: Enter uses staged launch; launch loader has four real labels (`Preparing launch`, `Loading mission world`, `Assembling rocket`, `Starting countdown`) with yielding and a painted frame before each blocking step; null `main.tscn` returns `ok=false` with the real reason to the error screen; title inline shaders moved to `assets/title_*.gdshader` and loaded at boot with the loader held through the first title frames; cloud deck shaders, puff atlases and title shaders added to `BOOT_RESOURCES`; `TitleScene.set_active_backdrop_paused` toggles SubViewport updates; `CloudOverlay` skips dry redraws.
- `tests/menu_checks.gd` changed only its Mission Control launch wait (from fixed `tick(3)` to waiting for `is_game_active`) because the staged loader now yields painted frames per step; no assertion was weakened.
- No edits to physics, cloud drag k, missions, presets, ladder, save format, UI look/tokens, cloud visuals, Simple/Advanced copy/layout or legacy UI layers. Deferred: Intel 0.80 render-scale switch, satellite sprite change, 60 s boot timeout.
- Unverified on real devices: Mac/iPhone Metal look for the external title shaders, real first-frame hold and loader paint timing, real frame cost, touch and audio; screenshots not captured headless.

---

# Round 14d verification — 17 December 2026 (UI detail: Simple / Advanced)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no Metal, no macOS runtime, no iPhone. 0 kr, offline, High look full, no deploy. Base commit `72f3e2a4dcaccade3d606100b21004310bbc0eba`.

| Check | Latest result |
|---|---|
| `tests/round14d_ui_depth_checks.gd` | `ROUND14D_UI_DEPTH_CHECKS PASS checks=158 failures=[]`, exit 0 |
| Default + persistence | Default `hud_mode` Simple; Save -> load -> Advanced persists across reload; settings v1 and save `VERSION = 3` unchanged |
| Label swaps | All 10 Simple -> Advanced swaps pass in HUD/MapRound14/orbit readouts; human time `12s`, `4m 12s`, `1h 42m`, `38 d` |
| Advanced-only rows | Orbital period, eccentricity, inclination, time to node, heat hidden in Simple and shown in Advanced (HUD + orbit map); live `earth_orbit_01` verified |
| Definition | Simple info line `Speed change left: How much faster or slower the ship can still go.` |
| Protected invariants | 6 file SHA-256 hashes unchanged; 37 mission defs, 9 presets, 15 ladder steps, save `VERSION = 3`; RocketMath and ComboTable unchanged |
| Layout sizes | Settings panel + HUD Simple/Advanced fit 844x390, 1280x720, 1565x720; no overlap/clip; helper one line; settings easily reachable from Pause > Settings |
| Existing focused tests | `HUD_CHECKS`, `MENU_CHECKS`, `ORBIT_CHECKS`, `ROUND7_UI_CHECKS`, `ROUND14_UI_SCREENS_CHECKS`, `ROUND14B_LAYOUT`, `QA_ROUND4B_CHECKS`, `SETTINGS_CHECKS` all PASS |
| Full suite | **all 45 scripts PASS** (44 existing + round 14d); initial 4-worker pass had timing-only orbit/round9 failures and missing local macOS zip, all rerun alone PASS |

## Round 14d notes

- `scripts/ui_depth.gd` central helper: `is_advanced()`, `set_advanced()`, `mode_name()`, `mode_label()`, `label()`, `phase_lead_text()`, `definition()`, `human_time()`, `detail_visible()`, `apply_detail_row()`; storage via existing settings key `hud_mode` (`simple`/`pro`).
- Changed labels and rows only; no physics, mission, preset, ladder, save format or RocketMath/ComboTable edits. No existing test was changed or weakened.
- First pass of new test had 4 failures: settings helper autowrapped to 201 px tall at 844x390, Advanced HUD detail rows widened the Pro panel to 402 px, and Advanced orbit map lacked `Ship dv`; fixed helper autowrap-off, moved details to full-width `ProDetailBox` at 11 px, and added Advanced map Ship dv; reran PASS.
- Suite note: initial 4-worker pass on the 2-core VM hit two timing-only failures (`orbit_checks` map update 1.007/1.727 ms vs <1 ms; `round9_builder_checks` RocketMath best 0.1478 ms vs <0.1 ms) and `round3_checks` missed the gitignored local macOS zip. Rebuilt `build/macos/AetherSpaceProgram.zip` headlessly (66 MB), reran orbit, round3 and round9 alone PASS; `planet_missions_checks` (`passed=12/12`) and `test_mission_simulation` PASS alone after runner restart.
- Unverified on real devices: iPhone 17/Mac Metal look, real touch long-press/info feel, real frame time, browser layout outside headless test sizes; no screenshots captured headless.

---

# Round 16 verification — 17 December 2026 (complete: step 1 + R16c; base 9567fb4, step 1 dc2e74e)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no Metal, no macOS runtime, no iPhone. 0 kr, offline generated assets, High look full, no deploy. Logs: `/tmp/r16c_suite/` and `/tmp/r16c_test.log` (not committed); base check log `/tmp/r16_base_test.log` from step 1.

| Check | Latest result |
|---|---|
| `tests/round16_cloud_flight_checks.gd` (final) | `ROUND16_CLOUD_FLIGHT_CHECKS PASS checks=703 failures=[]`, exit 0, 436 s |
| Same test on base `9567fb4` worktree (step 1 baseline) | exit 1 (missing new cloud scripts/seams; parse errors) |
| Drag k proof | k=0.03; all 7 decks <= 15 m/s; worst Venus half 6 km = **11.772 m/s**; guard k=0.06 = **23.544 m/s > 15**, rejected |
| Protected invariants | 6 file hashes unchanged; 37 defs, 9 presets, 15 ladder steps, save VERSION 3; 333 plan pairs = 0 differences |
| Trial hops drag off vs on | all 3 same outcome/success true (`earth_coastal_01`, `earth_orbit_01`, `moon_touchdown`); Moon 0 drag events |
| `tests/round15_cloud_core_checks.gd` | `ROUND15_CLOUD_CORE_CHECKS PASS checks=569 failures=[]` |
| `tests/audio.gd` | `AUDIO_CHECKS PASS failures=[]` (reran after `.import` restore) |
| `tests/round13_ui_kit_checks.gd` | `ROUND13_UI_KIT_CHECKS PASS checks=941 failures=[]` (rerun after `.import` restore) |
| `tests/round14c_loading_checks.gd` | `ROUND14C_LOADING PASS` (rerun after `.import` restore) |
| Full suite | **44/44 green on final code**: first pass 42/44 in 3112 s; only round13/round14c failed from missing local asset `.import` files; restored imports with Godot `--import`, verified `default_bus_layout.tres` unchanged, reran both + audio PASS; per-run details in `docs/round16_results.json` `suite` |

## R16c deliverables (cloud drag gate and regression proof)

- **Gate**: `FlightController.cloud_drag_enabled` default true; applied only in flight-sim `_apply_physics_forces` using `CloudDensity.sample`; requires planet `surface_density > 0`, not airless, `rho > 0.01 * surface_density`, `deck_id != ""`, density > 0, speed > 0.5 m/s; force opposite velocity `mass * k * 9.81 * density`; zero outside gates and in airless Moon/Mercury. `CloudDB` constants/closed-form `dv_max`/k guard/environment gate/max half; `FlightController._ready()` asserts k guard.
- **k proof**: `dv_max = k * 9.81 * 2 * half_m / 300`. Deck values: Venus orange_deck 11.772 m/s (half 6 km); Earth cumulus 1.962, stratus 0.883, altocumulus 1.570; Mars dust_ice_haze 5.886; Jupiter entry_haze 3.924; Saturn haze_deck 3.924. All <= 15. `cloud_drag_k_allowed(0.03)=true`; `cloud_drag_k_allowed(0.06)=false` (23.544 m/s). No halving needed.
- **Protected systems**: hashes for `scripts/rocket_math.gd` (`0f90abb3...`), `combo_table.gd` (`167c9d03...`), `rocket_design.gd` (`17b7723e...`), `mission_defs.gd` (`7a6398a5...`), `campaign_ladder.gd` (`491323f3...`), `save_store.gd` (`baa8fcb8...`) match; counts 37/9/15/3. No edits to RocketMath, ComboTable, presets, MissionDefs, ladder or save format.
- **37x9 plan**: 333 pairs, 0 differences (on/off codes identical: 0:104, 2:38, 3:2, 5:1, 9:96, 10:83, 11:9).
- **3 trial hops (full headless sims)**: all same outcome and success true. Details in `docs/round16_results.json` `trial_hops`: `earth_coastal_01` 6546 drag-on events/max density 0.718; `earth_orbit_01` 6896 events/max density 0.742, apo 100.61 vs 100.59 km, peri 99.91 vs 99.89 km; `moon_touchdown` drag events 0 both (airless).
- **Atlas fallback**: `CloudDecks.load_texture` calls `take_over_path` on fallback `ImageTexture` so path assertions pass without local `.import` files.

## Step 1 deliverables retained

- **Assets**: 1024x1024 RGBA `puff_atlas.webp` 47,598 B <= 90 KB and 512x512 `puff_atlas_half.webp` 15,860 B <= 45 KB; all 11 cloud WebP total 271,244 B <= 600 KB; deterministic hashes match. `tools/render_audio_fx.py` generates seamless stereo 48 kHz `cloud_rush.ogg` 40,443 B / 2.4 s, loop=true.
- **Data + decks**: `cloud_db.gd` l2 true all tiers, Jupiter/Saturn decks 4.0 km / half 2.0 km, coverage/alpha 0.35/0.30, Earth/Mars/Venus `half_km` + `coverage`. `cloud_decks.gd` 64 km wrap tile, 4 km outer fade, Earth High 3 groups/60, Balanced 2/46, Low merged 1/16 low shader + half atlas; other deck worlds 1/1/1; `draw_call_proxy()` shells-only unchanged, `deck_draw_proxy()` and `total_draw_proxy()` (Earth 5/4/2).
- **Shaders/wiring**: `cloud_deck.gdshader` Mobile High/Balanced `hint_depth_texture` soft depth, premultiplied, no depth write/shadows; `cloud_deck_low.gdshader` Low and all web Compatibility, no depth/screen reads, hard distance fade; Low sun/deck tint <=2 Hz. `CloudSystem` builds decks/flight, pushes overlay/audio/camera state.
- **Density/flight/overlay**: deterministic node-free `cloud_density.gd` (0 outside decks, entry 0.05, whiteout 0.15, caps 0.55/0.35/0.20, Low flat 0.20, droplets 16-32); `cloud_flight.gd` timings fog 0.6/1.5 s, low-pass 18k->2.2k/0.25 s, rush 0.25/0.15/0, trauma 0.40*buffer, exit 0.8/1.5/<=1/<=1.2 s, wetness drying 0.05/s; `cloud_overlay.gd` whiteout/fog under HUD+contact flash, droplets, 8 High rush streaks 0.4 s, reentry glow over decks.
- **Audio/camera**: Engine-only low-pass (6 buses, 18 AudioManager children unchanged; rush on reserved SFX pool player); separate `cloud_trauma`, effective max(contact, cloud), 3-7 Hz cloud buffet, reduced motion cloud trauma 0, Low one 2 px nudge and no continuous shake.

## Unverified / needs Mac/iPhone

- No Mac/Intel Mac/iPhone 17 landscape 844x390 run; no Metal/GPU shader compile, fill-rate or FPS measurement; no screenshots or visual review of decks, soft depth, Low merged deck, overlay, droplets, rush streaks, Low 2 px nudge or cloud drag feel; real-device audio low-pass, touch and cloud drag feel not tested. No preview/production deploy.

---

# Round 14c verification — 17 December 2026 (base bf069c1)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no Metal, no macOS runtime. 0 kr, offline, High look full, no deploy, no cloud screenshots. Protected systems unchanged: flight/orbital physics, missions, presets, ladder, save format, clouds, `RocketMath`/`ComboTable` math/values. Logs: `/tmp/r14c_new_test.log`, `/tmp/r14c_old_test.log`, `/tmp/r14c_suite/`, `/tmp/r14c_measure_cold.json`, `/tmp/r14c_measure_warm.json`.

| Check | Latest result |
|---|---|
| `tests/round14c_loading_checks.gd` on base `bf069c1` | `ROUND14C_LOADING checks=6 failures=6`, exit 1 (`/tmp/r14c_old_test.log`) |
| `tests/round14c_loading_checks.gd` on new code | `ROUND14C_LOADING checks=103 failures=0`, exit 0 |
| ComboTable byte hash | old = new `436b1a9b8219df9e04df7b2287770d54f045f97d8f4ca8a9ee8809f239bf3c54` (83 float32 + 19 int32 rows x 6400) |
| Cloud cold boot (`tools/measure_round14c_loading.gd`) | combo `built` `78.8 ms` (job `82 ms`), loader first frame `8.9 ms`, title `4292.8 ms`, click -> first flight frame `42.7 ms` |
| Cloud warm boot (same profile) | combo `cache` `2.11 ms` (job `3 ms`), loader first frame `10.9 ms`, title `3955.3 ms`, click -> first flight frame `29.3 ms` |
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` (after lazy-open Hangar preview collision fix) |
| Full suite | **43/43 PASS** (42 existing + round 14c; 2286 s total, 0 failures, 0 script errors; logs `/tmp/r14c_suite/` and `summary.tsv`) |

## Round 14c deliverables

- **Entry and loading screen**: `scenes/boot.tscn` project main scene; opaque `LoadingScreen` first frame; shared `LoadingRunner` runs 8 real boot jobs (systems, flight_data, audio, assets, launch_site, launch_pad, menus, title_view). Percent comes only from real job fractions/done; no timers/frames add progress, no minimum display time; instant jobs finish immediately. Timeout only opens the error screen with exact step name, detail, TRY AGAIN (retryable steps) and QUIT. Reduced motion uses a static orbit mark.
- **ComboTable worker**: 6,400-row build/cache load on a worker thread (`build_progress` every 64 rows); boot joins worker before menus/main; no table read before worker completion. Only `build_progress` added; math/values/cache identical (SHA-256 above).
- **Audio and assets**: `[boot] defer_audio_init=true`; 30 audio streams loaded via threaded `ResourceLoader` with real progress; 28 boot resources loaded via threaded `ResourceLoader`. `AudioManager.ensure_loaded()` preserves direct/test callers.
- **Staged UI launch**: button launch passes the existing base launch guard and mission capability gate before staged prepare/spawn/activate jobs under the opaque overlay with labels/trace; Try Again reruns launch. `GameManager.start_mission()` stays synchronous and unchanged; title Continue, trial lock and blocked-launch behaviour unchanged. Lazy Builder creation plus Hangar preview stale-node fix.
- **Results and Mac gate**: real cold/warm clouds numbers, per-step timings, test proof, files changed and phased Mac checklist (after 08:00) are in `docs/round14c_results.json`.

## Unverified / needs Mac

- Metal pipeline compile time; real cause of the exported Mac startup stall; loader look/fonts; window focus/restore; Gatekeeper first launch/signing/notarization; real GPU hang/Metal watchdog. Headless has no renderer, so no cloud screenshots. Follow `mac_checklist` in `docs/round14c_results.json`.

---

# Round 14b verification — 17 December 2026 (base f51d5d7)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no deploy, no loading screen (next round). No changes to flight/orbital physics, save, missions, clouds, RocketMath/ComboTable, part stats, XP/ladder or audio. Logs: `/tmp/r14b_suite/` (not committed).

| Check | Latest result |
|---|---|
| `tests/round14b_ui_layout_checks.gd` (new, new code) | `ROUND14B_LAYOUT PASS checks=1990 failures=0` |
| Same new test on old code (source edits stashed at `f51d5d7`) | `ROUND14B_LAYOUT checks=2066 failures=202`, exit 1 (`/tmp/round14b_old_fail.txt`) |
| `tests/round13_ui_kit_checks.gd` | `ROUND13_UI_KIT_CHECKS PASS checks=941 failures=[]` |
| `tests/round14_ui_screens_checks.gd` | `ROUND14_UI_SCREENS_CHECKS PASS checks=421 failures=[]` |
| `tests/round12_flight_safety_checks.gd` | `ROUND12_FLIGHT_SAFETY_CHECKS PASS checks=1187 failures=[]` |
| `tests/round11b_content_checks.gd` | `ROUND11B_CONTENT_CHECKS PASS checks=1156 failures=[]` |
| `tests/round11_ui_feel_checks.gd` | `ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=918 failures=[]` |
| `tests/round9_builder_checks.gd` | `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3311 failures=[]` |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2133 failures=[]` |
| `tests/round8_checks.gd` / `round7_ui_checks.gd` / `menu_checks.gd` / `hud_checks.gd` / `touch_checks.gd` | PASS |
| `tests/round2_checks.gd` / `perf_checks.gd` / `qa_round4b_checks.gd` / `round15_cloud_core_checks.gd` | PASS |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (584 s) |
| Full R1–15 + 14b suite (42 runs) | **42/42 PASS** (41 existing + round 14b, 1645 s total, 0 failures, 0 script errors; per-run logs `/tmp/r14b_suite/`) |

## Round 14b deliverables

- **All 12 screens** repaired at 844x390 and 1280x720 with one layout method and no opposite-anchor warnings; legacy screens/controls hidden or reparented under the new art layers. Per-screen fixes are listed in `docs/round14b_results.json` under `screens`.
- **Sky seam**: Round 14 `UIBackdrop` additive `CloudBand` rotated -9 degrees over the opaque Earth plate stayed visible over flight; hidden in flight now. Not Round 15.
- **Flight/Map**: `tools/capture_ui_screenshots.gd` starts `earth_orbit_01` with Orbit Runner where HUD is visible; Map opens via `hud.toggle_orbit_map()`, hides the R14 HUD layer and closes back to HUD. Before staging, orbit-profile missions use a display-only preview session in HUD; physics/save/missions unchanged. Touch drawer map keeps the legacy minimap before staging (round 3 touch test unchanged).
- **New test**: `tests/round14b_ui_layout_checks.gd` (1990 checks on new, 202 failures on old). No existing test file was edited; no assertion weakened or deleted; no legacy expectation updated.
- **Screenshots — NOT captured**: headless dummy renderer, 0 PNGs written; 36 manifest entries remain `"not captured: headless has no renderer"`. Tool keeps 12 screens x 3 sizes for a non-headless Mac.

## Unverified / needs Mac

- Real Mac non-headless captures (12 screens x 3 sizes incl. 1565x720), Metal look, font metrics and 11 px legibility; real GPU frame time; touch feel/haptics; post-staging real-session map visual; web runtime; StoreKit/TestFlight. Loading screen is next round.

---

# Round 15 verification — 17 December 2026 (base bc2e427)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, offline generated textures only, no paid assets/accounts/network, no preview/production/release deploy. No changes to flight physics, orbital physics, RocketMath/ComboTable values, parts/presets, missions, campaign ladder, XP table, save format, audio, or UI. Layer 2 billboard decks, whiteout, fly-through, puff atlas and round 16b planet spheres/rings were not built.

| Check | Latest result |
|---|---|
| `tests/round15_cloud_core_checks.gd` (new) | `ROUND15_CLOUD_CORE_CHECKS PASS checks=569 failures=[]` |
| Player smoke (Earth start, climb past 35 km, tier switch, return) | `ROUND15_PLAYER_SMOKE PASS start_alt=5m climbed_alt=40000m shell_fade=1.000 high_cirrus=1 balanced_cirrus=2 low_cirrus=0 proxy_high=2 proxy_balanced=2 proxy_low=1 returned_alt=5m returned_fade=0.000` |
| `tests/round2_checks.gd` | `ROUND2_CHECKS PASS failures=[]` (Mobile default + extra `--rendering-method gl_compatibility` run) |
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` (title budget 7,538 triangles, 1 shadowed light, SSAO off) |
| `tests/round14_ui_screens_checks.gd` | `ROUND14_UI_SCREENS_CHECKS PASS checks=421 failures=[]` |
| `tests/planet_theme_checks.gd` | `PLANET_THEME_CHECKS PASS failures=[]` |
| `tests/round3_checks.gd` | `ROUND3_CHECKS PASS failures=[]`; untracked macOS zip rebuilt headlessly, 68,127,406 B |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (691.33 s) |
| Full R1–15 suite (41 runs) | **ALL 41 PASS** (40 existing + round 15, 1907.4 s); per-run results in `docs/round15_results.json` under `suite` |

## Round 15 deliverables

- **Data** `scripts/cloud_db.gd`: 9 world rows (shells, coverage, day/night/terminator colours, scroll, L0/L1/L3 flags, R16 deck configs), tier layer table, 64 km deck tile, 8–35 km shell fade, 25 km cirrus fade, 0.22 ground shadow, 64 km L3 tile, whiteout caps 0.55/0.35/0.20. Shells: Earth 2, Mars 1 wispy, Venus/Jupiter/Saturn/Uranus/Neptune 1 thin (alpha ≤0.35), Moon/Mercury 0. 31 cloud hex colour literals all live here; 0 new hex in other cloud files.
- **Offline textures** (`tools/render_cloud_textures.py`, `tools/encode_cloud_textures.gd`): deterministic seeded tileable fBm, raw RGB PNG → WebP q0.85 (the 0.82/0.80 fallback was not needed). 9 assets, total **207,786 B** (budget 600 KB); per 1024×512 map max **32,926 B** (target ≤60 KB). Exact sizes/SHA-256 and regeneration match are in `docs/round15_results.json` (`assets`, `asset_determinism`). Dimensions: 7×1024×512 world maps, 512×256 Earth detail/erosion, 256×256 tileable sky/cirrus map.
- **Layer 1** (`scripts/cloud_system.gd`, `assets/cloud_shell.gdshader`): 64×32 shell spheres at `planet_radius × 1.010/1.022`, unshaded, `cull_disabled`, `depth_draw_never`, no depth/screen texture reads; lit/terminator/night shading from db colours; longitude scroll; altitude fade 8–35 km (20 km fade 0.417); draw proxy Earth 2/2/1 High/Balanced/Low at altitude, 0 at pad; High erosion detail, Balanced/Low base only; Low 1 shell and sun uniform max 2 updates in 1 s. Sun comes only from `DirectionalSun` (matches `basis.z` and `light_color`, follows a rotated light). Seam: `attach_planet`, `update_altitude`, `update_sun`, `set_tier`.
- **Layer 0** (`assets/atmosphere.gdshader`): Earth only; High uses `use_half_res_pass` + `AT_HALF_RES_PASS` with 3-octave cirrus from the 256² map R channel, merged via `HALF_RES_COLOR`; Balanced samples baked G channel once with no fBm (approved Q1); Low off; fades out by 25 km. Existing `cloud_cirrus` uniform stays 1 on High / 0 otherwise (round 2 contract kept); old analytic cirrus block removed; sky code lines containing ` and ` = 0.
- **Layer 3** (`assets/ground.gdshader`, `scripts/curved_ground.gd`): High 64 km mask multiplies ground albedo by `1 - 0.22 × mask`; Balanced slow dark blob near the pad (`cloud_blob_enabled`, offset stays <1,400 m); Low off; Jupiter L3 off; Earth/Mars/Venus mask on.
- **Wiring**: `scenes/main.tscn` adds `CloudSystem` under Main; `GameManager` binds it, attaches the selected planet, sets tier and sun in `_atmosphere_planet_setup`, updates altitude every physics tick in `_update_environment_atmosphere`; `QualityTier.apply` calls `set_tier`; `export_presets.cfg` includes `assets/clouds/*.webp` on Web and macOS. `docs/design/clouds.md` holds Section 2 in full; `docs/AGENT_CONTRACT.md` holds the standing rules.
- **Title** (`scripts/title_scene.gd`): Earth cloud shell at R×1.010 (48×24, no detail) using the shared shell material and existing title sun direction; title triangles 7,538 ≤ 25,000, particles 56 ≤ 60, 1 shadowed light, SSAO off.
- **Screenshots — NOT captured**: headless uses the dummy renderer, so **no PNGs were written** for round 15. `docs/round15_results.json` records `"screenshots": "not captured"` plus the unverified list.

## Unverified / needs Mac

- Real Metal / iPhone 17 look; real GPU frame time and overdraw for the half-res sky pass, orbital shell fill rate and 64 km L3 mask; Compatibility renderer ignores `use_half_res_pass`, so the sky look there is not visually verified; sun/terminator/night colour tuning in linear space; title Earth shell appearance; web export runtime check. Headless shader loads catch syntax/contracts, not GPU compilation quality. Layer 2 (decks, whiteout, fly-through, puff atlas) and round 16b (planet spheres/rings) are not built. No preview or production deploy.

## What Anubhav should check first on Mac

1. Launch a flight on Earth: the cloud shell is invisible at the pad, fades in while climbing 8–35 km, and shows soft lit clouds with warm terminator near the limb; check both shells at High, one at Low, and Low's slower sun tint updates.
2. On the sky: High cirrus wispy streaks overhead/below 25 km with half-res pass; Balanced baked cirrus band; Low clean sky. Confirm `shader_type sky` compiles cleanly on Metal and GL Compatibility.
3. Ground: High soft darker cloud patches drift slowly across terrain/ocean at 64 km tile; Balanced one slow dark blob near the pad; Low none. Jupiter shows no L3 shadow.
4. Orbit/high altitude: clouds parallax and scroll independently; sunlight direction matches the scene sun when the sun moves; Moon/Mercury have no shell.
5. Title screen: Earth limb carries the first cloud shell without exceeding the title triangle/particle/light budget.

---

# Round 14 verification — 17 December 2026 (base 737e90a)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview/production/release deploy. No changes to flight physics, RocketMath/ComboTable values, 30 part stats, mission defs, XP tables, audio, R6 visuals, save schema, trial cut or the 4 round 13 screens' behaviour. Logs: `tests/_logs/suite/round14_suite.json`, `tests/_logs/suite/f_*.log` (test logs are gitignored/not committed).

| Check | Latest result |
|---|---|
| `tests/round14_ui_screens_checks.gd` (new) | `ROUND14_UI_SCREENS_CHECKS PASS checks=421 failures=[]` |
| `tests/round13_ui_kit_checks.gd` | `ROUND13_UI_KIT_CHECKS PASS checks=941 failures=[]` |
| `tests/round12_flight_safety_checks.gd` | `ROUND12_FLIGHT_SAFETY_CHECKS PASS checks=1187 failures=[]` |
| `tests/round11b_content_checks.gd` | `ROUND11B_CONTENT_CHECKS PASS checks=1171 failures=[]` |
| `tests/round11_ui_feel_checks.gd` | `ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=918 failures=[]` |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2133 failures=[]` |
| `tests/round8_checks.gd` / `round9_builder_checks.gd` | `PASS checks=970` / `PASS sections=9/9 checks=3311` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (runner hit its 300 s timeout once; rerun alone PASS) |
| Full R1–14 suite (40 runs) | **ALL 40 PASS** (39 existing + round14); no existing test file was edited; `round3_checks` PASS after rebuilding gitignored macOS zip headlessly (`build/macos/AetherSpaceProgram.zip`, 65,518,400 B) |

## Round 14 deliverables

- **New overlays** `scripts/round14_ui.gd` (Tech Tree, Preflight, Hangar, Pause, Help) and `scripts/round14_flight_ui.gd` (Flight HUD instruments + Map), only `UITokens` + the 14 kit elements; `UITokens.SCRIM` added. Hook edits only in `tech_tree_ui.gd`, `help_screen.gd`, `menu_controller.gd`, `rocket_builder.gd`, `hud_controller.gd`, `orbit_map.gd`; legacy nodes/ids/callbacks/texts preserved.
- **Tech Tree**: 72 px violet XP RingGauge, `SectionHeader` Tiers, roman-numeral tier headers + "n / m unlocked" + BarGauge, connector lines (2 px violet when both ends unlocked), 64 px thumbnail node cards with 28 px state ring, cost chip/Unlocked check/lock icon, High HoverRim + lift, detail panel (desktop 280 px column, phone 160 px sheet) with 96 px thumbnail, H2 name, role, 3 stat deltas vs base part, Help ?, UNLOCK (N XP) disabled with reason when short, unlock celebration (280 ms ring draw + High violet sweep + light Haptic, no confetti). Detail actions are custom `TapAction` Controls so round 11B keeps its 32 visible Buttons.
- **Builder / Preflight + Hangar**: header gains HANGAR and CHECK 88 px buttons. Preflight: mission card (40 px PlanetBadge, H2 title, step chip, OrbitDiagram, world conditions strip), rocket side-profile diagram from PartDef dimensions (stage bands, numbers, name, mass), 3-cell TelemetryStrip (Δv with requirement/reserve ticks, liftoff TWR ticks 1.0/1.2, burn time), 5 PanelV2 flight-check rows from existing validation (stack complete, parts unlocked, TWR, Δv, mission), FIX opens the builder and first missing/locked slot palette, LAUNCH disabled with reason chip, EDIT/CLOSE. Hangar (`open_hangar`): framed stand with floor ring + gantry around the 3D preview, BACK chip, MISSION chip (opens Preflight), 3-cell TelemetryStrip, ENTER EDITOR, Flight check StateChip; open_builder() still opens the editor by default; Low uses flat plate + one light.
- **Flight HUD**: 72 px solar throttle RingGauge ("THROTTLE 72 %"), Δv BarGauge + mono value, 44×120 altitude tape (ticks every 100 m, centre mono value, max 8 Hz), 56 px attitude indicator High only, phase chip + 20 px planet badge with 180 ms crossfade, stage pucks, fuel bar, MAX-Q / STAGE SEPARATION / ORBIT REACHED toast (max 1, 2.4 s, 16 px slide), High sparkline; existing ? chip and Map chip kept. Hooks: `trigger_contact_flash(amber)` (white/amber 0 → 0.35 → 0 over 140 ms, no trigger) and `set_engine_heat(k, state)` / `hide_engine_heat()` (96×12 BarGauge, ticks 800/1000 K, numeric K, NOMINAL/HOT/OVERHEAT/CRITICAL, heat icon; red only >=1000 K; hidden by default because no engine temperature telemetry exists yet).
- **Map**: large OrbitDiagram (desktop left / phone top), body badge, ice orbit arc, dashed solar target, violet transfer, craft dot + 12-point trail, APO/PERI ticks; 6-cell data card (alt, speed, apo, peri, inc, next event); 5 × 88 px warp pills (1×/10×/100×/1k×/10k×) calling existing `session.set_warp`; 3-row legend; 1,000 km scale bar. Low: 10 Hz dot, no trail, no transfer animation; reduced motion drops transfer animation.
- **Pause**: SCRIM black @ 0.45, 360 px sheet (phone 360×300), H2 PAUSED, mission strip (badge + phase + T+), 5 icon rows aligned over legacy PauseMenu buttons (clicks pass through; desktop rows 88 px, phone 52 px visual rows inside the 300 px sheet with legacy PauseMenu buttons as the actual touch targets), 3 mode chips (warp, tier, reduced motion); SettingsPanel z-index raised so Settings still shows; fade only on Low/reduced motion.
- **Help**: icon category rail + 2 px solar active bar + 6 % tint, search icon, no-match category chips (legacy labels kept visible), numbered step dots + step chips, 96 px diagram inset frame, deep-link highlight pulse (1.5 s High/Balanced, static 1 s Low/reduced), rail slide off on Low/reduced; search behaviour kept; no "Open in flight" control exists and none was added.
- **Tiers / reduced motion**: High has HoverRim/grain/sweep/sparkline/attitude/transfer animation; Balanced drops HoverRim/grain/sweep/attitude; Low drops HoverRim/grain/sweep/sparkline/attitude, flat Hangar plate + one light, static gauges/orbit diagram, 10 Hz map dot/no trail, no extra toasts; reduced motion snaps phase/gauges, no sweeps/slides, static pulse.
- **Notes**: brief says "remaining 8 screens" but lists 7 headings; the 7 screens + 2 passive hooks are covered and this is recorded in `docs/round14_results.json`. Tech Tree detail buttons are custom Controls. No existing test file was changed.
- **Screenshots — NOT captured**: headless uses the dummy renderer, so **no PNGs were written**; `docs/screenshots/round14/manifest.json` records `"not captured: headless has no renderer"` for all 12 screens × 3 sizes. `tools/capture_ui_screenshots.gd` captures all 12 screens × 3 sizes into `docs/screenshots/round14/` in one run on a Mac/iPhone renderer. The look is unverified until those frames exist.
- **Draw-call proxy** (same helper as round 13): Tech Tree 21, Hangar 17, Preflight 47, HUD 25, Map 12 (High; within 70 UI budget; custom-draw art counted as 1–12 per overlay). Details and tier flags in `docs/round14_results.json`.

## Unverified / needs Mac

- Real Metal / iPhone 17 look; real font metrics and 11 px legibility; real frame time / FPS on device (not measured); haptics feel; touch feel (touch targets simulated headless); real screenshots (none captured in headless); StoreKit/TestFlight unchanged from earlier rounds. Headless layouts only simulate 844×390, 1280×720 and 1565×720. No preview or production deploy.

## What Anubhav should check first on Mac

1. Run `tools/capture_ui_screenshots.gd` with a real renderer and inspect the 36 frames in `docs/screenshots/round14/` (12 screens × 3 sizes).
2. Tech Tree from Mission Control / Builder: XP ring, tier bars, node rings, detail panel UNLOCK/? at 88 px, unlock ring + sweep + haptic, Low vs High.
3. Builder → HANGAR (stand around 3D preview, ENTER EDITOR, MISSION) → CHECK preflight (mission card, rocket profile, Δv/TWR bars, flight-check rows, FIX, disabled LAUNCH reason chip).
4. Flight: throttle ring, altitude tape (8 Hz), attitude indicator (High only), phase chip, stage pucks, toast; call `HUD.trigger_contact_flash(false/true)` and `HUD.set_engine_heat(...)` from the console to see the flash and four heat states.
5. Map: warp pills, data card, legend, scale bar, trail (High) vs no trail (Low); Pause sheet + Settings still opens; Help categories/search/no-match/pulse; reduced motion on/off.

---

# Round 13 verification — 17 December 2026 (base 9755c04)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview/production/release deploy. No changes to flight physics, RocketMath/ComboTable values, 30 part stats, mission defs, XP tables/node placement, audio, R6 visuals, save schema or trial cut. Logs: `tests/_logs/suite/final_summary.txt`, `tests/_logs/suite/f_*.log`.

| Check | Latest result |
|---|---|
| `tests/round13_ui_kit_checks.gd` (new) | `ROUND13_UI_KIT_CHECKS PASS checks=941 failures=[]` |
| `tests/round12_flight_safety_checks.gd` | `ROUND12_FLIGHT_SAFETY_CHECKS PASS checks=1187 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=970 failures=[] matrix=13` |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2133 failures=[]` |
| `tests/round11b_content_checks.gd` | `ROUND11B_CONTENT_CHECKS PASS checks=1477 failures=[]` |
| Full R1–13 suite (39 runs) | ALL 39 PASS (38 existing + round13; `round13` checks=941, `round12` checks=1187); first pass had only `round3_checks` missing the gitignored macOS zip (export rebuilt headlessly with the installed macOS template → `build/macos/AetherSpaceProgram.zip`, 65,409,898 bytes; rerun PASS); no existing test file was edited; logs `tests/_logs/suite/final_summary.txt` |

## Round 13 deliverables

- **Tokens** `scripts/ui_tokens.gd` (`UITokens`): exact warm dark palette (`BG_DEEP #0A0908`, panels `#14110F/#1C1815/#0D0B0A`, hairlines `#3D3832/#5A5148`, text `IVORY #F2EADF / SAND #B9AC9C / MUTED #7D7368`, accents `SOLAR #FFB454 / SOLAR_BRIGHT #FFD08A / PHOSPHOR #6FE3A1 / CAUTION #FFC24B / ALERT #FF5A47 / ICE #7FC8FF / VIOLET #9B8CFF`), type scale 44/28/20/17/15/12/11 + 0.8 unit scale, tracking -1% / +8% / +12%, 8 px grid + 4 icon gap + chip/panel/card/sheet padding + 88 px touch min, radius 14/10/999 + 12 thumbnail pad, strokes 1 px (2 selected) + 2 px focus offset, shadow alphas .30/.35/.50 with 8/14/24 y offsets, motion 100/180/280/450/320/260/1600/140 ms + stagger 40×7 + reduced 90–100 ms (95 ms roll crossfade, T_SWEEP only high, no reduced-motion sweeps), state maps, tier budgets and `tier_flags()` helpers (`role_font`, `role_size`, `draw_text`, `style_label`, `box`, `state_accent`, `step_state_to_accent`, formats).
- **Shared kit** `scripts/ui_kit/` 14 elements: K1 `KitIcon` 24 px, 34 glyphs (≥28); K2 `KitTelemetryStrip` 2–5 cells, h 64/48; K3 `KitRingGauge` 72 px arc; K4 `KitBarGauge`; K5 `KitSparkline` 72×24, 24 samples, 33 ms throttle; K6 `KitPlanetBadge` atlas `assets/ui/planets.png` (1152×128, 9 cells of 128, generated offline by `tools/gen_planet_atlas.gd`, 146,516 B); K7 `KitOrbitDiagram` 160×100 cached polylines; K8 `KitSectionHeader`; K9 `KitStateChip` + static `draw_chip`; K10 `KitValueRoll`; K11 `KitHoverRim` (High only); K12 `KitPanelV2` (rest/hover/sheet shadows, optional 2 px inner shadow + 3% grain + 1 px hover rim on High, 3 px left accent bar by state); K13 `KitDividerDiamond` (plain hairline Low); K14 `KitStagePuck` 32 px (44 phone). All instantiate and draw at 844×390, 1280×720, 1565×720.
- **Screens** `scripts/round13_ui.gd` wired from `scripts/menu_controller.gd` hooks (no new scene files):
  - **Title**: emblem lockup (orbital ellipse + planet + craft dot, wordmark `AETHER`, `AETHER SPACE PROGRAM` at +12% tracking, solar rule), Continue card (`NEXT: <step> — <title>` + PlanetBadge + mini OrbitDiagram, single bright SOLAR primary; hidden while a Resume card exists), Resume card (solar border, phosphor dot entry fade; routes through existing resume flow), secondary rows (Campaign, Mission Control, Rocket Builder, Controls, New + Tech Tree, Free Flight, Settings) with icon/chevron/HoverRim, 4-cell TelemetryStrip (rank, XP + 40 px BarGauge, ladder n/15, best Δv), status line (v0.3.0, saved dot/age, tier).
  - **Mission Control**: rank H1, 72 px XP RingGauge, version chip, 88 px header buttons; ActiveMissionCard hero on PanelV2 (state accent + shadow, 40 px PlanetBadge, step label, H2 title, learn line, StateChip, 3-cell strip, OrbitDiagram; 3D-rendered actions Builder / Fly + BRIEF with 88 px targets); Campaign progress SectionHeader + 15 step pips; hub grid 4 × 88 px cards (Campaign, Tech Tree, Fleet, Free Flight) with 40 px icon tile + status line + chevron; world strip = horizontal scroll of 9 × 88×88 PlanetBadge buttons; planet detail panel token styling; legacy RocketPanel hidden visually (texts kept).
  - **Campaign**: progress header (done count + `/ 15`, 8 px BarGauge, XP earned), world group headers with 24 px PlanetBadge and unchanged legacy heading text (incl. `Earth · steps 1-2`), spine cells (12 px badge at group start + 6 px state dot), step cards rebuilt as card art overlay (3 px accent bar, 40 px number block, StateChip, title, learn line; Done = 3-cell best-result strip with small bars; Next = raised solar border + soft shadow + one T_SWEEP on entry High + reduced-motion off; Locked = lock glyph + reason; Full game locked = `Full game locked` chip with info glyph plus separate 88 px info button `BtnCampaignLockHelp_N` opening Help `campaign_ladder`), `STEP INDEX` 88 px pill opening `StepIndexPanel` (15 read-only rows, never unlocks, Esc closes index first then Campaign), instructional hint hidden and cleared.
  - **Results**: verdict banner on PanelV2 sheet shadow (`ORBIT REACHED` / `MISSION FAILED` / `FIRM LANDING`, 48 px PlanetBadge, mission · world, cause, one T_SWEEP High), compact legacy OutcomeCard kept visible for round 7 sequence, headline stat (display size; orbit altitude / landing error / impact speed / time), 4-cell TelemetryStrip + 4 BarGauges (Δv margin %, propellant left %, landing speed vs limit, time vs limit), Sparkline row (altitude; High adds speed; Low hidden), XP row (ValueRoll + violet BarGauge on T_LONG, rank + next rank), 3 empty mastery medal rings, legacy primary/secondary buttons restyled to 88 px, new `BRIEF` button and disabled `SHARE · soon` button; round 12 debrief numbers/hint/offer buttons and texts stay visible; sequence alpha extended to new blocks.
  - **Legacy compatibility**: all existing node paths, ids, callbacks and `.text` values kept (`BtnLaunch.text == "CONTINUE"`, `LblResultTitle.text == "MISSION SUCCESS"/"MISSION FAILED"`, `CampaignStep_N.text`, `CampaignWorldGroup_N` headings, Results button texts, etc.). Legacy duplicate labels are hidden visually but keep their text. No existing test was modified.
- **Tiers & reduced motion**: Low → 0 HoverRim/grain/sweep, 2 backdrop satellites, flat panels, no sparkline/diagram animation/value roll, static pips; Balanced → no HoverRim/grain/sweep, 4 satellites, sparkline + value roll + diagram anim; High → HoverRim, PanelV2 grain/inner shadow, cloud band, sweep, altitude + speed sparklines. Reduced motion (`MotionScript.set_reduced` / `SettingsStore.reduce_motion`): no Next-card or verdict sweep, no roll/ring tween, ValueRoll 95 ms crossfade, movement tokens zero.
- **Draw-call proxy** (counts visible ColorRect/TextureRect + kit nodes + backdrop; custom vector art is not split into primitives; budgets UI/backdrop: High 70/12, Balanced 55/8, Low 40/5): High Title 19 (UI 11, verts 1088), MC 30 (22, 1832), Campaign 21 (13, 848), Results 18 (10, 1640); Balanced 9/24/20/16 (UI 2/17/13/9); Low 7/22/18/13 (UI 2/17/13/8). Backdrop calls are 8/7/5. All within budget in `docs/round13_results.json` (`draw_proxy`).
- **Screenshots — NOT real renders**: `tools/capture_round13_screenshots.gd` attempted 12 captures (Title, Mission Control, Campaign, Results × 844×390, 1280×720, 1565×720) into `docs/screenshots/round13/`. Headless uses the dummy renderer with no viewport texture, so **0 real captures were possible**; the 12 PNGs written are flat blank single-colour placeholders (no UI pixels, 1 unique colour each) and must not be read as the look. `docs/screenshots/round13/manifest.json` records this. Real look stays unverified.
- **Docs**: `docs/round13_results.json` (pass, counts, screenshots, tier flags/sets, draw proxy, files changed, unverified), `docs/FINAL_VERIFICATION.md`, `docs/ROUND_STATE.md`, `docs/WORK_STATUS.md`, `docs/AGENT_BOARD.md`, `README.md`.

---

# Round 12 verification — 17 December 2026 (base 07b1631)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview/production/release deploy. No changes to flight physics, RocketMath/ComboTable values, 30 part stats, audio, R6 visuals, trial cut, XP table/node placement. Logs: `tests/_logs/suite/final_summary.txt`, `tests/_logs/suite/f_*.log`.

| Check | Latest result |
|---|---|
| `tests/round12_flight_safety_checks.gd` (new) | `ROUND12_FLIGHT_SAFETY_CHECKS PASS checks=1187 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=970 failures=[]` (version 3 expectation) |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS checks=2133 failures=[]` (version 3 expectation) |
| `tests/round11b_content_checks.gd` | `ROUND11B_CONTENT_CHECKS PASS checks=1477 failures=[]` (I11/I12 feasible) |
| Full R1–12 suite (38 runs) | ALL 38 unique runs PASS (37 existing + round12; `round12` checks=1187); first pass had `round3_checks` missing the gitignored macOS zip (rebuilt, PASS) and `qa_round4b_checks` old failure-screen expectations (updated, PASS); logs `tests/_logs/suite/final_summary.txt` |

Round 12 note: the fresh runner had no `build/macos/AetherSpaceProgram.zip` (gitignored build artifact), so the first `round3_checks` run failed on `macOS export zip missing`. The macOS export was rebuilt headlessly from the current project with the installed template (`build/macos/AetherSpaceProgram.zip`, 65,185,330 bytes) and `round3_checks` then passed. No source change was needed. One old failure-screen test needed new expectations: `tests/qa_round4b_checks.gd` section 3 now checks the Round 12 debrief line (`Launch failed — ...`), debrief numbers (stage/fuel), `Retry from ascent`, and `Retry from launch`; the old stack failure details assertion (`Stack -> IGNITION_FAILED`, `Remaining Propellant`) is kept.

## Round 12 deliverables

- **Ladder reachability**: `DV_BUDGET_OVERRIDES` in `scripts/interplanetary_rules.gd` changes only I11 (9900 → 7700 m/s) and I12 (8250 → 7600 m/s); `scripts/campaign_ladder.gd` briefs quote 7,700 / 7,600. 6400-combo probe: unreachable=[]; I11 22 feasible, best margin 5.49%, min p_req 193,491.4 kg; I12 46 feasible, best margin 6.88%, min p_req 187,487.4 kg. Details in `docs/round12_results.json` (`retuned_steps`, `probe`).
- **FlightSnapshot** `scripts/flight_snapshot.gd`: version 1 plain dict (mission id, step, design, stage, vehicles with pos/vel/quat/ang vel/propellant/engine/docked/tanker flags, body/orbit, flags/objectives, time/warp, camera, active phase, pending result); named phases and 4 mission-type maps; 31 existing phase entries round-trip; header `Resume: M04, coast, T+ 1:05`.
- **Failure debrief** `scripts/failure_cause.gd`: 11 rules, 12-case injected failure matrix; title + sentence + numbers + hint; primary `Retry from [phase]` + `Retry from launch`; no auto-skip/retry; third-failure single offer (assist for ascent/staging/orbit_insertion/coast/landing, coach tip otherwise); success resets; streak persists; XP never paid twice on retry/restart/resume.
- **Save v3** `scripts/save_store.gd`: main + `save.cfg.prev` + progression-only `save.cfg.safe`; temp-write-then-replace; corrupt main falls back to prev; both-bad keeps XP/unlocked nodes/entitlements and has no flight to resume; v1/v2 migrate to same v3 shape; v2 no-slot loads no slot; active-flight slot with header; autosave at phase start, staging, docking, transfer, pause, focus loss and close; 30-iteration interrupted-save loop / 23 kills / 0 errors; finish and abandon clear slot; XP once.
- **UI**: Title/MC resume cards (88 px, clear on finish/abandon), Pause `Save and exit` + `Retry from [phase]`, failure debrief labels/buttons, title card wrapping fix, compact hides title cards when resume card visible and hides pause helper labels. Layout records for 844×390, 1280×720, 1565×720 in JSON; all new controls ≥88 px tall and positioned at x/y ≥ 0; pre-existing MC right column and results panel min-size overflow at 844×390 remains (right column width 550 ends at 892; results height >390), not introduced by round 12.
- **Tests/docs**: `docs/round12_results.json` written by test; `docs/round11b_results.json`, `docs/round8_results.json`, `docs/round10_results.json` refreshed by passing tests; this file, `ROUND_STATE`, `WORK_STATUS`, `AGENT_BOARD`, `README` updated.

## Unverified / needs Mac

- Real macOS Metal window look, High shaders and frame pacing; actual FPS/GPU ms/draw calls (not measured); physical phone touch targets and comfort at 844×390 (layout simulated headless); real focus loss/close app on Mac (notification handlers and crash-save hooks are covered headlessly); real device audio/haptics; StoreKit purchase/restore and saved entitlements on device. No preview or production deploy.

## What Anubhav should check first on Mac

1. Launch the game: Title should show the same First Light look; start a mission, reach ascent or max-q, press Pause → `Save and exit`; Title now shows a `Resume: <mission>, <phase>, T+ ...` card; press it and confirm flight resumes at that phase with the same vehicle/propellant/time. Pause again while flying, force-quit/refocus or close the app, relaunch and confirm the Resume card returns.
2. Trigger a failure (e.g. hard landing) and check the Results debrief: title — sentence, key numbers, hint, `Retry from [phase]`, `Retry from launch`; fail three times at the same phase and confirm one assist/coach offer appears; succeed and confirm the offer/streak resets and XP is not paid twice on retry or resume.
3. Mission Control: confirm the Resume card sits with the mission cards and Pause has both safety buttons; check layouts at 1565×720, 1280×720 and compact 844×390 (88 px targets).
4. Campaign ladder: I11 (Uranus Orbiter) and I12 (Neptune Flyby) should now plan feasibly with the probe combos and briefs quote 7,700 / 7,600; check `TREE`/`CAMPAIGN` still behave.
5. Save migration/robustness: with an old v1/v2 save, confirm it loads as v3 with XP/nodes/ladder intact; corrupt `save.cfg` and confirm calm recovery from `save.cfg.prev`; corrupt both and confirm campaign/XP/unlocks stay and no Resume card appears.

---

# Round 11B verification — 17 December 2026 (base 30d9da8)

Environment: Godot 4.7.2.stable.official.ed1daf0bf (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview/production/release deploy. No changes to flight physics, RocketMath/ComboTable values, the 30 part stats, MissionDefs numbers, trial cut, audio, or R6/R7/R11 UI tokens/motion. Logs: `/tmp/r11suite/final_summary.txt`, `/tmp/r11suite/f_*.log`.

| Check | Latest result |
|---|---|
| `tests/round11b_content_checks.gd` (new) | `ROUND11B_CONTENT_CHECKS PASS checks=1471 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=970 failures=[] matrix=13` (was 921) |
| `tests/round9_builder_checks.gd` | `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3299 failures=[]` (was 3293) |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2131 failures=[]` |
| `tests/round11_ui_feel_checks.gd` | `ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=918 failures=[]` |
| `tests/round7_ui_checks.gd` / `menu_checks.gd` / `builder_checks.gd` / `hud_checks.gd` / `touch_checks.gd` | PASS |
| `tests/staging_checks.gd` / `audio.gd` / `regression.gd` / `planet_missions_checks.gd` / `scenario_sweep.gd` | PASS after explicit dev-node setup; `planet_missions` 12/12, `scenario_sweep` 21/21 |
| `tests/round6_visuals_checks.gd` / `rocket_spec_checks.gd` / `rocket_design_checks.gd` | `checks=841` / `checks=374` / `checks=654`, `failures=[]` |
| `tests/flight_numbers_checks.gd` | `checks=208 failures=[]` (numbers unchanged) |
| `tests/orbit_math_checks.gd` / `orbit_session_checks.gd` / `orbit_checks.gd` / `orbit_return_checks.gd` | `passed=68` / `74` / `98 runs=3` / `41`, `failures=0` |
| `tests/round2_checks.gd` | PASS on Mobile and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` / `qa_round4b_checks.gd` / `settings_checks.gd` / `profile_checks.gd` | PASS (`qa_round4b` 14 sections, 0 failed) |
| `tests/world_checks.gd` / `worlds_checks.gd` / `contracts` / `edge_contracts` / `camera_checks` / `visual_checks` / `perf_checks` / `planet_theme_checks` | PASS (`world` 84 checks, `worlds` 1078 checks) |
| Full R1–11 suite (37 runs) | ALL 37 PASS in `/tmp/r11suite/final_summary.txt` (0 failures) |

First full-suite pass caught `staging_checks.gd` failing because old dev-full setup owned `Coastal Standard` but did not unlock its paid `grid_fins` node under the new progression gate. Fixed by calling `SaveStore.dev_unlock_all_nodes()` explicitly in `tests/staging_checks.gd` and `tests/audio.gd` (same setup pattern already used by the other old dev-full tests); neither test tests progression/trial locking, and R8/R11B tests assert that full ownership alone does not unlock paid nodes. Full suite was re-run green after the fix.

## Round 11B deliverables

- **Ladder** `scripts/campaign_ladder.gd`: 15 ordered steps `earth_coastal_01`, `earth_orbit_01`, `moon_touchdown`, then `I01`–`I12` (labels M01–M12); each has step, title, world, one “Today you learn” line and a calm 2–4 sentence brief from real defs (no `!`, no unflown landing claims; I01–I12 briefs say resolved on rails / not flown). Campaign view in Mission Control grouped by world (11 groups: Earth steps 1–2, Moon, Earth 4–5, Moon 6–7, Mars 8–9, Mercury, Venus, Jupiter, Saturn, Uranus, Neptune); cards show step, title, world, learn line, state (Done · Replay / Next / Locked / Full game locked) and best result if done. Done cards replayable; steps open after prior done; trial steps 1–3 work with existing 15 free parts; steps 4–15 full-game locked in trial; Free Flight unchanged; Title `CAMPAIGN` and MC `CAMPAIGN` entries. Results show `Next: step N — title` (or `Back to Campaign` if next locked/final); non-ladder missions keep legacy Next Mission behavior; failed ladder runs show no ladder Next. Help `campaign_ladder` and `tech_tree` added.
- **XP / tech tree** `scripts/xp_rules.gd` + `scripts/tech_tree.gd` + `scripts/tech_tree_ui.gd`: 5 tiers First Flight (8 free), Orbital Class (7 free), Heavy Lift (5 × 300 XP), Deep Space (5 × 400 XP), Flagship Finish (5 × 500 XP); exactly 30 design part IDs once each; tiers 1–2 = the 15 trial-free IDs unlocked from start; tiers 3–5 = 15 paid nodes (6000 XP total); `stainless` alias not a node. Step XP: Earth 300/350/450; I01 450, I02 450, I03–I09 500, I10 600, I11 700, I12 700 = 7500 total = exactly 125% of 6000 paid cost. XP only first-time ladder completion; replays 0; unlock explicit; ownership (`Entitlements`) separate from progression (`scripts/progression.gd`); selectable only if owned AND unlocked; trial earns/keeps XP steps 1–3; purchase preserves XP/nodes/ladder; owned-but-not-unlocked in presets/saves shows calm `Not unlocked yet` (vs trial `Locked in full game`), cannot launch, no silent swaps. Tree opens from Mission Control `TREE` and Builder `TREE`; state labels Unlocked / Can unlock · N XP / Not enough XP · N XP / Full game locked; 30 existing part thumbnails; existing style/backdrop/Motion/reduce-motion; 32 visible buttons (30 nodes + help/back), ≥88 px targets, 5 tiers, 2/3/3 columns at 844×390 / 1280×720 / 1565×720 (JSON `ui.tech_tree_layouts`).
- **SaveStore v2** `scripts/save_store.gd`: top-level `VERSION = 2`, `xp`, `unlocked_nodes`, derived `spent_xp`, `ladder`. `migrate(1, data)` / on-disk v1 migration marks completed ladder missions done and grants their first-time ladder XP once (idempotent), skips unknown/garbage IDs calmly; `save.cfg` v1 readable, `rockets.cfg` and `settings.cfg` v1 intact. Aliases `unlocked_node_ids` / `ladder_progress` sanitized. `SaveStore.dev_unlock_all_nodes()` explicit dev/test helper; full ownership alone does not unlock paid nodes (asserted).
- **ContentDB / wiring**: 49 missions (37 flight defs + I01–I12), derived 15 ladder-step IDs and 30 tech-node IDs, content version `r11b-content-1`; GameManager progression sync + launch gates + ladder result context; builder progression gating + TREE button; InterplanetaryUI completion hook/ladder Next/back-to-campaign signal; InterplanetaryRules lazy entitlements load (rules untouched); MenuController campaign view/tree overlay/Results ladder branch/Esc order; Help articles + screen keys.
- **Reachability audit** `docs/round11b_results.json`: 12 rows for steps 4–15 with prior cumulative XP, concrete cheapest-first affordable paid-node set (3 nodes at step 4 up to all 15 by step 14/15), free Orbit Runner combo at 0 kg payload, real `InterplanetaryRules.plan` result. Steps 4–13 (`I01`–`I10`) feasible with free combo `[titan_cluster, orbital_1800, vacuum_9, long_600, needle_nose, delta_fins, arctic_white]`; all 15 paid nodes total 6000 spent of 7500 XP at end. Steps 14 (`I11` Uranus Orbiter) and 15 (`I12` Neptune Flyby) are **not** reachable under accepted R10 mission numbers: exhaustive 6400-combo probe (5×5×4×4×4×4, livery fixed `arctic_white`, 0 kg payload, all 30 nodes) found 0 feasible plans for each; max full-refuel ship dv 8528.8 m/s (`raptor_cluster,scout_400,vacuum_9,xl_1000,needle_nose,stub_fins`) < required 10395 m/s (I11) / 8662.5 m/s (I12); minimum p_req with the 1000 t ship tank 1687.2 t (I11) / 1038.6 t (I12) > 1000 t. `hard_requirement_satisfied: false`; `working_combo: null` with evidence. Mission numbers, physics and part stats were not changed per brief. Disclosed blocker needing an Anubhav decision in a later round.

## Unverified / needs Mac

- Real macOS/iOS visual look and feel for Campaign cards and Tech Tree nodes at 844×390, 1280×720 and 1565×720; actual font metrics/readability and label wrapping on device; real pointer/touch target comfort, hover/press/motion feel, reduce-motion; actual FPS/GPU ms and draw-call cost of the new overlays (FPS not measured); Safari/WKWebView export; real StoreKit purchase/restore and saved `Not unlocked yet` presets on device; real device persistence of v2 save migration (save.cfg v1 / rockets.cfg preservation is checked headlessly); actual device trial/full transition and I01–I10 playthrough; I11/I12 blocker above. No preview or production deploy.

## What Anubhav should check first on Mac

1. Title → `CAMPAIGN`: 15 cards grouped by world; step 1 Next, step 2/3 Locked, steps 4–15 `Full game locked` in trial; press step 1 to fly Coastal Flight; complete steps 1–3 and check Results `Next: step 2 — Earth Orbit` / `Next: step 3 — Lunar Touchdown`, then `Back to Campaign` when step 4 is full-game locked; replay a Done card and confirm XP does not increase again.
2. Mission Control → `CAMPAIGN` and `TREE`; Builder → `TREE`: tree sits above the Builder, Esc closes it first; check 5 tiers, 30 nodes with thumbnails, names, costs and states `Unlocked` / `Can unlock` / `Not enough XP` / `Full game locked`; press a Can-unlock node once to unlock it; check the `?` Help articles `campaign_ladder` and `tech_tree`; check `Reduce motion`.
3. Full game ownership path: trial XP and ladder progress survive ownership; paid parts owned but not unlocked show calm `Not unlocked yet` in presets/saves and cannot launch; unlocking in TREE makes them selectable; a saved v1 save migrates to v2 once without double XP.
4. Campaign cards for I01–I10 open the interplanetary preview; finish a run and check `Next: step N — title` in both Results screens. I11/I12 preview calmly refuses with the tank message (documented reachability blocker; mission numbers unchanged).
5. Layouts at 1565×720, 1280×720 and compact 844×390 (phone web): card readability, tree scroll and 88 px targets, hover/press feel and real-device FPS.

---

# Round 11 verification — 17 December 2026 (base c582b4b)

Environment: Godot 4.7.2.stable.official (Linux x86_64 headless), no GPU/display, no browser, no iOS toolchain, no macOS runtime, no Metal. 0 kr, no paid assets/fonts/plugins/accounts/network, no preview or production deploy. Full logs: `/tmp/r11suite/final_summary.txt`, `/tmp/r11suite/f_*.log`, reruns `/tmp/r11suite/rerun_menu_checks.log`, `/tmp/r11suite/rerun_builder_checks.log`. New `tests/round11_ui_feel_checks.gd` PASS on standalone and suite runs. The full suite ran all 36 tests green; `menu_checks` and `builder_checks` were rerun after the last small wiring edits (Mission Control Help button, builder selection pop) and passed.

| Check | Latest result |
|---|---|
| `tests/round11_ui_feel_checks.gd` | `ROUND11_UI_FEEL_CHECKS PASS sections=15/15 checks=880 failures=[]` |
| `tests/round9_builder_checks.gd` | `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3293 failures=[]` |
| `tests/round10_interplanetary_checks.gd` | `ROUND10_INTERPLANETARY_CHECKS PASS sections=8/8 checks=2131 failures=[]` |
| `tests/round8_checks.gd` | `ROUND8_CHECKS PASS checks=921 failures=[] matrix=13` |
| `tests/round7_ui_checks.gd` | `ROUND7_UI_CHECKS PASS failures=[]` |
| `tests/menu_checks.gd` / `builder_checks.gd` / `hud_checks.gd` / `touch_checks.gd` | PASS (menu and builder rerun after final wiring) |
| `tests/round6_visuals_checks.gd` / `rocket_spec_checks.gd` / `rocket_design_checks.gd` | `checks=841` / `checks=374` / `checks=654`, `failures=[]` |
| `tests/flight_numbers_checks.gd` | `checks=208 failures=[] build_ms=87.052 load_ms=1.161 maxpay=39645.7421875 maxdv0=12853.0942382812` |
| `tests/orbit_math_checks.gd` / `orbit_session_checks.gd` / `orbit_checks.gd` / `orbit_return_checks.gd` | `passed=68` / `74` / `98 runs=3` / `41`, `failures=0` |
| `tests/planet_missions_checks.gd` | `PLANET_MISSIONS PASS passed=12/12 failures=[]` (SEC 673, 900 s runner limit) |
| `tests/scenario_sweep.gd` / `regression.gd` | `SCENARIO_SWEEP PASS failures=[] scenarios=21` / `REGRESSION PASS failures=[]` |
| `tests/round2_checks.gd` | PASS on Mobile and `--rendering-method gl_compatibility` |
| `tests/round3_checks.gd` / `qa_round4b_checks.gd` / `settings_checks.gd` / `audio.gd` / `profile_checks.gd` | PASS (`qa_round4b` 14 sections, 0 failed) |
| `tests/world_checks.gd` / `worlds_checks.gd` / `contracts` / `edge_contracts` / `camera_checks` / `staging_checks` / `visual_checks` / `perf_checks` / `planet_theme_checks` | PASS (`world` 84 checks, `worlds` 1078 checks) |

## Round 11 deliverables

- **Backdrop** `scripts/ui_backdrop.gd`: offline-baked blurred Earth plates `assets/ui/earth_backdrop.webp` 1920x1080 15,804 B, `earth_backdrop_phone.webp` 1748x804 (874:402) 10,664 B, `earth_backdrop_high.webp` 2560x1440 23,036 B (all WebP q85, <250 KB; no runtime blur shader). Plate scale 1.07; drift 8 px/60 s; 4 satellites (52/68/78/44 s at 8/-12/14/-6°, 1 Hz alpha beacon); rocket every 32 s; far ±2.6 px / near ±8 px / touch ±4 px; smoothing `1-exp(-6*delta)`. Low: no parallax, 2 satellites at 30 fps, base plate; Balanced: 4 satellites, base plate; High: 4 satellites, cloud-glow band + high-res plate. Draw calls 5/7/8 (budget 12). Pauses on sheets, Help, pause, results, settings, interplanetary, compact palette, builder Help and focus loss. Builder dim copy alpha 0.64.
- **Motion** `scripts/motion.gd`: tokens 100/180/280/450/900 ms; hover 1.04 + 6% 140 ms QUAD/OUT; press 0.95 + 8% 70 ms; release 1.03→1.0 180 ms BACK; card lift -4 px/solar 40%/160 in/120 out; card entry 14 px/240 ms/stagger 40 ms max 7 CUBIC/OUT; panel 28 px+fade 240/backdrop 160/out 180; tabs 200/140; HUD pulse 1.08 180, bars 220; alert 16 px 200; selection 1.15 180 BACK; ripple 1.2x 250 clipped rounded; one tween per node. Reduced motion: 110 ms fades (90-120), scales snap, drift/parallax stop, slight press tint.
- **Help** `scripts/help_content.gd` + `scripts/help_screen.gd`: 18 articles, 5 categories exactly (Quick Start 4 one-sentence steps, Controls touch+keyboard tables, Flight throttle/staging/map/warp/landing, Building presets/part preview/ghost/stages, Reference alert colors/symbols/units); schema `{id, category, title, steps, diagram, keywords}`; search title/keywords/body, “No match” + category list, topic chips under Quick Start; reachable Title `?`, Mission Control `?`, Pause `HELP`, Settings `OPEN HELP`, HUD `?`, hint `?`, builder `?`, card `?`; pauses sim + backdrop. Scattered instructions removed; short result/status strings required by existing tests kept.
- **Builder previews**: 31 thumbnails in `assets/ui/parts` (30 design ids + `stainless`, 256x256 RGBA transparent, generated offline); runtime ResourceLoader/Image fallback cached once, no live SubViewport per card. Info card 260x208 desktop / 520x140 phone over palette; 96 px thumbnail, 17 pt name, role, 2-4 stat bars + mono numbers, `PLACE`, `?`; disabled on invalid. Ghost `Preview/Ghost`: alpha 0.45, emission/rim 0.6, shadows off, no scripts/collisions; solar valid rim, alert invalid rim; connector highlight + stage badge; consecutive placements walk build order and land on right slots; selection pop 180 ms.
- **Future build (step 6)**: `scripts/ghost_service.gd` shipped; PartDef / RocketDesign v2 / RocketAssembler / BuildRules / BuildCommands plan only in `docs/round11_future_build_plan.md`. No RocketMath/ComboTable/MissionDefs/flight physics changes.
- **Export**: both presets `include_filter="assets/fonts/*.ttf,assets/ui/*.webp,assets/ui/parts/*.png"`; round 10 font fix kept. `tests/round7_ui_checks.gd` export check widened to font-prefix; round 11 asserts fonts + UI assets in both presets.
- **Review screenshots** `docs/screenshots/round11/` (`title`, `main_menu`, `builder_card_ghost`, `help`, 1280x720) are offline numpy mock-ups using actual backdrop and actual thumbnails, stamped OFFLINE RENDER - NO GPU CAPTURE — not device captures.

## Unverified / needs Mac

- Real macOS/iOS visual look and feel; actual FPS/GPU ms and draw-call counts; real pointer hover/press feel, touch ripple/haptics; High plate sharpness on iPhone 17 and Intel Air tier behavior; device font metrics for card names, Help tables and compact layouts; Safari/WKWebView export; StoreKit/TestFlight (unchanged). No preview or production deploy.

## What Anubhav should check first on Mac

1. Title and Mission Control: blurred Earth plate, slow satellites/rocket, hover/press on cards and buttons, `?` opens Help and pauses backdrop; Mission Control `?` in header.
2. Builder: select a part — thumbnail + info card (260 px), ghost on the stack; place consecutively (booster → tank → engine → nose/fins/livery); invalid state shows alert rim and disabled PLACE; `?` opens the matched Building article.
3. Help: all five categories, Quick Start chips, search and “No match”, keyboard/touch tables, Esc order, Help pauses the sim from HUD/Pause.
4. Settings → Accessibility → Reduce motion: fades only, no drift/parallax/slide/bounce; press tint remains.
5. Settings → Video High vs Balanced/Low: High cloud-glow band + high-res plate, Low no parallax and fewer satellites; check FPS on Intel Air/iPhone.
6. Fly a trial mission: font fix, HUD hints + `?`, trial gate unchanged; round 10 campaign still opens.
