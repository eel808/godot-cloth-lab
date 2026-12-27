extends Node3D
const Solver = preload("res://addons/tinynedo/solver.gd")
const CLOTH = preload("res://cloth.gdshader")
const STUDIO = preload("res://studio.gdshader")
const NX := 44
const NY := 36
const RADIUS := 0.367
const STEP := 1.0/60.0
const PERIOD := 300
var solver := Solver.new()
var panel := MeshInstance3D.new()
var sheet := ArrayMesh.new()
var textile := ShaderMaterial.new()
var orb: MeshInstance3D
var pos := PackedVector3Array()
var uv := PackedVector2Array()
var ix := PackedInt32Array()
var pins := PackedInt32Array()
var frame := 0
var stop_at := 0
var out_path := ""
var paused := false
var ready_gpu := false
var status := Label.new()
var samples := PackedFloat32Array()
var peak_pin := 0.0
var min_gap := 10.0
var peak_move := 0.0
var max_contact := 0
var last_capture := -1
var trace: FileAccess
var cam := Camera3D.new()
var side := 0
var cli := OS.get_cmdline_user_args()

func _mesh(geom: Mesh, at: Vector3, color: Color, metallic := 0.0, rough := 0.42) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metallic
	obj.material_override = mat
	obj.mesh = geom
	obj.position = at
	add_child(obj)
	return obj

func _light(rot: Vector3, color: Color, power: float, shadows := false) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = rot
	sun.light_color = color
	sun.light_energy = power
	sun.light_angular_distance = 3.0
	sun.shadow_enabled = shadows
	sun.directional_shadow_max_distance = 12.0
	sun.shadow_bias = 0.025
	add_child(sun)

func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r*2.0
	m.radial_segments = 64
	m.rings = 32
	return m

func _camera() -> void:
	var views := [Vector3(3.25,2.78,5.35),Vector3(5.9,2.65,1.8),Vector3(-2.8,2.6,-5.6)]
	cam.look_at_from_position(views[side],Vector3(0,1.225,0),Vector3.UP)

func _label(label: Label, at: Vector2, caption: String, size: int, tint: Color) -> void:
	label.text = caption
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	label.position = at
	add_child(label)

func _build() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#152532")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b5cced")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.83
	env.ssao_enabled = true
	env.ssao_radius = 0.25
	env.ssao_intensity = 2.1
	world.environment = env
	add_child(world)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.12
	cam.current = true
	add_child(cam)
	_camera()
	_light(Vector3(-44,-36,0),Color("#fff6e6"),1.62,true)
	_light(Vector3(-19,134,0),Color("#93dfff"),1.7)
	_light(Vector3(-19,42,0),Color("#d8e7ff"),0.49)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(25,25)
	var base := _mesh(floor_mesh,Vector3.ZERO,Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = STUDIO
	base.material_override = mat
	var rod := CylinderMesh.new()
	rod.top_radius = 0.019
	rod.bottom_radius = 0.019
	rod.height = 2.94
	_mesh(rod,Vector3(0,2.38,0),Color("#8491a2"),0.72).rotation.z = PI/2
	for sign_x in [-1.0,1.0]:
		_mesh(_ball(0.05),Vector3(1.47*sign_x,2.38,0),Color("#ffcc78"),0.55)
	orb = _mesh(_ball(RADIUS),_center(0),Color("#ee7641"),0.32,0.32)
	for y in NY+1:
		for x in NX+1:
			var u := float(x)/NX
			var v := float(y)/NY
			var id := y*(NX+1)+x
			var z := 0.044*sin(u*TAU*5.0)*(1.0-v*0.3)+v*0.22
			var point := Vector3((u-0.5)*2.54,2.31-v*1.97,z)
			if y == 0 and x%11 == 0:
				pins.append(id)
				var ring := TorusMesh.new()
				ring.inner_radius = 0.032
				ring.outer_radius = 0.045
				_mesh(ring,Vector3(point.x,2.346,point.z*0.5),Color("#ffc15a"),0.5).rotation.z = PI/2
				_mesh(_ball(.027),point,Color("#ffc15a"),0.42)
			pos.append(point)
			uv.append(Vector2(u,v))
			if x < NX and y < NY:
				var a := id
				var b := id+1
				var c := id+NX+1
				var d := id+NX+2
				if (x+y)%2 == 0:
					ix.append_array(PackedInt32Array([a,b,c,c,b,d]))
				else:
					ix.append_array(PackedInt32Array([a,b,d,a,d,c]))
	textile.shader = CLOTH
	textile.set_shader_parameter("cells",Vector2(NX,NY))
	panel.material_override = textile
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	panel.mesh = sheet
	add_child(panel)
	_surface(pos)
	_label(Label.new(),Vector2(32,28),"tinyNeDO",29,Color("#eef8ff"))
	_label(Label.new(),Vector2(34,70),"GODOT   /   VULKAN",13,Color("#81dadc"))
	_label(Label.new(),Vector2(34,524),"%d VERTICES    /    %d PINS" % [pos.size(),pins.size()],13,Color("#a5c4d8"))
	_label(status,Vector2(34,547),"INITIALIZING",16,Color("#f4c576"))
	_label(Label.new(),Vector2(607,550),"SPACE   pause      R   reset      G   grid      C   view",13,Color("#a5c4d8"))

func _surface(v: PackedVector3Array) -> void:
	var normal := PackedVector3Array()
	normal.resize(v.size())
	for i in v.size():
		var col := i%(NX+1)
		var dx := v[mini(i+1,i+NX-col)]-v[maxi(i-1,i-col)]
		var dy := v[mini(i+NX+1,NY*(NX+1)+col)]-v[maxi(i-NX-1,col)]
		normal[i] = dy.cross(dx).normalized()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = v
	data[Mesh.ARRAY_NORMAL] = normal
	data[Mesh.ARRAY_INDEX] = ix
	data[Mesh.ARRAY_TEX_UV] = uv
	sheet.clear_surfaces()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)

