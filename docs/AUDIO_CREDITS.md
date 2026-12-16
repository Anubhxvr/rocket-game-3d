# Audio credits — Round 4 audio rebuild

All audio in `assets/audio/` is **original work made for Aether Space Program**. Every sample was synthesized offline by `tools/generate_audio.py` (Python 3.12, numpy 2.5.5, soundfile 0.14.0 / libsndfile) from pure math (sine oscillators, filtered noise, envelopes, additive synthesis). No third-party samples, recordings, music, sound libraries or downloaded speech are used. Regenerate with `python3 tools/generate_audio.py` and validate with `python3 tools/check_audio_assets.py`.

**Licence for every file:** original work for Aether Space Program, project-owned, no third-party licence or attribution required. Budget: 0 kr.

## Voice lines: comms-tone fallback (not TTS speech)

The brief allows "a short comms tone plus caption if clean voice cannot be made". This VM has no text-to-speech engine installed (`espeak`, `espeak-ng`, `flite`, `festival`, `pico2wave` are all absent), and we did not download third-party voice models or speech. So each of the 12 Voice-bus callout files is an original **radio comms tone sequence**: a short band-limited squelch click, then 1–5 distinct tone syllables (different pitches, counts and shapes per line), then a closing squelch. The game always shows the matching caption words ("THREE", "TWO", "ONE", "IGNITION", "LIFTOFF", "STAGE SEPARATION", "BOOSTER LANDED", "SHIP LANDED", "ORBIT REACHED", "DEORBIT BURN", "SUCCESS", "FAILURE") at the same time. Replacing them later with clean recorded or licensed speech only needs new files under the same names.

## Files

| File | Role | Duration | Format | Source | Licence |
|---|---|---:|---|---|---|
| `engine_low.wav` | Engine loop, low rumble layer (follows throttle at all altitudes) | 2.000 s | WAV PCM 16-bit, 48 kHz, stereo, loop forward | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `engine_mid.wav` | Engine loop, mid roar layer (throttle x ambient pressure) | 1.500 s | WAV PCM 16-bit, 48 kHz, stereo, loop forward | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `engine_high.wav` | Engine loop, high air layer (throttle x pressure, strongest near ground) | 1.000 s | WAV PCM 16-bit, 48 kHz, stereo, loop forward | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `music_title.ogg` | Music, title theme (looped) | 48.000 s | OGG Vorbis stereo, 48 kHz, loop | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `music_flight.ogg` | Music, flight theme (looped; Mission Control map reuses it in round 5) | 60.000 s | OGG Vorbis stereo, 48 kHz, loop | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `ui_tap.wav` | UI event ui.tap | 0.036 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `ui_toggle.wav` | UI event ui.toggle | 0.090 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `ui_back.wav` | UI event ui.back | 0.107 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `ui_deny.wav` | UI event ui.deny (blocked launch, refused action) | 0.240 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `warn_new.wav` | UI event warn.new (new top-priority warning) | 0.337 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `engine_ignite.wav` | Engine event engine.ignite | 0.460 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `engine_shutdown.wav` | Engine event engine.shutdown | 0.260 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `rcs_puff.wav` | SFX event rcs.puff (<= 150 ms) | 0.119 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `clamps_release.wav` | SFX event clamps.release | 0.460 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `stage_separate.wav` | SFX event stage.separate | 0.920 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `legs_deploy.wav` | SFX event legs.deploy | 0.560 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `touchdown_booster.wav` | SFX event touchdown.booster | 0.620 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `touchdown_ship.wav` | SFX event touchdown.ship | 0.620 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_countdown_3.wav` | Voice line "3" (caption: THREE) | 0.516 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_countdown_2.wav` | Voice line "2" (caption: TWO) | 0.371 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_countdown_1.wav` | Voice line "1" (caption: ONE) | 0.226 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_ignition.wav` | Voice line "Ignition" | 0.516 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_liftoff.wav` | Voice line "Liftoff" | 0.556 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_stage_separation.wav` | Voice line "Stage separation" | 0.641 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_booster_landed.wav` | Voice line "Booster landed" | 0.596 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_ship_landed.wav` | Voice line "Ship landed" | 0.596 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_orbit_reached.wav` | Voice line "Orbit reached" | 0.711 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_deorbit_burn.wav` | Voice line "Deorbit burn" | 0.606 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_success.wav` | Voice line "Success" | 0.791 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |
| `voice_failure.wav` | Voice line "Failure" | 0.686 s | WAV PCM 16-bit, 48 kHz, mono | Original, synthesized by `tools/generate_audio.py` (numpy/soundfile) — no third-party samples or speech | Original work for Aether Space Program, project-owned, no third-party licence required |

## Totals (measured by `tools/check_audio_assets.py`)

- Files: 30
- Total audio payload: 2.895 MB (3035291 bytes) — limit 12 MB (WAV 1.891 MB / 1982682 bytes + music 1.004 MB / 1052609 bytes)
- Music: 1.004 MB (1052609 bytes) — limit 4 MB
- `engine_shutdown.wav` is kept to 0.260 s so the Engine bus is silent within the 300 ms cut/landing/reset window after the loops fade out.
- Engine loop seams (last-to-first sample jump): 0.0000%% of full scale for all three loops; first/last samples tapered to zero on a zero crossing; DC offset < 0.00004.

## Music composition notes

- `music_title.ogg`: 48.0 s, 80 BPM, 16 bars, D minor → B♭ → F → C (4 bars each), soft detuned pad chords, gentle eighth-note arpeggio, sub pulse on beats 1 and 3, sparse high shimmer, very soft air swell. Starts and ends at a bar boundary with zero-crossing fades.
- `music_flight.ogg`: 60.0 s, 96 BPM, 24 bars, Dm/B♭/F/C with a final C→A cadence, driving eighth-note bass pulse, 16th-note arpeggio, light off-beat ticks, soft pulse thump, octave shimmer over the last four bars for a rise back into the loop.

## Engine loop notes

- `engine_low.wav` 2.0 s: 41/47.5/82/94.5/123/164 Hz rumble with low-passed periodic noise and a slow 0.5 Hz flutter. Stays on in vacuum and on airless worlds (Moon, Mercury).
- `engine_mid.wav` 1.5 s: 148/224/298/446/570 Hz roar with 95–470 Hz periodic noise and a 4 Hz flutter; scaled by throttle × ambient pressure ratio.
- `engine_high.wav` 1.0 s: 1.4–5.2 kHz airy crackle with 7/13/23 Hz flutter; scaled by throttle × pressure (strongest near the ground, gone in vacuum).

All three loops are exactly periodic (FFT-built band noise + integer-cycle tones), so no crossfade is needed at the loop point.
