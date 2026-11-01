class_name SurfaceFrame
extends RefCounted
## Earth-fixed local tangent frame. Inertial subtraction is double precision before rendering.
const EARTH_RADIUS := 6371000.0
const OMEGA := 7.292115e-5
var longitude := 0.0
var latitude := 0.0
var body_radius := EARTH_RADIUS
var rotation_rate := OMEGA

func basis_at(epoch: float) -> Basis:
	var angle := longitude+rotation_rate*epoch
	var up := Vector3(cos(latitude)*cos(angle),cos(latitude)*sin(angle),sin(latitude))
	var east := Vector3(-sin(angle),cos(angle),0)
	return Basis(east,up,east.cross(up))

func position_at(state: OrbitalState, epoch: float) -> Vector3:
	var angle := longitude+rotation_rate*epoch
	var dx := state.x-body_radius*cos(latitude)*cos(angle)
	var dy := state.y-body_radius*cos(latitude)*sin(angle)
	var dz := state.z-body_radius*sin(latitude)
	var horizontal := cos(angle)*dx+sin(angle)*dy
	return Vector3(-sin(angle)*dx+cos(angle)*dy,cos(latitude)*horizontal+sin(latitude)*dz,sin(latitude)*horizontal-cos(latitude)*dz)

func velocity_at(state: OrbitalState, epoch: float) -> Vector3:
	var angle := longitude+rotation_rate*epoch
	var dx := state.vx+rotation_rate*state.y
	var dy := state.vy-rotation_rate*state.x
	var horizontal := cos(angle)*dx+sin(angle)*dy
	return Vector3(-sin(angle)*dx+cos(angle)*dy,cos(latitude)*horizontal+sin(latitude)*state.vz,sin(latitude)*horizontal-cos(latitude)*state.vz)

func to_inertial(position: Vector3, velocity: Vector3, epoch: float) -> OrbitalState:
	var angle := longitude+rotation_rate*epoch
	var x := (body_radius+position.y)*cos(latitude)*cos(angle)-position.x*sin(angle)+position.z*sin(latitude)*cos(angle)
	var y := (body_radius+position.y)*cos(latitude)*sin(angle)+position.x*cos(angle)+position.z*sin(latitude)*sin(angle)
	var z := (body_radius+position.y)*sin(latitude)-position.z*cos(latitude)
	var result := preload("res://scripts/orbital_state.gd").new([x,y,z],[-sin(angle)*velocity.x+cos(latitude)*cos(angle)*velocity.y+sin(latitude)*cos(angle)*velocity.z-rotation_rate*y,cos(angle)*velocity.x+cos(latitude)*sin(angle)*velocity.y+sin(latitude)*sin(angle)*velocity.z+rotation_rate*x,sin(latitude)*velocity.y-cos(latitude)*velocity.z])

	result.epoch = epoch
	return result

func transform_from(other: SurfaceFrame, epoch: float) -> Transform3D:
	assert(is_equal_approx(body_radius,other.body_radius),"Use a central-body transition between planetary frames.")
	var source_origin := other.to_inertial(Vector3.ZERO,Vector3.ZERO,epoch)
	var rotation := basis_at(epoch).transposed()*other.basis_at(epoch)
	return Transform3D(rotation,position_at(source_origin,epoch))
