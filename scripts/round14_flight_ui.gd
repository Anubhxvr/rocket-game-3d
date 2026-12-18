extends RefCounted
## Round 14 flight side: HUD instrument layer (throttle ring, altitude tape,
## engine heat module, delta-v bar, phase chip, stage pucks, attitude indicator,
## event toast, contact flash hook) and the Map layer (large orbit diagram,
## data card, warp pills, legend, scale bar). Tokens only; no hex literals.

const OrbitMathScript = preload("res://scripts/orbit_math.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const TimeWarpScript = preload("res://scripts/time_warp.gd")
const UiDepthScript = preload("res://scripts/ui_depth.gd")
const PlanetPreviewScript = preload("res://scripts/planet_preview.gd")
const PlanetPortraitBadgeScript = preload("res://scripts/planet_portrait_badge.gd")
const PlanetDBScript = preload("res://scripts/planet_db.gd")

const HEAT_MAX_K := 1200.0
const HEAT_HOT_K := 800.0
const HEAT_OVER_K := 1000.0
const HEAT_CRIT_K := 1150.0
const CONTACT_FLASH_PEAK := 0.35
const CONTACT_FLASH_MS := 140.0
const TOAST_SECONDS := 2.4
const TOAST_SLIDE_PX := 16.0
const PHASE_FADE_S := 0.18
const TAPE_HZ := 8.0
const TAPE_W := 44.0
const TAPE_H := 120.0
const RING_PX := 72.0
const ATTITUDE_PX := 56.0
const EVENT_TOASTS := {
	"max_q": {"title": "MAX-Q", "icon": "warn", "state": "warning"},
	"stage_separation": {"title": "STAGE SEPARATION", "icon": "decouple", "state": "open"},
	"orbit_reached": {"title": "ORBIT REACHED", "icon": "orbit", "state": "done"},
}

static func create_hud_overlay(hud_ref) -> Control:
	var o = HudRound14.new()
	o.hud = hud_ref
	o.name = "R14HudOverlay"
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return o

static func create_map_overlay(map_ref) -> Control:
	var o = MapRound14.new()
	o.map = map_ref
	o.name = "R14MapOverlay"
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return o

static func heat_state_word(k: float, explicit_state: String = "") -> String:
	var up := explicit_state.to_upper()
	if up in ["NOMINAL", "HOT", "OVERHEAT", "CRITICAL"]:
		return up
	if k >= HEAT_CRIT_K:
		return "CRITICAL"
	if k >= HEAT_OVER_K:
		return "OVERHEAT"
	if k >= HEAT_HOT_K:
		return "HOT"
	return "NOMINAL"

static func heat_color_for(k: float) -> Color:
	if k >= HEAT_OVER_K:
		return UITokens.ALERT
	if k >= HEAT_HOT_K:
		return UITokens.CAUTION
	return UITokens.PHOSPHOR

# ============================================================ altitude tape

class AltTape extends Control:
	var altitude_m: float = 0.0
	var display_m: float = 0.0
	var tap_count: int = 0
	var update_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(44.0, 120.0)
		size = custom_minimum_size
	func set_altitude(m: float, smooth: bool = true) -> void:
		altitude_m = maxf(0.0, m)
		update_count += 1
		if smooth and not UITokens.is_reduced_motion() and is_inside_tree():
			display_m = lerpf(display_m, altitude_m, 0.35 if absf(altitude_m - display_m) > 20.0 else 0.5)
		else:
			display_m = altitude_m
		queue_redraw()
	func _draw() -> void:
		tap_count += 1
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 8, 1), r)
		# Ticks every 100 m; labels every 500 m.
		var cy := size.y * 0.5
		var px_per_m := 0.06
		var base_100 := int(floor(display_m / 100.0)) * 100
		for off in range(-2, 3):
			var mark := base_100 + off * 100
			if mark < 0:
				continue
			var y := cy - (float(mark) - display_m) * px_per_m
			if y < 4.0 or y > size.y - 4.0:
				continue
			var major := mark % 500 == 0
			var x0 := 4.0 if major else 8.0
			draw_line(Vector2(x0, y), Vector2(16.0, y), UITokens.SAND if major else UITokens.HAIRLINE, 1.0, true)
		# Centre box: mono value + unit.
		var box_r := Rect2(4.0, cy - 15.0, size.x - 8.0, 30.0)
		draw_style_box(UITokens.box(UITokens.PANEL_BASE, UITokens.SOLAR, 5, 1), box_r)
		var val_txt: String
		var unit_txt: String
		if display_m >= 1000.0:
			val_txt = "%.1f" % (display_m / 1000.0)
			unit_txt = "km"
		else:
			val_txt = "%d" % int(round(display_m))
			unit_txt = "m"
		var f := UITokens.mono_font(UITokens.WEIGHT_SEMIBOLD)
		var fs := 12
		var w := f.get_string_size(val_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(box_r.position.x + 4.0, cy + 2.0), val_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITokens.IVORY)
		UITokens.draw_text(self, Vector2(box_r.position.x + 5.0 + w, cy + 2.0), unit_txt, "micro", UITokens.MUTED)
		UITokens.draw_text(self, Vector2(0.0, cy + 22.0), "ALT", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	func estimated_draw_calls() -> int:
		return 2

# ============================================================ attitude indicator

class AttitudeIndicator extends Control:
	var tilt_roll_deg: float = 0.0
	var tilt_pitch_deg: float = 0.0
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(56.0, 56.0)
		size = custom_minimum_size
	func set_tilt(roll_deg: float, pitch_deg: float) -> void:
		tilt_roll_deg = roll_deg
		tilt_pitch_deg = pitch_deg
		queue_redraw()
	func _draw() -> void:
		draw_count += 1
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2.0
		draw_circle(c, r, UITokens.PANEL_INSET)
		draw_arc(c, r, 0.0, TAU, 28, UITokens.HAIRLINE, 1.0, true)
		var rot := deg_to_rad(clampf(tilt_roll_deg, -60.0, 60.0))
		var pitch_off := clampf(tilt_pitch_deg, -45.0, 45.0) * 0.25
		var dir := Vector2(cos(rot), sin(rot))
		draw_line(c + dir * (r - 4.0) + Vector2(0, pitch_off), c - dir * (r - 4.0) + Vector2(0, pitch_off), UITokens.ICE, 1.6, true)
		# Prograde marker (centre chevron) and retrograde marker (opposite).
		draw_arc(c, 3.0, 0.0, TAU, 12, UITokens.PHOSPHOR, 1.4, true)
		draw_circle(c - dir * (r * 0.55), 2.2, UITokens.SOLAR)
		draw_line(c - Vector2(0, 8.0), c - Vector2(0, 12.0), UITokens.SAND, 1.0, true)
	func estimated_draw_calls() -> int:
		return 2

# ============================================================ HUD overlay

class HudRound14 extends Control:
	var hud = null
	var tier: int = -1
	var phone: bool = false
	var compact: bool = false
	var simple_compact: bool = false
	var reduced: bool = false
	var throttle_ring: KitRingGauge = null
	var dv_bar: KitBarGauge = null
	var heat_bar: KitBarGauge = null
	var puck_active: KitStagePuck = null
	var puck_next: KitStagePuck = null
	var badge: KitPlanetBadge = null
	var sparkline: KitSparkline = null
	var alt_tape: AltTape = null
	var attitude: AttitudeIndicator = null
	var draw_count: int = 0
	# telemetry sample (also filled by hud_controller)
	var throttle_ratio: float = 0.0
	var throttle_pct: int = 0
	var altitude_m: float = 0.0
	var vs_mps: float = 0.0
	var dv_mps: float = 0.0
	var dv_max_mps: float = 0.0
	var fuel_ratio: float = 1.0
	var phase_text: String = "PRE-LAUNCH"
	var phase_prev: String = ""
	var phase_fade: float = 1.0
	var phase_changes: int = 0
	var time_seconds: float = 0.0
	var planet_id: String = "earth"
	var stage_active: int = 1
	var stage_total: int = 2
	var roll_deg: float = 0.0
	var pitch_deg: float = 0.0
	var _tape_accum: float = 0.0
	var _tape_hz_seen: int = 0
	var _last_tape_tick: float = 0.0
	# engine heat (hidden by default; hook for round 18 physics)
	var engine_heat_k: float = 0.0
	var engine_heat_word: String = "NOMINAL"
	var engine_heat_visible: bool = false
	var engine_heat_updates: int = 0
	# event toast
	var toast_kind: String = ""
	var toast_timer: float = 0.0
	var toast_count: int = 0
	var toast_alpha: float = 0.0
	var toast_slide: float = 0.0
	# contact flash hook (no trigger yet; round 17 calls it)
	var flash_active: bool = false
	var flash_amber: bool = false
	var flash_alpha: float = 0.0
	var flash_elapsed: float = 0.0
	var contact_flash_count: int = 0
	# visible flags for tests
	var shows_attitude: bool = false
	var shows_sparkline: bool = false
	var shows_tape: bool = true
	var uses_fonts_ok: bool = true

	func _init() -> void:
		tier = int(QualityTier.current_tier)
		throttle_ring = KitRingGauge.new(RING_PX, UITokens.SOLAR)
		throttle_ring.name = "R14ThrottleRing"
		add_child(throttle_ring)
		dv_bar = KitBarGauge.new(0.0, UITokens.PHOSPHOR, "")
		dv_bar.name = "R14DeltaVBar"
		add_child(dv_bar)
		heat_bar = KitBarGauge.new(0.0, UITokens.PHOSPHOR, "")
		heat_bar.name = "R14HeatBar"
		heat_bar.thresholds = [HEAT_HOT_K / HEAT_MAX_K, HEAT_OVER_K / HEAT_MAX_K]
		heat_bar.show_value = false
		heat_bar.visible = false
		add_child(heat_bar)
		puck_active = KitStagePuck.new(1, true, false)
		puck_active.name = "R14StageActive"
		add_child(puck_active)
		puck_next = KitStagePuck.new(2, false, false)
		puck_next.name = "R14StageNext"
		add_child(puck_next)
		badge = KitPlanetBadge.new("earth", 20.0, false)
		badge.name = "R14PhaseBadge"
		add_child(badge)
		sparkline = KitSparkline.new()
		sparkline.name = "R14Sparkline"
		sparkline.visible = false
		add_child(sparkline)
		alt_tape = AltTape.new()
		alt_tape.name = "R14AltTape"
		add_child(alt_tape)
		attitude = AttitudeIndicator.new()
		attitude.name = "R14Attitude"
		add_child(attitude)
		refresh_flags()

	func _heat_color(k: float) -> Color:
		if k >= HEAT_OVER_K:
			return UITokens.ALERT
		if k >= HEAT_HOT_K:
			return UITokens.CAUTION
		return UITokens.PHOSPHOR

	func _heat_word(k: float, explicit_state: String = "") -> String:
		var up := explicit_state.to_upper()
		if up in ["NOMINAL", "HOT", "OVERHEAT", "CRITICAL"]:
			return up
		if k >= HEAT_CRIT_K:
			return "CRITICAL"
		if k >= HEAT_OVER_K:
			return "OVERHEAT"
		if k >= HEAT_HOT_K:
			return "HOT"
		return "NOMINAL"

	func refresh_flags() -> void:
		reduced = UITokens.is_reduced_motion()
		sparkline.set_meta("tier_ok", true)
		var flags := UITokens.tier_flags(tier)
		shows_sparkline = bool(flags.get("sparkline", false)) and tier == QualityTier.Tier.HIGH
		shows_attitude = tier == QualityTier.Tier.HIGH
		sparkline.visible = shows_sparkline
		attitude.visible = shows_attitude
		shows_tape = true
		alt_tape.visible = shows_tape
		queue_redraw()

	func apply_tier(p_tier: int) -> void:
		tier = int(p_tier)
		refresh_flags()
		apply_layout(size, phone)

	func apply_layout(vp: Vector2, is_phone: bool) -> void:
		phone = is_phone
		compact = vp.x <= 900.0 or vp.y <= 480.0
		var w := maxf(320.0, vp.x)
		var h := maxf(200.0, vp.y)
		var bottom_y := h - 12.0
		# Simple + compact shows only the simple HUD: keep the nodes laid out
		# (tests and layout read them) but draw nothing and zero their alpha.
		simple_compact = compact and hud != null and str(hud.get("hud_mode")) != "pro"
		# Desktop: clear the ControlsBar strip (top y = h - 124); phone: bottom-left.
		var ring_x := 16.0 if not phone else maxf(62.0, w * 0.18)
		var ring_y := maxf(8.0, bottom_y - 116.0) if phone else maxf(8.0, h - 242.0)
		throttle_ring.position = Vector2(ring_x, ring_y)
		throttle_ring.custom_minimum_size = Vector2(RING_PX, RING_PX + 16.0)
		throttle_ring.size = Vector2(RING_PX, RING_PX + 16.0)
		# Engine heat under the throttle ring.
		heat_bar.position = Vector2(ring_x, minf(h - 24.0, ring_y + RING_PX + 32.0))
		heat_bar.size = Vector2(96.0, 12.0)
		# Delta-v bar next to the throttle ring.
		var dv_x := ring_x + RING_PX + 14.0
		dv_bar.position = Vector2(dv_x, ring_y + RING_PX - 16.0)
		dv_bar.size = Vector2(110.0, 10.0)
		# Stage pucks + STAGE label near the throttle cluster.
		puck_active.set_phone(phone)
		puck_next.set_phone(phone)
		var px := ring_x + 4.0
		var py := ring_y - 44.0
		puck_active.position = Vector2(px, py)
		puck_next.position = Vector2(px + puck_active.tap_size() + 6.0, py + 6.0)
		# Altitude tape right of centre.
		var tape_x := minf(w - TAPE_W - 16.0, w * 0.5 + 36.0)
		alt_tape.position = Vector2(tape_x, maxf(8.0, (h - TAPE_H) * 0.5))
		alt_tape.size = Vector2(TAPE_W, TAPE_H)
		# Attitude indicator right of the tape (High only).
		attitude.position = Vector2(minf(w - ATTITUDE_PX - 16.0, alt_tape.position.x + TAPE_W + 8.0), alt_tape.position.y + 8.0)
		attitude.size = Vector2(ATTITUDE_PX, ATTITUDE_PX)
		# Sparkline above the tape on High.
		sparkline.position = Vector2(alt_tape.position.x - 14.0, maxf(4.0, alt_tape.position.y - 28.0))
		badge.position = Vector2(w * 0.5 - 56.0, 10.0)
		badge.size = Vector2(20.0, 20.0)
		# One planet badge only: the phase chip draws its own.
		badge.visible = false
		for c in [throttle_ring, dv_bar, heat_bar, puck_active, puck_next, alt_tape, attitude, sparkline, badge]:
			if c != null and is_instance_valid(c):
				(c as CanvasItem).modulate.a = 0.0 if simple_compact else 1.0
		queue_redraw()

	func update_telemetry_sample(sample: Dictionary, delta: float = 0.016) -> void:
		if sample.has("throttle"):
			throttle_ratio = clampf(float(sample.get("throttle", 0.0)), 0.0, 1.0)
			throttle_pct = int(round(throttle_ratio * 100.0))
			throttle_ring.set_value(throttle_ratio * 100.0)
			throttle_ring.caption = "THROTTLE %d %%" % throttle_pct
		if sample.has("alt_m"):
			altitude_m = maxf(0.0, float(sample.get("alt_m", 0.0)))
			_tape_accum += delta
			var min_step := 1.0 / TAPE_HZ
			if _tape_accum >= min_step - 0.0001:
				_tape_accum = 0.0
				_tape_hz_seen += 1
				_last_tape_tick += delta
				alt_tape.set_altitude(altitude_m, shows_tape and not compact)
		if sample.has("vs_mps"):
			vs_mps = float(sample.get("vs_mps", 0.0))
		if sample.has("dv_mps"):
			dv_mps = maxf(0.0, float(sample.get("dv_mps", 0.0)))
			if sample.has("dv_max_mps"):
				dv_max_mps = maxf(1.0, float(sample.get("dv_max_mps", maxf(dv_mps, 1.0))))
			elif dv_max_mps <= 0.0:
				dv_max_mps = maxf(dv_mps, 1.0)
			dv_bar.set_ratio(clampf(dv_mps / dv_max_mps, 0.0, 1.0), true, false)
			dv_bar.value_text = "%d m/s" % int(round(dv_mps))
		if sample.has("fuel_ratio"):
			fuel_ratio = clampf(float(sample.get("fuel_ratio", 1.0)), 0.0, 1.0)
		if sample.has("planet_id"):
			var np := str(sample.get("planet_id", "earth"))
			if np != planet_id:
				planet_id = np
				badge.set_planet(np)
		if sample.has("stage"):
			stage_active = int(sample.get("stage", 1))
		if sample.has("stage_total"):
			stage_total = int(sample.get("stage_total", 2))
			set_stage(stage_active, stage_total)
		if sample.has("roll_deg"):
			roll_deg = float(sample.get("roll_deg", 0.0))
		if sample.has("pitch_deg"):
			pitch_deg = float(sample.get("pitch_deg", 0.0))
		if shows_attitude:
			attitude.set_tilt(roll_deg, pitch_deg)
		if sample.has("time_s"):
			time_seconds = maxf(0.0, float(sample.get("time_s", 0.0)))
		if sample.has("phase"):
			set_phase(str(sample.get("phase", "ASCENT")))
		if shows_sparkline and sample.has("speed_mps"):
			sparkline.push_sample(float(sample.get("speed_mps", 0.0)), int(Time.get_ticks_msec()))
		advance_timers(delta)

	func set_phase(next_text: String) -> void:
		var up := next_text.to_upper()
		if up != phase_text:
			phase_prev = phase_text
			phase_text = up
			phase_changes += 1
			if reduced or not is_inside_tree():
				phase_fade = 1.0
			else:
				phase_fade = 0.0
		queue_redraw()

	func set_stage(active_stage: int, total: int) -> void:
		stage_active = active_stage
		stage_total = total
		puck_active.set_stage(active_stage, true)
		var has_next := active_stage < total
		puck_next.visible = has_next
		if has_next:
			puck_next.set_stage(active_stage + 1, false)
		queue_redraw()

	func push_toast(kind: String) -> bool:
		if not EVENT_TOASTS.has(kind):
			return false
		if tier == QualityTier.Tier.LOW and kind != "max_q":
			return false
		toast_kind = kind
		toast_timer = TOAST_SECONDS
		toast_count += 1
		toast_alpha = 1.0
		toast_slide = 0.0 if reduced else TOAST_SLIDE_PX
		queue_redraw()
		return true

	func toast_title() -> String:
		if EVENT_TOASTS.has(toast_kind):
			return str((EVENT_TOASTS[toast_kind] as Dictionary).get("title", ""))
		return ""

	func set_engine_heat(k: float, state: String = "") -> void:
		engine_heat_k = clampf(k, 0.0, HEAT_MAX_K)
		engine_heat_word = _heat_word(k, state)
		engine_heat_visible = true
		engine_heat_updates += 1
		heat_bar.visible = true
		var col: Color = _heat_color(k)
		heat_bar.set_color(col)
		heat_bar.set_ratio(clampf(k / HEAT_MAX_K, 0.0, 1.0), true, false)
		heat_bar.value_text = "%d K" % int(round(k))
		queue_redraw()

	func hide_engine_heat() -> void:
		engine_heat_visible = false
		heat_bar.visible = false
		queue_redraw()

	func trigger_contact_flash(amber: bool = false) -> void:
		flash_amber = amber
		flash_active = true
		flash_elapsed = 0.0
		flash_alpha = 0.0
		contact_flash_count += 1
		queue_redraw()

	func advance_timers(delta: float) -> void:
		if phase_fade < 1.0:
			phase_fade = 1.0 if reduced else minf(1.0, phase_fade + delta / PHASE_FADE_S)
			queue_redraw()
		if toast_timer > 0.0:
			toast_timer = maxf(0.0, toast_timer - delta)
			var live := clampf((TOAST_SECONDS - toast_timer) / 0.18, 0.0, 1.0)
			toast_slide = 0.0 if reduced else TOAST_SLIDE_PX * (1.0 - live)
			toast_alpha = clampf(toast_timer / 0.3, 0.0, 1.0) if toast_timer < 0.3 else 1.0
			if toast_timer <= 0.0:
				toast_kind = ""
			queue_redraw()
		if flash_active:
			flash_elapsed += delta
			var dur := float(CONTACT_FLASH_MS) / 1000.0
			var t := clampf(flash_elapsed / maxf(0.001, dur), 0.0, 1.0)
			flash_alpha = CONTACT_FLASH_PEAK * (t / 0.4) if t < 0.4 else CONTACT_FLASH_PEAK * (1.0 - (t - 0.4) / 0.6)
			if t >= 1.0:
				flash_active = false
				flash_alpha = 0.0
			queue_redraw()

	func _fmt_phase_time(s: float) -> String:
		var total := int(maxf(0.0, s))
		return "T+%02d:%02d" % [total / 60, total % 60]

	func _draw() -> void:
		draw_count += 1
		# Contact flash overlay: white or amber full-screen, 0 -> 0.35 -> 0.
		if flash_alpha > 0.001:
			var fc := UITokens.SOLAR if flash_amber else UITokens.IVORY
			draw_rect(Rect2(Vector2.ZERO, size), Color(fc.r, fc.g, fc.b, flash_alpha), true)
		if simple_compact:
			return
		# Throttle caption/value handled by the ring gauge; draw the fuel bar (kept on Low).
		var ring := throttle_ring
		if ring != null:
			var fy := ring.position.y + ring.size.y + 2.0
			var fw := RING_PX
			var fr := Rect2(ring.position.x, fy, fw, 6.0)
			draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 3, 1), fr)
			var fill_w := maxf(0.0, (fw - 2.0) * fuel_ratio)
			if fill_w > 0.5:
				var fcol := UITokens.ALERT if fuel_ratio < 0.15 else (UITokens.CAUTION if fuel_ratio < 0.30 else UITokens.ICE)
				draw_rect(Rect2(fr.position.x + 1.0, fr.position.y + 1.0, fill_w, 4.0), fcol, true)
			UITokens.draw_text(self, Vector2(ring.position.x, fr.position.y + 18.0), "FUEL %d%%" % int(round(fuel_ratio * 100.0)), "micro", UITokens.SAND)
		# Round 14d: Simple says "Speed change left"; Advanced says "Ship dv".
		UITokens.draw_text(self, Vector2(dv_bar.position.x, dv_bar.position.y - 4.0), UiDepthScript.label("speed_change_left"), "micro", UITokens.SAND)
		# Stage label above pucks.
		UITokens.draw_text(self, Vector2(puck_active.position.x, puck_active.position.y - 6.0), "STAGE %d/%d" % [stage_active, stage_total], "micro", UITokens.SAND)
		# Engine heat module (numeric K + state word + heat icon), visible only when hook sets a value.
		if engine_heat_visible:
			var hx := heat_bar.position.x
			var hy := heat_bar.position.y
			var hcol: Color = _heat_color(engine_heat_k)
			KitIcon.draw_glyph(self, "heat", Rect2(hx, hy - 16.0, 14.0, 14.0), hcol, 1.6)
			UITokens.draw_text(self, Vector2(hx + 18.0, hy - 5.0), "%d K · %s" % [int(round(engine_heat_k)), engine_heat_word], "micro", hcol)
		# Phase chip top-centre with 20 px planet badge + 180 ms crossfade on change.
		var chip_w := 196.0
		var chip_x := (size.x - chip_w) * 0.5
		if compact:
			chip_x = maxf(chip_x, 370.0)
		var chip_r := Rect2(chip_x, 56.0, chip_w, 28.0)
		draw_style_box(UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1), chip_r)
		var cy := chip_r.position.y + chip_r.size.y * 0.5
		KitPlanetBadge.draw_badge(self, planet_id, Rect2(chip_r.position.x + 6.0, cy - 10.0, 20.0, 20.0))
		var txt := "%s · %s" % [phase_text, _fmt_phase_time(time_seconds)]
		if phase_fade < 1.0 and phase_prev != "":
			var old_txt := "%s · %s" % [phase_prev, _fmt_phase_time(time_seconds)]
			UITokens.draw_text(self, Vector2(chip_r.position.x + 32.0, cy + 4.0), old_txt, "micro", Color(UITokens.IVORY.r, UITokens.IVORY.g, UITokens.IVORY.b, 1.0 - phase_fade))
			UITokens.draw_text(self, Vector2(chip_r.position.x + 32.0, cy + 4.0), txt, "micro", Color(UITokens.IVORY.r, UITokens.IVORY.g, UITokens.IVORY.b, phase_fade))
		else:
			UITokens.draw_text(self, Vector2(chip_r.position.x + 32.0, cy + 4.0), txt, "micro", UITokens.IVORY)
		# Event toast top-right, max 1, 2.4 s, slide down 16 px.
		if toast_kind != "" and toast_alpha > 0.01 and EVENT_TOASTS.has(toast_kind):
			var td: Dictionary = EVENT_TOASTS[toast_kind]
			var tw := 176.0
			var tr := Rect2(size.x - tw - 12.0, 56.0 + toast_slide, tw, 34.0)
			draw_style_box(UITokens.box(UITokens.PANEL_RAISED, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1), tr)
			var accent := UITokens.state_accent(str(td.get("state", "warning")))
			draw_rect(Rect2(tr.position.x + 1.0, tr.position.y + 6.0, UITokens.ACCENT_BAR_W, tr.size.y - 12.0), accent, true)
			KitIcon.draw_glyph(self, str(td.get("icon", "warn")), Rect2(tr.position.x + 10.0, tr.position.y + 7.0, 20.0, 20.0), accent, 1.8)
			UITokens.draw_text(self, Vector2(tr.position.x + 36.0, tr.position.y + 21.0), str(td.get("title", "")), "label", UITokens.IVORY, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)

	func estimated_draw_calls() -> int:
		var n := 1
		for c in [throttle_ring, dv_bar, heat_bar, puck_active, puck_next, badge, sparkline, alt_tape, attitude]:
			if c != null and c.visible and c.has_method("estimated_draw_calls"):
				n += int(c.estimated_draw_calls())
		return n

	func tier_report() -> Dictionary:
		var flags := UITokens.tier_flags(tier)
		return {
			"tier": QualityTier.tier_label(tier),
			"grain": bool(flags.get("grain", false)),
			"hover_rim": bool(flags.get("hover_rim", false)),
			"sweep": bool(flags.get("sweep", false)),
			"sparkline": shows_sparkline,
			"attitude": shows_attitude,
			"flat_panels": bool(flags.get("flat_panels", false)),
			"reduced_motion": reduced,
		}

