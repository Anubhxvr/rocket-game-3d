class_name SurfacePropellantPlant
extends RefCounted
## Illustrative solar ISRU: finite local ice, atmospheric CO2, explicit energy and mass balances.
const KIT_MASS := 18000.0
const WATER_PER_KG := 2.25/4.6
const CO2_PER_KG := 2.75/4.6
const OXYGEN_SURPLUS_PER_KG := 0.4/4.6
const JOULES_PER_KG := 30000000.0
const ARRAY_WATTS := 6000000.0
const BATTERY_CAPACITY := 3600000000.0
var deployed := false
var water_remaining := 3000000.0
var propellant := 0.0
var capacity := 1200000.0
var battery := 0.0
var produced := 0.0
var transferred := 0.0
var water_used := 0.0
var co2_used := 0.0
var oxygen_vented := 0.0
var energy_generated := 0.0
var energy_spent := 0.0
var output_rate := 0.0
# Integral of max(0,A*cos(theta)+B), valid across nights and any number of rotations.
static func _primitive(theta: float, a: float, b: float) -> float:
	var edge := acos(clampf(-b/a,-1,1))
	var cycles := floorf((theta+edge)/TAU)
	var u := minf(fposmod(theta+edge,TAU),2*edge)
	return cycles*(2*a*sin(edge)+2*b*edge)+a*(sin(u-edge)+sin(edge))+b*u
static func solar_exposure(start: float, finish: float, a: float, b: float) -> float:
	if a < 1e-12: return maxf(0,b)*(finish-start)
	if b >= a: return maxf(0,a*(sin(finish)-sin(start))+b*(finish-start))
	if b <= -a: return 0
	return maxf(0,_primitive(finish,a,b)-_primitive(start,a,b))
static func generated_joules(dt: float, epoch: float, frame: SurfaceFrame, navigator: SolarNavigator, watts: float, body_name: String = "Mars") -> float:
	var mars := navigator.state_at(body_name,epoch-dt*0.5)
	if not mars or dt <= 0: return 0
	var sun := Vector3(-mars.x,-mars.y,-mars.z).normalized()
	var a := cos(frame.latitude)*sqrt(sun.x*sun.x+sun.y*sun.y)
	var b := sin(frame.latitude)*sun.z
	var azimuth := atan2(sun.y,sun.x)
	var start := frame.longitude+frame.rotation_rate*(epoch-dt)-azimuth
	var finish := start+frame.rotation_rate*dt
	var exposure := solar_exposure(start,finish,a,b)/frame.rotation_rate
	return watts*pow(SolarNavigator.AU/mars.radius(),2)*exposure
func tick(dt: float, epoch: float, frame: SurfaceFrame, navigator: SolarNavigator) -> void:
	output_rate = 0
	if not deployed or dt <= 0: return
	var generation := generated_joules(dt,epoch,frame,navigator,ARRAY_WATTS)
	energy_generated += generation
	var available := battery+generation
	var amount := minf(0.2*dt,minf(capacity-propellant,minf(water_remaining/WATER_PER_KG,available/JOULES_PER_KG)))
	amount = maxf(0,amount)
	water_remaining = maxf(0,water_remaining-amount*WATER_PER_KG)
	water_used += amount*WATER_PER_KG
	co2_used += amount*CO2_PER_KG
	oxygen_vented += amount*OXYGEN_SURPLUS_PER_KG
	produced += amount
	propellant += amount
	energy_spent += amount*JOULES_PER_KG
	battery = clampf(available-amount*JOULES_PER_KG,0,BATTERY_CAPACITY)
	output_rate = amount/dt
func refuel(ship: FlightController) -> float:
	if not deployed or not ship.is_touchdown: return 0
	var amount := minf(propellant,maxf(0,ship.max_propellant-ship.propellant_mass))
	ship.propellant_mass += amount; ship.mass = ship.dry_mass+ship.propellant_mass
	propellant -= amount; transferred += amount
	return amount
func serialize() -> Dictionary:
	return {"deployed":deployed,"water_remaining":water_remaining,"propellant":propellant,"battery":battery,"produced":produced,"transferred":transferred,"water_used":water_used,"co2_used":co2_used,"oxygen_vented":oxygen_vented,"energy_generated":energy_generated,"energy_spent":energy_spent}
func restore(data: Dictionary) -> void:
	if data.is_empty(): return
	for key in serialize(): set(key,data[key])
