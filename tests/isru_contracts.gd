extends SceneTree
var failures: Array[String] = []
const Plant = preload("res://scripts/surface_propellant_plant.gd")
func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
func _initialize() -> void:
	check(absf(Plant.solar_exposure(0,TAU,1,0)-2) < 1e-10,"Daily solar integral")
	check(Plant.solar_exposure(PI-0.1,PI+0.1,1,0) == 0,"Night generated sunlight")
	for offset in [-0.8,0.0,0.7]:
		var integral := 0.0
		for i in 20000: integral += maxf(0,cos(-3.7+(i+0.5)*0.001)+offset)*0.001
		check(absf(integral-Plant.solar_exposure(-3.7,16.3,1,offset)) < 0.00001,"Solar horizon integral mismatch")
	var navigator := SolarNavigator.new()
	var frame := SurfaceFrame.new(); frame.body_radius = CelestialBodies.radius("Mars"); frame.rotation_rate = CelestialBodies.rotation("Mars"); frame.latitude = 0.3
	var plant = Plant.new()
	plant.tick(86400,86400,frame,navigator)
	check(plant.produced == 0,"Undeployed plant produced fuel")
	plant.deployed = true
	for i in 3000: plant.tick(16666,25916000+(i+1)*16666.0,frame,navigator)
	check(plant.produced > 900000 and plant.propellant <= plant.capacity,"Time-warp production missing or overflowed")
	check(absf(plant.water_used+plant.co2_used-plant.produced-plant.oxygen_vented) < 0.001,"Chemical mass balance")
	check(absf(plant.water_used+plant.water_remaining-3000000) < 0.001,"Finite ice balance")
	check(plant.energy_spent <= plant.energy_generated+0.01,"Created chemical energy")
	var cloned = Plant.new(); cloned.restore(plant.serialize())
	check(cloned.serialize() == plant.serialize(),"Plant save roundtrip")
	var ship := FlightController.new(); ship.max_propellant = 1200000; ship.propellant_mass = 10000; ship.dry_mass = 81000
	check(plant.refuel(ship) == 0,"Airborne ship refueled")
	ship.is_touchdown = true
	var before: float = plant.propellant+ship.propellant_mass
	var moved: float = plant.refuel(ship)
	check(moved > 0 and ship.propellant_mass <= ship.max_propellant and absf(before-plant.propellant-ship.propellant_mass) < 0.0001,"Surface transfer conservation")
	ship.free()
	var limited = Plant.new(); limited.deployed = true; limited.water_remaining = 0.5
	for i in 20: limited.tick(86400,25916000+(i+1)*86400,frame,navigator)
	check(limited.water_remaining == 0 and absf(limited.produced-0.5/Plant.WATER_PER_KG) < 1e-7,"Ice exhaustion was bypassed")
	FileAccess.open("res://docs/validation/isru-contracts.json",FileAccess.WRITE).store_string(JSON.stringify({"plant":plant.serialize(),"transferred":moved,"failures":failures},"  ",true,true))
	print("ISRU CONTRACTS ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