func _center(f: int) -> Vector3:
	var t := TAU*float(f%PERIOD)/PERIOD
	return Vector3(1.12*cos(t),1.13+0.23*sin(t+0.4),0.75-1.03*pow(sin(t),2))

func _ready() -> void:
	for a in cli:
		if a.begins_with("frames="):
			stop_at = int(a.get_slice("=",1))
		elif a.begins_with("out="):
			out_path = a.get_slice("=",1)
		elif a == "grid":
			textile.shader = CLOTH
			textile.set_shader_parameter("show_grid",true)
		elif a == "back":
			side = 2
		elif a == "side":
			side = 1
	_build()
	if DisplayServer.get_name() == "headless":
		print("SCENE_READY_STATIC_ONLY")
		return
	if "fast" in cli:
		solver.iterations = 6
		solver.substeps = 1
	if not solver.setup(pos,ix,pins):
		status.text = "GPU UNAVAILABLE"
		push_error(solver.issue)
		if stop_at > 0:
			get_tree().quit(2)
		return
	print("CLOTH_READY v=",solver.n," f=",solver.nf," clusters=",solver.nc," stages=",solver.kernels.size())
	ready_gpu = true
	if "trace" in cli and out_path != "":
		DirAccess.make_dir_recursive_absolute(out_path)
		trace = FileAccess.open(out_path.path_join("mesh.bin"),FileAccess.WRITE)
		trace.store_buffer(ix.to_byte_array())
	if out_path != "":
		DirAccess.make_dir_recursive_absolute(out_path)
		RenderingServer.frame_post_draw.connect(_record)

func _physics_process(_dt: float) -> void:
	if not ready_gpu or paused or (stop_at > 0 and frame >= stop_at):
		return
	frame += 1
	var next := _center(frame)
	solver.sphere_velocity = (next-orb.position)/STEP
	orb.position = next
	solver.sphere = Vector4(next.x,next.y,next.z,RADIUS+0.006)
	solver.wind = Vector3(0.95,0.1,-1.1+1.25*sin(frame*0.045))
	var t := Time.get_ticks_usec()
	var v := solver.step(STEP)
	if v.size() != pos.size():
		ready_gpu = false
		push_error(solver.issue)
		get_tree().quit(3)
		return
	_surface(v)
	if frame > 30:
		samples.append((Time.get_ticks_usec()-t)/1000.0)
		if samples.size() > 600:
			samples.remove_at(0)
	if stop_at > 0:
		if trace:
			trace.store_buffer(PackedVector3Array([next]).to_byte_array())
			trace.store_buffer(v.to_byte_array())
		for k in pins:
			peak_pin = maxf(peak_pin,v[k].distance_to(pos[k]))
		var contact := 0
		for k in v.size():
			var gap := v[k].distance_to(next)-RADIUS
			min_gap = minf(min_gap,gap)
			peak_move = maxf(peak_move,v[k].distance_to(pos[k]))
			if gap < 0.018:
				contact += 1
		max_contact = maxi(max_contact,contact)
	status.text = "LIVE    /    %05.2f s" % (frame*STEP)
	if stop_at > 0 and frame >= stop_at:
		samples.sort()
		var median := samples[samples.size()/2] if not samples.is_empty() else 0.0
		var p95 := samples[floori(samples.size()*0.95)] if not samples.is_empty() else 0.0
		print("CLOTH_RESULT frames=",frame," sample_n=",samples.size()," median_ms=",median," p95_ms=",p95," pin_drift=",peak_pin," min_gap=",min_gap," peak_move=",peak_move," max_contact=",max_contact," rms=",solver.update_rms())
		if peak_pin > 0.0001 or min_gap < -0.0001 or peak_move > 4.0:
			get_tree().quit(4)
		elif out_path == "":
			get_tree().quit(0)

func _record() -> void:
	if frame < 1 or frame == last_capture:
		return
	last_capture = frame
	if frame%2 == 0:
		var err := get_viewport().get_texture().get_image().save_png(out_path.path_join("drape%04d.png" % (frame/2)))
		if err != OK:
			get_tree().quit(5)
			return
	if frame >= stop_at:
		print("CAPTURE_DONE ",frame)
		get_tree().quit(0)

func _unhandled_input(e: InputEvent) -> void:
	if not ready_gpu or stop_at > 0 or not e is InputEventKey or not e.pressed or e.echo:
		return
	match e.keycode:
		KEY_SPACE:
			paused = not paused
			status.text = "PAUSED" if paused else "LIVE"
		KEY_R:
			solver.reset()
			frame = 0
			orb.position = _center(0)
			_surface(pos)
			status.text = "RESET"
			samples.clear()
		KEY_G:
			textile.set_shader_parameter("show_grid",not textile.get_shader_parameter("show_grid"))
		KEY_C:
			side = (side+1)%3
			_camera()

func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_record):
		RenderingServer.frame_post_draw.disconnect(_record)
	if trace:
		trace.close()
	solver.close()

