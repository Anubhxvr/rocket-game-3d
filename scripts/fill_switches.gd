extends RefCounted
## Round 45 fill-cost diagnostic switches. One registry, default all off.
## Settable from the command line (--fill-switch=<id>, --fill-switches=a,b) and
## from tools/fill_budget_probe.gd. No save or settings file writes happen here.
## Normal play never reads a switch unless the player or a tool set one.

const IDS: Array[String] = [
	"msaa_off",
	"fxaa_for_msaa",
	"hdr_off",
	"scale_085",
	"cloud_shell2_off_below_65k",
	"plume_stepdown_above_3_2k",
	"radiance_128",
	"shadows_off_static",
	"full_look",
]
const CUT_IDS: Array[String] = [
	"msaa_off",
	"fxaa_for_msaa",
	"hdr_off",
	"scale_085",
	"cloud_shell2_off_below_65k",
	"plume_stepdown_above_3_2k",
	"radiance_128",
	"shadows_off_static",
]
const LABELS := {
	"msaa_off": "MSAA off",
	"fxaa_for_msaa": "FXAA instead of MSAA",
	"hdr_off": "HDR/glow off",
	"scale_085": "3D render scale 0.85",
	"cloud_shell2_off_below_65k": "second cloud shell off below 65 km",
	"plume_stepdown_above_3_2k": "plume detail step down above 3.2 km",
	"radiance_128": "radiance map 128",
	"shadows_off_static": "shadows off on static scenes",
	"full_look": "full look (everything on)",
}

static var _on: Dictionary = {}
## Cached booleans for per-frame hooks. Updated only when switch state changes.
## 0 = normal path, 1 = full_look override, 2 = cut switch active.
static var cloud_shell_mode: int = 0
static var plume_mode: int = 0
static var full_look_cache: bool = false
static var cloud_shell2_cut_cache: bool = false
static var plume_stepdown_cut_cache: bool = false

static func _refresh_cache() -> void:
	full_look_cache = bool(_on.get("full_look", false))
	cloud_shell2_cut_cache = bool(_on.get("cloud_shell2_off_below_65k", false)) and not full_look_cache
	plume_stepdown_cut_cache = bool(_on.get("plume_stepdown_above_3_2k", false)) and not full_look_cache
	cloud_shell_mode = 1 if full_look_cache else (2 if cloud_shell2_cut_cache else 0)
	plume_mode = 1 if full_look_cache else (2 if plume_stepdown_cut_cache else 0)

static func _ensure() -> void:
	if _on.is_empty():
		for id in IDS:
			_on[id] = false

static func reset_all() -> void:
	_on.clear()
	_ensure()
	_refresh_cache()

static func ids() -> Array:
	return IDS.duplicate()

static func cut_ids() -> Array:
	return CUT_IDS.duplicate()

static func is_known(id: String) -> bool:
	return IDS.has(id)

static func is_on(id: String) -> bool:
	_ensure()
	return bool(_on.get(id, false))

static func active_ids() -> Array:
	_ensure()
	var out: Array = []
	for id in IDS:
		if bool(_on.get(id, false)):
			out.append(id)
	return out

static func switch_list_text() -> String:
	var a := active_ids()
	return "default" if a.is_empty() else ",".join(a)

static func full_look_active() -> bool:
	return full_look_cache

static func cloud_shell2_cut_active() -> bool:
	return cloud_shell2_cut_cache

static func plume_stepdown_cut_active() -> bool:
	return plume_stepdown_cut_cache

static func parse_switch_args(args: PackedStringArray) -> Dictionary:
	var out: Array = []
	for raw in args:
		var s := str(raw)
		var text := ""
		if s.begins_with("--fill-switch="):
			text = s.substr(14)
		elif s.begins_with("--fill-switches="):
			text = s.substr(16)
		else:
			continue
		var val := text.strip_edges()
		if val == "" or val == "none" or val == "default":
			continue
		var parts: Array = []
		if val == "all":
			parts = CUT_IDS.duplicate()
		else:
			for p in val.split(",", false):
				parts.append(str(p).strip_edges())
		for id_raw in parts:
			var id := str(id_raw)
			if id == "" or id == "none" or id == "default":
				continue
			if not IDS.has(id):
				return {"ok": false, "error": "Unknown fill switch: " + id, "switches": []}
			if not out.has(id):
				out.append(id)
	if out.has("full_look") and out.size() > 1:
		return {"ok": false, "error": "full_look cannot be mixed with other switches.", "switches": []}
	return {"ok": true, "error": "", "switches": out}

