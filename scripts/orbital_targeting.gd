class_name OrbitalTargeting
extends RefCounted
## Double-precision differential correction for short-arc Lambert cancellation.
static func cross(a: Array, b: Array) -> Array:
	return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
static func dot(a: Array, b: Array) -> float:
	return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
static func intercept(state: OrbitalState, target: PackedFloat64Array, duration: float, mu: float, guess: PackedFloat64Array) -> Dictionary:
	if duration <= 0 or guess.size() != 3: return {}
	var velocity := Array(guess)
	for iteration in 12:
		var initial := OrbitalState.new([state.x,state.y,state.z],velocity)
		var end := initial.copy()
		if not OrbitalMechanics.coast(end,duration,mu): return {}
		var residual := [target[0]-end.x,target[1]-end.y,target[2]-end.z]
		if sqrt(dot(residual,residual)) < 0.5:
			return {"departure":PackedFloat64Array(velocity),"arrival":PackedFloat64Array([end.vx,end.vy,end.vz])}
		var columns: Array = []
		for axis in 3:
			var changed := velocity.duplicate()
			changed[axis] += 0.1
			var trial := OrbitalState.new([state.x,state.y,state.z],changed)
			if not OrbitalMechanics.coast(trial,duration,mu): return {}
			columns.append([(trial.x-end.x)/0.1,(trial.y-end.y)/0.1,(trial.z-end.z)/0.1])
		var determinant := dot(columns[0],cross(columns[1],columns[2]))
		if absf(determinant) < 1e-9: return {}
		var delta := [dot(residual,cross(columns[1],columns[2]))/determinant,dot(columns[0],cross(residual,columns[2]))/determinant,dot(columns[0],cross(columns[1],residual))/determinant]
		if sqrt(dot(delta,delta)) > 200000: return {}
		for i in 3: velocity[i] += delta[i]
	return {}
