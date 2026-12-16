# Web build and hosting

## Public play link

- Preview (public, live, verified 16 December 2026, redeployed after round 2): https://starship-flight-simulation-zgstmn-preview.freebuff.site
- Production (not deployed yet, needs Anubhav's OK): https://starship-flight-simulation-zgstmn.freebuff.site
- Site id: `112d47c2-bede-4ce0-8ba8-7dac6ca1ade6` (Sites panel; do not put it in `.freebuff/project-id`).

The preview site was re-deployed on 16 December 2026 with all dream-round features (9 worlds, 12 missions, Rocket Builder, Mission Control, profile, touch controls), then again the same day after round 2 (launch block for TWR < 1.00 and the Jupiter mission profile retune).

## How the web build is made

The Linux Godot 4.7.2 binary and web export templates are in `/tmp/godot` and `~/.local/share/godot/export_templates/4.7.2.stable` (not in git). Export preset: `export_presets.cfg` (preset name `Web`, single-threaded templates, Compatibility renderer, excludes `tests/*`, `docs/*`, `build/*`, `site/*`). The preset's `html/head_include` adds a mobile viewport meta tag and a CSS "Rotate your phone" portrait hint.

```bash
# 1. Refresh the import cache and .uid/.import files first
/tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --editor --path . --quit
# 2. Export
mkdir -p build/web
/tmp/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --export-release "Web" build/web/index.html
```

Final export sizes (16 December 2026, round 2): `index.wasm` 39,514,754 bytes, `index.pck` 298,932 bytes, plus `index.html`, `index.js`, icons and the two audio worklets. `grep -c 'Rotate your phone' build/web/index.html` returns 1 (the head include landed in the export HTML). Run the editor import (`--headless --editor --path . --quit`) again after the export so the `.import` files for the PNGs in `build/web` and `build/site` are regenerated; they are tracked with the build.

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
