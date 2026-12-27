extends Node3D
const Fabric = preload("res://panels.gdshader")
const Worker = preload("res://worker.gd")
const ALL := 12
var panels: Array[ShaderMaterial] = []
var title := Label.new()
var meter := Label.new()
var out := ""
var quick := false
var reps := 240
var warm := 60
var auto_exit := false
var report := {}
var active_jobs: Array[Worker] = []
var failure := ""
var references := {}
var shots := {}

func _ground() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.15
	add_child(camera)
	camera.look_at_from_position(Vector3(1.75,2.05,11.5),Vector3(0,0,0))
	camera.current = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#101b2d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b6ccea")
	environment.ambient_light_energy = .65
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	for r in [Vector3(-40,-42,0),Vector3(-20,125,0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = r
		light.light_energy = 1.26
		add_child(light)
	var grid := PlaneMesh.new()
	grid.subdivide_width = 45
	grid.subdivide_depth = 45
	for j in ALL:
		var m := MeshInstance3D.new()
		m.mesh = grid
		m.position = Vector3((j%4-1.5)*2.28,.81-1.71*(j/4),0)
		m.custom_aabb = AABB(Vector3(-2,-1,-2),Vector3(4,4,4))
		var mat := ShaderMaterial.new()
		mat.shader = Fabric
		mat.set_shader_parameter("far_panel",true)
		mat.set_shader_parameter("dye",Color("#6177aa"))
		m.material_override = mat
		add_child(m)
		panels.append(mat)
	for label in [title,meter]:
		label.add_theme_font_size_override("font_size",25)
		label.add_theme_color_override("font_color",Color("#89e1de"))
		add_child(label)
	title.position = Vector2(48,22)
	meter.position = Vector2(48,1013)
	title.text = "tinyNeDO    /    MULTI-PANEL TEST"
	meter.text = "Checking independent cloth motion"

func _ready() -> void:
	_ground()
	if DisplayServer.get_name() == "headless":
		print("SCENE_STATIC")
		return
	for a in OS.get_cmdline_user_args():
		if a=="quick":
			quick = true
			reps = 16
			warm = 6
		elif a.begins_with("report="):
			out = a.trim_prefix("report=")
			auto_exit = true
	if out.is_empty():
		out = ProjectSettings.globalize_path("user://").path_join("scale_"+str(Time.get_unix_time_from_system()))
	DirAccess.make_dir_recursive_absolute(out)
	if FileAccess.file_exists(out.path_join("results.json")):
		_fail("Output already exists")
		return
	await get_tree().process_frame
	var size := get_viewport().get_texture().get_size()
	report = {"device":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,
		"viewport":[size.x,size.y],"display_grid":47,"iterations":6,"substeps":1,"step_seconds":1.0/60.0,"warmup":warm,"samples":reps,"quick":quick,"complete":false,"rows":[]}
	if size != Vector2(1920,1080):
		_fail("Expected 1920 x 1080, got "+str(size))
		return
	var cases := [
		["visual",0,16],["serial",1,24],["serial",4,24],["batch",4,24],
		["direct",4,24],["direct",1,24],["direct",12,16]]
	if not quick:
		cases.append_array([["serial",4,16],["batch",4,16],["direct",4,16],["direct",8,16],
			["batch",12,16],["direct",12,24],["batch",12,24],["direct",4,24],["visual",0,16]])
	report.expected = cases.size()
	report.isolation = _isolation()
	print("ISOLATION ",JSON.stringify(report.isolation))
	if not report.isolation.ok:
		_fail("Independent trajectory check failed")
		return
	for test: Array in cases:
		var row := await _run(test[0],test[1],test[2])
		if not failure.is_empty():
			_fail(failure)
			return
		report.rows.append(row)
		print("ROW ",JSON.stringify(row))
		_store()
	report.complete = true
	_store()
	print("BENCH_DONE ",out)
	if auto_exit:
		get_tree().quit()
	else:
		title.text = "tinyNeDO    /    RESULTS     •     "+str(report.device)
		meter.text = out
		_table()

func _table() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#ed101b2d")
	bg.position = Vector2(160,110)
	bg.size = Vector2(1600,860)
	add_child(bg)
	var t := Label.new()
	t.add_theme_font_size_override("font_size",24)
	t.position = Vector2(50,35)
	t.text = "12 visible    /    1080p     •     Frame median / P95 in ms     •     No characters or game logic\n\n"
	for r: Dictionary in report.rows:
		t.text += "%s      %5.2f   /   %5.2f ms\n" % [r["case"],r.frame50,r.frame95]
	bg.add_child(t)

func _store() -> void:
	var f := FileAccess.open(out.path_join("results.json"),FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report,"  "))
		f.close()
	else:
		_fail("Report write failed")

func _fail(message: String) -> void:
	printerr("BENCH_FAIL ",message)
	if not out.is_empty():
		var notice := FileAccess.open(out.path_join("failure-"+str(Time.get_ticks_usec())+".txt"),FileAccess.WRITE)
		if notice:
			notice.store_string(message)
			notice.close()
	get_tree().quit(9)

func _isolation() -> Dictionary:
	var worst := 0.0
	var cross_talk := 0.0
	var minimum_changed := INF
	var details := {}
	for side in [16,24]:
		var changed := 0.0
		var independent := Worker.new()
		independent.configure(side,1,0,false)
		var batch := Worker.new()
		batch.configure(side,4,0,false)
		if not independent.issue.is_empty() or not batch.issue.is_empty():
			print(independent.issue,batch.issue)
			batch.shutdown()
			independent.shutdown()
			return {"ok":false}
		var ref: Array[PackedVector3Array] = []
		for i in range(1,33):
			var a := independent.step(i)
			var b := batch.step(i)
			if a.size()!=side*side or b.size()!=4*a.size():
				batch.shutdown()
				independent.shutdown()
				return {"ok":false}
			for k in a.size():
				worst = maxf(worst,a[k].distance_to(b[k]))
			if i in [1,2,5,12,24,32]:
				print("PARITY side=",side," step=",i," max_error=",worst)
			ref.append(b)
		batch.s.reset()
		for i in range(1,33):
			var moved := batch.step(i,true)
			if moved.size() != 4*side*side:
				batch.shutdown()
				independent.shutdown()
				return {"ok":false}
			for k in moved.size():
				var err := ref[i-1][k].distance_to(moved[k])
				if k/(side*side)==1:
					if k%(side*side)>=side:
						changed = maxf(changed,err)
				else:
					cross_talk = maxf(cross_talk,err)
		minimum_changed = minf(minimum_changed,changed)
		details[str(side*side)] = changed
		batch.shutdown()
		independent.shutdown()
	return {"ok":worst<.0001 and cross_talk<.0001 and minimum_changed>.005,
		"max_solo_to_batch_m":worst,"max_neighbor_delta_m":cross_talk,"moved_free_vertex_m_by_grid":details}

func _pct(series: Array, fraction: float) -> float:
	if series.is_empty():
		return -1.
	var sorted := series.duplicate()
	sorted.sort()
	return snappedf(float(sorted[ceili(sorted.size()*fraction)-1]),.001)

func _run(mode: String, count: int, side: int) -> Dictionary:
	var code := "%s_%dx%d" % [mode,count,side*side]
	var direct := mode=="direct"
	var serial := mode=="serial"
	title.text = "tinyNeDO    /    "+mode.to_upper()+"     •     %d  ×  %d VERTICES" % [count,side*side]
	meter.text = "TEAL    simulated      /      BLUE    vertex shader                                    %02d  +  %02d" % [count,ALL-count]
	var jobs := 0 if count==0 else (count if serial else 1)
	for k in jobs:
		var w := Worker.new()
		active_jobs.append(w)
		if direct:
			RenderingServer.call_on_render_thread(w.configure.bind(side,count,0,true))
			await w.prepared
		else:
			w.configure(side,1 if serial else count,k,false)
		if not w.issue.is_empty():
			failure = w.issue
			await _release(null)
			return {}
	var main: Worker = active_jobs[0] if jobs else null
	var tex: Texture2D
	var wrapper: Texture2DRD
	var im: Image
	var upload: ImageTexture
	if direct:
		wrapper = Texture2DRD.new()
		wrapper.texture_rd_rid = main.img
		tex = wrapper
	elif jobs:
		im = Image.create_empty(side,side*count,false,Image.FORMAT_RGBAF)
		upload = ImageTexture.create_from_image(im)
		tex = upload
	for i in ALL:
		var mat := panels[i]
		mat.set_shader_parameter("far_panel", i>=count)
		mat.set_shader_parameter("dye",Color("#159a9c" if i<count else "#526eac"))
		mat.set_shader_parameter("coords",tex if i<count else null)
		mat.set_shader_parameter("side",side)
		mat.set_shader_parameter("panel_id",i if i<count else 0)
		mat.set_shader_parameter("total",maxi(1,count))
	await get_tree().process_frame
	var frame_ms := []
	var blocking := []
	var submit := []
	var last: Array[PackedVector3Array] = []
	last.resize(jobs)
	var prev := Time.get_ticks_usec()
	for f in range(1,warm+reps+1):
		for i in range(count,ALL):
			panels[i].set_shader_parameter("phase",float(i)*1.41+float(f)*.05236)
		var t := Time.get_ticks_usec()
		if direct:
			RenderingServer.call_on_render_thread(main.step.bind(f))
		elif jobs:
			var bytes := PackedByteArray()
			for j in jobs:
				var w := active_jobs[j]
				last[j] = w.step(f)
				bytes.append_array(w.s.last_bytes)
			im.set_data(side,side*count,false,Image.FORMAT_RGBAF,bytes)
			upload.update(im)
		var us := Time.get_ticks_usec()-t
		if f>warm:
			if direct:
				submit.append(us*.001)
			elif jobs:
				blocking.append(us*.001)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if f>warm:
			frame_ms.append((now-prev)*.001)
		prev = now
	# Read GPU data and take the screenshot outside the timed loop.
	for skip in 5:
		await get_tree().process_frame
	if direct:
		RenderingServer.call_on_render_thread(main._inspect_texture)
		await main.finished
	elif jobs:
		for j in jobs:
			active_jobs[j].verify(last[j])
			active_jobs[j].rms = active_jobs[j].s.update_rms()
	var error := 0.0
	var moved := 0.0
	var gpu := []
	var gpu_tail := 0.0
	for w in active_jobs:
		error = maxf(error,w.pin_error)
		moved = maxf(moved,w.motion)
		if w.checks==0 or w.pin_error>.0001 or w.motion<.01 or not w.issue.is_empty() or w.s.count!=warm+reps or not is_finite(w.rms) or w.rms<=0:
			failure = code+" "+w.issue+" pins="+str(w.pin_error)+" motion="+str(w.motion)+" rms="+str(w.rms)
		for key: int in w.timings:
			if key>warm:
				gpu.append(w.timings[key])
	var agreement := -1.0
	if jobs:
		var final := PackedVector3Array()
		for w in active_jobs:
			final.append_array(w.final_positions)
		var ref_key := Vector2i(count,side)
		if references.has(ref_key):
			var previous: PackedVector3Array = references[ref_key]
			if previous.size()!=final.size():
				failure = "Reference size mismatch"
			else:
				for j in final.size():
					agreement = maxf(agreement,previous[j].distance_to(final[j]))
				if agreement > .0001:
					failure = "Final geometry mismatch "+str(agreement)
		else:
			references[ref_key] = final
			agreement = -1.
	if gpu.size()>=reps*.80:
		gpu_tail = _pct(gpu,.95)
	else:
		gpu_tail = -1.
	var number: int = shots.get(code,0)
	shots[code] = number+1
	var shot := code+("_"+str(number+1) if number>0 else "")+".png"
	if get_viewport().get_texture().get_image().save_png(out.path_join(shot))!=OK:
		failure = "Could not save screenshot"
	var misses := 0
	for t: float in frame_ms:
		if t>1000./60.:
			misses+=1
	var row := {"case":code,"image":shot,"mode":mode,"panels":count,"vertices_each":side*side,"total_visible":ALL,
		"frame50":_pct(frame_ms,.5),"frame95":_pct(frame_ms,.95),"over_16ms67":misses,"wait95":_pct(blocking,.95),
		"submit95":_pct(submit,.95),"gpu95":gpu_tail,"gpu_samples":gpu.size(),"motion_m":moved,"pin_error_m":error,"matched_end_max_m":agreement}
	await _release(wrapper)
	return row

func _release(wrapper: Texture2DRD) -> void:
	for mat in panels:
		mat.set_shader_parameter("far_panel",true)
		mat.set_shader_parameter("coords",null)
	if wrapper:
		wrapper.texture_rd_rid = RID()
	await get_tree().process_frame
	for w in active_jobs:
		if w.direct:
			RenderingServer.call_on_render_thread(w.shutdown)
			await w.finished
		else:
			w.shutdown()
	active_jobs.clear()
	await get_tree().process_frame

func _exit_tree() -> void:
	for w in active_jobs:
		if w.direct:
			RenderingServer.call_on_render_thread(w.shutdown)
		else:
			w.shutdown()
