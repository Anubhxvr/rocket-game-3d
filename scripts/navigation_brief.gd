extends RefCounted
## Read-only presentation of canonical guidance; never issues commands or predicts unsupported outcomes.
const PHASES := {
	"DEPARTURE_COAST":"Coast to departure", "DEPARTURE_BURN":"Departure burn",
	"ESCAPE_COAST":"Coast to planetary escape", "SOLAR_COAST":"Interplanetary cruise",
	"CORRECTION_COAST":"Coast to course correction", "CORRECTION_BURN":"Course correction",
	"APPROACH_BURN":"Setting arrival altitude", "CAPTURE_COAST":"Coast to capture",
	"CAPTURE_BURN":"Braking into orbit", "MARS_ORBIT":"Mars orbit achieved", "EARTH_ORBIT":"Earth orbit achieved",
	"DEORBIT_WAIT_COAST":"Waiting for land overflight", "DEORBIT_BURN":"Lowering periapsis",
	"ENTRY_COAST":"Coast to atmospheric entry", "ATMOSPHERIC_ENTRY":"Atmospheric braking",
	"LANDING_APPROACH":"Powered landing approach", "SURFACE_HANDOFF":"Surveying landing terrain",
	"SURFACE_ACTIVE":"Surface operations", "SURFACE_ASCENT":"Climbing to orbit", "DESCENT_ABORTED":"Descent aborted",
	"PLANE_COAST":"Coast to orbital plane node", "PLANE_BURN":"Matching orbital planes",
	"TRANSFER_FIRST_BURN":"Entering phasing orbit", "FIRST_TRANSFER_COAST":"Coast to phasing orbit",
	"CIRCULARIZE_PHASE_BURN":"Settling into phasing orbit", "PHASING_COAST":"Waiting for target alignment",
	"TRANSFER_TARGET_BURN":"Transferring to target orbit", "TARGET_TRANSFER_COAST":"Coast to target orbit",
	"CIRCULARIZE_TARGET_BURN":"Matching target orbit"
}
static func duration(seconds: float) -> String:
	var value := maxi(0,int(ceil(seconds)))
	if value >= 86400: return "%d d %d h" % [value/86400,(value%86400)/3600]
	if value >= 3600: return "%d h %d min" % [value/3600,(value%3600)/60]
	if value >= 60: return "%d min %d s" % [value/60,value%60]
	return "%d s" % value
static func describe(ship: OrbitalCraft, epoch: float) -> Dictionary:
	if ship.navigation.is_empty() and ship.maneuver.is_empty(): return {}
	var rendezvous := ship.navigation.is_empty()
	var n := ship.maneuver if rendezvous else ship.navigation
	var phase: String = n.get("phase","")
	var terminal := phase in ["MARS_ORBIT","EARTH_ORBIT"]
	var surface := phase in ["DEORBIT_WAIT_COAST","DEORBIT_BURN","ENTRY_COAST","ATMOSPHERIC_ENTRY","LANDING_APPROACH","SURFACE_HANDOFF","DESCENT_ABORTED"]
	var objective := "%s → %s" % [str(n.get("source",ship.center)).to_upper(),str(n.get("destination",ship.center)).to_upper()]
	if rendezvous: objective = "RENDEZVOUS / TARGET #%03d" % ship.target_id
	elif surface: objective = ship.center.to_upper()+" LANDING"
	elif phase == "SURFACE_ASCENT": objective = ship.center.to_upper()+" ASCENT"
	elif phase == "SURFACE_ACTIVE": objective = ship.center.to_upper()+" SURFACE"
	elif terminal: objective = ship.center.to_upper()+" ORBIT"
	var mode := "AUTOPILOT" if ship.autopilot else "MANUAL GUIDANCE"
	if terminal: mode = "MANEUVER COMPLETE"
	var next := "Follow the guidance marker; take over with the flight controls."
	if phase.ends_with("COAST"):
		next = ("Next alignment in " if rendezvous else "Next maneuver in ")+duration(float(n.get("deadline",epoch))-epoch-(90 if rendezvous else 0))
	elif phase.ends_with("BURN") or phase in ["SURFACE_ASCENT","LANDING_APPROACH"]:
		next = "Throttle target %.0f%% · engine response %.0f%%" % [ship.throttle_target*100,ship.throttle*100]
	elif phase == "ATMOSPHERIC_ENTRY": next = "Atmospheric braking; powered approach follows."
	elif phase == "SURFACE_HANDOFF": next = "Checking slope, roughness and 25 m clearance."
	elif terminal: next = "Choose the next maneuver or a surface landing."
	elif phase == "DESCENT_ABORTED": next = "Review the warning before resuming flight."
	if ship.status == "LANDED": mode = "TOUCHDOWN CONFIRMED"; next = "Open surface controls for the next operation."
	var margin := ""
	var caution := ""
	var critical := false
	if (surface or phase == "SURFACE_ACTIVE") and ship.status != "LANDED":
		margin = "Landing propellant: %.1f t" % (ship.fuel/1000)
		if ship.fuel < 3000: caution = "Landing propellant critically low."; critical = true
	elif n.has("reserve") and ship.status != "LANDED":
		var amount: float = ship.fuel-float(n.reserve)
		margin = "Above landing reserve: %.1f t" % (amount/1000)
		if amount < 0: caution = "Below planned landing reserve by %.1f t" % (-amount/1000)
	if phase.ends_with("BURN") and ship.engines.count(true) == 0:
		caution = "All engines disabled; enable engines before the burn."
		critical = true
	if ship.status in ["COLLISION","OUTSIDE ENVELOPE"] or phase == "DESCENT_ABORTED":
		mode = "GUIDANCE STOPPED"; caution = "Flight cannot continue automatically; review the warning."; critical = true
	return {"objective":objective,"mode":mode,"phase":PHASES.get(phase,phase.replace("_"," ").capitalize()),"next":next,"margin":margin,"caution":caution,"critical":critical}
