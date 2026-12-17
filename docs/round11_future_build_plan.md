# Round 11 — scratch-built rocket foundation (step 6)

Status: **GhostService shipped; PartDef / RocketDesign v2 / RocketAssembler / BuildRules / BuildCommands documented only.**

The brief says to do the small low-risk steps from research section 5 now and stop and document if the RocketDesign refactor risks breaking flight or save. The current flight path, save format and all Round 8/9 tests depend on the existing slot-id `RocketDesign` (`booster_engine`, `booster_tank`, `ship_engine`, `ship_tank`, `nose`, `fins`, `livery`) and on `RocketSpec` / `RocketMath` values derived from it. A forced instance-graph rewrite in this UI-feel round would risk the exact 30-part / 9-preset / trial-gate / save behaviour the brief says to keep. So only `GhostService` is implemented now, with the remaining design below.

## Shipped in Round 11

- `scripts/ghost_service.gd`
  - Pure planning helpers that are headless-testable and do not know whether a part came from a preset or from the palette:
    - `slot_for_category`, `stage_for_slot`, `parent_for_slot`
    - `next_free_slot`, `next_free_slot_after`, `next_slot_in_order`, `snap_slot`
    - `can_place`, `reason_for`, `ghost_state`, `first_valid_slot`, `plan_consecutive`
  - Visual `GhostOverlay` child under the builder stack preview `Ghost` node: alpha solar hologram using the pre-rendered part thumbnail, albedo alpha 0.45, emission/rim 0.6, shadows off, no physics, no collisions, no script processing; valid rim solar/phosphor, invalid rim alert; connector highlight and stage badge.
  - The builder's `preview_part`, `place_previewed_part`, `_advance_ghost_after_place` and card `Place` all go through `GhostService`.

## Planned split (future round, not built now)

### 1. PartDef per part

Extend the catalog rows (or wrap them in a `PartDef` resource) with:

- `id`, display name, category, scene path
- attach nodes: `[{id, tag, parent_id, transform}]` with tags such as `booster_bottom`, `booster_top`, `ship_root`, `fin_root`, `nose_tip`
- stats kept as the same source numbers used by `RocketMath` (mass, thrust, Isp, propellant, lengths)
- `thumbnail_path = "res://assets/ui/parts/<id>.png"` (already generated for all 30 design parts)
- mass and stage role (`booster`, `ship`, `payload`, `cosmetic`)

First step is data-only: add fields without changing `RocketSpec` or any RocketMath result. The 30 thumbnails, 9 presets and `stainless` alias stay.

### 2. RocketDesign v2 (pure serializable data)

- Shape: `{version: 2, design_name, instances: [{uid, part_id, parent_uid, attach_id, stage}]}`.
- Presets serialize to the same shape; `uid` is stable within a design.
- Keep `from_slot_dict()` / `to_slot_dict()` migration for saved `user://rockets.cfg` and `save.cfg` entries. Unknown ids skip calmly as today.
- Save tests must prove an old slot-id design loads to identical `RocketSpec` numbers before the builder is switched to instances.

### 3. RocketAssembler — one path

- `scripts/rocket_assembler.gd` builds the runtime tree and `RocketSpec` from `RocketDesign` instances only.
- Builder preview, ghost placement, part thumbnails (already offline PNG), flight vehicle scene and hangar preview all read that one assembler result instead of keeping a second scene-node copy in the UI.
- GhostService then takes `PartDef` attach tags / assembler nodes for snapping, not a fixed category table. Its public API and pure helpers can stay as the compatibility layer for slots.

### 4. BuildRules and BuildCommands

- `BuildRules` (pure): valid parent/attach pairs, stage count 1–4, total part and mass/thrust limits, trial locks, symmetry rules if ever added. Returns calm reasons (no exclamation marks).
- `BuildCommands`: `Place`, `Remove`, `Move`, `SetStage` commands operating on `RocketDesign` with `do` / `undo`; one undo stack in the builder, cleared on preset load/close. Undo/redo is cheap once designs are pure instances and is deferred until then.

### 5. Migration order and safety checks

1. Add `PartDef` fields and `RocketDesign` instance array plus serialization tests (no UI switch).
2. Add `RocketAssembler`; compare assembled `RocketSpec` against the slot path for all 9 presets × 30 parts and both payload settings (exact numbers).
3. Switch builder preview/ghost to the assembler; keep old slot API wrappers until tests pass.
4. Switch flight scene/spec loading and save migration last.
5. Only then add scratch-built UI (new part picker, free attach, undo/redo).

Stop condition for each step: if save migration or flight numbers differ, keep the old path and document instead of forcing it.

## Known Round 11 limits

- The stack builder still works on the existing 7 slot nodes behind `GhostService`; it does not place arbitrary parts at arbitrary attach nodes yet.
- `GhostOverlay` is a 2D pre-rendered visual on the stack preview (no extra 3D scene per card and no live SubViewport per part); it uses the same thumbnail art as the palette card.
- Part card stats are compact summaries from the catalog; they do not add new physics numbers.
