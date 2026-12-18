class_name ContactFlash
extends Control
## Round 17 under-HUD contact flash. Sits after CloudOverlay and before HUD
## under UI, so it can never paint over HUD instruments or text. It ignores
## the mouse and never blocks input. Reduced Motion turns the flash off
## together with shake.

const DURATION_S := 0.16
const PEAKS := {"high": 0.16, "balanced": 0.12, "low": 0.08}

var flash_active: bool = false
var flash_amber: bool = false
var flash_alpha: float = 0.0
var flash_elapsed: float = 0.0
var flash_peak: float = 0.0
var flash_count: int = 0
var reduced_motion: bool = false
var tier: int = QualityTier.Tier.HIGH
var last_contact_type: String = ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)

func trigger(amber: bool = false, p_tier: int = -1, p_reduced: bool = false, contact_type: String = "") -> void:
	tier = int(QualityTier.current_tier) if p_tier < 0 else clampi(int(p_tier), QualityTier.Tier.LOW, QualityTier.Tier.HIGH)
	reduced_motion = p_reduced
	flash_amber = amber
	last_contact_type = contact_type
	flash_count += 1
	flash_elapsed = 0.0
	flash_alpha = 0.0
	flash_peak = 0.0 if reduced_motion else float(PEAKS.get(QualityTier.tier_label(tier).to_lower(), 0.16))
	flash_active = flash_peak > 0.0
	queue_redraw()

func advance(delta: float) -> void:
	if not flash_active:
		flash_alpha = 0.0
		return
	flash_elapsed += delta
	var t := clampf(flash_elapsed / DURATION_S, 0.0, 1.0)
	flash_alpha = flash_peak * (t / 0.35) if t < 0.35 else flash_peak * (1.0 - (t - 0.35) / 0.65)
	if t >= 1.0:
		flash_active = false
		flash_alpha = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	advance(delta)

func reset() -> void:
	flash_active = false
	flash_alpha = 0.0
	flash_peak = 0.0
	flash_elapsed = 0.0
	queue_redraw()

func _draw() -> void:
	if flash_alpha <= 0.001:
		return
	var col := UITokens.SOLAR if flash_amber else UITokens.IVORY
	draw_rect(Rect2(Vector2.ZERO, size), Color(col.r, col.g, col.b, clampf(flash_alpha, 0.0, PEAKS["high"])))
