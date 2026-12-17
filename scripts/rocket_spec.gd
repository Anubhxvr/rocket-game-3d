class_name RocketSpec
extends Resource
## Per-engine visual specification for one stage. Engine parts are variable:
## each catalog engine id has its own bell count, ring layout and nozzle size.
## Brief convention uses +Z as the vehicle axis; in Godot scenes local +Y is the
## vehicle axis, so engine_positions holds the ring offsets as Vector3(x, 0, z)
## in metres with every nozzle exit at local y = 0.

const CATEGORY_DEFAULT := {
	"booster_engine": "raptor_cluster",
	"ship_engine": "vector_3",
}

@export var engine_id: String = "raptor_cluster"
@export var engine_type: String = "raptor_sl"
@export var nozzle_exit_radius: float = 0.66
@export var exit_local_z: float = 0.0
@export var bell_count: int = 33
@export var ring_layout: Array = []
@export var engine_positions: Array[Vector3] = []
@export var socket_height_m: float = 2.91
@export var bell_height_m: float = 3.1
@export var layout_name: String = "Raptor 33 3-10-20"
@export var category: String = "booster_engine"
@export var ring_gap_m: float = 0.08


static func _ring(ring: int, count: int, radius: float, type: String, bell_radius: float, phase_deg: float = 0.0) -> Dictionary:
	return {
		"ring": ring,
		"count": count,
		"radius": radius,
		"type": type,
		"bell_radius": bell_radius,
		"phase_rad": deg_to_rad(phase_deg),
	}


## Every engine id in the R5b catalog gets its own layout. Raptor 33-bell
## 3-10-20 is the reference for raptor_cluster only; other boosters and ships
## use their own bell counts and rings (not fixed 33 or 3+3).
static func all_layouts() -> Dictionary:
	return {
		# --- Booster engines -------------------------------------------------
		"raptor_cluster": {
			"category": "booster_engine",
			"engine_id": "raptor_cluster",
			"engine_type": "raptor_sl",
			"nozzle_exit_radius": 0.66,
			"bell_height_m": 3.1,
			"socket_height_m": 2.91,
			"layout_name": "Raptor 33 3-10-20",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 3, 1.1, "sl", 0.66, 0.0),
				_ring(1, 10, 2.5, "sl", 0.66, 18.0),
				_ring(2, 20, 4.4, "sl", 0.66, 0.0),
			],
		},
		"kestrel_light": {
			"category": "booster_engine",
			"engine_id": "kestrel_light",
			"engine_type": "raptor_sl",
			"nozzle_exit_radius": 0.55,
			"bell_height_m": 2.0,
			"socket_height_m": 1.85,
			"layout_name": "Kestrel 9 1-8",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "sl", 0.55, 0.0),
				_ring(1, 8, 1.9, "sl", 0.55, 0.0),
			],
		},
		"merlin_heavy": {
			"category": "booster_engine",
			"engine_id": "merlin_heavy",
			"engine_type": "raptor_sl",
			"nozzle_exit_radius": 0.60,
			"bell_height_m": 2.6,
			"socket_height_m": 2.40,
			"layout_name": "Merlin 24 1-7-16",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "sl", 0.60, 0.0),
				_ring(1, 7, 1.6, "sl", 0.60, 0.0),
				_ring(2, 16, 3.85, "sl", 0.60, 11.25),
			],
		},
		"titan_cluster": {
			"category": "booster_engine",
			"engine_id": "titan_cluster",
			"engine_type": "raptor_sl",
			"nozzle_exit_radius": 0.50,
			"bell_height_m": 3.0,
			"socket_height_m": 2.75,
			"layout_name": "Titan 46 1-6-14-25",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "sl", 0.50, 0.0),
				_ring(1, 6, 1.2, "sl", 0.50, 0.0),
				_ring(2, 14, 2.7, "sl", 0.50, 12.86),
				_ring(3, 25, 4.35, "sl", 0.50, 0.0),
			],
		},
		"jupiter_array": {
			"category": "booster_engine",
			"engine_id": "jupiter_array",
			"engine_type": "raptor_sl",
			"nozzle_exit_radius": 0.45,
			"bell_height_m": 3.0,
			"socket_height_m": 2.80,
			"layout_name": "Jupiter 58 1-5-10-16-26",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "sl", 0.45, 0.0),
				_ring(1, 5, 1.1, "sl", 0.45, 0.0),
				_ring(2, 10, 2.2, "sl", 0.45, 18.0),
				_ring(3, 16, 3.25, "sl", 0.45, 11.25),
				_ring(4, 26, 4.3, "sl", 0.45, 0.0),
			],
		},
		# --- Ship engines ----------------------------------------------------
		"vector_3": {
			"category": "ship_engine",
			"engine_id": "vector_3",
			"engine_type": "mixed",
			"nozzle_exit_radius": 0.66,
			"bell_height_m": 4.4,
			"socket_height_m": 4.4,
			"layout_name": "Vector Three 3 SL + 3 RVac",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "sl", 0.66, 0.0),
				_ring(1, 2, 1.1, "sl", 0.66, 90.0),
				_ring(2, 3, 2.55, "vac", 1.15, 0.0),
			],
		},
		"mini_vac": {
			"category": "ship_engine",
			"engine_id": "mini_vac",
			"engine_type": "rvac",
			"nozzle_exit_radius": 1.15,
			"bell_height_m": 4.4,
			"socket_height_m": 4.4,
			"layout_name": "Mini Vacuum 1 RVac",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "vac", 1.15, 0.0),
			],
		},
		"vacuum_9": {
			"category": "ship_engine",
			"engine_id": "vacuum_9",
			"engine_type": "rvac",
			"nozzle_exit_radius": 1.15,
			"bell_height_m": 4.4,
			"socket_height_m": 4.4,
			"layout_name": "Vacuum Nine 1-8",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "vac", 1.15, 0.0),
				_ring(1, 8, 2.5, "vac", 1.15, 0.0),
			],
		},
		"titan_ship": {
			"category": "ship_engine",
			"engine_id": "titan_ship",
			"engine_type": "mixed",
			"nozzle_exit_radius": 0.66,
			"bell_height_m": 4.4,
			"socket_height_m": 4.4,
			"layout_name": "Titan Ship 3 SL + 6 RVac",
			"ring_gap_m": 0.08,
			"ring_layout": [
				_ring(0, 1, 0.0, "sl", 0.66, 0.0),
				_ring(1, 2, 1.2, "sl", 0.66, 90.0),
				_ring(2, 6, 3.0, "vac", 1.15, 0.0),
			],
		},
	}


