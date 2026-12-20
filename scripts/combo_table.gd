class_name ComboTable
extends RefCounted
## Precomputed flight numbers for all 42,000 part combinations (ComboTable v3).
## 83 float32 + 19 int32 = 408 bytes per combo; 42,000 rows = 17,136,000 bytes.
## Cache: user://combo_table_v3.bin with magic "AETH", version 3, catalog hash.

const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")

const MAGIC := "AETH"
const VERSION := 3
const COMBO_COUNT := 42000
const FLOAT_COUNT := 83
const INT_COUNT := 19
const ROW_BYTES := 408
const CACHE_PATH := "user://combo_table_v3.bin"
const WORLD_ORDER: Array[String] = [
	"mercury", "venus", "earth", "moon", "mars",
	"jupiter", "saturn", "uranus", "neptune",
]
const FNV_OFFSET := 0x4bf29ce484222325
const FNV_PRIME := 1099511628211
const HASH_MASK := 0x7FFFFFFFFFFFFFFF

static var _float_rows: PackedFloat32Array = PackedFloat32Array()
static var _int_rows: PackedInt32Array = PackedInt32Array()
static var _loaded: bool = false
static var _catalog_hash: int = 0
static var _build_ms: float = 0.0
static var _load_ms: float = 0.0
static var _source: String = ""
static var _building: bool = false
static var _thread: Thread = null
static var _thread_done: bool = false
## Round 14c loading progress only (0..1 rows completed). Does not change values.
static var build_progress: float = 0.0


static func catalog_text() -> String:
	var lines: Array[String] = []
	var specs := [
		["booster_engine", ["thrust_n", "isp_sl_s", "isp_vac_s", "mass_kg", "throttle_min", "throttle_max"]],
		["booster_tank", ["propellant_kg", "mass_kg"]],
		["ship_engine", ["thrust_n", "isp_sl_s", "isp_vac_s", "mass_kg", "throttle_min", "throttle_max"]],
		["ship_tank", ["propellant_kg", "mass_kg", "descent_area_factor"]],
		["nose", ["mass_kg", "descent_area_factor"]],
		["fins", ["mass_kg", "descent_area_factor"]],
	]
	for spec in specs:
		var category: String = str(spec[0])
		var fields: Array = spec[1]
		for part in PartCatalogScript.get_parts(category):
			var vals: Array[String] = [str(part.get("id", ""))]
			for field in fields:
				var v: float = 0.0
				if field == "isp_sl_s":
					v = RocketMathScript.part_isp_sl(part)
				elif field == "isp_vac_s":
					v = RocketMathScript.part_isp_vac(part)
				elif field == "throttle_min":
					v = RocketMathScript.part_throttle_min(part)
				elif field == "throttle_max":
					v = RocketMathScript.part_throttle_max(part)
				elif field == "descent_area_factor":
					v = float(part.get(field, 1.0))
				else:
					v = float(part.get(field, 0.0))
				vals.append("%.6f" % v)
			lines.append(category + "|" + "|".join(vals))
	return "\n".join(lines)


static func catalog_hash() -> int:
	var h: int = FNV_OFFSET
	for b in catalog_text().to_utf8_buffer():
		h = ((h ^ int(b)) * FNV_PRIME) & HASH_MASK
	return h


static func ensure_loaded() -> void:
	if _loaded:
		build_progress = 1.0
		return
	_catalog_hash = catalog_hash()
	if load_cache():
		build_progress = 1.0
		return
	build_all()
	save_cache()
	build_progress = 1.0


static func is_loaded() -> bool:
	return _loaded


static func build_time_ms() -> float:
	return _build_ms


static func load_time_ms() -> float:
	return _load_ms


static func source() -> String:
	return _source


static func get_float_rows() -> PackedFloat32Array:
	ensure_loaded()
	return _float_rows


static func get_int_rows() -> PackedInt32Array:
	ensure_loaded()
	return _int_rows


static func get_float(index: int, field: int) -> float:
	ensure_loaded()
	if index < 0 or index >= COMBO_COUNT or field < 0 or field >= FLOAT_COUNT:
		return 0.0
	return _float_rows[index * FLOAT_COUNT + field]


static func get_int(index: int, field: int) -> int:
	ensure_loaded()
	if index < 0 or index >= COMBO_COUNT or field < 0 or field >= INT_COUNT:
		return 0
	return _int_rows[index * INT_COUNT + field]


