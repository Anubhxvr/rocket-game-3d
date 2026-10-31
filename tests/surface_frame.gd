extends SceneTree
func _initialize() -> void:
	var failures: Array[String] = []
	for longitude in [0.0,1.2,-2.9]:
		var frame = preload("res://scripts/surface_frame.gd").new()
		frame.longitude = longitude
		for epoch in [0.0,800.0,20000000.0]:
			var position := Vector3(300,4000,-80)
			var velocity := Vector3(130,-25,4)
			var state = frame.to_inertial(position,velocity,epoch)
			if frame.position_at(state,epoch).distance_to(position) > 0.001: failures.append("Position round trip")
			if frame.velocity_at(state,epoch).distance_to(velocity) > 0.0001: failures.append("Velocity round trip")
			if absf(frame.basis_at(epoch).determinant()-1) > 0.000001: failures.append("Frame not right handed")
	var a = preload("res://scripts/surface_frame.gd").new()
	var b = preload("res://scripts/surface_frame.gd").new()
	b.longitude = 0.08
	var relative: Transform3D = b.transform_from(a,123)
	var inverse: Transform3D = a.transform_from(b,123)
	if (inverse*(relative*Vector3(300,4000,-80))).distance_to(Vector3(300,4000,-80)) > 0.1: failures.append("Coordinated origin round trip")
	print("SURFACE FRAME ","PASS" if failures.is_empty() else "FAIL"," ",failures)
	quit(0 if failures.is_empty() else 1)
