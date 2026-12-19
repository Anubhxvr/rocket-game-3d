Round 19 (round 29) real-Mac error hunt, main 341b6a7fa4df473ea4b60af7932dda450e84b134
==========================================================================================
Machine: Intel Mac, Intel UHD Graphics 617, Godot 4.7.2, Vulkan Forward Mobile / Metal.
Window: 844x390. Owner save used as-is (no dev unlock, no save reset). No game code edited.

Files
-----
camp_*.png          campaign flow probe screenshots (844x390, real renderer)
hang_*.png          hangar editor probe screenshots (844x390, real renderer)
crops/live_*.png    live real launch (Godot --path ~/AetherSpaceProgram --resolution 844x390)
                    screen captures 1.4 s .. 82.2 s, cropped to the game window
logs/live_out.log, logs/live_err.log          live launch stdout / stderr (0 errors)
logs/campaign_probe_out.log / _err.log        campaign flow probe
logs/hangar_probe_out.log / _err.log          hangar editor probe
logs/fps_probe_out.log / _err.log, logs/fps_r29.json   FPS probe
logs/perf_probe_out.log / _err.log, logs/perf_probe.json   --probe=1 --probe-seconds=10
logs/r29_*.gd, r29_live.sh                    probe scripts (in /tmp, not in repo)

1. Campaign failure
-------------------
Owner save state: xp=0, spent_xp=6000, unlocked_nodes = all 30, owned_products=[],
ladder={} (0/15), selected_rocket_name="Coastal Standard".
get_launch_block_reason() on title and after step 1 FLY:
"Launch blocked: Coastal Standard has locked parts (Grid Fins (locked in full game)).
Locked in full game. Change the rocket in the Builder."
Coastal Standard preset uses fins_id=grid_fins (scripts/rocket_design.gd:269).
grid_fins is in Entitlements.TRIAL_LOCKED_PARTS.
7 of 9 presets are not selectable: Coastal Standard, Interplanetary Heavy, Cargo Hauler,
Titan Ultra, Lightest, Heaviest, Tanker XL.
Flow: Title CAMPAIGN -> Campaign step 1 "Coastal Flight" (FLY) -> Mission Control
(mission earth_coastal_01, design Coastal Standard, campaign_open=false) -> press FLY
(BtnLaunchSelected at (16,262) 178x44) -> launch blocked, no launch screen, game_active=false,
no error line in stderr. Blocked message label visible=true but is painted behind the
Mission Control left card: the press looks like nothing happens.
Campaign step 4 (M01 Earth Orbit): btn_primary disabled text "LOCKED", lock "Locked in full game";
press does nothing (silent return in aether_campaign.gd:323-327).
Mission Control defects at 844x390: card says "M02 · Coastal Flight", "Step 2 of 4",
"LOCKED · locked parts" (wrong mission tag / step count); launch button is hidden behind the
left card; CAMPAIGN button overlaps "0 of 15 done"; only 4 of 9 world tiles visible.

2. 3D hangar editor at 844x390
------------------------------
Top bar: MENU (44x44) shows "M", UNDO (44x44) "U", REMOVE (52x44) "RE", SAVE (44x44) "S" -
labels clipped. OLD BUILDER 82x44 hidden (visible=false).
Chips 66x20 (Engines/Tanks/Boosters/Utility); tiles 68x64 with 32x40 menu button.
Click ship-engine tile -> options sheet opens at (608,64) 220x266, but the SPECS card is drawn
on top at the same rect (608,64) 220x270, STOP mouse filter. The variant list text paints
through both cards. Clicking the Mini Vacuum variant row (616,164 200x48) does nothing:
last_ui_event stays "tile:ship_engine", design ship_engine stays vector_3. Variant swap by
click: FAIL (covered). Undo count stayed 0.
Finish click works: Carbon Black -> "Finish: Carbon Black", undo=1 (colour strip 56 px wide at
x=782 overlaps specs card right edge; 10 finishes, 6 visible, rest need scroll; X button at
788,74 clipped).
Remove: click fins hotspot (44x44) then REMOVE -> "Part removed", fins="", undo=2 (2 clicks).
UNDO -> "Undone", fins=grid_fins restored (1 click).
Drag: press booster engine tile, move to booster engine hotspot (414,272 44x44), snap
appears at pointer (371,270) (about 60 px before hotspot centre) -> drop -> "Placed on booster
engine", undo=1. Dropped the same part (raptor_cluster), design did not change.
Hotspots: 6 buttons 44x44 clamped to x<=544 and y<=280.
DRAG OUT grip (200x44) is visible=false until the options sheet is open, and the sheet is
covered by SPECS.
Locked parts are not marked or filtered in the editor: ship_engine offers Mini Vacuum (LOCKED),
Titan Ship Engine (LOCKED); fins offers grid_fins (LOCKED), heavy_fins, stub_fins (LOCKED);
locked variants can be placed freely.

