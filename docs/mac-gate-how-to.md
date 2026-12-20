# Mac evidence gate — how to run it

Run this one line from the repository root on the Intel MacBook Air:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . --script tools/mac_gate.gd
```

It takes about **8 to 12 minutes**. Do not click the game window or the terminal while it runs. Keep the Mac plugged in and awake. No input is needed.

It works on a clean pull of `main`. It does not need a `build/` folder, the macOS export zip, any test-only asset, or any file that is not in git. It needs only Godot 4.7.2 and macOS. There is no network use and no cost.

## What you get

- `docs/mac_gate_<date>.json` — all raw numbers and a summary.
- `docs/screenshots/mac_gate_<date>_<time>/` — 33 PNG files, one folder for this run.
- A short summary in the terminal: slowest tier and moment, its FPS, and three likely causes.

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
- **Start to title** — launch to the first drawn title screen. **Title to playable** — title to the first drawn playable flight frame.
- **Settings** — the live scale, edge smoothing, glow, colour mode, cloud shells and engine plume level in that row.

Each row warms up for 3 seconds, then measures for 20 seconds. The tool turns off vertical sync and the Intel automatic scale drop during a row, keeps the window in front, and marks a row invalid if the window loses focus.

## Safety and limits

The run uses a clearly named temporary copy of the runtime project with its own separate user data folder. **It never touches your real saves or settings.** It deletes the copy after the run. If the copy fails or disk space is low, it stops with a clear line.

Every normal stage stops at 60 seconds. Every startup run stops at 90 seconds. A stage that overruns is killed, recorded, and the next stage runs. A whole-run guard stops new stages in time to finish inside 15 minutes.

The cloud cannot test a real Mac screen, Metal graphics, real GPU counters or screenshots. The cloud tests only the **dry-run**:

```sh
godot --headless --path . --script tools/mac_gate.gd -- --dry-run --out=docs/mac_gate_dry_run.json
```

Dry-run writes null FPS and no PNGs. It proves the tool’s plumbing, **not** the real Mac run. Real-renderer code paths stay unproven until a real Mac report exists. One run is a snapshot; heat and other apps can move the numbers.
