class_name AppleStore
extends RefCounted
## Isolated Apple StoreKit 2 adapter (Round 8).
## Active only on iOS when a StoreKit plugin singleton is present; otherwise it
## reports unavailable and StoreService falls back to NullStore. The VM cannot
## build or test iOS/StoreKit; no emulator or real-payment claims are made.
## No paid plugin is bundled in this repo. When the plugin is added later, it
## must expose the StoreKit singleton methods used below; missing methods are
## treated as unavailable and never crash.

const PRODUCT_ID := "com.aetherspaceprogram.fullunlock"
const BUNDLE_ID := "com.aetherspaceprogram.game"
const PLUGIN_SINGLETONS := ["StoreKit", "StoreKit2", "AppleStoreKit"]


static func _plugin() -> Object:
	if not OS.has_feature("ios"):
		return null
	for name in PLUGIN_SINGLETONS:
		if Engine.has_singleton(str(name)):
			var obj = Engine.get_singleton(str(name))
			if obj != null:
				return obj
	return null


static func plugin_available() -> bool:
	var plugin := _plugin()
	if plugin == null:
		return false
	return plugin.has_method("is_available") or plugin.has_method("get_products") or plugin.has_method("purchase")


func platform_name() -> String:
	return "apple"


func is_available() -> bool:
	var plugin := _plugin()
	if plugin == null:
		return false
	if plugin.has_method("is_available"):
		var ok = plugin.call("is_available")
		return true if ok else false
	return plugin.has_method("get_products") or plugin.has_method("purchase")


func _unavailable(action: String) -> Dictionary:
	var res := {
		"ok": false,
		"status": "unavailable",
		"message": "Store is unavailable on this platform.",
		"platform": platform_name(),
	}
	if action == "restore":
		res["products"] = []
	elif action == "purchase":
		res["product_id"] = PRODUCT_ID
	return res


func get_products() -> Array:
	var plugin := _plugin()
	if plugin == null or not plugin.has_method("get_products"):
		return [{
			"id": PRODUCT_ID,
			"bundle_id": BUNDLE_ID,
			"type": "non_consumable",
			"title": "Full Game Unlock",
			"description": "Unlock all worlds, missions and parts.",
			"price": "",
			"available": false,
		}]
	var raw = plugin.call("get_products", [PRODUCT_ID])
	if raw is Array:
		return raw
	return []


func purchase(product_id: String = PRODUCT_ID) -> Dictionary:
	var plugin := _plugin()
	if plugin == null or not plugin.has_method("purchase"):
		return _unavailable("purchase")
	var raw = plugin.call("purchase", str(product_id))
	if raw is Dictionary:
		var out: Dictionary = (raw as Dictionary).duplicate(true)
		out["platform"] = platform_name()
		if not out.has("status"):
			out["status"] = "pending"
		return out
	return _unavailable("purchase")


func restore() -> Dictionary:
	var plugin := _plugin()
	if plugin == null or not plugin.has_method("restore"):
		return _unavailable("restore")
	var raw = plugin.call("restore")
	if raw is Dictionary:
		var out: Dictionary = (raw as Dictionary).duplicate(true)
		out["platform"] = platform_name()
		if not out.has("status"):
			out["status"] = "restore_empty"
		return out
	return _unavailable("restore")


func get_owned() -> Array:
	var plugin := _plugin()
	if plugin == null or not plugin.has_method("get_owned"):
		return []
	var raw = plugin.call("get_owned")
	if raw is Array:
		return raw
	return []
