extends Node3D

const Panels = preload("res://addons/cloth_lite/cloth_batch.gd")
const Trials = preload("res://trials.gd")
const GRIDS := [Vector2i(2,1),Vector2i(4,3),Vector2i(6,4),Vector2i(8,6),Vector2i(12,8)]
var cloth := Panels.new()
var camera := Camera3D.new()
var key := DirectionalLight3D.new()
var backdrop := MeshInstance3D.new()
var hud := CanvasLayer.new()
var heading := Label.new()
var meta := Label.new()
var note_a := Label.new()
var note_b := Label.new()
var notice := Label.new()
var foot := Label.new()
var page := 2
var busy := false
var frozen := false
var shadows := false
var args := OS.get_cmdline_user_args()
var output := ""
var adapter := ""
var previous_limit := 60

func _ready() -> void:
	_environment()
	_ui()
	cloth.capacity = 96
	cloth.demo_motion = true
	cloth.auto_step = false
	cloth.wind = Vector3(.55,.05,-4.3)
	add_child(cloth)
	print("CLOTH_STAGE_READY")
	if DisplayServer.get_name()=="headless":
		return
	adapter = RenderingServer.get_video_adapter_name().trim_prefix("NVIDIA GeForce ")
	await cloth.online
	if not cloth.ready_for_use:
		notice.text = cloth.device.issue
		push_error(cloth.device.issue)
		if not args.is_empty():
			get_tree().quit(4)
		return
	for arg in args:
		if arg.begins_with("out="):
			output = arg.trim_prefix("out=")
	_set_shadows(false)
	layout(2)
	if args.has("record") or args.has("preview") or args.has("test") or args.has("verify"):
		if output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
			push_error("Use a new folder for capture or measurement.")
			get_tree().quit(8)
			return
		busy = true
		print("DEVICE ",adapter," ",get_viewport().get_texture().get_size())
		await get_tree().process_frame
		var trial := Trials.new()
		var passed := false
		if args.has("test"):
			passed = await trial.benchmark(self,output)
		elif args.has("verify"):
			passed = await trial.verify(self,output)
		else:
			passed = await trial.capture(self,output,args.has("preview"))
		cloth.shutdown()
		await cloth.device.disposed
		await get_tree().process_frame
		print("LAB_END ",passed)
		get_tree().quit(0 if passed else 9)
		return
	Engine.max_fps = 60
	cloth.auto_step = true

func _environment() -> void:
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 9.0
	camera.near = .5
	camera.far = 36.
	camera.look_at_from_position(Vector3(2.15,2.5,23),Vector3.ZERO)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#13223a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d3e2fa")
	env.ambient_light_energy = .38
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	key.rotation_degrees = Vector3(-23,-28,0)
	key.light_energy = 1.48
	key.light_color = Color("#ffefe2")
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 40.
	key.shadow_opacity = .65
	key.shadow_normal_bias = .5
	key.shadow_blur = 1.55
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-14,71,0)
	rim.light_color = Color("#a4dfff")
	rim.light_energy = 1.05
	add_child(rim)
	var wall := QuadMesh.new()
	wall.size = Vector2(62,40)
	backdrop.mesh = wall
	backdrop.position.z = -1.42
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#243450")
	mat.roughness = 1.
	mat.metallic_specular = 0.
	backdrop.material_override = mat
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)

