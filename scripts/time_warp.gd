class_name TimeWarp
extends RefCounted
## Round 5 time warp rules.
## Analytic steps > 4x run only on Kepler rails while coasting in vacuum.
## Physics warp 1x/2x/4x uses more substeps (never scaled forces).
## Warp stops before events (event - 10 s) or before a node burn (node - duration/2).

const ANALYTIC_STEPS := [1.0, 10.0, 100.0, 1000.0, 10000.0, 100000.0, 1000000.0]
const PHYSICS_STEPS := [1.0, 2.0, 4.0]
const EVENT_LEAD_S := 10.0
const MAX_PHYSICS := 4.0

static func is_analytic(multiplier: float) -> bool:
	return multiplier > MAX_PHYSICS

static func is_physics_step(multiplier: float) -> bool:
	for v in PHYSICS_STEPS:
		if absf(multiplier - v) < 1e-9:
			return true
	return false

static func is_valid_step(multiplier: float) -> bool:
	if is_physics_step(multiplier):
		return true
	for v in ANALYTIC_STEPS:
		if absf(multiplier - v) < 1e-9:
			return true
	return false

## Context: { "thrusting": bool, "in_atmosphere": bool }.
## >4x analytic is rejected while thrusting or inside an atmosphere.
## Physics warp <=4x is always available.
static func can_use(multiplier: float, ctx: Dictionary = {}) -> bool:
	if not is_valid_step(multiplier):
		return false
	if not is_analytic(multiplier):
		return true
	if bool(ctx.get("thrusting", false)):
		return false
	if bool(ctx.get("in_atmosphere", false)):
		return false
	return true

## All steps in order for UI +/- buttons: 1x, 2x, 4x, 10x ... 1,000,000x.
static func all_steps() -> Array:
	var out: Array = [1.0, 2.0, 4.0]
	for v in ANALYTIC_STEPS:
		if v > MAX_PHYSICS:
			out.append(v)
	return out

## Next allowed step in direction (+1 / -1); clamps at the ends.
static func step_from(current: float, direction: int, ctx: Dictionary = {}) -> float:
	var steps := all_steps()
	var idx := 0
	var best := INF
	for i in range(steps.size()):
		if absf(float(steps[i]) - current) < best:
			best = absf(float(steps[i]) - current)
			idx = i
	var dir := 1 if direction >= 0 else -1
	var i2 := idx
	for _k in range(steps.size()):
		i2 = clampi(i2 + dir, 0, steps.size() - 1)
		if can_use(float(steps[i2]), ctx):
			return float(steps[i2])
		if i2 == 0 or i2 == steps.size() - 1:
			break
	# Current step is not allowed: fall back to 1x physics.
	return 1.0

## Manual flight input drops warp to 1x.
static func after_manual_input(current: float) -> float:
	return 1.0 if current > 1.0 else current

## Time at which warp must stop for an event: event_time - 10 s.
static func event_stop_time(event_time: float) -> float:
	return maxf(0.0, event_time - EVENT_LEAD_S)

## Time at which warp must stop for a node burn: node_time - duration / 2.
static func node_stop_time(node_time: float, burn_duration: float) -> float:
	return maxf(0.0, node_time - maxf(0.0, burn_duration) * 0.5)

## Physics substeps per simulated step for a given multiplier (more substeps, same forces).
static func substeps(multiplier: float, base_tick: float = 1.0 / 60.0) -> Array:
	if is_analytic(multiplier):
		return []
	var count := int(round(clampf(multiplier, 1.0, MAX_PHYSICS)))
	var out: Array = []
	for _i in range(count):
		out.append(base_tick)
	return out

## Analytic jump along a two-body conic with an event stop clamp.
static func analytic_advance(state: Dictionary, mu: float, dt: float, stop_at_time: float, now: float) -> Dictionary:
	var step := dt
	if stop_at_time > now:
		step = minf(dt, stop_at_time - now)
	var next_state: Dictionary = OrbitMath.propagate(state, mu, step)
	return {"state": next_state, "dt": step}

## Symplectic velocity-Verlet step used by physics warp checks: forces are evaluated
## at fixed dt substeps, never scaled by the warp multiplier.
static func integrate_step(state: Dictionary, mu: float, accel_inertial: Vector3, dt: float) -> Dictionary:
	var r: Vector3 = Vector3(float(state.x), float(state.y), float(state.z))
	var v: Vector3 = Vector3(float(state.vx), float(state.vy), float(state.vz))
	var r_mag := maxf(r.length(), 1.0)
	var g0 := -r * (mu / (r_mag * r_mag * r_mag))
	var a0 := g0 + accel_inertial
	var r1 := r + v * dt + a0 * (0.5 * dt * dt)
	var r1_mag := maxf(r1.length(), 1.0)
	var g1 := -r1 * (mu / (r1_mag * r1_mag * r1_mag))
	var a1 := g1 + accel_inertial
	var v1 := v + (a0 + a1) * (0.5 * dt)
	return OrbitMath.make_state(r1.x, r1.y, r1.z, v1.x, v1.y, v1.z)

## Simulate a prograde finite burn from an initial state with substep physics.
## multiplier = 1, 2 or 4: the simulated second uses 1/(60*multiplier)-s substeps
## (more substeps per second, same forces). Returns the final state.
static func simulate_burn(state: Dictionary, mu: float, dv_target: float, accel: float, multiplier: float = 1.0, burn_seconds: float = 0.0) -> Dictionary:
	var cur := OrbitMath.state_copy(state)
	var sub := 1.0 / (60.0 * clampf(multiplier, 1.0, MAX_PHYSICS))
	var total := burn_seconds if burn_seconds > 0.0 else dv_target / maxf(accel, 1e-6)
	var steps := int(round(total / sub))
	var remaining := dv_target
	for _i in range(steps):
		if remaining <= 1e-9:
			break
		var dir := _prograde_dir(cur)
		var step_dv := accel * sub
		# Finite burn ends within the last substep.
		if step_dv > remaining:
			var sub_step: float = remaining / accel
			cur = integrate_step(cur, mu, dir * accel, sub_step)
			break
		cur = integrate_step(cur, mu, dir * accel, sub)
		remaining -= step_dv
	return cur

static func _prograde_dir(state: Dictionary) -> Vector3:
	var r := Vector3(float(state.x), float(state.y), float(state.z))
	var v := Vector3(float(state.vx), float(state.vy), float(state.vz))
	var h := r.cross(v)
	if h.length_squared() < 1e-6:
		return v.normalized() if v.length_squared() > 1e-9 else Vector3.RIGHT
	var p := h.cross(r)
	if p.length_squared() < 1e-12:
		return v.normalized()
	return p.normalized()