static func _cmdline_args() -> PackedStringArray:
	var all := PackedStringArray()
	all.append_array(OS.get_cmdline_args())
	all.append_array(OS.get_cmdline_user_args())
	return all

static func apply_from_cmdline(main_node: Node, menu_node: Node = null) -> Dictionary:
	var parsed := parse_switch_args(_cmdline_args())
	if not bool(parsed.ok):
		push_error("FILL_SWITCH_ARG_ERROR " + str(parsed.error))
		return parsed
	var applied: Array = []
	for id in parsed.switches:
		var r := apply_switch(str(id), main_node, menu_node, str(id) == "shadows_off_static")
		if not bool(r.get("ok", false)):
			return {"ok": false, "error": str(r.get("error", "apply failed")), "switches": applied}
		applied.append(str(id))
	return {"ok": true, "error": "", "switches": applied}

# ---------------------------------------------------------------- live state

static func _all_nodes(base: Node) -> Array:
	var out: Array = []
	if base == null or not is_instance_valid(base):
		return out
	var stack: Array = [base]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == null or not is_instance_valid(n):
			continue
		out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out

static func _vps(main_node: Node) -> Array:
	var out: Array = []
	if main_node == null or not is_instance_valid(main_node):
		return out
	var rvp: Viewport = main_node.get_viewport() if main_node.is_inside_tree() else null
	if rvp != null:
		out.append([rvp, "__root__"])
	for n in _all_nodes(main_node):
		if n is SubViewport:
			out.append([n, str(n.get_path())])
	return out

static func _envs(main_node: Node) -> Array:
	var out: Array = []
	for n in _all_nodes(main_node):
		if n is WorldEnvironment:
			var we := n as WorldEnvironment
			if we.environment != null:
				out.append([we.environment, str(n.get_path())])
	return out

static func _lights(main_node: Node) -> Array:
	var out: Array = []
	for n in _all_nodes(main_node):
		if n is DirectionalLight3D:
			out.append([n, str(n.get_path())])
	return out

static func _vehicles(main_node: Node) -> Array:
	var out: Array = []
	for n in _all_nodes(main_node):
		if n is RigidBody3D and n.has_method("_update_visual_effects"):
			out.append(n)
	return out

static func _clouds(main_node: Node) -> Array:
	var out: Array = []
	for n in _all_nodes(main_node):
		if n.has_method("update_altitude") and n.get("altitude_m") != null:
			out.append(n)
	return out

static func capture_state(main_node: Node) -> Dictionary:
	_ensure()
	var settings: Dictionary = {}
	for pair in _vps(main_node):
		var vp = pair[0]
		if vp == null or not is_instance_valid(vp):
			continue
		var key := "vp:" + str(pair[1])
		settings[key] = {
			"msaa_3d": int(vp.msaa_3d),
			"screen_space_aa": int(vp.screen_space_aa),
			"scaling_3d_scale": snappedf(float(vp.scaling_3d_scale), 0.0001),
			"scaling_3d_mode": int(vp.scaling_3d_mode),
		}
	for pair in _envs(main_node):
		var env: Environment = pair[0]
		var key2 := "env:" + str(pair[1])
		var sky: Sky = env.sky
		settings[key2] = {
			"glow_enabled": bool(env.glow_enabled),
			"tonemap_mode": int(env.tonemap_mode),
			"radiance_size": int(sky.radiance_size) if sky != null else -1,
		}
	for pair in _lights(main_node):
		var l: DirectionalLight3D = pair[0]
		settings["light:" + str(pair[1])] = {
			"shadow_enabled": bool(l.shadow_enabled),
			"directional_shadow_mode": int(l.directional_shadow_mode),
			"directional_shadow_max_distance": snappedf(float(l.directional_shadow_max_distance), 0.001),
		}
	return {"settings": settings, "tree": tree_signature(main_node), "active": active_ids()}

