class_name TinyNedoCloth
extends Node3D
## Runtime-only node for a separate world-space cloth proxy. See PORT.md.
## Local rewrite of the Apache-2.0 upstream stub. The input resource stays untouched.
const Solver = preload("res://addons/tinynedo/solver.gd")
@export var target_mesh_instance: MeshInstance3D
@export var pin_indices: PackedInt32Array
@export var pin_driver: Node3D
@export var sphere_driver: Node3D
@export_range(0.0, 10.0, 0.001) var sphere_radius := 0.0
@export var floor_y := 0.0
@export var wind_velocity := Vector3.ZERO
@export_range(1, 4) var substeps := 2
@export_range(1, 16) var iterations := 8
@export var density := 0.22
@export var stretch_mu := 46.0
@export var area_ka := 72.0
@export var bending := 0.0016
@export var damping := 0.72
@export var friction := 0.32
var solver := Solver.new()
var original: Mesh
var output := ArrayMesh.new()
var faces: PackedInt32Array
var offsets := PackedVector3Array()
var arrays := []
var prev := Vector3.ZERO
var active := false
var error_text := ""
var fixed := PackedInt32Array()
var with_driver := false

func _reject(why: String) -> void:
	error_text = why
	stop()
	push_error("TinyNedoCloth "+why)

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(target_mesh_instance) or not target_mesh_instance.is_inside_tree():
		_reject("Assign a separate MeshInstance3D inside the tree")
		return
	original = target_mesh_instance.mesh
	if not original or original.get_surface_count() != 1 or target_mesh_instance.get_blend_shape_count() > 0:
		_reject("Expected one surface without morphs")
		return
	if original is ArrayMesh and original.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		_reject("Need triangles")
		return
	arrays = original.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_INDEX] == null or arrays[Mesh.ARRAY_BONES] != null:
		_reject("Use indexed triangles and a non-skinned proxy")
		return
	faces = arrays[Mesh.ARRAY_INDEX]
	var world: PackedVector3Array = target_mesh_instance.global_transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	fixed = pin_indices.duplicate()
	if fixed.is_empty() and arrays[Mesh.ARRAY_COLOR] != null:
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in colors.size():
			if colors[i].r > 0.5:
				fixed.append(i)
	solver.density = density
	solver.bending = bending
	solver.stretch = stretch_mu
	solver.area_stiffness = area_ka
	solver.friction = friction
	solver.damping = damping
	solver.iterations = iterations
	solver.substeps = substeps
	if not solver.setup(world,faces,fixed):
		_reject(solver.issue)
		return
	with_driver = is_instance_valid(pin_driver)
	if with_driver:
		for k in fixed:
			offsets.append(pin_driver.to_local(world[k]))
	if is_instance_valid(sphere_driver):
		prev = sphere_driver.global_position
	arrays[Mesh.ARRAY_TANGENT] = null
	active = true

func _physics_process(dt: float) -> void:
	if not active:
		return
	if not is_instance_valid(target_mesh_instance) or (with_driver and not is_instance_valid(pin_driver)):
		stop()
		return
	if target_mesh_instance.mesh != output and target_mesh_instance.mesh != original:
		stop()
		return
	if with_driver:
		if not solver.set_pin_targets(fixed,pin_driver.global_transform*offsets):
			_reject("Invalid animated pin targets")
			return
	solver.wind = wind_velocity
	solver.floor_y = floor_y
	solver.sphere = Vector4.ZERO
	if is_instance_valid(sphere_driver) and sphere_radius > 0:
		var now := sphere_driver.global_position
		solver.sphere = Vector4(now.x,now.y,now.z,sphere_radius)
		solver.sphere_velocity = (now-prev)/dt
		prev = now
	var p := solver.step(dt)
	if p.is_empty():
		_reject(solver.issue)
		return
	var local := target_mesh_instance.global_transform.affine_inverse()*p
	var norm := PackedVector3Array()
	norm.resize(p.size())
	for k in range(0,faces.size(),3):
		var a := faces[k]
		var b := faces[k+1]
		var c := faces[k+2]
		var normal := (local[c]-local[a]).cross(local[b]-local[a])
		norm[a] += normal
		norm[b] += normal
		norm[c] += normal
	for k in norm.size():
		norm[k] = norm[k].normalized()
	arrays[Mesh.ARRAY_VERTEX] = local
	arrays[Mesh.ARRAY_NORMAL] = norm
	output.clear_surfaces()
	output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	output.surface_set_material(0,original.surface_get_material(0))
	if target_mesh_instance.mesh != output:
		target_mesh_instance.mesh = output

func stop() -> void:
	active = false
	if is_instance_valid(target_mesh_instance) and target_mesh_instance.mesh == output:
		target_mesh_instance.mesh = original
	solver.close()

func _exit_tree() -> void:
	stop()
