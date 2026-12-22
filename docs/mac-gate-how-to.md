# Mac evidence gate — how to run it

Run this one line from the repository root on the Intel MacBook Air:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . --script tools/mac_gate.gd
```

The older 18 stages take about **10 to 14 minutes**. Round 45 adds a 19th stage, the fill-budget probe: 22 rows at 600 measured frames each (plus 60 warm-up frames per row). That stage has its own 1,800-second limit. The fill stage runs before the 24 performance children, so the whole command keeps its 150-minute guard (9,000 seconds) and still gives fill real time. The first run can be slower while it copies the import cache. Do not click the game window or the terminal while it runs. Keep the Mac plugged in and awake. No input is needed.

It works on a clean pull of `main`. It detects a missing or stale `.godot/global_script_class_cache.cfg` before the run and refreshes it with a headless import. The import writes only the ignored `.godot` cache; no tracked file changes. It does not need a `build/` folder, the macOS export zip, any test-only asset, or any file that is not in git. It needs only Godot 4.7.2 and macOS. There is no network use and no cost.

## What you get

- `docs/mac_gate_<date>.json` — all raw numbers and a summary.
- `docs/screenshots/mac_gate_<date>_<time>/` — 33 PNG files, one folder for this run.
- A short summary in the terminal: slowest tier and moment, its FPS, and three likely causes.
- A compact fill-budget block sorted by FPS, one line per row: scene, switch, runtime tier, FPS, median ms, draw calls and primitives. The same block lines are in the JSON `fill_budget.summary_block`, with the raw `R45_FILL` lines in `fill_budget.raw_lines`.

The fill-budget stage runs every switch at `pad_idle_high` and `powered_ascent`, plus `default` and `full_look` at `near_planet`, so each `full_look` row sits next to the default row for the same scene. Every row prints the exact runtime tier string (including `High Intel` when GPU detection chose the Intel High path) and its switch list. Rows are comparable only when the tier matches the scene's default row; a different tier is marked `not_comparable` with the reason. `full_look` is the key row: it forces MSAA 2x, FXAA off, glow on, 3D scale 1.0, radiance 256, both cloud shells below 65 km, full plume detail and shadows on.

Send back **the JSON file and the screenshot folder**. You can zip the folder. You do not need to send your saves.

## The four tiers

- **Low** — the lightest look. Smaller 3D image, no glow.
- **Balanced** — the middle look. Smaller 3D image than High, no edge smoothing, glow on.
- **High** — the full look with full 3D image and edge smoothing.
- **High Intel** — the full look with the Intel Mac changes: slightly smaller 3D image, lighter edge smoothing, one cloud layer.

## What the numbers mean

- **Average FPS** — frames drawn per second over the 20-second sample. Higher is better.
- **1% low** — the speed in the slowest 1% of frames. Lower than average means stutter.
- **Worst frame** — the longest single frame, in milliseconds. Lower is better.
- **Median frame** — the middle frame time, in milliseconds. Half the frames are faster, half are slower.
- **Draw calls and primitives** — what the renderer says it drew each frame. More can cost time.
- **Video memory** — memory reported by the renderer. It says “unavailable” if macOS does not report it.
- **Start to title** — launch to the first drawn title screen. **Title to playable** — title to the first drawn playable flight frame through the real Campaign FLY path (Campaign step 1 primary button).
- **Launch request to mission ready** — Campaign FLY press to the `mission_ready` trace mark. The startup report also records stack spawns, cloud shell rebuilds and loader frame waits per cold run.
- **Settings** — the live scale, edge smoothing, glow, colour mode, cloud shells and engine plume level in that row.

Each row warms up for 3 seconds, then measures for 20 seconds. The tool turns off vertical sync and the Intel automatic scale drop during a row, keeps the window in front, and marks a row invalid if the window loses focus.

## Safety and limits

The run uses a clearly named temporary copy of the runtime project with its own separate user data folder. **It never touches your real saves or settings.** It deletes the copy after the run. If the copy fails or disk space is low, it stops with a clear line.

The temporary copy reuses the project import cache in `.godot/imported` when it can. It copies only that cache, not the `.godot` editor state. If the cache is missing or not usable, it runs a full import.

Every performance stage (one tier and one moment) stops at 300 seconds. The screenshots stage stops at 1,800 seconds. Every startup run stops at 240 seconds. The import and copy setup stages stop at 300 seconds. The Round 45 fill-budget stage stops at 1,800 seconds, because 22 rows at 600 frames can take longer than 300 seconds on the Intel Mac. The fill stage runs before the 24 performance children. A stage that overruns is killed, recorded, and the run fails with a small JSON report. A whole-run guard stops new stages to finish inside 150 minutes (9,000 seconds). Each stage in the JSON records the exact command it ran and how many seconds it took.

On a real renderer, a fill row fails when it has no frame time or no draw calls. The stage fails when any row fails, and every failing row is named at the top of the fill stage output before the summary block. Headless probe rows print tree counts and `no_renderer`; they never print a fake FPS and are not used for Mac evidence.

If the run fails, it still writes a small JSON file with `ok: false`, the failed stage, the reason and the limits. It does not print paths for files that were not written. The last line is `MAC_GATE_DONE ok=false errors=<n>`, and the exit code is 2.

The cloud cannot test a real Mac screen, Metal graphics, real GPU counters or screenshots. The cloud tests only the **dry-run**:

```sh
godot --headless --path . --script tools/mac_gate.gd -- --dry-run --out=docs/mac_gate_dry_run.json
```

Dry-run writes null FPS and no PNGs. It also validates the new `fill-child` argument contract and lists the 22 planned fill rows, without starting a child. It proves the tool’s plumbing, **not** the real Mac run. Real-renderer code paths stay unproven until a real Mac report exists. One run is a snapshot; heat and other apps can move the numbers.
