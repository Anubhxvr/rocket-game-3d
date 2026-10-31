# Flight audio and solar-system maps

`audio/launch_roar.wav` is adapted from NASA's **Discovery STS-131: Sound of Launch**, not a recording of this vehicle's engines. Original: https://www.nasa.gov/wp-content/uploads/2015/01/590189main_ringtone_131_launchNats.mp3, linked from https://www.nasa.gov/historical-sounds/ . Credit: NASA. NASA media-use guidelines: https://www.nasa.gov/nasa-brand-center/images-and-media/ . No NASA endorsement is implied.

Processing: decode to mono 22,050 Hz / signed 16-bit PCM; take seconds 3–18; remove DC/very-low-frequency content with a one-pole filter; crossfade the first/last 1.5 seconds; normalize peak to 0.78. Result: 13.5-second seamless loop. Throttle changes level and modest playback rate. This is cinematic monitoring audio, not a simulation of vacuum sound propagation or a specific methalox engine acoustic signature.

`audio/aero_buffet.wav` is original deterministic filtered-noise synthesis (seed 4801), nine-second crossfaded loop. No external audio source. Its amplitude follows dynamic pressure with a transonic enhancement. Startup, mute and shutdown behavior are controlled by `audio_manager.gd`.

All `planets/2k_*.jpg` and `planets/2k_saturn_ring_alpha.png` maps are by **Solar System Scope / INOVE**, downloaded from https://www.solarsystemscope.com/textures/ . License: [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). Maps are used without image edits; lighting, rotations, atmospheric shells and cloud compositing are applied at runtime. Source files are from `https://www.solarsystemscope.com/textures/download/` under the same filenames. Their maps combine NASA-based imagery with artistic color treatment and gap filling; they are not raw scientific mosaics.

`planets/orbital_elements.json` contains NASA/JPL Table 1 elements and rates for 1800–2050, from https://ssd.jpl.nasa.gov/planets/approx_pos.html . The Earth record represents the Earth–Moon barycenter. Planet/moon physical constants are rounded educational values; references: https://ssd.jpl.nasa.gov/planets/phys_par.html and https://ssd.jpl.nasa.gov/sats/phys_par/ . Major-moon paths use illustrative circular orbits; procedural satellite materials other than the Moon are original.

GitHub source research, pinned revisions, decisions and notices are retained under `docs/references/solar_upgrade/` and described in `docs/SOLAR_UPGRADE_REFERENCES.md`. No external engine-simulator, N-body, AGPL or GPL implementation is linked into the game.
