class_name OrbitalState
extends RefCounted
## Six double scalars in an inertial, planet-centered SI frame. Vector3 is render-only.
var x: float
var y: float
var z: float
var vx: float
var vy: float
var vz: float
var epoch := 0.0

func _init(position: Array = [0.0,0.0,0.0], velocity: Array = [0.0,0.0,0.0]) -> void:
	x = position[0]; y = position[1]; z = position[2]
	vx = velocity[0]; vy = velocity[1]; vz = velocity[2]

func radius() -> float:
	return sqrt(x*x + y*y + z*z)

func speed() -> float:
	return sqrt(vx*vx + vy*vy + vz*vz)

func radial_speed() -> float:
	return (x*vx + y*vy + z*vz) / maxf(1.0, radius())

func packed() -> PackedFloat64Array:
	return PackedFloat64Array([x,y,z,vx,vy,vz,epoch])

func copy() -> OrbitalState:
	var result := OrbitalState.new([x,y,z], [vx,vy,vz])
	result.epoch = epoch
	return result

func relative_position(origin: OrbitalState) -> Vector3:
	# Subtract in double precision before converting to the renderer's float Vector3.
	return Vector3(x-origin.x, y-origin.y, z-origin.z)
