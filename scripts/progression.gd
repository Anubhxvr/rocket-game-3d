extends RefCounted
## Round 11B: single wrapper that keeps the two gates separate.
## Ownership comes from Entitlements (trial cut / full-game purchase / dev
## switch). Progression comes from SaveStore v2 (XP, unlocked tech nodes,
## ladder progress). A part is selectable only when owned AND unlocked.
## Calm lock reasons distinguish "not unlocked yet" from "full game".

const SaveStoreScript = preload("res://scripts/save_store.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")
const TechTreeScript = preload("res://scripts/tech_tree.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const ContentDBScript = preload("res://scripts/content_db.gd")
const InterplanetaryRulesScript = preload("res://scripts/interplanetary_rules.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const ProfileScript = preload("res://scripts/profile.gd")

const STATE_UNLOCKED := "unlocked"
const STATE_CAN_UNLOCK := "can_unlock"
const STATE_NOT_ENOUGH_XP := "not_enough_xp"
const STATE_FULL_GAME_LOCKED := "full_game_locked"

const STEP_DONE := "done"
const STEP_NEXT := "next"
const STEP_OPEN := "open"
const STEP_LOCKED := "locked"
const STEP_FULL_GAME_LOCKED := "full_game_locked"


# ---------------------------------------------------------------- tech nodes

static func xp_total() -> int:
	return SaveStoreScript.xp_total()


static func spent_xp() -> int:
	return SaveStoreScript.spent_xp()


static func available_xp() -> int:
	return SaveStoreScript.available_xp()


static func is_node_known(node_id: String) -> bool:
	return XpRulesScript.is_node(str(node_id).strip_edges())


static func is_node_unlocked(node_id: String) -> bool:
	return SaveStoreScript.is_node_unlocked(node_id)


static func node_state(node_id: String) -> String:
	var nid := str(node_id).strip_edges()
	if not XpRulesScript.is_node(nid):
		return ""
	if XpRulesScript.is_free_node(nid):
		return STATE_UNLOCKED
	if EntitlementsScript.dev_unlock_all_active():
		return STATE_UNLOCKED
	if not EntitlementsScript.is_part_unlocked(nid):
		return STATE_FULL_GAME_LOCKED
	if SaveStoreScript.is_node_unlocked(nid):
		return STATE_UNLOCKED
	if available_xp() >= XpRulesScript.node_cost(nid):
		return STATE_CAN_UNLOCK
	return STATE_NOT_ENOUGH_XP


static func node_state_label(state: String, node_id: String = "") -> String:
	match state:
		STATE_UNLOCKED:
			return "Unlocked"
		STATE_CAN_UNLOCK:
			var cost := XpRulesScript.node_cost(node_id) if node_id != "" else 0
			return "Can unlock · %d XP" % cost
		STATE_NOT_ENOUGH_XP:
			var cost2 := XpRulesScript.node_cost(node_id) if node_id != "" else 0
			return "Not enough XP · %d XP" % cost2
		STATE_FULL_GAME_LOCKED:
			return "Full game locked"
	return "Locked"


static func node_status(node_id: String) -> Dictionary:
	var nid := str(node_id).strip_edges()
	var base := XpRulesScript.node(nid)
	if base.is_empty():
		return {}
	var state := node_state(nid)
	var cost := int(base.get("cost", 0))
	return {
		"id": nid,
		"name": str(base.get("name", nid)),
		"category": str(base.get("category", "")),
		"role": str(base.get("role", "")),
		"description": str(base.get("description", "")),
		"tier": int(base.get("tier", 0)),
		"tier_id": str(base.get("tier_id", "")),
		"tier_name": str(base.get("tier_name", "")),
		"paid": bool(base.get("paid", false)),
		"cost": cost,
		"cost_label": "Start" if cost <= 0 else "%d XP" % cost,
		"state": state,
		"state_label": node_state_label(state, nid),
		"unlocked": state == STATE_UNLOCKED,
		"can_unlock": state == STATE_CAN_UNLOCK,
		"owned": EntitlementsScript.is_part_unlocked(nid),
		"selectable": state == STATE_UNLOCKED and EntitlementsScript.is_part_unlocked(nid),
		"full_game_locked": state == STATE_FULL_GAME_LOCKED,
		"not_enough_xp": state == STATE_NOT_ENOUGH_XP,
	}


static func tree_tiers() -> Array:
	var out: Array = []
	for tier in TechTreeScript.tiers():
		var copy: Dictionary = (tier as Dictionary).duplicate(true)
		var nodes: Array = []
		var unlocked_count := 0
		for raw_node in copy.get("nodes", []):
			var status := node_status(str((raw_node as Dictionary).get("id", "")))
			if not status.is_empty():
				nodes.append(status)
				if bool(status.get("unlocked", false)):
					unlocked_count += 1
		copy["nodes"] = nodes
		copy["unlocked_count"] = unlocked_count
		copy["total_count"] = nodes.size()
		copy["progress_label"] = "%d / %d unlocked" % [unlocked_count, nodes.size()]
		copy["full_game_locked"] = not EntitlementsScript.is_full_unlocked() and bool(copy.get("paid", false))
		out.append(copy)
	return out


static func unlock_node(node_id: String) -> Dictionary:
	var nid := str(node_id).strip_edges()
	if not XpRulesScript.is_node(nid):
		return {"ok": false, "reason": "unknown_node", "node_id": nid, "calm_text": "Unknown part.", "xp_awarded": 0}
	var state := node_state(nid)
	if state == STATE_UNLOCKED:
		return {
			"ok": false, "reason": "already_unlocked", "node_id": nid,
			"state": state, "calm_text": "%s is already unlocked." % XpRulesScript.node_name(nid),
			"spent_xp": spent_xp(), "available_xp": available_xp(),
		}
	if state == STATE_FULL_GAME_LOCKED:
		return {
			"ok": false, "reason": "full_game_locked", "node_id": nid,
			"state": state, "calm_text": "Full game only.",
			"spent_xp": spent_xp(), "available_xp": available_xp(),
		}
	if state == STATE_NOT_ENOUGH_XP:
		return {
			"ok": false, "reason": "not_enough_xp", "node_id": nid,
			"state": state,
			"calm_text": "Not enough XP. %s costs %d XP." % [XpRulesScript.node_name(nid), XpRulesScript.node_cost(nid)],
			"cost": XpRulesScript.node_cost(nid),
			"spent_xp": spent_xp(), "available_xp": available_xp(),
		}
	var res: Dictionary = SaveStoreScript.unlock_node(nid)
	res["state"] = node_state(nid)
	if bool(res.get("ok", false)):
		res["calm_text"] = "Unlocked %s." % XpRulesScript.node_name(nid)
	else:
		res["calm_text"] = "Could not unlock %s." % XpRulesScript.node_name(nid)
	return res


# ---------------------------------------------------------------- part + design gates

static func _design_value(design, field: String) -> String:
	if design == null:
		return ""
	if design is Dictionary:
		return str((design as Dictionary).get(field, ""))
	return str(design.get(field))


static func _design_has_method(design, method_name: String) -> bool:
	if design == null:
		return false
	if design is Dictionary:
		return false
	return design.has_method(method_name)


static func part_lock_kind(part_id: String) -> String:
	var pid := str(part_id).strip_edges()
	if pid == "":
		return ""
	if pid == "stainless":
		return "" if EntitlementsScript.is_part_unlocked(pid) else "full_game"
	if not XpRulesScript.is_node(pid):
		if not ContentDBScript.has_id(ContentDBScript.KIND_PART, pid):
			return "unknown"
		# Any non-node design part outside the tree falls back to ownership only.
		return "" if EntitlementsScript.is_part_unlocked(pid) else "full_game"
	if not EntitlementsScript.is_part_unlocked(pid):
		return "full_game"
	if not XpRulesScript.is_free_node(pid) and not SaveStoreScript.is_node_unlocked(pid):
		if EntitlementsScript.dev_unlock_all_active():
			return ""
		return "not_unlocked"
	return ""


static func part_lock_reason(part_id: String) -> String:
	var pid := str(part_id).strip_edges()
	match part_lock_kind(pid):
		"full_game":
			return "Full game only"
		"not_unlocked":
			return "Not unlocked yet"
		"unknown":
			return "Unknown part"
	return ""


static func part_selectable(part_id: String) -> bool:
	var pid := str(part_id).strip_edges()
	if pid == "":
		return false
	return part_lock_reason(pid) == ""


static func _part_display_name(pid: String) -> String:
	if XpRulesScript.is_node(pid):
		return XpRulesScript.node_name(pid)
	if pid == "stainless":
		return "Stainless"
	return ContentDBScript.display_name(ContentDBScript.KIND_PART, pid)


static func design_issues(design) -> Array:
	var out: Array = []
	if design == null:
		return out
	for pair in EntitlementsScript.DESIGN_PART_FIELDS:
		var pid := _design_value(design, str(pair[1])).strip_edges()
		if pid == "":
			continue
		var kind := part_lock_kind(pid)
		if kind == "":
			continue
		out.append({
			"part_id": pid,
			"name": _part_display_name(pid),
			"category": str(pair[0]),
			"kind": kind,
			"reason": part_lock_reason(pid),
			"calm_reason": "Full game only" if kind == "full_game" else ("Not unlocked yet" if kind == "not_unlocked" else "Unknown part"),
		})
	return out


static func design_lock_state(design) -> Dictionary:
	var issues := design_issues(design)
	var locked_parts: Array = []
	var full_game_parts: Array = []
	var not_unlocked_parts: Array = []
	var unknown_parts: Array = []
	var detail_parts: Array = []
	for raw in issues:
		var issue: Dictionary = raw
		var pid := str(issue.get("part_id", ""))
		if not locked_parts.has(pid):
			locked_parts.append(pid)
		match str(issue.get("kind", "")):
			"full_game":
				if not full_game_parts.has(pid):
					full_game_parts.append(pid)
				detail_parts.append("%s (full game only)" % str(issue.get("name", pid)))
			"not_unlocked":
				if not not_unlocked_parts.has(pid):
					not_unlocked_parts.append(pid)
				detail_parts.append("%s (not unlocked yet)" % str(issue.get("name", pid)))
			_:
				if not unknown_parts.has(pid):
					unknown_parts.append(pid)
				detail_parts.append("%s (unknown part)" % str(issue.get("name", pid)))
	var reason := ""
	var short_label := "READY"
	if not issues.is_empty():
		var dname := ""
		if design != null:
			if design is Dictionary:
				dname = str((design as Dictionary).get("design_name", ""))
			elif _design_has_method(design, "get"):
				dname = str(design.get("design_name"))
			elif _design_has_method(design, "get_design_name"):
				dname = str(design.get_design_name())
		var who := (" %s" % dname) if dname != "" else " This rocket"
		if not_unlocked_parts.is_empty() and full_game_parts.is_empty():
			reason = "Launch blocked:%s has locked parts (%s). Unknown parts cannot fly. Change the rocket in the Builder." % [who, ", ".join(PackedStringArray(detail_parts))]
			short_label = "LOCKED · unknown part"
		elif full_game_parts.is_empty():
			reason = "Launch blocked:%s has locked parts (%s). Not unlocked yet: unlock them in the Tech Tree or choose unlocked parts in the Builder." % [who, ", ".join(PackedStringArray(detail_parts))]
			short_label = "LOCKED · not unlocked yet"
		elif not_unlocked_parts.is_empty() and unknown_parts.is_empty():
			reason = "Launch blocked:%s has locked parts (%s). Full game only. Change the rocket in the Builder." % [who, ", ".join(PackedStringArray(detail_parts))]
			short_label = "LOCKED · Full game only"
		else:
			reason = "Launch blocked:%s has locked parts (%s). Full game only for some parts; other parts are not unlocked yet. Change the rocket in the Builder or unlock parts in the Tech Tree." % [who, ", ".join(PackedStringArray(detail_parts))]
			short_label = "LOCKED · locked parts · Full game only and not unlocked yet"
	return {
		"selectable": issues.is_empty(),
		"issues": issues,
		"locked_parts": locked_parts,
		"full_game_parts": full_game_parts,
		"not_unlocked_parts": not_unlocked_parts,
		"unknown_parts": unknown_parts,
		"reason": reason,
		"short_label": short_label,
		"has_not_unlocked": not not_unlocked_parts.is_empty(),
		"has_full_game_locked": not full_game_parts.is_empty(),
		"has_unknown": not unknown_parts.is_empty(),
	}


static func design_selectable(design) -> bool:
	return design_issues(design).is_empty()


static func design_lock_reason(design) -> String:
	return str(design_lock_state(design).get("reason", ""))


static func preset_lock_state(preset_name: String) -> Dictionary:
	var entry := ContentDBScript.resolve(ContentDBScript.KIND_PRESET, preset_name)
	if entry.is_empty():
		return {
			"selectable": false, "issues": [], "locked_parts": [], "full_game_parts": [],
			"not_unlocked_parts": [], "unknown_parts": [],
			"reason": "Unknown rocket preset.", "short_label": "LOCKED · unknown rocket",
			"has_not_unlocked": false, "has_full_game_locked": false, "has_unknown": true,
		}
	var issues: Array = []
	var locked_parts: Array = []
	var full_game_parts: Array = []
	var not_unlocked_parts: Array = []
	var unknown_parts: Array = []
	var details: Array = []
	for raw_pid in entry.get("parts", []):
		var pid := str(raw_pid).strip_edges()
		if pid == "":
			continue
		var kind := part_lock_kind(pid)
		if kind == "":
			continue
		if not locked_parts.has(pid):
			locked_parts.append(pid)
		match kind:
			"full_game":
				if not full_game_parts.has(pid):
					full_game_parts.append(pid)
				details.append("%s (full game only)" % _part_display_name(pid))
			"not_unlocked":
				if not not_unlocked_parts.has(pid):
					not_unlocked_parts.append(pid)
				details.append("%s (not unlocked yet)" % _part_display_name(pid))
			_:
				if not unknown_parts.has(pid):
					unknown_parts.append(pid)
				details.append("%s (unknown part)" % _part_display_name(pid))
		issues.append({"part_id": pid, "name": _part_display_name(pid), "kind": kind, "reason": part_lock_reason(pid)})
	var selectable := issues.is_empty()
	var reason := ""
	var short_label := "READY"
	if not selectable:
		if not_unlocked_parts.is_empty() and full_game_parts.is_empty():
			reason = "%s has locked parts (%s). Unknown parts cannot fly. Choose another rocket." % [preset_name, ", ".join(PackedStringArray(details))]
			short_label = "LOCKED · unknown part"
		elif full_game_parts.is_empty():
			reason = "%s has locked parts (%s). Not unlocked yet: unlock them in the Tech Tree or choose another rocket." % [preset_name, ", ".join(PackedStringArray(details))]
			short_label = "LOCKED · not unlocked yet"
		elif not_unlocked_parts.is_empty() and unknown_parts.is_empty():
			reason = "%s has locked parts (%s). Full game only. Choose another rocket." % [preset_name, ", ".join(PackedStringArray(details))]
			short_label = "LOCKED · Full game only"
		else:
			reason = "%s has locked parts (%s). Full game only for some parts; other parts are not unlocked yet. Choose another rocket or unlock parts in the Tech Tree." % [preset_name, ", ".join(PackedStringArray(details))]
			short_label = "LOCKED · locked parts · Full game only and not unlocked yet"
	return {
		"selectable": selectable,
		"issues": issues,
		"locked_parts": locked_parts,
		"full_game_parts": full_game_parts,
		"not_unlocked_parts": not_unlocked_parts,
		"unknown_parts": unknown_parts,
		"reason": reason,
		"short_label": short_label,
		"has_not_unlocked": not not_unlocked_parts.is_empty(),
		"has_full_game_locked": not full_game_parts.is_empty(),
		"has_unknown": not unknown_parts.is_empty(),
	}


static func preset_selectable(preset_name: String) -> bool:
	return bool(preset_lock_state(preset_name).get("selectable", false))


# ---------------------------------------------------------------- campaign ladder

static func full_game_unlocked() -> bool:
	return EntitlementsScript.is_full_unlocked()


static func step_state(step_or_id) -> String:
	var step: Dictionary = {}
	if step_or_id is Dictionary:
		step = CampaignLadderScript.get_step_by_mission(str((step_or_id as Dictionary).get("mission_id", "")))
	elif step_or_id is int or step_or_id is float:
		step = CampaignLadderScript.get_step(int(step_or_id))
	else:
		step = CampaignLadderScript.get_step_by_mission(str(step_or_id))
	if step.is_empty():
		return STEP_LOCKED
	var mid := str(step.get("mission_id", ""))
	var num := int(step.get("step", 0))
	var trial_step := bool(step.get("trial", false))
	if trial_step:
		if not EntitlementsScript.is_mission_unlocked(mid):
			return STEP_FULL_GAME_LOCKED
	else:
		# Trial sees steps 4-15 as full-game locked, including I01 which keeps
		# its separate R10 trial mapping in InterplanetaryUI.
		if not EntitlementsScript.is_full_unlocked():
			return STEP_FULL_GAME_LOCKED
	if SaveStoreScript.is_ladder_step_done(mid):
		return STEP_DONE
	var first := first_incomplete_step()
	if num == first:
		return STEP_NEXT
	# Round 29: with the full game unlocked, every step stays independently
	# playable. Sequential locks only return when the dev unlock is switched off.
	if EntitlementsScript.is_full_unlocked():
		return STEP_OPEN
	var prior_done := true
	for n in range(1, num):
		var prior_mid := CampaignLadderScript.mission_id_for_step(n)
		if not SaveStoreScript.is_ladder_step_done(prior_mid):
			prior_done = false
			break
	if not prior_done:
		return STEP_LOCKED
	return STEP_OPEN


static func step_state_label(state: String) -> String:
	match state:
		STEP_DONE:
			return "Done · Replay"
		STEP_NEXT:
			return "Next"
		STEP_OPEN:
			return "Open"
		STEP_LOCKED:
			return "Locked"
		STEP_FULL_GAME_LOCKED:
			return "Full game locked"
	return "Locked"


static func step_lock_reason(step_or_id) -> String:
	var step: Dictionary = {}
	if step_or_id is Dictionary:
		step = step_or_id
	elif step_or_id is int or step_or_id is float:
		step = CampaignLadderScript.get_step(int(step_or_id))
	else:
		step = CampaignLadderScript.get_step_by_mission(str(step_or_id))
	if step.is_empty():
		return "Unknown step."
	var state := step_state(step)
	match state:
		STEP_FULL_GAME_LOCKED:
			return "Full game only"
		STEP_LOCKED:
			var num := int(step.get("step", 0))
			var prior := CampaignLadderScript.mission_id_for_step(num - 1)
			var prior_step := CampaignLadderScript.get_step(num - 1)
			if not prior.is_empty():
				return "Finish step %d — %s first" % [num - 1, str(prior_step.get("title", ""))]
			return "Finish earlier steps first"
	return ""


static func has_completed_step(mission_id: String) -> bool:
	return SaveStoreScript.is_ladder_step_done(CampaignLadderScript.canonical_mission_id(mission_id))


static func first_incomplete_step() -> int:
	for raw_step in CampaignLadderScript.get_steps():
		var s: Dictionary = raw_step
		if not SaveStoreScript.is_ladder_step_done(str(s.get("mission_id", ""))):
			return int(s.get("step", 0))
	return 0


static func next_step_number() -> int:
	return first_incomplete_step()


static func next_step() -> Dictionary:
	var n := first_incomplete_step()
	if n <= 0:
		return {}
	return CampaignLadderScript.get_step(n)


static func step_best_text(step_or_id) -> String:
	var step: Dictionary = {}
	if step_or_id is Dictionary:
		step = step_or_id
	elif step_or_id is int or step_or_id is float:
		step = CampaignLadderScript.get_step(int(step_or_id))
	else:
		step = CampaignLadderScript.get_step_by_mission(str(step_or_id))
	if step.is_empty():
		return ""
	var entry := SaveStoreScript.ladder_entry(str(step.get("mission_id", "")))
	if not bool(entry.get("completed", false)):
		return ""
	var txt := str(entry.get("best_result", "")).strip_edges()
	if txt != "":
		return txt
	var elapsed := float(entry.get("best_elapsed", -1.0))
	if elapsed > 0.0:
		return "Best: %.2fs" % elapsed
	return "Completed"


static func step_view(step_or_id) -> Dictionary:
	var step: Dictionary = {}
	if step_or_id is Dictionary:
		step = CampaignLadderScript.get_step_by_mission(str((step_or_id as Dictionary).get("mission_id", "")))
	elif step_or_id is int or step_or_id is float:
		step = CampaignLadderScript.get_step(int(step_or_id))
	else:
		step = CampaignLadderScript.get_step_by_mission(str(step_or_id))
	if step.is_empty():
		return {}
	var out: Dictionary = step.duplicate(true)
	var state := step_state(step)
	out["state"] = state
	out["state_label"] = step_state_label(state)
	out["lock_reason"] = step_lock_reason(step)
	out["best_result"] = step_best_text(step)
	out["done"] = state == STEP_DONE
	out["is_next"] = state == STEP_NEXT
	out["replayable"] = state == STEP_DONE
	out["playable"] = state == STEP_DONE or state == STEP_NEXT or state == STEP_OPEN
	out["full_game_locked"] = state == STEP_FULL_GAME_LOCKED
	out["locked"] = state == STEP_LOCKED or state == STEP_FULL_GAME_LOCKED
	return out


static func campaign_steps() -> Array:
	var out: Array = []
	for raw in CampaignLadderScript.get_steps():
		out.append(step_view(str((raw as Dictionary).get("mission_id", ""))))
	return out


## Contiguous world groups with step views, keeping step order 1..15.
static func campaign_groups() -> Array:
	var groups: Array = []
	var current: Dictionary = {}
	for raw in CampaignLadderScript.get_steps():
		var s: Dictionary = raw
		var world := str(s.get("world", ""))
		if current.is_empty() or str(current.get("world", "")) != world:
			if not current.is_empty():
				groups.append(current)
			current = {
				"world": world,
				"world_id": str(s.get("world_id", "")),
				"trial_group": bool(s.get("trial", false)),
				"title": world,
				"steps": [],
			}
		(current["steps"] as Array).append(step_view(str(s.get("mission_id", ""))))
	if not current.is_empty():
		groups.append(current)
	for g in groups:
		var w := str((g as Dictionary).get("world", ""))
		var step_views: Array = (g as Dictionary).get("steps", [])
		if not step_views.is_empty():
			var first := int((step_views[0] as Dictionary).get("step", 0))
			var last := int((step_views[step_views.size() - 1] as Dictionary).get("step", 0))
			if first != last:
				(g as Dictionary)["title"] = "%s · steps %d-%d" % [w, first, last]
	return groups


static func completed_step_count() -> int:
	var count := 0
	for raw in CampaignLadderScript.get_steps():
		if SaveStoreScript.is_ladder_step_done(str((raw as Dictionary).get("mission_id", ""))):
			count += 1
	return count


static func campaign_summary() -> Dictionary:
	var done := completed_step_count()
	var next_s := next_step()
	return {
		"completed": done,
		"total": CampaignLadderScript.total_steps(),
		"xp_total": xp_total(),
		"xp_spent": spent_xp(),
		"xp_available": available_xp(),
		"next_step": int(next_s.get("step", 0)),
		"next_mission_id": str(next_s.get("mission_id", "")),
		"next_title": str(next_s.get("title", "")),
		"full_game_unlocked": EntitlementsScript.is_full_unlocked(),
	}


## Awards first-time step XP through SaveStore, updates ladder progress and
## mirrors the new XP/missions into the legacy Profile so title/results match.
static func complete_ladder_step(mission_id: String, info: Dictionary = {}) -> Dictionary:
	var mid := CampaignLadderScript.canonical_mission_id(mission_id)
	var step := CampaignLadderScript.get_step_by_mission(mid)
	if step.is_empty():
		return {"ok": false, "reason": "unknown_step", "first_time": false, "xp_awarded": 0, "xp_total": xp_total()}
	if not bool(step.get("trial", false)) and not EntitlementsScript.is_full_unlocked():
		return {"ok": false, "reason": "full_game_locked", "mission_id": mid, "first_time": false, "xp_awarded": 0, "xp_total": xp_total()}
	var res: Dictionary = SaveStoreScript.complete_ladder_step(mid, info)
	if bool(res.get("ok", false)):
		sync_profile()
	return res


static func sync_profile() -> bool:
	var data: Dictionary = SaveStoreScript.load_data()
	var pdata: Dictionary = ProfileScript.default_data()
	pdata["xp"] = maxi(0, int(data.get("xp", 0)))
	pdata["missions"] = (data.get("missions", {}) as Dictionary).duplicate(true) if data.get("missions", {}) is Dictionary else {}
	pdata["selected_mission_id"] = str(data.get("selected_mission_id", MissionCatalogScript.get_default_id()))
	pdata["selected_rocket_name"] = str(data.get("selected_rocket_name", SaveStoreScript.DEFAULT_ROCKET_NAME))
	return ProfileScript.save_data(pdata)
