extends SceneTree
func _initialize() -> void:
	var m := OrbitalSession.new(); m.seed_earth_orbit()
	var s := m.active(); s.fuel = 1200000; s.max_fuel = 1200000
	var p := m.navigator.find_mars_window(0,s.state.radius(),s.dry_mass,100000,s.isp)
	InterplanetaryGuidance.start(m,s,p)
	var f := s.state.copy()
	OrbitalMechanics.coast(f,s.navigation.deadline, m.mu)
	var v := Vector3(s.navigation.excess[0],s.navigation.excess[1],s.navigation.excess[2])
	var desired := InterplanetaryGuidance.velocity_for_asymptote(f,v,m.mu)
	print("GEOMETRY ",s.navigation," inf=",v.length()," dv=",(desired-Vector3(f.vx,f.vy,f.vz)).length()," gamma=",asin(desired.dot(Vector3(f.x,f.y,f.z).normalized())/desired.length()))
	quit()
