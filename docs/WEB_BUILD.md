# Web build and hosting

## Public play link

- Preview (public, live, verified 16 December 2026, redeployed after the round-2 brief / Aether Space Program): https://starship-flight-simulation-zgstmn-preview.freebuff.site
- Production (not deployed yet, needs Anubhav's OK): https://starship-flight-simulation-zgstmn.freebuff.site
- Site id: `112d47c2-bede-4ce0-8ba8-7dac6ca1ade6` (Sites panel; do not put it in `.freebuff/project-id`).

The preview site was re-deployed on 16 December 2026 with all dream-round features (9 worlds, 12 missions, Rocket Builder, Mission Control, profile, touch controls), then again the same day after round 2 (launch block for TWR < 1.00 and the Jupiter mission profile retune), after round 3 (speed, camera, visible gimbal, real staging/ascent), and after the round-2 brief (Aether Space Program: curved horizon, sky, themes, launch effects, quality tiers; requestId `r2-aether-preview-20261216-e`, 20:13 UTC).

## Round 4 (16 December 2026): audio rebuild

- Final local export: `index.pck` 3,850,824 bytes (md5 `d182c0b693dadcc2cc4dc299261ca44c`), `index.wasm.gz` 10,084,297 bytes, `index.html` 6,035 bytes (title `Aether Space Program`, `Rotate your phone` present), worklets unchanged. Copied to `build/site`.
- Preview deploy attempted once with `requestId: r4-audio-preview-20261216-a`: refused with `site_deployed_from_another_chat` — the live preview at https://starship-flight-simulation-zgstmn-preview.freebuff.site was last deployed from chat "GitHub Repo Code Visibility Question" (id `42422cf2-20dd-4e61-b28a-49ef83e3821d`). The tool requires `replaceChat` and Anubhav's explicit confirmation to replace that app; not done, so the public preview still serves the round-3 build (`index.pck` 707,968 bytes, md5 `3d186326345fde12bb26852ec227e893`). Production not deployed.
- Browser checks on the local preview server (`python3 site/local_test_server.py 3001`, cloud Chromium, 1280×720 and 844×390): silent before first input; title music after first key/tap (1 player); tab hide/show holds position and resumes without doubled loops (title 2.01 → 2.01 → 2.98 s; flight 5.96 → 5.96 → 6.93 s, engine layers 3 → 0 → 3); Pause Music -18.1 dB / Engine -80 dB / 0 layers; resume restores; R restart keeps 1 music player + 3 engine layers; mute and sliders work; settings persist across reload after an 8 s IndexedDB flush; 0 console errors (only WebGL ReadPixels warnings from screenshots). Screenshots in `docs/screenshots/round4/`.
- Web audio cost (1280×720, Low, 30 s launch after Launch): audio on 93 frames / 30,087 ms = 323.52 ms/frame (3.09 fps); all muted 90 frames / 30,113 ms = 334.59 ms/frame (2.99 fps); difference -11.07 ms/frame, below run noise — not measurable in the cloud browser.
- Web settings note: `user://settings.cfg` is saved via temp file + rename; IndexedDB sync is asynchronous in the cloud browser, so allow ~8 s after a change before reloading in tests.
- macOS export rebuilt for `round3_checks`: `build/macos/AetherSpaceProgram.zip` 63,091,117 bytes, sha256 `9aca4fe7f229c1e538665d3886ee8d1fe8842477af8bc83d7a5e63d3338bf7d1` (not tracked in git, same as round 3).

## Round 3 (16 December 2026): UI refresh, identity, Mac renderer, saves

- Final local export: `index.pck` 710,064 bytes (md5 `1c9b1344a77102245464990ea0d9dfdb`), `index.wasm.gz` 10,084,297 bytes, HTML title `Aether Space Program`, "Rotate your phone" head include present (1 match).
- Live preview currently serves the earlier round-3 UI build deployed at 21:39 UTC: `index.pck` 707,968 bytes (md5 `3d186326345fde12bb26852ec227e893`). Every deploy attempt after 21:40 UTC returned `sites_request_failed` / `environment_not_found` ("Sites is not enabled on this backend, or this site was not found"), although `sites list` still shows the preview environment published. The final rebuild (wrapped Low ground path with 2-octave cloud shell, Pro label width, render stats label, quality row descriptions) is in `build/site` and ready to deploy when the backend works.
- Web Low pass profiling at 1280×720 (cloud Chromium, one toggle at a time, 6 s rAF): baseline 279.84 ms/frame; sky off 192.77 (−87.07); ground off 155.96 (−123.88, dominant); clouds off 266.19 (−13.65); shadows off 269.47 (−10.37). Low now uses an analytic ground/sea/glint path with triangle waves and keeps the 2-octave cloud shell; Balanced and High keep the full ground shader.
- Browser checks on the live build: title at 1280×720 and 844×390; flight Simple HUD + hint, Pro HUD, Pause, Settings & More at 1280×720 and 844×390; flight and Pause at 844×390; 100 km and 200 km photo shots on web Low. Screenshots in `docs/screenshots/round3/`. No console errors (only WebGL ReadPixels warnings from screenshots).
- Web FPS on the live build: Low title 3.77 fps (265.44 ms/frame, 66 draws); Balanced title 3.27 fps (305.80 ms/frame, 90 draws); Low flight 8–9 fps at 844×390 (87 draws ascent, 70 pause); Low Pause 8 fps at 844×390, 3–4 fps at 1280×720. Cloud-browser WebGL fragment throughput is software-like; these are not laptop/phone predictions.
- macOS export: `export_presets.cfg` macOS universal preset (bundle `com.aetherspaceprogram.game`, version 0.3.0, `icon.icns`, Import ETC2 ASTC on, unsigned); `build/macos/AetherSpaceProgram.zip` 60,385,518 bytes, sha256 `0f744d5feb09f0a44bb71716fd473db1f73ad405cfc44e25598c4141ba1ca3e3`. Info.plist checked inside the zip. Finder/Dock icon screenshot not possible on Linux.

## How the web build is made

The Linux Godot 4.7.2 binary and web export templates are in `/tmp/godot` and `~/.local/share/godot/export_templates/4.7.2.stable` (not in git). Export preset: `export_presets.cfg` (preset name `Web`, single-threaded templates, Compatibility renderer, excludes `tests/*`, `docs/*`, `build/*`, `site/*`). The preset's `html/head_include` adds a mobile viewport meta tag and a CSS "Rotate your phone" portrait hint.

```bash
# 1. Refresh the import cache and .uid/.import files first
/tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --editor --path . --quit
# 2. Export
mkdir -p build/web
/tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --export-release "Web" build/web/index.html
```

Final export sizes (16 December 2026, round-2 brief / Aether Space Program): `index.wasm` 39,514,754 bytes, `index.pck` 385,824 bytes (md5 `f23d4fd1442a2c379fa8edb9ad89306d`), `index.wasm.gz` 10,084,297 bytes, plus `index.html` (title `Aether Space Program`), `index.js`, icons and the two audio worklets. `grep -c 'Rotate your phone' build/web/index.html` returns 1 (the head include landed in the export HTML). Run the editor import (`--headless --editor --path . --quit`) again after the export so the `.import` files for the PNGs in `build/web` and `build/site` are regenerated; they are tracked with the build.

## How the site is packed (25 MiB per file limit)

`build/site/` holds the upload copy. `index.wasm` (about 39.5 MB) is stored as `index.wasm.gz` (10,084,297 bytes). `site/worker.js` answers `/index.wasm` by fetching `/index.wasm.gz` from `env.ASSETS` and streaming it through `DecompressionStream("gzip")` with `Content-Type: application/wasm` and revalidation caching.

```bash
rm -rf build/site && mkdir -p build/site
cp build/web/index.html build/web/index.js build/web/index.pck build/web/index.png \
   build/web/index.icon.png build/web/index.apple-touch-icon.png \
   build/web/index.audio.worklet.js build/web/index.audio.position.worklet.js build/site/
gzip -9 -c build/web/index.wasm > build/site/index.wasm.gz
```

Local test server: `python3 site/local_test_server.py 3000` (serves `build/site`, gz path tested in the cloud browser through the chat preview hostname).

Deploy command uses the Sites tool with `manifestPath: site-manifest.json`, `environment: "preview"`, a fresh `requestId`, and the site id above. `site-manifest.json` points at `site/worker.js` and `build/site`.

## Verification on the live public URL (16 December 2026)

Round-2 brief / Aether Space Program (final build, cloud Chromium, 1024 x 693, fresh URLs, 16 December 2026):

- Title-screen FPS (wait 10.5 s + 2 s, 5 s rAF count): **Balanced 4.22 fps** (22 frames / 5,212 ms), **Low 4.63 fps** (24 frames / 5,181.1 ms); before this round (round-1 final build) Balanced was 8.08 fps. Title draw calls 85 Balanced / 64 Low; flight draw calls 97–146. The drop is the cost of the richer curved ground, sky, clouds and shadows on the cloud browser's software-like WebGL fragment path; the 50–60 fps laptop target is not verified there.
- Full Earth Coastal Flight / 01 mission flown in the browser (default Balanced): **FULL MISSION SUCCESS**, 387.9 s, XP +100, booster `SAFE_TOUCHDOWN` error 1.69 m / 61,214 kg, ship `SAFE_TOUCHDOWN` error 0.59 m / 219,081 kg; 0 console errors. Screenshots: `docs/web-r4-title.png`, `docs/web-r4-title-low.png`, `docs/web-r4-launch.png`, `docs/web-r4-liftoff.png`, `docs/web-r4-flight-1.png`, `docs/web-r4-flight-2.png`, `docs/web-r4-flight-3.png`, `docs/web-r4-results.png`; altitude shots in `docs/screenshots/round2/`.
- Not checked in the browser: High/Mobile tiers (need a Mac/iPhone), phone viewport on the final build, physical touch device.

Round 3 (fresh query `?r3=after&final=1`, cloud Chromium, 1024 x 693, 16 December 2026):

- Title-screen frame rate (cache cleared, wait 10.5 s + 2 s, 5 s rAF count): 6.29 fps before -> 8.08 fps after (default Balanced, shadows/MSAA off, 0.75 scale, full sky/sea, clouds). Low title measured 9.96 fps in a probe build. The cloud browser's WebGL fragment throughput is software-like (simple full-screen shader 60 fps; 24-iteration shader 12.65 fps), so 50-60 fps was not reached there.
- Title loaded with `Graphics: Balanced` default; Enter started the Earth mission; pause showed `FPS: 8` and `Graphics: Balanced`; ascent at T+01:11 was at 19.25 km / 641.7 m/s in the gravity turn; at T+02:15 the HUD showed `TRACKING: SHIP`, `SECO AND COAST`, 60.04 km, so the camera stayed on the ship after staging; V switched to the booster (`TRACKING: BOOSTER`, `COAST TO APOGEE`) and back. No console errors; only WebGL ReadPixels warnings from screenshots.
- Screenshots: `docs/web-r3-title-final.png`, `docs/web-r3-pause-final.png`, `docs/web-r3-flight-early.png`, `docs/web-r3-flight-mid.png`, `docs/web-r3-flight-staged.png`, `docs/web-r3-flight-booster-view.png`, `docs/web-r3-flight-ship-view.png`.
- Not checked in the browser: full landing flight (covered headless for all 12 missions), phone viewport, physical touch device.

Earlier rounds:

Cloud Chromium loaded the redeployed preview site fresh and checked:

- Title screen with the new UI (mission, world, rocket, TWR, XP, rank, completed count), no console errors at load.
- Mission Control with the 9-world map, mission cards, planet facts, build/launch buttons.
- Rocket Builder with parts list, stats, warnings, presets, 2D preview and Save/Use/Close.
- Selecting Jupiter shows the red warning `TWR 0.63 — this rocket cannot lift off here. Build a stronger rocket.`
- Selecting Jupiter Cloud Deck, then reloading the page, restores mission, world, rocket and planet theme (profile in browser storage).
- Launching runs the mission with the touch-control overlay visible on the HUD.
- 844 × 390 phone-landscape viewport renders the title and results screens cleanly.

- Round 2 (`?v=6`, 1280 x 720): Mission Control with Jupiter + Coastal Standard shows the red `Launch blocked: ...` message after pressing LAUNCH SELECTED MISSION and stays open; back on the title, Start Mission stays on the title and shows the same message; no console errors (only WebGL ReadPixels warnings from screenshots).

Screenshots: dream round `docs/web-dream-title.png`, `docs/web-dream-mc.png`, `docs/web-dream-builder.png`, `docs/web-dream-jupiter.png`, `docs/web-dream-restored.png`, `docs/web-dream-launch.png`, `docs/web-dream-phone-title.png`, `docs/web-dream-phone-results.png`; round 2 `docs/web-round2-title.png`, `docs/web-round2-mc.png`, `docs/web-round2-mc-blocked.png`, `docs/web-round2-title-blocked.png`.

Not verified: touch input on a physical phone, phone frame rate, the portrait hint on a real device, and production deployment.

## Notes learned the hard way

- Do not rely on a manual `Content-Encoding: gzip` header from a Worker; Cloudflare drops it. Decompress in the Worker.
- A bad cached `/index.wasm` (from an earlier `max-age=3600` response) stuck in the browser cache. The worker now uses `max-age=0, must-revalidate` for the wasm.
- The chat preview hostname (`*.agent37.app` / `*.freebuff.site` preview) needs the signed-in cloud browser; the Sites URL is public and works on a phone.
- Load a fresh query string (`?v=5`) when checking a redeploy so the page and pck are not taken from cache.