static func row_floats(index: int) -> PackedFloat32Array:
	ensure_loaded()
	var out := PackedFloat32Array()
	if index < 0 or index >= COMBO_COUNT:
		return out
	out.resize(FLOAT_COUNT)
	var base: int = index * FLOAT_COUNT
	for i in FLOAT_COUNT:
		out[i] = _float_rows[base + i]
	return out


static func row_ints(index: int) -> PackedInt32Array:
	ensure_loaded()
	var out := PackedInt32Array()
	if index < 0 or index >= COMBO_COUNT:
		return out
	out.resize(INT_COUNT)
	var base: int = index * INT_COUNT
	for i in INT_COUNT:
		out[i] = _int_rows[base + i]
	return out


static func index_from_ids(ids: Array) -> int:
	if ids.size() < 6:
		return -1
	var be_ids: Array = PartCatalogScript.get_part_ids("booster_engine")
	var bt_ids: Array = PartCatalogScript.get_part_ids("booster_tank")
	var se_ids: Array = PartCatalogScript.get_part_ids("ship_engine")
	var st_ids: Array = PartCatalogScript.get_part_ids("ship_tank")
	var nose_ids: Array = PartCatalogScript.get_part_ids("nose")
	var fins_ids: Array = PartCatalogScript.get_part_ids("fins")
	var i_be: int = be_ids.find(str(ids[0]))
	var i_bt: int = bt_ids.find(str(ids[1]))
	var i_se: int = se_ids.find(str(ids[2]))
	var i_st: int = st_ids.find(str(ids[3]))
	var i_nose: int = nose_ids.find(str(ids[4]))
	var i_fins: int = fins_ids.find(str(ids[5]))
	if i_be < 0 or i_bt < 0 or i_se < 0 or i_st < 0 or i_nose < 0 or i_fins < 0:
		return -1
	return ((((i_be * bt_ids.size() + i_bt) * se_ids.size() + i_se) * st_ids.size() + i_st) * nose_ids.size() + i_nose) * fins_ids.size() + i_fins


static func index_from_design(design) -> int:
	return index_from_ids(RocketMathScript.combo_ids_from_design(design))


static func ids_from_index(index: int) -> Array:
	if index < 0 or index >= COMBO_COUNT:
		return []
	var be_ids: Array = PartCatalogScript.get_part_ids("booster_engine")
	var bt_ids: Array = PartCatalogScript.get_part_ids("booster_tank")
	var se_ids: Array = PartCatalogScript.get_part_ids("ship_engine")
	var st_ids: Array = PartCatalogScript.get_part_ids("ship_tank")
	var nose_ids: Array = PartCatalogScript.get_part_ids("nose")
	var fins_ids: Array = PartCatalogScript.get_part_ids("fins")
	var i: int = index
	var i_fins: int = i % fins_ids.size()
	i /= fins_ids.size()
	var i_nose: int = i % nose_ids.size()
	i /= nose_ids.size()
	var i_st: int = i % st_ids.size()
	i /= st_ids.size()
	var i_se: int = i % se_ids.size()
	i /= se_ids.size()
	var i_bt: int = i % bt_ids.size()
	i /= bt_ids.size()
	var i_be: int = i % be_ids.size()
	return [be_ids[i_be], bt_ids[i_bt], se_ids[i_se], st_ids[i_st], nose_ids[i_nose], fins_ids[i_fins]]


static func load_cache() -> bool:
	if not FileAccess.file_exists(CACHE_PATH):
		return false
	var t0: int = Time.get_ticks_usec()
	var f := FileAccess.open(CACHE_PATH, FileAccess.READ)
	if f == null:
		return false
	var magic: String = f.get_buffer(4).get_string_from_utf8()
	if magic != MAGIC:
		f.close()
		return false
	var version: int = f.get_16()
	var count: int = f.get_16()
	var hash_value: int = f.get_64()
	var world_count: int = f.get_16()
	if version != VERSION or count != COMBO_COUNT or world_count != WORLD_ORDER.size() or hash_value != _catalog_hash:
		f.close()
		return false
	for i in world_count:
		var n: int = f.get_16()
		var wid: String = f.get_buffer(n).get_string_from_utf8()
		if wid != WORLD_ORDER[i]:
			f.close()
			return false
	var float_n: int = COMBO_COUNT * FLOAT_COUNT
	var int_n: int = COMBO_COUNT * INT_COUNT
	var float_bytes: PackedByteArray = f.get_buffer(float_n * 4)
	var int_bytes: PackedByteArray = f.get_buffer(int_n * 4)
	f.close()
	if float_bytes.size() != float_n * 4 or int_bytes.size() != int_n * 4:
		return false
	_float_rows = float_bytes.to_float32_array()
	_int_rows = int_bytes.to_int32_array()
	_loaded = true
	_source = "cache"
	_load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return true


