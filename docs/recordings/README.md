# Round 4 audio preview mixes

These three 18 s OGG files are **offline preview mixes**, not gameplay or browser captures.
`tools/make_audio_previews.py` mixes the shipped original assets (`assets/audio/`) at the
event times measured in the full automatic Earth Coastal Flight / 01 run
(`docs/audio_results.json` → `mission.marks_ms`) with the round-4 bus trims and the
-0.3 dB limiter ceiling. Voice ducking, pitch drift and the exact throttle curve are
approximated.

| File | Content |
|---|---|
| `round4_launch_18s.ogg` | Countdown 3-2-1, ignition, liftoff, clamps release, engine ramp, flight music |
| `round4_staging_18s.ogg` | Engine cutoff, stage separation SFX + callout, ship engine relight |
| `round4_landing_18s.ogg` | Ship touchdown + callout, booster touchdown + callout, success callout |

No ffmpeg or screen/audio capture tool is installed in the VM, so real gameplay
recordings could not be made.
