class_name MissionConfig
extends Resource
## SI units. Fixed local frame: +Y altitude, +X offshore, sea level Y=0.
@export var platform_a := Vector3(900,0,60)
@export var platform_b := Vector3(3500,0,-60)
@export var ship_apogee := 135000.0
@export var separation_speed := 220.0
@export var ship_ascent_reserve := 90000.0
@export var recovery_timeout := 1100.0