static func save_cache() -> bool:
	if not _loaded:
		return false
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(MAGIC.to_utf8_buffer())
	f.store_16(VERSION)
	f.store_16(COMBO_COUNT)
	f.store_64(_catalog_hash)
	f.store_16(WORLD_ORDER.size())
	for wid in WORLD_ORDER:
		var bytes: PackedByteArray = wid.to_utf8_buffer()
		f.store_16(bytes.size())
		f.store_buffer(bytes)
	f.store_buffer(_float_rows.to_byte_array())
	f.store_buffer(_int_rows.to_byte_array())
	f.close()
	return true


static func build_all() -> void:
	build_progress = 0.0
	var t0: int = Time.get_ticks_usec()
	if _catalog_hash == 0:
		_catalog_hash = catalog_hash()
	var be_parts: Array = PartCatalogScript.get_parts("booster_engine")
	var bt_parts: Array = PartCatalogScript.get_parts("booster_tank")
	var se_parts: Array = PartCatalogScript.get_parts("ship_engine")
	var st_parts: Array = PartCatalogScript.get_parts("ship_tank")
	var nose_parts: Array = PartCatalogScript.get_parts("nose")
	var fins_parts: Array = PartCatalogScript.get_parts("fins")
	var be_t := PackedFloat64Array()
	var be_i := PackedFloat64Array()
	var be_m := PackedFloat64Array()
	for p in be_parts:
		be_t.append(float(p.thrust_n))
		be_i.append(RocketMathScript.part_isp_sl(p))
		be_m.append(float(p.mass_kg))
	var bt_p := PackedFloat64Array()
	var bt_m := PackedFloat64Array()
	for p in bt_parts:
		bt_p.append(float(p.propellant_kg))
		bt_m.append(float(p.mass_kg))
	var se_t := PackedFloat64Array()
	var se_i := PackedFloat64Array()
	var se_m := PackedFloat64Array()
	for p in se_parts:
		se_t.append(float(p.thrust_n))
		se_i.append(RocketMathScript.part_isp_vac(p))
		se_m.append(float(p.mass_kg))
	var st_p := PackedFloat64Array()
	var st_m := PackedFloat64Array()
	var st_f := PackedFloat64Array()
	for p in st_parts:
		st_p.append(float(p.propellant_kg))
		st_m.append(float(p.mass_kg))
		st_f.append(float(p.get("descent_area_factor", 1.0)))
	var nose_m := PackedFloat64Array()
	var nose_f := PackedFloat64Array()
	for p in nose_parts:
		nose_m.append(float(p.mass_kg))
		nose_f.append(float(p.get("descent_area_factor", 1.0)))
	var fins_m := PackedFloat64Array()
	var fins_f := PackedFloat64Array()
	for p in fins_parts:
		fins_m.append(float(p.mass_kg))
		fins_f.append(float(p.get("descent_area_factor", 1.0)))
	var n_be: int = be_parts.size()
	var n_bt: int = bt_parts.size()
	var n_se: int = se_parts.size()
	var n_st: int = st_parts.size()
	var n_nose: int = nose_parts.size()
	var n_fins: int = fins_parts.size()

	var floats := PackedFloat32Array()
	floats.resize(COMBO_COUNT * FLOAT_COUNT)
	var ints := PackedInt32Array()
	ints.resize(COMBO_COUNT * INT_COUNT)
	var g_arr: Array[float] = RocketMathScript.WORLD_G
	var r_arr: Array[float] = RocketMathScript.WORLD_RADIUS
	var rho_arr: Array[float] = RocketMathScript.WORLD_DENSITY
	var rec_arr: Array[float] = RocketMathScript.WORLD_REC_TWR
	var drag_arr: Array[float] = RocketMathScript.WORLD_DRAG
	var dv_orb := PackedFloat64Array()
	for wi in 9:
		dv_orb.append(RocketMathScript.ORBIT_FACTOR * sqrt(g_arr[wi] * r_arr[wi]))
	var g0: float = RocketMathScript.G0
	var reserve: float = RocketMathScript.RESERVE_FRAC
	var margin: float = RocketMathScript.MARGIN
	var boiloff: float = RocketMathScript.BOILOFF
	var k_hop: float = RocketMathScript.K_GRAV_HOP
	var k_ob: float = RocketMathScript.K_GRAV_ORBIT_BOOSTER
	var k_os: float = RocketMathScript.K_GRAV_ORBIT_SHIP
	var m_ref: float = RocketMathScript.M_REF
	var t_ref: float = RocketMathScript.T_BURN_REF
	var side_cda: float = RocketMathScript.SIDE_CDA
	var payload_default: float = RocketMathScript.PAYLOAD_DEFAULT
	var earth_g: float = g_arr[2]
	var earth_rho: float = rho_arr[2]
	var earth_drag: float = drag_arr[2]
	var earth_dv_orb: float = dv_orb[2]
	var earth_rec: float = rec_arr[2]
	var budgets := [
		RocketMathScript.DEST_BUDGETS["mercury"][2],
		RocketMathScript.DEST_BUDGETS["venus"][2],
		0.0,
		RocketMathScript.DEST_BUDGETS["moon"][2],
		RocketMathScript.DEST_BUDGETS["mars"][2],
		RocketMathScript.DEST_BUDGETS["jupiter"][2],
		RocketMathScript.DEST_BUDGETS["saturn"][2],
		RocketMathScript.DEST_BUDGETS["uranus"][2],
		RocketMathScript.DEST_BUDGETS["neptune"][2],
	]
	var all_budgets := [
		RocketMathScript.DEST_BUDGETS["moon"][0], RocketMathScript.DEST_BUDGETS["moon"][1], RocketMathScript.DEST_BUDGETS["moon"][2],
		RocketMathScript.DEST_BUDGETS["venus"][0], RocketMathScript.DEST_BUDGETS["venus"][1], RocketMathScript.DEST_BUDGETS["venus"][2],
		RocketMathScript.DEST_BUDGETS["mars"][0], RocketMathScript.DEST_BUDGETS["mars"][1], RocketMathScript.DEST_BUDGETS["mars"][2],
		RocketMathScript.DEST_BUDGETS["mercury"][0], RocketMathScript.DEST_BUDGETS["mercury"][1], RocketMathScript.DEST_BUDGETS["mercury"][2],
		RocketMathScript.DEST_BUDGETS["jupiter"][0], RocketMathScript.DEST_BUDGETS["jupiter"][1], RocketMathScript.DEST_BUDGETS["jupiter"][2],
		RocketMathScript.DEST_BUDGETS["saturn"][0], RocketMathScript.DEST_BUDGETS["saturn"][1], RocketMathScript.DEST_BUDGETS["saturn"][2],
		RocketMathScript.DEST_BUDGETS["uranus"][0], RocketMathScript.DEST_BUDGETS["uranus"][1], RocketMathScript.DEST_BUDGETS["uranus"][2],
		RocketMathScript.DEST_BUDGETS["neptune"][0], RocketMathScript.DEST_BUDGETS["neptune"][1], RocketMathScript.DEST_BUDGETS["neptune"][2],
	]

	for idx in COMBO_COUNT:
		if idx % 64 == 0:
			build_progress = float(idx) / float(COMBO_COUNT)
		var ii: int = idx
		var i_fins: int = ii % n_fins
		ii /= n_fins
		var i_nose: int = ii % n_nose
		ii /= n_nose
		var i_st: int = ii % n_st
		ii /= n_st
		var i_se: int = ii % n_se
		ii /= n_se
		var i_bt: int = ii % n_bt
		ii /= n_bt
		var i_be: int = ii % n_be

		var desc_factor: float = st_f[i_st] * nose_f[i_nose] * fins_f[i_fins]
		var m_db: float = bt_m[i_bt] + be_m[i_be]
		var m_pb: float = bt_p[i_bt]
		var m_ds: float = st_m[i_st] + se_m[i_se] + nose_m[i_nose] + fins_m[i_fins]
		var m_ps: float = st_p[i_st]
		var tb_thrust: float = be_t[i_be]
		var ib: float = be_i[i_be]
		var ts_thrust: float = se_t[i_se]
		var isp: float = se_i[i_se]
		var m_wet: float = m_db + m_pb + m_ds + m_ps
		var u_b: float = (1.0 - reserve) * m_pb
		var u_s: float = (1.0 - reserve) * m_ps
		var r_b: float = reserve * m_pb
		var r_s: float = reserve * m_ps
		var dv1: float = ib * g0 * log(m_wet / (m_wet - u_b))
		var dv2_100: float = isp * g0 * log((m_ds + m_ps + payload_default) / (m_ds + r_s + payload_default))
		var dv2_0: float = isp * g0 * log((m_ds + m_ps) / (m_ds + r_s))
		var tb1: float = u_b * ib * g0 / tb_thrust
		var tb2: float = u_s * isp * g0 / ts_thrust
		var drag1_earth: float = earth_drag * (m_ref / m_wet) * (tb1 / t_ref)
		var drag2_earth_0: float = 0.5 * earth_drag * (m_ref / (m_ds + m_ps)) * (tb2 / t_ref)
		var drag2_earth_100: float = 0.5 * earth_drag * (m_ref / (m_ds + m_ps + payload_default)) * (tb2 / t_ref)
		var orb1_earth: float = dv1 - earth_g * tb1 * k_ob - drag1_earth
		var orb2_earth_0: float = dv2_0 - earth_g * tb2 * k_os - drag2_earth_0
		var orb2_earth_100: float = dv2_100 - earth_g * tb2 * k_os - drag2_earth_100
		var twr_launch_earth: float = tb_thrust / (m_wet * earth_g)
		var twr_sep_earth_0: float = ts_thrust / ((m_ds + m_ps) * earth_g)
		var earth_orbit_ok: bool = twr_launch_earth >= earth_rec and twr_sep_earth_0 >= 1.05 and orb1_earth > 0.0 and orb2_earth_0 > 0.0 and (orb1_earth + orb2_earth_0) >= margin * earth_dv_orb

		# Propellant left in LEO and tanker numbers.
		var need_leo: float = margin * earth_dv_orb - orb1_earth
		var prop_left: float = maxf(0.0, (m_ds + m_ps) * exp(-need_leo / (isp * g0)) - m_ds)
		var v_term: float = sqrt(2.0 * m_ds * earth_g / (earth_rho * side_cda * desc_factor))
		var land_earth_100: float = 1.2 * minf(sqrt(2.0 * earth_g * 100000.0), v_term)
		var prop_ret: float = m_ds * (exp(land_earth_100 / (isp * g0)) - 1.0)
		var delivered: float = maxf(0.0, (prop_left - r_s - prop_ret) * (1.0 - boiloff))
		var deficit: float = maxf(0.0, m_ps - prop_left)
		var n_raw: int = 0
		if deficit > 1.0:
			if delivered <= 1.0:
				n_raw = 255
			else:
				n_raw = int(ceil(deficit / delivered))
		var n_capped: int = 255
		if earth_orbit_ok and n_raw <= RocketMathScript.MAX_TANKERS:
			n_capped = n_raw

		# Deep-space capability at default payload.
		var deep_ok: bool = false
		if earth_orbit_ok and n_capped != 255:
			for b in all_budgets:
				if dv2_100 >= margin * float(b):
					deep_ok = true
					break

		# Max payload LEO (binary search with payload carried from the pad).
		var max_pay: float = 0.0
		if earth_orbit_ok:
			var lo: float = 0.0
			var hi: float = 200000.0
			for _k in 24:
				var mid: float = (lo + hi) * 0.5
				var mw: float = m_wet + mid
				var ok: bool = true
				if tb_thrust / (mw * earth_g) < earth_rec:
					ok = false
				elif ts_thrust / ((m_ds + m_ps + mid) * earth_g) < 1.05:
					ok = false
				else:
					var dv1p: float = ib * g0 * log(mw / (mw - u_b))
					var tb1p: float = tb1
					var drag1p: float = earth_drag * (m_ref / mw) * (tb1p / t_ref)
					var a1: float = dv1p - earth_g * tb1p * k_ob - drag1p
					var dv2p: float = isp * g0 * log((m_ds + m_ps + mid) / (m_ds + r_s + mid))
					var drag2p: float = 0.5 * earth_drag * (m_ref / (m_ds + m_ps + mid)) * (tb2 / t_ref)
					var a2: float = dv2p - earth_g * tb2 * k_os - drag2p
					if a1 <= 0.0 or a2 <= 0.0 or (a1 + a2) < margin * earth_dv_orb:
						ok = false
				if ok:
					lo = mid
				else:
					hi = mid
			max_pay = lo

		var base_f: int = idx * FLOAT_COUNT
		var base_i: int = idx * INT_COUNT
		floats[base_f + 0] = m_db
		floats[base_f + 1] = m_pb
		floats[base_f + 2] = m_ds
		floats[base_f + 3] = m_ps
		floats[base_f + 4] = m_wet
		floats[base_f + 5] = tb_thrust
		floats[base_f + 6] = ts_thrust
		floats[base_f + 7] = ib
		floats[base_f + 8] = isp
		floats[base_f + 9] = dv1
		floats[base_f + 10] = dv2_100
		floats[base_f + 11] = dv2_0
		floats[base_f + 12] = dv2_100
		floats[base_f + 13] = dv2_0
		floats[base_f + 14] = prop_left
		floats[base_f + 15] = prop_left
		floats[base_f + 16] = delivered
		floats[base_f + 17] = max_pay
		floats[base_f + 18] = ib * g0 * log((m_db + r_b) / m_db)
		floats[base_f + 19] = isp * g0 * log((m_ds + r_s + payload_default) / (m_ds + payload_default))

		var mask: int = 0
		for wi in 9:
			var g: float = g_arr[wi]
			var twr_l: float = tb_thrust / (m_wet * g)
			var twr_s: float = ts_thrust / ((m_ds + m_ps + payload_default) * g)
			var twr_land: float = ts_thrust / ((m_ds + payload_default) * g)
			var drag_ref: float = drag_arr[wi]
			var drag1: float = drag_ref * (m_ref / m_wet) * (tb1 / t_ref)
			var drag2_100: float = 0.5 * drag_ref * (m_ref / (m_ds + m_ps + payload_default)) * (tb2 / t_ref)
			var drag2_0: float = 0.5 * drag_ref * (m_ref / (m_ds + m_ps)) * (tb2 / t_ref)
			var hop1: float = dv1 - g * tb1 * k_hop - drag1
			var hop2: float = dv2_100 - g * tb2 * k_hop - drag2_100
			var orb1: float = dv1 - g * tb1 * k_ob - drag1
			var orb2: float = dv2_0 - g * tb2 * k_os - drag2_0
			floats[base_f + 20 + wi] = twr_l
			floats[base_f + 29 + wi] = twr_s
			floats[base_f + 38 + wi] = twr_land
			floats[base_f + 47 + wi] = hop1
			floats[base_f + 56 + wi] = hop2
			floats[base_f + 65 + wi] = orb1
			floats[base_f + 74 + wi] = orb2
			var ok_w: bool = twr_l >= rec_arr[wi] and ts_thrust / ((m_ds + m_ps) * g) >= 1.05 and orb1 > 0.0 and orb2 > 0.0 and (orb1 + orb2) >= margin * dv_orb[wi]
			if ok_w:
				mask |= (1 << wi)
			var cap: int = 0
			if twr_l < 1.0:
				cap = 0
			elif twr_l < rec_arr[wi]:
				cap = 1
			elif twr_land < 1.0:
				cap = 2
			elif not ok_w:
				cap = 3
			elif deep_ok:
				cap = 5
			else:
				cap = 4
			ints[base_i + 1 + wi] = cap
		ints[base_i + 0] = mask
		for wi in 9:
			var n_dest: int = 255
			if wi == 2:
				n_dest = n_capped if earth_orbit_ok else 255
			elif earth_orbit_ok and dv2_100 >= margin * float(budgets[wi]):
				n_dest = n_capped
			ints[base_i + 10 + wi] = n_dest

	_float_rows = floats
	_int_rows = ints
	_loaded = true
	_source = "built"
	_build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	build_progress = 1.0


static func reset_for_tests() -> void:
	_loaded = false
	_float_rows = PackedFloat32Array()
	_int_rows = PackedInt32Array()
	_source = ""
	_build_ms = 0.0
	_load_ms = 0.0
	_catalog_hash = 0


static func invalidate_cache_for_tests() -> void:
	if FileAccess.file_exists(CACHE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE_PATH))
	reset_for_tests()
