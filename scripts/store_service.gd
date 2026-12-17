class_name StoreService
extends RefCounted
## Round 8 store abstraction: no real payments in this round.
## One interface: is_available(), get_products(), purchase(product_id),
## restore(), get_owned(). Product id com.aetherspaceprogram.fullunlock
## (non-consumable, bundle com.aetherspaceprogram.game). No login, ads, coins
## or network calls of our own. NullStore on web; MockStore in tests; AppleStore
## is isolated in scripts/apple_store.gd and falls back to NullStore safely.

signal message_shown(text: String)

const EntitlementsScript = preload("res://scripts/entitlements.gd")
const AppleStoreScript = preload("res://scripts/apple_store.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")

const PRODUCT_ID := "com.aetherspaceprogram.fullunlock"
const BUNDLE_ID := "com.aetherspaceprogram.game"

static var _in_flight: bool = false
static var _pending_messages: Array[String] = []
static var _last_shown_message: String = ""


class NullStore extends RefCounted:
	## Web / unavailable platform: never owned, no fake payment.
	func platform_name() -> String:
		return "null"

	func is_available() -> bool:
		return false

	const PRODUCT_ID := "com.aetherspaceprogram.fullunlock"
	const BUNDLE_ID := "com.aetherspaceprogram.game"

	func get_products() -> Array:
		return [{
			"id": PRODUCT_ID,
			"bundle_id": BUNDLE_ID,
			"type": "non_consumable",
			"title": "Full Game Unlock",
			"description": "Unlock all worlds, missions and parts.",
			"price": "",
			"available": false,
		}]

	func purchase(product_id: String) -> Dictionary:
		return {
			"ok": false,
			"status": "unavailable",
			"product_id": product_id,
			"message": "Store is unavailable on this platform.",
			"platform": platform_name(),
		}

	func restore() -> Dictionary:
		return {
			"ok": false,
			"status": "unavailable",
			"products": [],
			"message": "Store is unavailable on this platform.",
			"platform": platform_name(),
		}

	func get_owned() -> Array:
		return []


class MockStore extends RefCounted:
	## Scripted test adapter. Outcomes: success, cancelled, pending/deferred,
	## failed, already_owned; restore: found, empty, failed.
	var _purchase_queue: Array = []
	var _restore_queue: Array = []

	func _init(purchases: Array = [], restores: Array = []) -> void:
		_purchase_queue = purchases.duplicate()
		_restore_queue = restores.duplicate()

	func platform_name() -> String:
		return "mock"

	func is_available() -> bool:
		return true

	func queue_purchase(status: String) -> void:
		_purchase_queue.append(str(status).to_lower())

	func queue_restore(status: String) -> void:
		_restore_queue.append(str(status).to_lower())

	func set_purchase_outcomes(outcomes: Array) -> void:
		_purchase_queue = outcomes.duplicate()

	func set_restore_outcomes(outcomes: Array) -> void:
		_restore_queue = outcomes.duplicate()

	const PRODUCT_ID := "com.aetherspaceprogram.fullunlock"
	const BUNDLE_ID := "com.aetherspaceprogram.game"

	func get_products() -> Array:
		return [{
			"id": PRODUCT_ID,
			"bundle_id": BUNDLE_ID,
			"type": "non_consumable",
			"title": "Full Game Unlock",
			"description": "Unlock all worlds, missions and parts.",
			"price": "",
			"available": true,
		}]

	func purchase(product_id: String) -> Dictionary:
		var status := "success"
		if not _purchase_queue.is_empty():
			status = str(_purchase_queue.pop_front()).to_lower()
		if status == "deferred":
			status = "pending"
		match status:
			"success":
				return {"ok": true, "status": "success", "product_id": product_id, "message": "Purchase complete.", "platform": platform_name()}
			"cancelled", "canceled":
				return {"ok": false, "status": "cancelled", "product_id": product_id, "message": "", "platform": platform_name()}
			"pending":
				return {"ok": false, "status": "pending", "product_id": product_id, "message": "Purchase is pending. The trial stays active until it finishes.", "platform": platform_name()}
			"already_owned":
				return {"ok": true, "status": "already_owned", "product_id": product_id, "message": "Already owned.", "platform": platform_name()}
			_:
				return {"ok": false, "status": "failed", "product_id": product_id, "message": "Purchase could not be completed. Try again later.", "platform": platform_name()}

	func restore() -> Dictionary:
		var status := "empty"
		if not _restore_queue.is_empty():
			status = str(_restore_queue.pop_front()).to_lower()
		match status:
			"found", "restore_found", "success":
				return {"ok": true, "status": "restore_found", "products": [PRODUCT_ID], "message": "Purchase restored.", "platform": platform_name()}
			"failed", "restore_failed", "error":
				return {"ok": false, "status": "restore_failed", "products": [], "message": "Restore could not be completed. Try again later.", "platform": platform_name()}
			_:
				return {"ok": false, "status": "restore_empty", "products": [], "message": "No purchase found to restore.", "platform": platform_name()}

	func get_owned() -> Array:
		return EntitlementsScript.owned_product_ids()


var adapter: RefCounted = null


func _init(adapter_override = null) -> void:
	if adapter_override != null:
		adapter = adapter_override
	else:
		adapter = default_adapter()


static func default_adapter() -> RefCounted:
	if OS.has_feature("web"):
		return NullStore.new()
	if AppleStoreScript.plugin_available():
		return AppleStoreScript.new()
	return NullStore.new()


func set_adapter(adapter_override) -> void:
	adapter = adapter_override


func platform() -> String:
	if adapter != null and adapter.has_method("platform_name"):
		return str(adapter.call("platform_name"))
	return "null"


func is_available() -> bool:
	return adapter != null and bool(adapter.call("is_available"))