func _set_shadows(enable: bool) -> void:
	shadows = enable
	key.shadow_enabled = enable
	key.rotation_degrees = Vector3(-15,-19,0) if enable else Vector3(-23,-28,0)
	backdrop.visible = enable
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if enable else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _label(node: Label, at: Vector2, width: float, px: int, color: String, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 600 if px>=30 else 400
	node.add_theme_font_override("font",font)
	node.add_theme_font_size_override("font_size",px)
	node.add_theme_color_override("font_color",Color(color))
	node.horizontal_alignment = align
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.position = at
	node.size = Vector2(width,56)
	hud.add_child(node)

func _ui() -> void:
	add_child(hud)
	_label(heading,Vector2(58,27),1130,36,"#f0f5ff")
	_label(meta,Vector2(1110,29),750,25,"#aec4de",HORIZONTAL_ALIGNMENT_RIGHT)
	_label(foot,Vector2(50,995),1820,25,"#bdd0e7",HORIZONTAL_ALIGNMENT_CENTER)
	_label(note_a,Vector2(105,926),770,30,"#a9c3ff",HORIZONTAL_ALIGNMENT_CENTER)
	_label(note_b,Vector2(1045,926),770,30,"#70e1d6",HORIZONTAL_ALIGNMENT_CENTER)
	_label(notice,Vector2(52,410),1816,29,"#e8f5fc",HORIZONTAL_ALIGNMENT_CENTER)

func layout(which: int) -> void:
	page = which
	notice.text = ""
	var grid: Vector2i = GRIDS[page]
	var columns := grid.x
	var rows := grid.y
	var n := columns*rows
	cloth.set_count(n)
	cloth.material.set_shader_parameter("compare_left",page==0)
	for i in n:
		var pos := Vector3(((i%columns)-(columns-1)*.5)*2.28,((rows-1)*.5-i/columns)*1.92,0.)
		if page==0:
			pos.y += .07
		cloth.place(i,Transform3D(Basis.IDENTITY,pos))
	camera.size = 2.56 if page==0 else maxf(rows*1.92,columns*2.28*9./16.)*(1.255 if page>=3 else 1.18)
	camera.look_at_from_position(Vector3(2.15,2.5,23),Vector3.ZERO)
	cloth.restart()
	refresh()

func refresh() -> void:
	heading.text = "同屏对照     /     布边、惯性与回弹" if page==0 else "轻量布料      /      %d 片同屏" % cloth.count
	meta.text = "ClothLite      /      Godot 4.8      ·      "+adapter
	note_a.text = "旧版     /     波形动画" if page==0 else ""
	note_b.text = "轻量版     /     实时物理解算" if page==0 else ""
	foot.text = "1  对照      2–5  数量      空格  阵风      S  阴影      Q  迭代 %d      P  暂停      B  测试      R  复位" % cloth.iterations

func _process(_delta: float) -> void:
	if page==0 and not busy and cloth.ready_for_use:
		cloth.material.set_shader_parameter("seconds",cloth.clock_s)

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or busy or not cloth.ready_for_use:
		return
	if not notice.text.is_empty():
		notice.text = ""
		cloth.show()
		refresh()
		return
	if event.keycode>=KEY_1 and event.keycode<=KEY_5:
		layout(event.keycode-KEY_1)
	elif event.keycode==KEY_SPACE:
		cloth.gust = 1.
	elif event.keycode==KEY_R:
		cloth.restart()
	elif event.keycode==KEY_S:
		_set_shadows(not shadows)
	elif event.keycode==KEY_Q:
		cloth.iterations = 4 if cloth.iterations==6 else 6
		refresh()
	elif event.keycode==KEY_P:
		frozen = not frozen
		cloth.auto_step = not frozen
	elif event.keycode==KEY_B:
		await interactive_test()

func interactive_test() -> void:
	busy = true
	var old := page
	var level := cloth.iterations
	var shade := shadows
	previous_limit = Engine.max_fps
	Engine.max_fps = 0
	cloth.auto_step = false
	var trial := Trials.new()
	var folder := ProjectSettings.globalize_path("user://").path_join("Results-"+str(Time.get_unix_time_from_system()))
	if not output.is_empty():
		folder = output
	var ok := false
	if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder)==OK:
		ok = await trial.benchmark(self,folder)
	Engine.max_fps = previous_limit
	hud.visible = true
	cloth.hide()
	_set_shadows(shade)
	cloth.iterations = level
	layout(old)
	notice.position.y = 275
	heading.text = "1080p 性能记录    /    "+adapter
	meta.text = "按任意键返回"
	foot.text = folder
	note_a.text = ""
	note_b.text = ""
	notice.text = trial.summary if ok else "测试未完成。请检查 1920 × 1080 独立窗口及输出目录。"
	cloth.auto_step = not frozen
	busy = false