static func tree_signature(main_node: Node) -> String:
	if main_node == null or not is_instance_valid(main_node):
		return ""
	var parts: Array = []
	var rvp: Viewport = main_node.get_viewport() if main_node.is_inside_tree() else null
	if rvp != null:
		parts.append("rootvp|%d|%d|%.4f|%d" % [int(rvp.msaa_3d), int(rvp.screen_space_aa), float(rvp.scaling_3d_scale), int(rvp.scaling_3d_mode)])
	for n in _all_nodes(main_node):
		var line := "%s|%s" % [str(n.get_path()), n.get_class()]
		if n is Node3D:
			line += "|v=%s" % str((n as Node3D).visible)
		if n is CanvasItem:
			line += "|cv=%s" % str((n as CanvasItem).visible)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			line += "|mesh=%d|mat=%d|cast=%d" % [
				mi.mesh.get_instance_id() if mi.mesh != null else 0,
				mi.material_override.get_instance_id() if mi.material_override != null else 0,
				int(mi.cast_shadow),
			]
		elif n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			line += "|mm=%d|mat=%d|cast=%d" % [
				mmi.multimesh.get_instance_id() if mmi.multimesh != null else 0,
				mmi.material_override.get_instance_id() if mmi.material_override != null else 0,
				int(mmi.cast_shadow),
			]
		elif n is DirectionalLight3D:
			var dl := n as DirectionalLight3D
			line += "|shadow=%s|mode=%d|dist=%.3f" % [str(dl.shadow_enabled), int(dl.directional_shadow_mode), float(dl.directional_shadow_max_distance)]
		elif n is SubViewport:
			var sv := n as SubViewport
			line += "|msaa=%d|fxaa=%d|scale=%.4f|mode=%d" % [int(sv.msaa_3d), int(sv.screen_space_aa), float(sv.scaling_3d_scale), int(sv.scaling_3d_mode)]
		elif n is WorldEnvironment:
			var env := (n as WorldEnvironment).environment
			if env != null:
				line += "|glow=%s|tonemap=%d|rad=%d" % [str(env.glow_enabled), int(env.tonemap_mode), int(env.sky.radiance_size) if env.sky != null else -1]
		parts.append(line)
	return "|".join(parts).sha256_text()

static func settings_equal(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a.get("settings", {})) == JSON.stringify(b.get("settings", {})) \
		and str(a.get("active", [])) == str(b.get("active", []))

static func states_equal(a: Dictionary, b: Dictionary) -> bool:
	return settings_equal(a, b) and str(a.get("tree", "")) == str(b.get("tree", ""))

static func capture_snapshot(main_node: Node) -> Dictionary:
	_ensure()
	var props: Array = []
	for pair in _vps(main_node):
		var vp = pair[0]
		if vp == null or not is_instance_valid(vp):
			continue
		for prop in ["msaa_3d", "screen_space_aa", "scaling_3d_scale", "scaling_3d_mode"]:
			props.append({"obj": vp, "prop": prop, "value": vp.get(prop)})
	for pair in _envs(main_node):
		var env: Environment = pair[0]
		for prop in ["glow_enabled", "tonemap_mode"]:
			props.append({"obj": env, "prop": prop, "value": env.get(prop)})
		if env.sky != null:
			props.append({"obj": env.sky, "prop": "radiance_size", "value": env.sky.radiance_size})
	for pair in _lights(main_node):
		var l: DirectionalLight3D = pair[0]
		for prop in ["shadow_enabled", "directional_shadow_mode", "directional_shadow_max_distance"]:
			props.append({"obj": l, "prop": prop, "value": l.get(prop)})
	return {"props": props}

static func restore_snapshot(snapshot: Dictionary, main_node: Node) -> Dictionary:
	var id := str(snapshot.get("switch", ""))
	if IDS.has(id):
		_on[id] = false
	_refresh_cache()
	for raw in snapshot.get("props", []):
		var p: Dictionary = raw
		var obj = p.get("obj")
		if obj != null and is_instance_valid(obj):
			obj.set(str(p.get("prop", "")), p.get("value"))
	_refresh_runtime(main_node)
	return capture_state(main_node)

