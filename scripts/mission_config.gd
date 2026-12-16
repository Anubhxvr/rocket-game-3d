class_name MissionConfig
extends Resource
## SI units. Fixed local frame: +Y altitude, +X offshore, sea level Y=0.
@export var platform_a := Vector3(900,0,60)
@export var platform_b := Vector3(45000,0,-60)
@export var ship_apogee := 65000.0
@export var separation_altitude := 30000.0
@export var separation_speed := 900.0
@export var ship_ascent_reserve := 100000.0
@export var recovery_timeout := 900.0