# ============================================================ Map overlay

class MapRound14 extends Control:
	var map = null
	var tier: int = -1
	var compact: bool = false
	var phone: bool = false
	var reduced: bool = false
	var trail: Array = []
	var max_trail: int = 12
	var craft_dot: Vector2 = Vector2.ZERO
	var craft_valid: bool = false
	var dot_updates: int = 0
	var _dot_accum: float = 0.0
	var pill_buttons: Dictionary = {}
	var pill_row: HBoxContainer = null
	var pills_built: bool = false
	var data_card_rect: Rect2 = Rect2()
	var diagram_rect: Rect2 = Rect2()
	var legend_rect: Rect2 = Rect2()
	var scale_rect: Rect2 = Rect2()
	var next_event_text: String = "--"
	var data_cells: Array = []
	var last_sample: Dictionary = {}
	var uses_trail: bool = true
	var transfer_animated: bool = true
	# Round 16b: one shared 256x256 planet preview on High/Balanced; Low uses
	# the portrait atlas and never creates a SubViewport.
	var preview = null
	var preview_ticks: int = 0
	var last_preview_ms: float = 0.0

	func _init() -> void:
		_build_pills()
		refresh_flags()

	func apply_tier(p_tier: int) -> void:
		tier = int(p_tier)
		reduced = UITokens.is_reduced_motion()
		uses_trail = tier != QualityTier.Tier.LOW
		transfer_animated = tier != QualityTier.Tier.LOW and not reduced
		max_trail = 12 if uses_trail else 0
		if not uses_trail:
			trail.clear()
		_drop_preview()
		queue_redraw()

	func refresh_flags() -> void:
		if tier < 0:
			tier = int(QualityTier.current_tier)
		reduced = UITokens.is_reduced_motion()
		uses_trail = tier != QualityTier.Tier.LOW
		transfer_animated = tier != QualityTier.Tier.LOW and not reduced
		max_trail = 12 if uses_trail else 0
		if not uses_trail:
			trail.clear()
		_drop_preview()
		queue_redraw()

	func _preview_pid() -> String:
		var pid := "earth"
		if map != null and is_instance_valid(map) and map.session != null:
			pid = str(map.session.primary_id)
		return pid if PlanetDBScript.has_world(pid) else "earth"

	func _ensure_preview():
		if tier == QualityTier.Tier.LOW:
			return null
		if preview == null or not is_instance_valid(preview):
			preview = PlanetPreviewScript.new()
			preview.name = "PlanetPreview"
			add_child(preview)
		return preview

	func _drop_preview() -> void:
		if preview != null and is_instance_valid(preview):
			preview.drop()
			preview.queue_free()
		preview = null

	func _tick_preview(delta: float) -> void:
		if tier == QualityTier.Tier.LOW or not visible or map == null or not is_instance_valid(map):
			if preview != null and is_instance_valid(preview):
				preview.tick(0.0, false)
			return
		var pv = _ensure_preview()
		if pv == null:
			return
		var pid := _preview_pid()
		if pv.get_planet_visual() == null or pv.world_id != pid or pv.tier != tier:
			var t0 := Time.get_ticks_usec()
			pv.configure(pid, tier)
			last_preview_ms = float(Time.get_ticks_usec() - t0) / 1000.0
		if pv.tick(delta, true):
			preview_ticks += 1

	func preview_rect() -> Rect2:
		if diagram_rect.size.x <= 40.0 or diagram_rect.size.y <= 40.0:
			return Rect2()
		var c := diagram_rect.get_center()
		var md := minf(diagram_rect.size.x, diagram_rect.size.y)
		var pr := clampf(md * 0.24, 12.0, 60.0)
		return Rect2(c.x - pr, c.y - pr, pr * 2.0, pr * 2.0)

	func portrait_rect() -> Rect2:
		if diagram_rect.size.x <= 40.0 or diagram_rect.size.y <= 40.0:
			return Rect2()
		var c := diagram_rect.get_center()
		var br := minf(28.0, minf(diagram_rect.size.x, diagram_rect.size.y) * 0.20)
		return Rect2(c.x - br, c.y - br, br * 2.0, br * 2.0)

	func _build_pills() -> void:
		if pills_built:
			return
		pills_built = true
		pill_row = HBoxContainer.new()
		pill_row.name = "R14WarpPills"
		pill_row.add_theme_constant_override("separation", 2)
		add_child(pill_row)
		for val in [1.0, 10.0, 100.0, 1000.0, 10000.0]:
			var b := Button.new()
			b.name = "R14WarpPill_%d" % int(val)
			b.text = "1×" if val < 10.0 else ("%dk×" % int(val / 1000.0) if val >= 1000.0 else "%d×" % int(val))
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			b.custom_minimum_size = Vector2(88.0, 88.0)
			b.clip_text = true
			b.add_theme_font_override("font", UITokens.role_font("label"))
			b.add_theme_font_size_override("font_size", UITokens.TYPE_MICRO)
			b.add_theme_color_override("font_color", UITokens.SAND)
			b.add_theme_color_override("font_hover_color", UITokens.IVORY)
			b.add_theme_color_override("font_pressed_color", UITokens.SOLAR)
			b.add_theme_stylebox_override("normal", UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_PILL), 1))
			b.add_theme_stylebox_override("hover", UITokens.box(UITokens.PANEL_RAISED, UITokens.STROKE_STRONG, int(UITokens.RADIUS_PILL), 1))
			b.add_theme_stylebox_override("pressed", UITokens.box(UITokens.PANEL_RAISED, UITokens.SOLAR, int(UITokens.RADIUS_PILL), 2))
			b.set_meta("warp_value", val)
			b.pressed.connect(_on_pill.bind(val))
			pill_row.add_child(b)
			pill_buttons[int(val)] = b

	func _on_pill(val: float) -> void:
		if map == null or not is_instance_valid(map):
			return
		if map.session == null:
			map._refresh_view()
		if map.session != null:
			map.session.set_warp(val)
			if map.has_method("_sync_warp_index"):
				map._sync_warp_index()
			if map.has_method("queue_redraw"):
				map.queue_redraw()
		refresh_pills()
		queue_redraw()

	func refresh_pills() -> void:
		var cur := 1.0
		if map != null and is_instance_valid(map) and map.session != null:
			cur = float(map.session.warp_multiplier)
		for k in pill_buttons.keys():
			var b: Button = pill_buttons[k]
			var active := is_equal_approx(float(k), cur)
			b.add_theme_stylebox_override("normal", UITokens.box(UITokens.SOLAR_TINT if active else UITokens.PANEL_BASE, UITokens.SOLAR if active else UITokens.HAIRLINE, int(UITokens.RADIUS_PILL), 2 if active else 1))
			b.add_theme_color_override("font_color", UITokens.SOLAR if active else UITokens.SAND)
			b.set_meta("active", active)

	func apply_layout(vp: Vector2, map_rect: Rect2, is_phone: bool) -> void:
		phone = is_phone
		compact = vp.x <= 900.0 or vp.y <= 480.0
		var mr := map_rect
		if mr.size.x < 40.0 or mr.size.y < 40.0:
			mr = Rect2(108.0, 12.0, maxf(120.0, vp.x - 224.0), maxf(80.0, vp.y - 220.0))
		if compact:
			# Top row: diagram + data card. Bottom band: warp pills, legend, scale.
			var band_y := mr.end.y - 94.0
			var top_y := mr.position.y + 6.0
			var top_h := maxf(60.0, band_y - 6.0 - top_y)
			var diag_w := maxf(80.0, (mr.size.x - 12.0) * 0.55 - 6.0)
			diagram_rect = Rect2(mr.position.x + 6.0, top_y, diag_w, top_h)
			var card_w := minf(240.0, maxf(80.0, mr.end.x - diagram_rect.end.x - 12.0))
			data_card_rect = Rect2(diagram_rect.end.x + 6.0, top_y, card_w, top_h)
			if pill_row != null:
				pill_row.position = Vector2(mr.position.x + 6.0, band_y)
				pill_row.size = Vector2(440.0, 88.0)
			legend_rect = Rect2(mr.end.x - 156.0, band_y, 150.0, 54.0)
			scale_rect = Rect2(mr.end.x - 150.0, band_y + 60.0, 142.0, 22.0)
		else:
			var diag_w2 := maxf(80.0, mr.size.x * 0.56 - 8.0)
			var diag_h2 := maxf(60.0, minf(mr.size.y * 0.72, mr.size.y - 100.0))
			diagram_rect = Rect2(mr.position.x + 6.0, mr.position.y + 6.0, diag_w2, diag_h2)
			var card_w2 := minf(280.0, maxf(80.0, mr.end.x - diagram_rect.end.x - 12.0))
			data_card_rect = Rect2(diagram_rect.end.x + 6.0, mr.position.y + 6.0, card_w2, maxf(60.0, mr.size.y - 106.0))
			var band_y2 := mr.end.y - 94.0
			if pill_row != null:
				pill_row.position = Vector2(mr.position.x + mr.size.x * 0.5 - 220.0, band_y2)
				pill_row.size = Vector2(440.0, 88.0)
			legend_rect = Rect2(mr.position.x + 8.0, mr.end.y - 62.0, 150.0, 54.0)
			scale_rect = Rect2(mr.end.x - 150.0, mr.end.y - 28.0, 142.0, 22.0)
		refresh_pills()
		queue_redraw()

	func _process(delta: float) -> void:
		if not visible or map == null or not is_instance_valid(map):
			if preview != null and is_instance_valid(preview):
				preview.tick(0.0, false)
			return
		_tick_preview(delta)
		var sess = map.session
		if sess == null:
			return
		var step := 1.0 / 10.0 if tier == QualityTier.Tier.LOW else 1.0 / 30.0
		_dot_accum += delta
		if _dot_accum < step:
			return
		_dot_accum = 0.0
		sample_session(sess)
		queue_redraw()

	func sample_session(sess) -> void:
		var time_s := float(sess.time)
		var st: Dictionary = sess.state
		var el: Dictionary = sess.elements()
		var r_body := float(sess.body_radius())
		var mu := float(sess.mu())
		var alt_m := maxf(0.0, OrbitMathScript.radius(st) - r_body)
		var speed := OrbitMathScript.speed(st)
		var apo := float(sess.apoapsis_alt())
		var peri := float(sess.periapsis_alt())
		var inc_deg := rad_to_deg(float(el.get("i", 0.0))) if bool(el.get("valid", false)) else 0.0
		var next_t := -1.0
		for ev in sess.events:
			if ev is Dictionary:
				var et := float(ev.get("time", -1.0))
				if et >= time_s and (next_t < 0.0 or et < next_t):
					next_t = et
		next_event_text = "--" if next_t < 0.0 else _fmt_dur(next_t - time_s)
		var advanced := UiDepthScript.is_advanced()
		data_cells = [
			{"label": "Altitude", "value": _fmt_km(alt_m), "unit": "km", "state": ""},
			{"label": UiDepthScript.label("orbit_speed"), "value": "%.2f" % (speed / 1000.0), "unit": "km/s", "state": ""},
			{"label": UiDepthScript.label("high_point"), "value": _fmt_km(apo), "unit": "km", "state": ""},
			{"label": UiDepthScript.label("low_point"), "value": _fmt_km(peri), "unit": "km", "state": ""},
			{"label": UiDepthScript.label("inclination") if advanced else UiDepthScript.label("closest_pass"), "value": ("%.1f" % inc_deg) if advanced else next_event_text, "unit": "deg" if advanced else "", "state": ""},
			{"label": UiDepthScript.label("closest_pass") if advanced else "Next event", "value": next_event_text, "state": "open"},
		]
		# Craft dot on the diagram orbit ellipse (uses the current true anomaly).
		var nu := float(el.get("nu", 0.0)) if bool(el.get("valid", false)) else time_s * 0.2
		var c := diagram_rect.get_center()
		var rx := diagram_rect.size.x * 0.42
		var ry := diagram_rect.size.y * 0.36
		craft_dot = c + Vector2(cos(nu) * rx, -sin(nu) * ry)
		craft_valid = true
		dot_updates += 1
		if uses_trail:
			trail.append(craft_dot)
			while trail.size() > max_trail:
				trail.pop_front()
		last_sample = {
			"alt_m": alt_m, "speed_mps": speed, "apo_m": apo, "peri_m": peri,
			"inc_deg": inc_deg, "next_event_s": next_t - time_s if next_t >= 0.0 else -1.0,
		}

	func _fmt_km(m: float) -> String:
		if not is_finite(m):
			return "inf"
		return "%.1f" % (m / 1000.0)

	func _fmt_dur(s: float) -> String:
		# Round 14d human time: 12s, 4m 12s, 1h 42m, 38 d.
		return UiDepthScript.human_time(s)

	func _draw() -> void:
		if data_cells.is_empty():
			return
		# Large orbit diagram panel.
		if diagram_rect.size.x > 40.0 and diagram_rect.size.y > 40.0:
			draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1), diagram_rect)
			var c := diagram_rect.get_center()
			var rx := diagram_rect.size.x * 0.42
			var ry := diagram_rect.size.y * 0.36
			# Body: shared 3D preview on High/Balanced, portrait atlas on Low.
			var pid := _preview_pid()
			var drew_preview := false
			if tier != QualityTier.Tier.LOW and preview != null and is_instance_valid(preview):
				var tex: Texture2D = preview.get_texture() if preview.has_3d() and preview.world_id == pid else null
				if tex != null:
					draw_texture_rect(tex, preview_rect(), false)
					drew_preview = true
			if not drew_preview:
				PlanetPortraitBadgeScript.draw_portrait(self, pid, portrait_rect())
			# Orbit arcs: current ice solid, target solar dashed, transfer violet.
			var ice_pts := PackedVector2Array()
			var tgt_pts := PackedVector2Array()
			var xfer_pts := PackedVector2Array()
			for i in 49:
				var a := TAU * float(i) / 48.0
				ice_pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
				tgt_pts.append(c + Vector2(cos(a) * rx * 1.22, sin(a) * ry * 1.22))
				xfer_pts.append(c + Vector2(cos(a) * rx * 1.42 - rx * 0.2, sin(a) * ry * 0.55 - ry * 0.75))
			draw_polyline(ice_pts, Color(UITokens.ICE.r, UITokens.ICE.g, UITokens.ICE.b, 0.85), 1.6, true)
			for i in range(0, tgt_pts.size() - 1, 2):
				draw_line(tgt_pts[i], tgt_pts[i + 1], Color(UITokens.SOLAR.r, UITokens.SOLAR.g, UITokens.SOLAR.b, 0.7), 1.2, true)
			if uses_trail:
				draw_polyline(xfer_pts, Color(UITokens.VIOLET.r, UITokens.VIOLET.g, UITokens.VIOLET.b, 0.55 if transfer_animated else 0.35), 1.2, true)
			# apo / peri ticks with labels.
			draw_line(Vector2(c.x + rx, c.y - 6.0), Vector2(c.x + rx, c.y + 6.0), UITokens.SAND, 1.4)
			UITokens.draw_text(self, Vector2(c.x + rx + 4.0, c.y - 4.0), "APO", "micro", UITokens.SAND)
			draw_line(Vector2(c.x - rx, c.y - 6.0), Vector2(c.x - rx, c.y + 6.0), UITokens.SAND, 1.4)
			UITokens.draw_text(self, Vector2(c.x - rx - 26.0, c.y - 4.0), "PERI", "micro", UITokens.SAND)
			# Craft dot + trailing path.
			if uses_trail and trail.size() >= 2:
				var pts := PackedVector2Array()
				for p in trail:
					pts.append(p as Vector2)
				draw_polyline(pts, Color(UITokens.SOLAR_BRIGHT.r, UITokens.SOLAR_BRIGHT.g, UITokens.SOLAR_BRIGHT.b, 0.55), 1.4, true)
			if craft_valid:
				draw_circle(craft_dot, 3.6, UITokens.SOLAR_BRIGHT)
				draw_arc(craft_dot, 6.5, 0.0, TAU, 16, Color(UITokens.SOLAR.r, UITokens.SOLAR.g, UITokens.SOLAR.b, 0.5), 1.2, true)
		# Side data card with TelemetryStrip cells.
		if data_card_rect.size.x > 60.0:
			draw_style_box(UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1), data_card_rect)
			UITokens.draw_text(self, Vector2(data_card_rect.position.x + 10.0, data_card_rect.position.y + 18.0), "ORBIT DATA", "label", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
			var short_card := data_card_rect.size.y < 120.0
			var show_n := 4 if short_card else 6
			var cells := data_cells.slice(0, mini(show_n, data_cells.size()))
			var cols := 2 if data_card_rect.size.x >= 220.0 else 1
			var cw := (data_card_rect.size.x - 16.0) / float(cols)
			var rows_n := int(ceil(float(cells.size()) / float(cols)))
			var y0 := data_card_rect.position.y + (20.0 if short_card else 28.0)
			var ch := clampf((data_card_rect.end.y - 14.0 - y0 - float(maxi(0, rows_n - 1)) * 4.0) / float(maxi(1, rows_n)), 18.0, 40.0)
			var val_role := "label" if ch < 30.0 else "value"
			for i in cells.size():
				var cell: Dictionary = cells[i]
				var cxi := i % cols
				var cyi := i / cols
				var cr := Rect2(data_card_rect.position.x + 8.0 + cxi * cw, y0 + cyi * (ch + 4.0), cw - 4.0, ch)
				if cr.end.y > data_card_rect.end.y - 4.0:
					break
				draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 6, 1), cr)
				UITokens.draw_text(self, Vector2(cr.position.x + 6.0, cr.position.y + (9.0 if short_card else 13.0)), str(cell.get("label", "")), "micro", UITokens.SAND)
				var vt := str(cell.get("value", "--"))
				var vy := cr.position.y + cr.size.y - 4.0
				UITokens.draw_text(self, Vector2(cr.position.x + 6.0, vy), vt, val_role, UITokens.IVORY)
				var unit := str(cell.get("unit", ""))
				if unit != "":
					var vw := UITokens.text_width(vt, val_role)
					UITokens.draw_text(self, Vector2(cr.position.x + 10.0 + vw, vy), unit, "unit", UITokens.MUTED)
			UITokens.draw_text(self, Vector2(data_card_rect.position.x + 10.0, data_card_rect.end.y - 8.0), "NEXT EVENT  " + next_event_text, "micro", UITokens.SOLAR)
		# Legend: 3 rows, 16 px glyphs.
		if legend_rect.size.x > 20.0:
			draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 8, 1), legend_rect)
			var rows := [["orbit", "ORBIT", UITokens.ICE], ["sun", "TARGET", UITokens.SOLAR], ["rocket", "CRAFT", UITokens.VIOLET]]
			for i in rows.size():
				var row: Array = rows[i]
				var ly := legend_rect.position.y + 4.0 + i * 17.0
				KitIcon.draw_glyph(self, str(row[0]), Rect2(legend_rect.position.x + 6.0, ly, 16.0, 16.0), row[2] as Color, 1.6)
				UITokens.draw_text(self, Vector2(legend_rect.position.x + 28.0, ly + 12.0), str(row[1]), "micro", UITokens.SAND)
		# Scale bar bottom-right: 1,000 km at current zoom.
		if scale_rect.size.x > 20.0 and map != null:
			var sc := float(map._current_scale)
			var px := clampf(1000000.0 * sc, 12.0, scale_rect.size.x - 16.0)
			var y := scale_rect.end.y - 6.0
			draw_line(Vector2(scale_rect.end.x - px - 6.0, y), Vector2(scale_rect.end.x - 6.0, y), UITokens.IVORY, 1.4, true)
			draw_line(Vector2(scale_rect.end.x - px - 6.0, y - 3.0), Vector2(scale_rect.end.x - px - 6.0, y + 3.0), UITokens.IVORY, 1.4, true)
			draw_line(Vector2(scale_rect.end.x - 6.0, y - 3.0), Vector2(scale_rect.end.x - 6.0, y + 3.0), UITokens.IVORY, 1.4, true)
			UITokens.draw_text(self, Vector2(scale_rect.end.x - px - 6.0, y - 8.0), "1,000 km", "micro", UITokens.SAND)

	func estimated_draw_calls() -> int:
		return 12

	func tier_report() -> Dictionary:
		var flags := UITokens.tier_flags(tier)
		return {
			"tier": QualityTier.tier_label(tier),
			"grain": bool(flags.get("grain", false)),
			"hover_rim": bool(flags.get("hover_rim", false)),
			"sweep": bool(flags.get("sweep", false)),
			"trail": uses_trail,
			"transfer_anim": transfer_animated,
			"reduced_motion": reduced,
		}
