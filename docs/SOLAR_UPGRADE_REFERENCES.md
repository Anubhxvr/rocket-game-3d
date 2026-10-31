# Audio, aerodynamic presentation and solar-system reference audit

31 October 2026. This upgrades the existing Godot 4.7.2 / Jolt / OpenGL game. The user chose an explorable solar-system atlas first. No seamless interplanetary rocket flight or curved-Earth mission rewrite is included.

## Applied to this upgrade

| Reference | Inspected revision / material | Result |
|---|---|---|
| [engine-sim](https://github.com/ange-yaghi/engine-sim) | `85f7c3b959a908ed5232ede4f1a4ac7eafe6b630`; `src/synthesizer.cpp`, README, MIT notice | Studied DC removal, filtered noise and audio processing. This is a piston-engine synthesizer, not a rocket recording library; no runtime/library copied. Replaced our tonal 0.8-second oscillator with an attributed NASA launch sample, long crossfade and restrained throttle pitch. |
| [GDQuest Godot Shaders](https://github.com/gdquest-demos/godot-shaders) | `05a3931acc85513b67b80b6e88671a596a3f9693`; `godot/Shaders/shockwave_3d.gdshader`, README and LICENSE | Studied bounded smoothstep envelopes. Independently wrote a lightweight Compatibility shader for condensation and refractive nose compression. Upstream code MIT, artwork CC BY 4.0; no upstream artwork used. |
| [threejs-solar-system](https://github.com/stiutin/threejs-solar-system) | `902d0379f2d6737c280af6408c8b66177056a971`; `src/main.js`, README, MIT | Reference for separating physical orbital data from compressed display distances, planet focus, surface maps, cloud shells and rings. Native Godot implementation uses independently expressed JPL equations and data. No Three.js dependency. |
| [Solar System Scope textures](https://www.solarsystemscope.com/textures/) | Primary texture catalog and CC BY 4.0 terms, downloaded 2K maps | Imported 14 maps: eight planets, Earth night/cloud layers, Sun, Moon, rings and Milky Way. Attribution in atlas and `assets/THIRD_PARTY.md`; provenance hashes in asset manifest. |
| [NASA historical sounds](https://www.nasa.gov/historical-sounds/) | Discovery STS-131 natural launch sound, official MP3 and NASA media guidance | 13.5-second mono exhaust loop; retained filename, source URL, processing and credits. Not presented as a Starship recording. |
| [JPL approximate positions](https://ssd.jpl.nasa.gov/planets/approx_pos.html) | Table 1 and algorithm, 1800–2050 | Advance all six elements with their century rates; solve Kepler's equation; rotate into the ecliptic; convert axes to Godot. Real AU values remain separate from display compression. UI stops at fit boundary. This is not Horizons precision or an integrated N-body simulation. |
| [NASA Glenn dynamic pressure](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/dynamic-pressure/) and [normal shock equations](https://www.grc.nasa.gov/www/k-12/airplane/normal.html) | q = ½ρv², perfect-gas normal-shock pressure ratio | Q drives buffet/shake/audio. Mach and density gate condensation/nose shells; gamma=1.4 normal-shock pressure diagnostic has an independent Mach-2 check (ratio 4.5). Visible condensation assumes moisture; no humidity, CFD or shock-capturing solver is claimed. Max Q is confirmed only after pressure falls, not at a preset Mach. |

## Additional physics and planet references

| Repository | Pinned revision / license | Concrete future use and decision |
|---|---|---|
| [ProceduralPlanetGodot](https://github.com/athillion/ProceduralPlanetGodot) | `850ea37428deb1d7c00669f892caa847cd3a0f88`, MIT; README/file layout inspected | Reference for sphere terrain and separated ocean/atmosphere effects. A renderer is not a solution for Earth-scale precision or colliders. Retain native OpenGL fallback; no imported addon or terrain-quality claim. |
| [Orbiter](https://github.com/orbitersim/orbiter) | `b0af20ab842334dd747237d3a8ca67e01a4b87d8`, MIT core; README/license inspected | Reference for future central gravity, orbital navigation and celestial frames. Windows simulator and separately licensed visual assets are not installed. Before flight integration: shared frame/datum, origin shifting for both stages/decks, insertion/deorbit regressions. |
| [Solar-XR](https://github.com/TU-Dublin-Computer-Science/Solar-XR) | `83a7c8fe07fd0964f8748c87c07ed2d4cfa886e4`, AGPL-3.0; Godot orbit prototype, README/license inspected | Examined orbit-parameter organization; no code/assets adopted into runtime. VR/hand tracking and copyleft integration do not suit this upgrade. |
| [REBOUND](https://github.com/hannorein/rebound) | `262a9cce102c69ca2cf7f3c6c1264e5e60002b7d`, GPL-3.0; README/license inspected | Strong future **offline** N-body reference: WHFast/IAS15, close-encounter integrators, energy and angular-momentum drift comparisons. Not installed or represented as part of current game physics. |
| [poliastro](https://github.com/poliastro/poliastro) | `21fd7719e89a7d22b4eac63141a60a7f1b01768c`, MIT; README/license inspected | Offline orbit propagation and transfer-design comparison candidate. Check archived project/dependency compatibility before use. No package installed, Lambert transfer or patched-conic flight claim. |
| [Celestia](https://github.com/CelestiaProject/Celestia) | `f90fa68f2cca23cf9024c362969d5de6c341f215`, GPL-2.0; README/license inspected | Reference for catalog-driven celestial exploration and surface-detail loading. No renderer/code/texture package copied; its data/assets have separate provenance requirements. |

Saved metadata, relevant source excerpts/full small reference files, README and license notices reside in `docs/references/solar_upgrade/`. Runtime code is native GDScript and shaders; downloaded runtime artwork/audio is explicitly attributed. The existing references in `GITHUB_REFERENCES.md` remain relevant.

## Delivered behavior and limits

- Better hull: smooth tangent-ogive nose, swept thermal flaps, weld bands, raceways, service ports, marking, three sea-level plus three vacuum engine bells. Cosmetics do not alter collision, mass or guidance.
- Flight effects: pressure-dependent low-frequency buffet, transonic vapor cone, supersonic nose refraction/compression shell, bounded camera shake, orange high-Q telemetry, and post-peak Max Q callout. Mesh/shader effects add no per-particle Python or CPU particle loops. New shader variants are prepared behind the launch cover.
- Atlas: Sun, eight surface-mapped planets, fourteen selectable major moons, Earth clouds/night lights, Saturn rings, instanced asteroid belt, overview, orbit/label switches, camera drag/zoom/picking, clock control and vacuum orbit-altitude calculator. Close-ups isolate the selected system. Solar time is independent of mission time. Closing restores previous pause/audio state.
- Orbits/sizes/moon distances are compressed separately for legibility; moon paths and most moon surfaces are illustrative. Axial tilts and rotation periods are educational approximations, not full IAU pole/rotation models. Belt is scenery, not simulated asteroid gravitation. No landing on other planets or seamless Earth-to-planet travel yet.
- Native captures are controlled presentation fixtures; headless numerical/flight checks are separate evidence. Performance and final validation are recorded in `WORK_STATUS.md`.