static func _apply_props_for(id: String, main_node: Node, static_scene: bool) -> void:
	match id:
		"msaa_off":
			for pair in _vps(main_node):
				var vp = pair[0]
				if vp != null and is_instance_valid(vp):
					vp.msaa_3d = Viewport.MSAA_DISABLED
		"fxaa_for_msaa":
			for pair in _vps(main_node):
				var vp2 = pair[0]
				if vp2 != null and is_instance_valid(vp2):
					vp2.msaa_3d = Viewport.MSAA_DISABLED
					vp2.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		"hdr_off":
			for pair in _envs(main_node):
				(pair[0] as Environment).glow_enabled = false
		"scale_085":
			for pair in _vps(main_node):
				var vp3 = pair[0]
				if vp3 != null and is_instance_valid(vp3):
					vp3.scaling_3d_scale = 0.85
		"cloud_shell2_off_below_65k", "plume_stepdown_above_3_2k":
			pass
		"radiance_128":
			for pair in _envs(main_node):
				var env2: Environment = pair[0]
				if env2.sky != null:
					env2.sky.radiance_size = Sky.RADIANCE_SIZE_128
		"shadows_off_static":
			if static_scene:
				for pair in _lights(main_node):
					(pair[0] as DirectionalLight3D).shadow_enabled = false
		"full_look":
			for pair in _vps(main_node):
				var vp4 = pair[0]
				if vp4 != null and is_instance_valid(vp4):
					vp4.msaa_3d = Viewport.MSAA_2X
					vp4.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
					vp4.scaling_3d_scale = 1.0
			for pair in _envs(main_node):
				var env3: Environment = pair[0]
				env3.glow_enabled = true
				env3.tonemap_mode = Environment.TONE_MAPPER_ACES
				if env3.sky != null:
					env3.sky.radiance_size = Sky.RADIANCE_SIZE_256
			for pair in _lights(main_node):
				var dl3: DirectionalLight3D = pair[0]
				dl3.shadow_enabled = true
				dl3.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				dl3.directional_shadow_max_distance = 300.0

static func _refresh_runtime(main_node: Node) -> void:
	if main_node == null or not is_instance_valid(main_node):
		return
	for c in _clouds(main_node):
		var alt := float(c.get("altitude_m"))
		c.call("update_altitude", alt)
	for v in _vehicles(main_node):
		v.call("_update_visual_effects", 0.0)
	for n in _all_nodes(main_node):
		if n is SubViewport:
			var sv := n as SubViewport
			if sv.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
				sv.render_target_update_mode = SubViewport.UPDATE_ONCE

static func apply_overrides(main_node: Node, static_scene: bool = false) -> void:
	_ensure()
	if main_node == null or not is_instance_valid(main_node):
		return
	if is_on("full_look"):
		_apply_props_for("full_look", main_node, static_scene)
		_refresh_runtime(main_node)
		return
	for id in CUT_IDS:
		if is_on(id):
			_apply_props_for(id, main_node, static_scene)
	_refresh_runtime(main_node)

static func apply_switch(switch_id: String, main_node: Node, _menu_node: Node = null, static_scene: bool = false) -> Dictionary:
	_ensure()
	if not IDS.has(switch_id):
		return {"ok": false, "error": "Unknown fill switch: " + switch_id, "switch": switch_id}
	var before := capture_state(main_node)
	var snap := capture_snapshot(main_node)
	snap["switch"] = switch_id
	snap["static_scene"] = static_scene
	_on[switch_id] = true
	_refresh_cache()
	_apply_props_for(switch_id, main_node, static_scene)
	_refresh_runtime(main_node)
	var after := capture_state(main_node)
	return {
		"ok": true, "error": "", "switch": switch_id, "snapshot": snap,
		"before_state": before, "after_state": after,
		"changed": not states_equal(before, after),
	}

static func restore_switch(snapshot: Dictionary, main_node: Node) -> Dictionary:
	var after := restore_snapshot(snapshot, main_node)
	return {"ok": true, "state": after}
