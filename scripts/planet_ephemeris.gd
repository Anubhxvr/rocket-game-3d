extends RefCounted
## NASA/JPL Table 1 approximate heliocentric positions, 1800–2050.
const AU_KM := 149597870.7
const J2000 := 2451545.0
const MIN_JD := 2378497.5
const MAX_JD := 2469807.5

static func solve_kepler(mean_anomaly: float, eccentricity: float) -> float:
	var mean := wrapf(mean_anomaly, -PI, PI)
	var eccentric := mean
	for i in 12:
		var change := (eccentric - eccentricity * sin(eccentric) - mean) / (1.0 - eccentricity * cos(eccentric))
		eccentric -= change
		if absf(change) < 1e-12: break
	return eccentric

static func orbital_position(elements: Array, eccentric: float) -> Vector3:
	var a: float = elements[0]
	var e: float = elements[1]
	var inc := deg_to_rad(elements[2])
	var node := deg_to_rad(elements[5])
	var peri := deg_to_rad(elements[4] - elements[5])
	var x := a * (cos(eccentric) - e)
	var y := a * sqrt(1.0 - e * e) * sin(eccentric)
	# Ecliptic z becomes Godot y; negate ecliptic y to preserve handedness.
	return Vector3((cos(peri) * cos(node) - sin(peri) * sin(node) * cos(inc)) * x + (-sin(peri) * cos(node) - cos(peri) * sin(node) * cos(inc)) * y,
		sin(peri) * sin(inc) * x + cos(peri) * sin(inc) * y,
		-((cos(peri) * sin(node) + sin(peri) * cos(node) * cos(inc)) * x + (-sin(peri) * sin(node) + cos(peri) * cos(node) * cos(inc)) * y))

static func elements_at(record: Dictionary, jd: float) -> Array:
	var t := (clampf(jd, MIN_JD, MAX_JD) - J2000) / 36525.0
	var values := []
	for i in 6: values.append(record.elements[i] + record.rates[i] * t)
	return values

static func position_au(record: Dictionary, jd: float) -> Vector3:
	var values := elements_at(record, jd)
	return orbital_position(values, solve_kepler(deg_to_rad(values[3] - values[4]), values[1]))

static func display_position(au: Vector3) -> Vector3:
	# Compress distance for an inspectable atlas. SI/AU calculations stay independent.
	return au.normalized() * sqrt(au.length()) * 80.0

static func circular_speed(mu_km3_s2: float, radius_km: float) -> float:
	return sqrt(mu_km3_s2 / maxf(radius_km, 0.001))
