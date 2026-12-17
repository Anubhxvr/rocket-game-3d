SECTION 2 (from aether-design-v2.md in design chat 2951fd53, turn f7fa7e80)

## 2. Real clouds

### 2.1 What Godot 4.7 gives us (verified facts)
- Volumetric fog / FogVolume is Forward+ only. Not available on Mobile or Compatibility. So ray-marched fog volumes cannot ship on an iPhone build using the Mobile renderer, or on web.
- Sky shaders support a half-resolution sub-pass (use_half_res_pass, AT_HALF_RES_PASS), so a raymarched cloud layer can run at quarter pixel count; this works in Forward+ and Mobile, not Compatibility (Compatibility ignores the sub-pass).
- Sky shader clouds in the wild (Sky3D, Clay John's volumetric cloud demos): quarter-res sky raymarch saves the most performance; 3D noise instead of 2D costs about 0.5-1.5 ms extra on desktop; Clay's v2 renders the sky to a texture over 64 frames and is ~20x faster. Desktop numbers only; treat all phone numbers as estimates to measure.
- Rendering tiers: High on iPhone 17 should use the Mobile renderer (raster, tile-friendly, Metal); Mac can use Forward+ for High/Balanced; web export runs Compatibility (GL/WebGL). Clouds must work on all three renderers.

### 2.2 Options compared (chosen: E, hybrid B+D+A+shadow)
A. Sky shader raymarch: only as a thin cirrus/haze layer on High.
B. Layered cloud shells (2-3 planet-radius spheres, scrolling cloud textures, unshaded, alpha): Yes, Layer 1.
C. Ray-marched volumetric in a quad/FogVolume: Reject as default (Mobile heavy, no Compatibility).
D. Billboard cloud decks (pre-rendered puffs, MultiMesh quads, soft depth fade, sun tint): Yes, Layer 2.
E. Hybrid (B + D + A thin + ground shadow): Recommended.

### 2.3 CloudSystem (four parts)
One node CloudSystem owned by the flight scene and the agency exterior. Reads per-world config scripts/cloud_db.gd (data only) and camera altitude; enables/fades layers.

Layer 0 - high sky layer (High only). Small addition to the existing sky shader: 3-octave 2D fbm cirrus streaks + warm glow band around sun direction, evaluated in the half-res sub-pass; 1 texture (256^2 tileable noise, generated offline). Fades out above 25 km (sky becomes black space with stars; the shell takes over). Balanced: baked cirrus band in the sky gradient texture (no shader work). Low: none.

Layer 1 - orbital cloud shells (all tiers). Two concentric sphere meshes (64x32 segments, ~4k tris) at R x 1.010 (main deck) and R x 1.022 (high wispy deck) around the planet visual, cull_disabled, no depth write, unshaded spatial shader:
- Texture: assets/clouds/<world>_clouds_a.webp 1024x512 tiling (wraps in longitude; equirect UV). Generated offline: coverage mask from low-frequency noise shaped by world config, fbm detail, soft edges. _b.webp = detail/erosion at 512x256 (High only).
- Shading: lit = smoothstep(-0.15, 0.35, dot(N, sun_dir)); colour = mix(night_col, day_col, lit) + terminator tint mix(lit_col, #FF8A5A, terminator_band * 0.35); alpha = coverage x shell alpha x smoothstep(near_fade) so layer 1 fades in between 8 km and 35 km.
- Motion: longitude UV scroll ~0.0004 rad/s visual; two shells scroll at different rates for parallax.
- Visible on every world with clouds (2.4). Moon and Mercury: layer disabled.
- Draw calls: 2 High/Balanced, 1 Low.

Layer 2 - local cloud decks (all tiers). Per world, 1-3 decks at fixed altitudes. Each deck is one MultiMeshInstance3D of 28 camera-facing (Y-axis billboard, slight per-instance roll +/-12 deg) quads with one material: atlas of 4 puff variants (assets/clouds/puff_atlas.webp 1024x1024, RGBA, soft alpha, top-lit gradient baked in + alpha erosion), ALPHA_BLEND premultiplied, depth_draw_never, soft depth fade using hint_depth_texture (0.8 km fade near, 0.4 km fade against geometry), shadows_disabled.
- Placement: deck covers a 64 x 64 km tile; each sprite has position (seeded per deck), scale 2.5-7 km wide, 0.8-2.2 km tall, brightness, variant. Deck root follows round(camera.xz / 64 km) x 64 km; each sprite wraps modulo 64 km, infinite with no popping (sprite opacity fades in outer 4 km ring).
- Sun tint per frame: one global uniform cloud_sun_color + cloud_ambient set by world sun elevation.
- Fly-through: cloud_whiteout = clamp based on sprites within 2.5 km of camera along view direction. While > 0: soft white full-screen gradient overlay (alpha <= 0.55 High, 0.35 Balanced, 0.2 Low) and blend Environment.fog colour toward cloud white by up to 0.6 for 1.5 s. In front of camera, 6-10 rush streak quads (High only) pass in 0.4 s. On exit, clear in 0.8 s.
- Reentry: decks stay; existing reentry glow/plasma draws over them.
- Draw calls: 3 (one per deck) High/Balanced; Low merges all decks into 1 multimesh with 8 sprites each.

Layer 3 - ground shadow (High; Balanced simplified). One scrolling cloud-shadow mask (256^2, same coverage texture as layer 1, tiled) sampled inside terrain/ground material with world xz at cloud altitude projection: multiplies ground albedo by 1 - 0.22 x mask. Balanced: curved_ground.gd gets one slow-moving dark blob only near the pad. Low: none.

Cost summary and budgets (estimates, measure on real devices):
Layer / draw calls / iPhone High / Mac Balanced / Web Low:
L0 sky cirrus: 0 sky / 0.4-0.9 ms / 0.2-0.5 ms / 0
L1 shells (2/2/1): 2/2/1 / 0.3-0.5 ms / 0.2-0.35 ms / 0.3-0.7 ms
L2 decks (3x28 / 3x28 / 1x8): 3/3/1 / 0.9-2.4 ms / 0.7-1.7 ms / 0.4-0.9 ms
L3 ground shadow: 0 in shader / 0.05-0.1 ms / 0.05 ms / 0
Total added: 5/5/2 draw calls / 1.7-3.9 ms / 1.2-2.6 ms / 0.7-1.6 ms
Flight frame on iPhone 17 High must stay <= 12 ms GPU (16.6 ms frame, 60 fps with headroom). Stutter guard (rolling frame-time check -> step down one tier) must exist before clouds ship to iPhone. Only a real iPhone 17 and the Intel Air can prove these, with RenderingServer.get_rendering_info draw-call count, frame-time log and Godot GPU profiler in a stress scene.

### 2.4 Per-world cloud decks (data in cloud_db.gd)
World | L0 cirrus | L1 shells (coverage, colours) | L2 decks | Notes
Earth | Yes (thin) | 2, cov 0.55; day #F4F7FF, night #1A2233, terminator #FF9A6A | Cumulus 1.8 km (28, 2.5-7 km wide, 0.9-2.0 km tall), stratus 0.9 km (18 flat, wide), altocumulus 5.5 km (16 small, 14 High only) | Full stack, quality target
Mars | No | 1 wispy, cov 0.10, alpha 0.30, colour #EBD9C6 (CO2 ice) | 1 thin dust/ice haze deck at 18 km, 10 sprites, alpha 0.25 | Thin atmosphere: sparse
Venus | No | 2 opaque cream decks, cov 0.95 and 0.85, banded streaks #F3E4B4 / #D9B77A, scroll 0.0008 rad/s | 1 opaque orange deck at 48 km, 14 large sprites #E7C27F, alpha 0.8 | From space featureless cream globe; in-cloud whiteout is orange
Jupiter | No | 2 zonal band shells (zones/belts + Great Red Spot baked), cov 0.7 white ammonia streaks | 1 thin haze deck at entry floor, 8 sprites #E8D3B0 | Ground is cloud top; no L3 shadow
Saturn | No | 2 shells, pale gold bands + white storm ovals, low contrast | 1 thin haze deck, 6 sprites #E9D9B5 | Very calm look
Uranus | No | 1 shell, flat cyan #9FE3E6 with faint band lines, one small bright cloud | 0 | Mostly featureless
Neptune | No | 1 shell, deep blue #3E63C8 bands + one dark spot + 3 white cirrus streaks | 0 |
Moon, Mercury | No | None | None | Keep sky clean

IMPORTANT UPDATE from Section 9.1.3 (later design decision, 15:31): gas giant bands, the Great Red Spot and Neptune's dark spot live on the planet albedo in round 16b, NOT on cloud shells. cloud_db.gd rows for Venus, Jupiter, Saturn, Uranus and Neptune must hold only thin streaks/haze on their one L1 shell (alpha <= 0.35, 1 shell). Earth keeps 2 shells. So L1 shells: Earth 2; Venus 1 thin; Jupiter 1 thin; Saturn 1 thin; Uranus 1 thin; Neptune 1 thin; Mars 1 wispy; Moon/Mercury 0.

All cloud textures are produced by one offline script tools/render_cloud_textures.py (tileable value-noise fbm, deterministic seed per world, no external images) and encoded to WebP q85 by the existing tools/encode_ui_images.gd pattern. Target: <= 60 KB per 1024x512 cloud map, <= 90 KB puff atlas, total new cloud assets <= 600 KB.

### 2.5 Low tier degradation (explicit)
- L0 off. L1 one shell, base texture, no erosion, lit/terminator only. L2 single merged multimesh, 8 sprites per deck (Earth cumulus + stratus merged), half-res atlas, no soft depth texture (hard alpha fade by distance instead), no rush streaks, whiteout overlay flat alpha 0.2. L3 off. Clouds do not update sun uniform more than 2 Hz.
- Compatibility renderer (web Low): shells and decks use shader_type spatial with no screen/depth texture reads that fail on GLES3; gate soft-depth with #ifdef or render_mode check. Coder tests the web export directly.

### 2.6 What is provable headlessly vs device-only
Headless: cloud_db.gd schema complete for 9 worlds; tier -> layer enable table; asset files exist under size budget; shell mesh radii > planet radius; deck wrap function is continuous (no jump crossing 64 km boundary); whiteout 0 outside 2.5 km and <= cap; deterministic sprite layouts (seeded); shader files parse (--headless preload; catches syntax, not GPU compile); draw-call count of node graph (multimesh instances = 1 each); headless screenshots for shots where GPU renders.
Device-only: real frame time and overdraw on iPhone 17 High; look of lit/terminator shading; fly-through feel and timing; soft-depth artefacts; web export rendering on Safari; whether the sky sub-pass is visible/clean on iOS Metal; thermal throttling over a 3-minute flight.
END SECTION 2