func get_products() -> Array:
	if adapter == null:
		return []
	var out = adapter.call("get_products")
	return out if out is Array else []


func get_owned() -> Array:
	return EntitlementsScript.owned_product_ids()


static func set_in_flight(value: bool) -> void:
	_in_flight = bool(value)
	if not _in_flight:
		_flush_pending()


static func is_in_flight() -> bool:
	return _in_flight


static func get_last_shown_message() -> String:
	return _last_shown_message


static func drain_pending_messages() -> Array:
	var out := _pending_messages.duplicate()
	_pending_messages.clear()
	return out


static func _flush_pending() -> void:
	if _pending_messages.is_empty():
		return
	_last_shown_message = _pending_messages[_pending_messages.size() - 1]
	_pending_messages.clear()


func _deliver(result: Dictionary) -> Dictionary:
	result["success"] = bool(result.get("ok", false))
	if not result.has("already_owned"):
		result["already_owned"] = str(result.get("status", "")) == "already_owned"
	var msg := str(result.get("message", ""))
	if msg == "":
		result["message_suppressed"] = false
		return result
	if _in_flight:
		result["message_suppressed"] = true
		_pending_messages.append(msg)
		return result
	result["message_suppressed"] = false
	_last_shown_message = msg
	message_shown.emit(msg)
	return result


func purchase(product_id: String = PRODUCT_ID) -> Dictionary:
	var pid := str(product_id).strip_edges()
	if pid == "":
		pid = PRODUCT_ID
	if pid != PRODUCT_ID:
		return _deliver({
			"ok": false, "status": "failed", "product_id": pid,
			"message": "That product is not available.", "owned": get_owned(), "platform": platform(),
		})
	if EntitlementsScript.is_full_unlocked():
		return _deliver({
			"ok": true, "status": "already_owned", "product_id": pid,
			"message": "Already owned.", "owned": get_owned(), "platform": platform(),
		})
	if adapter == null:
		adapter = default_adapter()
	var raw = adapter.call("purchase", pid)
	var res: Dictionary = raw if raw is Dictionary else {}
	var status := str(res.get("status", "failed")).to_lower()
	var out := {
		"ok": false, "status": status, "product_id": pid,
		"message": str(res.get("message", "")), "owned": get_owned(), "platform": platform(),
	}
	if status == "success":
		EntitlementsScript.grant_entitlement(pid)
		out["ok"] = true
		out["owned"] = get_owned()
		if str(out.message) == "":
			out["message"] = "Purchase complete."
	elif status == "already_owned":
		# One grant path; set_entitlement dedups so an existing entitlement is
		# never written twice. Adapter-reported ownership is persisted once.
		EntitlementsScript.grant_entitlement(pid)
		out["ok"] = true
		out["owned"] = get_owned()
		if str(out.message) == "":
			out["message"] = "Already owned."
	elif status == "pending":
		out["ok"] = false
		if str(out.message) == "":
			out["message"] = "Purchase is pending. The trial stays active until it finishes."
	elif status == "cancelled" or status == "canceled":
		out["status"] = "cancelled"
		out["ok"] = false
		out["message"] = ""
	elif status == "unavailable":
		out["ok"] = false
		if str(out.message) == "":
			out["message"] = "Store is unavailable on this platform."
	else:
		out["status"] = "failed"
		out["ok"] = false
		if str(out.message) == "":
			out["message"] = "Purchase could not be completed. Try again later."
	return _deliver(out)


func restore() -> Dictionary:
	if adapter == null:
		adapter = default_adapter()
	var raw = adapter.call("restore")
	var res: Dictionary = raw if raw is Dictionary else {}
	var status := str(res.get("status", "restore_failed")).to_lower()
	var out := {
		"ok": false, "status": status, "products": [],
		"message": str(res.get("message", "")), "owned": get_owned(), "platform": platform(),
	}
	if status == "restore_found" or status == "found" or status == "success":
		var found: Array = []
		var products_raw = res.get("products", [PRODUCT_ID])
		if products_raw is Array:
			for item in products_raw:
				if str(item) == PRODUCT_ID:
					found.append(PRODUCT_ID)
		if found.is_empty():
			found.append(PRODUCT_ID)
		for item in found:
			EntitlementsScript.grant_entitlement(str(item))
		out["ok"] = true
		out["status"] = "restore_found"
		out["products"] = found
		out["owned"] = get_owned()
		if str(out.message) == "":
			out["message"] = "Purchase restored."
	elif status == "restore_empty" or status == "empty" or status == "none":
		out["status"] = "restore_empty"
		out["ok"] = false
		if str(out.message) == "":
			out["message"] = "No purchase found to restore."
	elif status == "unavailable":
		out["ok"] = false
		if str(out.message) == "":
			out["message"] = "Store is unavailable on this platform."
	else:
		out["status"] = "restore_failed"
		out["ok"] = false
		if str(out.message) == "":
			out["message"] = "Restore could not be completed. Try again later."
	return _deliver(out)


## Resolve a pending mock purchase in tests (not used on web).
func resolve_pending(status: String = "success") -> Dictionary:
	if EntitlementsScript.is_full_unlocked():
		return _deliver({"ok": true, "status": "already_owned", "product_id": PRODUCT_ID, "message": "Already owned.", "owned": get_owned(), "platform": platform()})
	if str(status).to_lower() == "success":
		EntitlementsScript.grant_entitlement(PRODUCT_ID)
		return _deliver({"ok": true, "status": "success", "product_id": PRODUCT_ID, "message": "Purchase complete.", "owned": get_owned(), "platform": platform()})
	return _deliver({"ok": false, "status": "cancelled", "product_id": PRODUCT_ID, "message": "", "owned": get_owned(), "platform": platform()})