## Layout dictionary for one catalog engine id. Unknown ids fall back to the
## category default so visuals never fail on a bad design.
static func layout_for(category: String, engine_id: String) -> Dictionary:
	var layouts := all_layouts()
	if layouts.has(engine_id):
		var found: Dictionary = layouts[engine_id]
		if str(found.get("category", "")) == category:
			return found.duplicate(true)
	var fallback_id := str(CATEGORY_DEFAULT.get(category, "raptor_cluster"))
	var fallback: Dictionary = layouts.get(fallback_id, layouts["raptor_cluster"])
	return fallback.duplicate(true)


static func for_engine(category: String, engine_id: String) -> RocketSpec:
	var layout := layout_for(category, engine_id)
	var spec = load("res://scripts/rocket_spec.gd").new()
	spec.category = str(layout.get("category", category))
	spec.engine_id = str(layout.get("engine_id", engine_id))
	spec.engine_type = str(layout.get("engine_type", "raptor_sl"))
	spec.nozzle_exit_radius = float(layout.get("nozzle_exit_radius", 0.66))
	spec.exit_local_z = 0.0
	spec.bell_height_m = float(layout.get("bell_height_m", 3.1))
	spec.socket_height_m = float(layout.get("socket_height_m", 2.91))
	spec.layout_name = str(layout.get("layout_name", spec.engine_id))
	spec.ring_gap_m = float(layout.get("ring_gap_m", 0.08))

	var rings: Array = []
	var raw_rings: Array = layout.get("ring_layout", [])
	for raw in raw_rings:
		if raw is Dictionary:
			rings.append((raw as Dictionary).duplicate(true))
	spec.ring_layout = rings

	var positions: Array[Vector3] = []
	for ring_entry in rings:
		var ring := ring_entry as Dictionary
		var count := int(ring.get("count", 0))
		var radius := float(ring.get("radius", 0.0))
		var phase := float(ring.get("phase_rad", 0.0))
		for i in count:
			if count <= 1 or radius <= 0.0:
				positions.append(Vector3.ZERO)
			else:
				var angle := phase + TAU * float(i) / float(count)
				positions.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	spec.engine_positions = positions
	spec.bell_count = positions.size()
	spec.resource_name = "RocketSpec_" + spec.engine_id
	return spec


## True when any ring in this layout uses vacuum bells (RVac).
func has_vacuum_bells() -> bool:
	for ring_entry in ring_layout:
		if ring_entry is Dictionary and str((ring_entry as Dictionary).get("type", "sl")) == "vac":
			return true
	return false


## Outer reach from the stage axis (ring radius + bell radius) in metres.
func max_reach_m() -> float:
	var reach := nozzle_exit_radius
	for ring_entry in ring_layout:
		if ring_entry is Dictionary:
			var ring := ring_entry as Dictionary
			reach = maxf(reach, float(ring.get("radius", 0.0)) + float(ring.get("bell_radius", nozzle_exit_radius)))
	return reach


func ring_count_sum() -> int:
	var total := 0
	for ring_entry in ring_layout:
		if ring_entry is Dictionary:
			total += int((ring_entry as Dictionary).get("count", 0))
	return total


## Ring entries that contain SL bells / vacuum bells, for engine subset visuals.
func positions_by_type(type_name: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var cursor := 0
	for ring_entry in ring_layout:
		if ring_entry is Dictionary:
			var ring := ring_entry as Dictionary
			var count := int(ring.get("count", 0))
			if str(ring.get("type", "sl")) == type_name:
				for i in count:
					if cursor + i < engine_positions.size():
						out.append(engine_positions[cursor + i])
			cursor += count
	return out
