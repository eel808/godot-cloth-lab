extends SceneTree
const ClothNode = preload("res://addons/tinynedo/tiny_nedo_cloth.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var target := MeshInstance3D.new()
	var original := PlaneMesh.new()
	original.size = Vector2(.6,.6)
	original.subdivide_depth = 7
	original.subdivide_width = 7
	target.mesh = original
	target.position = Vector3(1,1.2,0)
	target.rotation.z = 0.15
	root.add_child(target)
	var driver := Node3D.new()
	root.add_child(driver)
	var node := ClothNode.new()
	node.target_mesh_instance = target
	node.pin_indices = PackedInt32Array([0,8])
	node.pin_driver = driver
	root.add_child(node)
	if not node.active:
		printerr("NODE_FAILED ",node.error_text)
		quit(2)
		return
	node.set_physics_process(false)
	var v0: PackedVector3Array = original.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var refpos := target.to_global(v0[0])
	var drift := 0.0
	for i in 30:
		driver.position.x += .002
		node._physics_process(1.0/60.0)
		var v: PackedVector3Array = target.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		drift = maxf(drift,(target.to_global(v[0])-refpos).distance_to(driver.position))
	var output: PackedVector3Array = target.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var move := v0[-1].distance_to(output[-1])
	var unchanged: bool = original.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == v0
	node.stop()
	print("NODE_TEST drift=",drift," moved=",move," restored=",target.mesh==original," untouched=",unchanged)
	if drift < 1e-5 and move > .02 and target.mesh==original and unchanged:
		print("NODE_PASS")
		quit(0)
	else:
		quit(3)

