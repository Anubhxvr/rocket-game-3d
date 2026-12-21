extends RefCounted
## Round 11 Help content: the one place all how-to copy lives. Screens reference
## article ids only. Schema per article:
##   {id, category, title, steps[], diagram, keywords[]}
## Controls/Reference steps may use "left|keyboard|touch" cells for tables.

const CATEGORIES := ["Quick Start", "Controls", "Flight", "Building", "Reference"]

const QUICK_TOPIC_IDS := [
	"hangar_2d", "quick_pick_rocket", "quick_check_pad", "quick_ignite_stage", "quick_reach_orbit",
	"flight_throttle", "flight_staging", "flight_warp",
	"flight_landing", "building_part_preview", "building_ghost", "building_stages",
]

const SCREEN_ARTICLES := {
	"title": "hangar_2d",
	"hangar_2d": "hangar_2d",
	"mission_control": "hangar_2d",
	"pad": "quick_check_pad",
	"hud": "controls_flight",
	"hud_hint": "controls_flight",
	"builder": "building_part_preview",
	"builder_presets": "building_presets",
	"builder_part_card": "building_part_preview",
	"builder_ghost": "building_ghost",
	"pause": "quick_pick_rocket",
	"settings_controls": "controls_flight",
	"results": "quick_reach_orbit",
	"campaign": "campaign_ladder",
	"campaign_ladder": "campaign_ladder",
	"tech_tree": "tech_tree",
	"builder_tech_tree": "tech_tree",
}

const HINT_ARTICLES := {
	"steer": "controls_flight",
	"throttle": "flight_throttle",
	"stage": "flight_staging",
	"warp": "flight_warp",
	"lights": "controls_flight",
	"target": "quick_reach_orbit",
	"landing": "flight_landing",
}