3. Errors and warnings (exact lines)
------------------------------------
Live launch stdout/stderr up to 82 s: 0 errors, 0 warnings.
Hangar editor probe stderr (6x, on open_editor):
WARNING: Nodes with non-equal opposite anchors will have their size overridden after _ready().
     at: _set_size (scene/gui/control.cpp:1519)
     [0] apply_layout (res://scripts/hangar_editor.gd:764) / :766
Probe exit leaks:
WARNING: 1 RID of type "CanvasItem" was leaked.
WARNING: 2 RIDs of type "Texture" were leaked.
WARNING: 28 ObjectDB instances were leaked at exit
ERROR: 1 resources still in use at exit
ERROR: 2 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
ERROR: 1 RID allocations of type 'PN18TextServerAdvanced12FontAdvancedE' were leaked at exit.

4. Title screen glitch (live launch with owner save)
----------------------------------------------------
Owner save has an active flight checkpoint ("Resume: earth_coastal_01, landing, T+ 0:13").
On title the flight HUD stays visible on top of the title menu: PRE-LAUNCH, T+0:00, warp,
PAUSE, MAP, CAMERA, AUTO PILOT, STEER pad, ALTITUDE/SPEED/STAGE, THROTTLE, Quit. "AETHER" is
overlapped by "PRE-LAUNCH" (60.0 s onward, still there at 82.2 s).
Startup: first frame 1.39 s no window; 9.39 s loading "Preparing flight data" 3 %;
14.26 s "Loading models and textures" 66 %; 20.5 s 67 %; 40.3 s 67 %; 50.7 s 83 % with title
menu and flight HUD showing behind the overlay; 70.2 s title visible with HUD glitch on top.

5. FPS (844x390, earth_orbit_01, Coastal Standard, 10 s each, real Mac)
-----------------------------------------------------------------------
High 16.33 fps (166 frames, 10.168 s, 3D scale 0.85)
Balanced 14.76 fps (150 frames, 10.164 s, 3D scale 0.75)
Low 19.38 fps (194 frames, 10.013 s, 3D scale 0.70)

6. Part unlock gating (read only)
---------------------------------
scripts/entitlements.gd  Ownership. is_full_unlocked() = dev switch
  (ProjectSettings game/full_game_unlocked or set_dev_full_game_unlocked) OR
  owned_products has com.aetherspaceprogram.fullunlock / com.aetherspaceprogram.game.
  Without it: is_part_unlocked() = stainless + TRIAL_FREE_PARTS (15 ids); the other 15
  (TRIAL_LOCKED_PARTS) are "locked in full game"; is_mission_unlocked = 3 trial missions;
  is_world_unlocked = earth, moon.
scripts/progression.gd   part_lock_kind/part_selectable: entitlement first (full_game), then
  XP node (not_unlocked). design_selectable/design_lock_reason. step_state: steps 1-3 trial,
  steps 4-15 full_game_locked without entitlement; step_view playable=false when locked.
scripts/campaign_ladder.gd  15 steps; trial=true for steps 1-3 (earth_coastal_01,
  earth_orbit_01, moon_touchdown), trial=false for I01-I12.
scripts/xp_rules.gd  30 part nodes; First Flight 8 free + Orbital Class 7 free = 15 trial
  parts; Heavy Lift / Deep Space / Flagship Finish 5 paid each; is_free_node.
scripts/tech_tree.gd  tier/node layout; scripts/save_store.gd v3 xp, unlocked_nodes,
  spent_xp, owned_products, ladder, dev_unlock_all_nodes().
scripts/game_manager.gd  get_launch_block_reason(): mission entitlement, missing slots,
  Progression.design_selectable, TWR. get_mission_block_reason().
scripts/rocket_builder.gd (legacy) / scripts/hangar_editor.gd, hangar_editor_model.gd:
  no lock check in the 3D hangar editor (no Progression/Entitlements reference).
Owner save has all 30 tech nodes unlocked (spent_xp=6000) but owned_products=[] so 15 parts
stay "Locked in full game". To unlock all parts for testing: grant entitlement
com.aetherspaceprogram.fullunlock via SaveStore owned_products, or dev switch
game/full_game_unlocked=true (never set in shipped project.godot).

7. --probe=1 --probe-seconds=10 JSON (High tier, perf_probe.gd round 23)
------------------------------------------------------------------------
Run: Godot --path . --resolution 844x390 -- --probe=1 --probe-seconds=10
     --probe-out=/tmp/r29_logs/perf_probe.json  (log: logs/perf_probe_out.log)
GPU: Intel UHD Graphics 617, Mobile, intel path, High, 3D scale 0.85, FXAA 1, MSAA 0.
Mean FPS per 10 s sample (layers removed cumulatively, so later samples are faster):
  alt 240 m:   baseline 20.87, sky 22.34, ground 23.09, shells 24.28, decks 21.36,
               plume 24.78, ui 25.04, globe 23.85, msaa_off 24.69, scale_0.8 24.14,
               scale_0.7 23.41, freeze 25.66
  alt 5000 m:  baseline 11.29, sky 9.25, ground 8.84, shells 6.77, decks 23.00,
               plume 19.50, ui 31.00, globe 19.39, msaa_off 18.56, scale_0.8 18.65,
               scale_0.7 17.45, freeze 18.54
  alt 34000 m: baseline 18.25, sky 15.07, ground 17.10, shells 17.16, decks 16.07,
               plume 14.43, ui 46.46, globe 17.82, msaa_off 12.06, scale_0.8 14.05,
               scale_0.7 16.06, freeze 16.70
Probe stderr: 2x
SCRIPT ERROR: Cannot call method 'find_children' on a previously freed instance.
          at: _apply_layer (res://scripts/perf_probe.gd:234)
  (backtrace _run_all :119, _measure :167); plus the usual exit RID/resource leak lines.
JSON written: logs/perf_probe.json.

8. Exported build
-----------------
builds/mac/Aether Space Program.app and builds/mac/AetherSpaceProgram.zip exist but are
dated Dec 17 16:35 (older than main 341b6a7). Not launched in this box.
