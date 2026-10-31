
extends SceneTree
func _init():
    var scn = load('res://scenes/rocket_stack.tscn')
    var s = scn.instantiate()
    root.add_child(s)
    print('Inverse inertia tensor basis:', s.get_inverse_inertia_tensor())
    print('Physics direct state inertia:', PhysicsServer3D.body_get_direct_state(s.get_rid()).inverse_inertia)
    quit(0)