const ARTICLES := [
	{
		"id": "hangar_2d",
		"category": "Quick Start",
		"title": "Build in the hangar",
		"steps": [
			"On a fresh pad, tap the amber action for Engine, then Tank, then Nose. Fins are optional and fill with the standard fin set.",
			"Tap any slot, then tap one of its four part cards to install that part immediately.",
			"Tap Target to choose the destination. HAVE, NEED, lift and READY use that target.",
			"Tap Check Flight to read the Flight Check sheet, then Launch. Fix Rocket on the same pad always offers a live next step.",
		],
		"diagram": "controls",
		"keywords": ["hangar", "build", "slot", "part", "target", "flight check", "launch", "fix rocket", "dv", "lift", "ready"],
	},
	{
		"id": "quick_pick_rocket",
		"category": "Quick Start",
		"title": "Pick a rocket",
		"steps": [
			"Tap a mission card to pick a rocket that can fly it.",
		],
		"diagram": "rocket",
		"keywords": ["rocket", "preset", "mission", "card", "choose", "select", "builder"],
	},
	{
		"id": "quick_check_pad",
		"category": "Quick Start",
		"title": "Check the pad",
		"steps": [
			"Press CONTINUE to roll out on the launch pad.",
		],
		"diagram": "pad",
		"keywords": ["pad", "launch", "continue", "roll out", "mission", "check", "target"],
	},
	{
		"id": "quick_ignite_stage",
		"category": "Quick Start",
		"title": "Ignite and stage",
		"steps": [
			"Hold SPACE or STAGE to lift off, then stage when the booster is empty.",
		],
		"diagram": "ignite",
		"keywords": ["ignite", "space", "stage", "throttle", "lift off", "launch", "booster"],
	},
	{
		"id": "quick_reach_orbit",
		"category": "Quick Start",
		"title": "Reach orbit",
		"steps": [
			"Reach the target altitude and speed, then land both stages softly.",
		],
		"diagram": "orbit",
		"keywords": ["orbit", "target", "altitude", "speed", "land", "landing", "recover", "100 km"],
	},
	{
		"id": "controls_flight",
		"category": "Controls",
		"title": "Flight controls",
		"steps": [
			"Steer|W A S D|Drag right pad",
			"Throttle|Up / Down|Hold THR + / -",
			"Engine on / off|Space|AUTO / Manual",
			"Stage|Enter|Hold STAGE",
			"Autopilot|G|AUTO PILOT",
			"Camera|C|CAMERA",
			"View vehicle|V|Stage chip",
			"Restart|R|PAUSE > Restart",
			"Pause or close|Escape|PAUSE / MORE",
		],
		"diagram": "controls",
		"keywords": ["controls", "keyboard", "touch", "steer", "wasd", "throttle", "space", "stage", "autopilot", "camera", "restart", "pause", "sas", "lights", "help", "keys"],
	},
	{
		"id": "controls_menus",
		"category": "Controls",
		"title": "Menus & builder",
		"steps": [
			"Open Help or close a panel|Escape|BACK / CLOSE",
			"Open the hangar from title|Tap|BUILD ROCKET",
			"Switch UI detail Simple / Advanced|H|PAUSE > Settings",
			"Toggle lights|L|MORE > LIGHTS",
			],
		"diagram": "controls",
		"keywords": ["keyboard", "escape", "back", "hangar", "builder", "hud", "simple", "pro", "lights", "touch"],
	},
	{
		"id": "flight_throttle",
		"category": "Flight",
		"title": "Throttle",
		"steps": [
			"Hold THR + or the Up key to open the engine; THR - or Down closes it.",
			"Manual mode gives direct throttle control; autopilot holds the flight plan.",
		],
		"diagram": "throttle",
		"keywords": ["throttle", "engine", "manual", "autopilot", "thr", "power", "space"],
	},
	{
		"id": "flight_staging",
		"category": "Flight",
		"title": "Staging",
		"steps": [
			"Hold STAGE or Enter (or tap STAGE) at the target altitude and speed to separate.",
			"After separation the booster and ship fly as two vehicles; V switches the view.",
		],
		"diagram": "staging",
		"keywords": ["stage", "staging", "separate", "booster", "ship", "enter", "hold", "switch", "v"],
	},
	{
		"id": "flight_warp",
		"category": "Flight",
		"title": "Time warp",
		"steps": [
			"Tap WARP to cycle time acceleration and coast to the next event.",
			"Warp returns to normal time at burns, staging and atmosphere entry.",
		],
		"diagram": "warp",
		"keywords": ["warp", "time", "coast", "acceleration", "event", "speed"],
	},
	{
		"id": "flight_landing",
		"category": "Flight",
		"title": "Landing",
		"steps": [
			"Keep vertical speed under 4 m/s and touch down inside the landing zone.",
			"Land the booster on Platform A, then recover the ship.",
		],
		"diagram": "landing",
		"keywords": ["landing", "land", "soft", "vertical speed", "platform", "recover", "touchdown", "deorbit"],
	},
	{
		"id": "building_presets",
		"category": "Building",
		"title": "Presets",
		"steps": [
			"Choose a preset or saved rocket to load a complete stack.",
			"SAVE stores your edits; USE applies the rocket to the active mission.",
		],
		"diagram": "preset",
		"keywords": ["presets", "saved", "rocket", "save", "use", "load", "builder", "stack"],
	},
	{
		"id": "building_part_preview",
		"category": "Building",
		"title": "Part preview",
		"steps": [
			"Tap a part to see its thumbnail and key numbers on the part card.",
			"The primary Place button fits the part into its slot on the stack.",
		],
		"diagram": "part_card",
		"keywords": ["part", "preview", "card", "thumbnail", "place", "palette", "stats", "builder", "help"],
	},
	{
		"id": "building_ghost",
		"category": "Building",
		"title": "Ghost placement",
		"steps": [
			"The solar ghost previews the selected part on the ship before it is placed.",
			"A phosphor rim means valid; an alert rim means it cannot go in that slot.",
		],
		"diagram": "ghost",
		"keywords": ["ghost", "placement", "preview", "valid", "invalid", "rim", "place", "attach", "snap"],
	},
	{
		"id": "building_stages",
		"category": "Building",
		"title": "Stages",
		"steps": [
			"Stage 1 is the booster stack; Stage 2 is the ship stack with payload.",
			"Parts show their stage badge; swapping a part updates flight numbers.",
		],
		"diagram": "stages",
		"keywords": ["stages", "stage 1", "stage 2", "booster", "ship", "payload", "badge", "stack", "connector"],
	},
	{
		"id": "ref_alerts",
		"category": "Reference",
		"title": "Alert colors",
		"steps": [
			"Caution|Amber|Amber warning to check soon.",
			"Alert|Red|Red warning; resolve it now.",
			"Good|Phosphor|Phosphor marks ready, locked-free and stamped.",
			"Info|Sky|Sky blue marks labels and navigation.",
		],
		"diagram": "colors",
		"keywords": ["alert", "caution", "warning", "red", "amber", "phosphor", "sky", "colors", "status"],
	},
	{
		"id": "ref_symbols",
		"category": "Reference",
		"title": "Symbols",
		"steps": [
			"▲|Warning|Active flight warning banner.",
			"● / ○|Selected|Filled is active; hollow is available.",
			"Δv|Delta-v|Change in velocity, in m/s.",
			"×|Warp|Time multiplier; 1× is normal time.",
			"?|Help|Opens the matching Help article.",
		],
		"diagram": "symbols",
		"keywords": ["symbols", "icons", "triangle", "delta-v", "dv", "warp", "help", "selected", "badge"],
	},
	{
		"id": "ref_units",
		"category": "Reference",
		"title": "Units",
		"steps": [
			"Altitude|km|Distance above the surface or sea level.",
			"Speed|m/s|Vertical and orbital velocity.",
			"Mass|t|Metric tonnes; 1 t = 1,000 kg.",
			"Thrust|MN|Meganewtons; 1 MN = 1,000,000 N.",
			"Delta-v|m/s|Ideal velocity budget.",
			"TWR|ratio|Thrust divided by weight; above 1 lifts off.",
		],
		"diagram": "units",
		"keywords": ["units", "km", "m/s", "tonnes", "ton", "mn", "twr", "mass", "thrust", "payload", "altitude", "speed"],
	},
	{
		"id": "campaign_ladder",
		"category": "Reference",
		"title": "Campaign ladder",
		"steps": [
			"Campaign orders 15 steps: the three trial flights, then M01 to M12.",
			"Each step opens when the steps before it are done, and first-time wins earn XP.",
		],
		"diagram": "map",
		"keywords": ["campaign", "ladder", "steps", "missions", "xp", "order", "replay", "next", "trial"],
	},
	{
		"id": "tech_tree",
		"category": "Reference",
		"title": "Tech tree",
		"steps": [
			"Tech tree has five tiers and 40 part nodes; tiers 1 and 2 start unlocked.",
			"Earn XP from first-time ladder steps, then unlock paid nodes in tiers 3 to 5.",
		],
		"diagram": "part_card",
		"keywords": ["tech tree", "xp", "unlock", "node", "tier", "parts", "full game", "builder"],
	},
]

