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
