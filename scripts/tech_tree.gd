extends RefCounted
## Round 11B: tech tree content built from XpRules + PartCatalog.
## Five named tiers, exactly 30 design part ids once each. Tier 1-2 are the
## 15 trial-free nodes (unlocked from the start); tiers 3-5 are the 15 paid
## nodes bought with XP. `stainless` is an alias and is not a node.
## This file is pure content: ownership + unlock gating lives in Progression.

const XpRulesScript = preload("res://scripts/xp_rules.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")

const TIER_COUNT := 5
const NODE_COUNT := 30


static func tiers() -> Array:
	return XpRulesScript.tiers()


static func tier_count() -> int:
	return XpRulesScript.tiers().size()


static func all_nodes() -> Array:
	var out: Array = []
	for tier in XpRulesScript.tiers():
		for node in (tier.get("nodes", []) as Array):
			out.append(node)
	return out


static func node_ids() -> Array:
	var out: Array = []
	for node in all_nodes():
		out.append(str((node as Dictionary).get("id", "")))
	return out


static func node(node_id: String) -> Dictionary:
	return XpRulesScript.node(node_id)


static func has_node(node_id: String) -> bool:
	return XpRulesScript.is_node(node_id)


static func tier_for_node(node_id: String) -> Dictionary:
	var n := node(node_id)
	if n.is_empty():
		return {}
	for tier in tiers():
		if int((tier as Dictionary).get("tier", 0)) == int(n.get("tier", 0)):
			return tier
	return {}


static func nodes_in_tier(tier_number: int) -> Array:
	for tier in tiers():
		if int((tier as Dictionary).get("tier", 0)) == tier_number:
			return (tier as Dictionary).get("nodes", [])
	return []


static func free_node_ids() -> Array:
	return XpRulesScript.free_node_ids()


static func paid_node_ids() -> Array:
	return XpRulesScript.paid_node_ids()


static func is_free_node(node_id: String) -> bool:
	return XpRulesScript.is_free_node(node_id)


static func is_paid_node(node_id: String) -> bool:
	return XpRulesScript.is_paid_node(node_id)


static func node_cost(node_id: String) -> int:
	return XpRulesScript.node_cost(node_id)


static func validate() -> Array:
	var issues: Array = []
	for issue in XpRulesScript.validate():
		issues.append(str(issue))
	var tiers_list := tiers()
	if tiers_list.size() != TIER_COUNT:
		issues.append("tier count is not 5")
	var seen: Dictionary = {}
	for tier in tiers_list:
		var tier_num := int((tier as Dictionary).get("tier", 0))
		if tier_num < 1 or tier_num > TIER_COUNT:
			issues.append("invalid tier index %d" % tier_num)
		for raw_node in ((tier as Dictionary).get("nodes", []) as Array):
			var n: Dictionary = raw_node
			var nid := str(n.get("id", ""))
			if seen.has(nid):
				issues.append("duplicate node id: " + nid)
			seen[nid] = true
			if not PartCatalogScript.get_design_part_ids().has(nid):
				issues.append("node is not a design part: " + nid)
			if nid == "stainless":
				issues.append("stainless alias must not be a node")
	if seen.size() != NODE_COUNT:
		issues.append("node count is %d, expected 30" % seen.size())
	for nid in PartCatalogScript.get_design_part_ids():
		if not seen.has(str(nid)):
			issues.append("design part missing from tech tree: " + str(nid))
	# First two tiers are free; tiers 3-5 are paid.
	for tier in tiers_list:
		var tier_num2 := int((tier as Dictionary).get("tier", 0))
		for raw_node in ((tier as Dictionary).get("nodes", []) as Array):
			var nid2 := str((raw_node as Dictionary).get("id", ""))
			if tier_num2 <= 2 and XpRulesScript.is_paid_node(nid2):
				issues.append("paid node in free tier: " + nid2)
			if tier_num2 >= 3 and not XpRulesScript.is_paid_node(nid2):
				issues.append("free node in paid tier: " + nid2)
	return issues