static func get_categories() -> Array:
	return CATEGORIES.duplicate()

static func get_articles() -> Array:
	var out: Array = []
	for a in ARTICLES:
		out.append((a as Dictionary).duplicate(true))
	return out

static func get_article(id: String) -> Dictionary:
	for a in ARTICLES:
		if str((a as Dictionary).get("id", "")) == id:
			return (a as Dictionary).duplicate(true)
	return {}

static func has_article(id: String) -> bool:
	return not get_article(id).is_empty()

static func articles_in_category(category: String) -> Array:
	var out: Array = []
	for a in ARTICLES:
		if str((a as Dictionary).get("category", "")) == category:
			out.append((a as Dictionary).duplicate(true))
	return out

static func article_body(article: Dictionary) -> String:
	var parts: Array[String] = []
	for s in article.get("steps", []):
		parts.append(str(s).replace("|", " "))
	return " ".join(PackedStringArray(parts))

static func article_matches(article: Dictionary, query: String) -> bool:
	var q := query.strip_edges().to_lower()
	if q == "":
		return true
	var hay := str(article.get("title", "")).to_lower() + " " + article_body(article).to_lower()
	for kw in article.get("keywords", []):
		hay += " " + str(kw).to_lower()
	return hay.contains(q)

## Filters titles, keywords and body (case-insensitive). Empty query returns all.
static func search(query: String) -> Array:
	var q := query.strip_edges()
	var out: Array = []
	for a in ARTICLES:
		if article_matches(a as Dictionary, q):
			out.append((a as Dictionary).duplicate(true))
	return out

static func first_article_in_category(category: String) -> String:
	var list := articles_in_category(category)
	if list.is_empty():
		return ""
	return str((list[0] as Dictionary).get("id", ""))

static func hint_article(hint_id: String) -> String:
	return str(HINT_ARTICLES.get(hint_id, "controls_flight"))

static func screen_article(screen_name: String) -> String:
	return str(SCREEN_ARTICLES.get(screen_name, "quick_pick_rocket"))

## Returns the category list shown beside "No match".
static func category_list_text() -> String:
	return "  ·  ".join(PackedStringArray(CATEGORIES))
