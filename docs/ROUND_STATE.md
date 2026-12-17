# Round 9 state — 17 December 2026 (real rocket builder: 9A editor core, 9B flight, parts, trial)

Base: `659398806ee953a5fd1be8bf2b94b2420000adec` (round 8, verified on `main`). Branch: `freebuff/41c87f7a24d36d56889b53ba` → push to `main` (Anubhxvr/rocket-game-3d).

## Shipped in round 9

- **Touch-first stack builder** — `scripts/rocket_builder.gd` replaced the old dropdown builder with a full-screen landscape three-zone editor: left part palette, center live rocket stack (slot grid + true-size stack diagram + R6 HangarPreview), right flight numbers. At 844x390 (and landscape phone logical sizes) the palette becomes a bottom sheet; all zones scroll and do not overlap. Every visible button has a minimum and actual target of at least 88x88 px. Tapping a slot opens that category's palette; tapping a part places/replaces it; remove leaves an empty slot with a calm missing-part hint. All 7 categories use one ordered stack (booster engine, booster tank, ship engine, ship tank, nose, fins, livery) with one part per slot.
- **One source of truth** — live numbers call `RocketMath.evaluate` (ComboTable row + formulas); `RocketDesign.validate()` delegates to `RocketMath.validate_design` plus missing slot labels; menu compatibility and title/mission cards read `RocketMath.evaluate`. No single-stack dv is shown: stage rows are `Stage 1 (booster): Δv ideal <comma> m/s · TWR %.2f · burn %.0f s` and `Stage 2 (ship, 100 t/0 kg): ...`; totals show 100 t / 0 kg; to-orbit is green/red; payload default 100 t with 0 kg toggle. Wet/dry mass split, propellant split and launch thrust are shown.
- **World strip and missions** — 9 world chips with exact R5b capability reasons (`Cannot take off`, `Low TWR`, `Ship engine too weak`, `Suborbital only`, `Reaches orbit cannot leave`, `Deep space`) and colours. Mission list for the selected world uses `evaluate_mission_combo` + `MissionDefs.reason_text` with check/cross. Interplanetary panel appears only at code 5 with destination, class, tankers needed, Δv after full refuel and payload selector.
- **Presets and saves** — all 9 presets load; editing a preset marks it Custom and saving never overwrites a preset. Custom designs save/load through R8 SaveStore (`user://save.cfg`, mirrored to `rockets.cfg`); restart and trial→full carry-over keep working; legacy `rockets.cfg` designs merge; old/unknown part ids are skipped calmly.
- **Trial gate** — R8 15 free / 15 locked exact split and 108 buildable trial combos kept; locked palette parts are disabled with calm `LOCKED` text and refused through the UI path; locked presets/saved rockets show `Locked in full game` and are blocked at launch with the calm reason; locked worlds/missions show the locked reason; Orbit Runner and Lunar Scout stay free and fly. Builder, autopilot and Free Flight stay available.
- **Esc and typing** — one Esc path through GameManager/MenuController: palette open closes palette first; next Esc closes builder and returns to the exact opener (Title or Mission Control). Typing in the name field never triggers flight shortcuts or starts a mission.
- **Flight, parts, trial** — GameManager/StagingManager take stack mass, propellant, thrust, Isp and separation masses from the same RocketMath combo row; real parts, livery, nose and fins go through R6 VehicleVisuals; HUD stage counter handles 1–4 stages. Launch buttons are blocked with the calm reason when the stack is incomplete, locked in trial or cannot complete the selected mission (`GameManager.get_mission_block_reason`); programmatic node-guard flights keep the shared TWR guard. No part stats, RocketMath/ComboTable values, MissionDefs numbers, flight physics/orbit code, audio, R6 visual tuning or R7 design tokens changed. No campaign ladder, XP tree, share codes, photo mode, codex, challenges or interplanetary mission flight built.

## Verification numbers

- `tests/round9_builder_checks.gd`: `ROUND9_BUILDER_CHECKS PASS sections=9/9 checks=3275 failures=[]`; stack edit 31 parts, 7 replaces, 7 removes, all 6,400 combos expressible through slots (4,682 ms); 9 presets + 20 fixed random combos match ComboTable/RocketMath rows; `RocketMath.evaluate` avg 0.0725 ms / best 0.0694 ms; world strip 3 combos x 9 worlds = 27 checks, 111 mission rows, codes seen 0/3/4/5; payload flip Interplanetary Heavy; trial 15/15, 15 locked refusals, 108 combos, Orbit Runner orbit ok; saves round-trip/restart/legacy/unknown skipped/preset protected; Esc Title + Mission Control palette-first/typing safe; layout 844x390, 1280x720, 1565x720 with 36/68/68 buttons, min target 88 px, 0 text overflow; flight smoke custom `Round9 Coastal Custom` on `earth_coastal_01` full success 25,368 frames, staged at 32,945 m / 900 m/s, both SAFE_TOUCHDOWN, 418.7 s.
- Results doc: `docs/round9_results.json`.
- Full R1–8 suite re-run in the VM: all PASS (see `docs/FINAL_VERIFICATION.md` for the table).

## Existing test updates

- No existing assertions were weakened. `tests/builder_checks.gd` and other R1–8 tests were kept passing with the new builder; the new builder keeps old node names and adds Round 9 nodes/APIs. Only round-9 check script is new; docs results JSONs touched by test runs are restored and not part of the round-9 change.

## Unverified / open

- Real touch feel and physical target comfort on iPhone 17.
- Real 3D preview look and frame rate on iPhone 17 and Intel Air; no GPU screenshots; FPS stays unmeasured.
- Real StoreKit/TestFlight/App Store Connect behaviour unchanged from round 8.
- Full 6,400-combo UI refresh frame pacing on device hardware (slot API/expressibility and RocketMath evaluate timing are measured headless).
- No preview deploy and no production deploy; 0 kr, no paid plugins/accounts/network.
