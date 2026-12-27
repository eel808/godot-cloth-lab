extends RefCounted
const Batch = preload("res://addons/cloth_lite/cloth_batch.gd")
var summary := ""

func capture(lab: Node, output: String, preview: bool) -> bool:
	var cloth: Batch = lab.cloth
	var camera: Camera3D = lab.camera
	var view := lab.get_viewport()
	var tree := lab.get_tree()
	var frame := 0
	for which: int in [0,1,2,3]:
		lab._set_shadows(which==3)
		lab.layout(which)
		lab.foot.text = [
			"左侧沿用原来的波形变形，右侧加入重力、阵风与球体接触",
			"每片 144 个物理点      /      529 个显示顶点",
			"固定上沿随动      /      分别计算每片布的惯性",
			"同一批次解算      /      开启实时投影"
		][which]
		var length := 300 if which==0 else 180
		for j in length:
			if (which==0 and j==148) or (which>0 and j==78):
				cloth.gust = .85
			cloth.step()
			if which==0:
				cloth.material.set_shader_parameter("seconds",cloth.clock_s)
				camera.look_at_from_position(Vector3(2.+4.*sin(j*.0103),2.,23.),Vector3.ZERO)
			await RenderingServer.frame_post_draw
			frame+=1
			if not preview or j in [12,55,94,139,177,215,280]:
				var file := output.path_join("frame_%04d" % frame)
				var shot := view.get_texture().get_image()
				var saved := shot.save_png(file+".png") if preview else shot.save_jpg(file+".jpg",.995)
				if saved!=OK:
					return false
			await tree.process_frame
		print("SHOT ",which," FRAME ",frame)
	return true

func _percentile(raw: Array, cut: float) -> float:
	if raw.is_empty():
		return -1.
	var series := raw.duplicate()
	series.sort()
	return snappedf(float(series[ceili(cut*series.size())-1]),.0001)

func _save(doc: Dictionary, path: String) -> bool:
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f==null:
		return false
	f.store_string(JSON.stringify(doc,"  "))
	f.close()
	return true

func _driver(cloth: Batch) -> void:
	# Model the per-item input uploads of a batch attached to different moving actors.
	var t := cloth.clock_s
	for i in cloth.count:
		var phase := float(i)*2.4
		var shift := Vector3(.064*sin(3.*t+phase),.01*sin(4.*t),.04*cos(2.6*t+phase))
		var accel := Vector3(1.7*cos(2.*t+phase),0.,.9*sin(3.1*t))
		var ball := Vector4(.25*sin(2.*t+phase),-.06,-.4+.27*(1.-cos(2.65*t)),.28)
		cloth.drive(i,shift,accel,ball)

func _run_stage(lab: Node, phase: String, warm: int, samples: int, first: int) -> Dictionary:
	var cloth: Batch = lab.cloth
	var tree := lab.get_tree()
	var vp := lab.get_viewport().get_viewport_rid()
	var animate := phase=="live"
	cloth.visible = phase!="off"
	var wall := []
	var viewport_gpu := []
	var submit := []
	var kernel := []
	var misses := 0
	var prev := Time.get_ticks_usec()
	for i in warm+samples:
		var start := Time.get_ticks_usec()
		if animate:
			if i==warm+77:
				cloth.gust = .85
			if not cloth.demo_motion:
				_driver(cloth)
			cloth.step(first+i)
		var request := Time.get_ticks_usec()-start
		await tree.process_frame
		var now := Time.get_ticks_usec()
		if i>=warm:
			var delta := (now-prev)*.001
			wall.append(delta)
			if delta>1000./60.:
				misses+=1
			var view_ms := RenderingServer.viewport_get_measured_render_time_gpu(vp)
			if view_ms>0.:
				viewport_gpu.append(view_ms)
			if animate:
				submit.append(request*.001)
		prev = now
	if animate:
		# Process remaining timestamp results outside the measured frames.
		for j in 6:
			cloth.step(first+warm+samples+j)
			await tree.process_frame
		await _snapshot(cloth,tree)
		for i in range(first+warm,first+warm+samples):
			if cloth.device.samples.has(i):
				kernel.append(cloth.device.samples[i])
	return {"phase":phase,"n":wall.size(),"misses":misses,
		"frame50":_percentile(wall,.50),"frame95":_percentile(wall,.95),"frame99":_percentile(wall,.99),
		"frame_max":_percentile(wall,1.),"viewport_n":viewport_gpu.size(),
		"viewport50":_percentile(viewport_gpu,.50),"viewport95":_percentile(viewport_gpu,.95),
		"submit95":_percentile(submit,.95),"kernel_n":kernel.size(),
		"kernel50":_percentile(kernel,.5),"kernel95":_percentile(kernel,.95)}

func benchmark(lab: Node, output: String) -> bool:
	var cloth: Batch = lab.cloth
	var tree := lab.get_tree()
	var view := lab.get_viewport()
	var size := view.get_texture().get_size()
	if size!=Vector2(1920,1080):
		print("EXPECTED_1080P ",size)
		return false
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
	var cases := [[1,false,6],[2,false,6],[3,false,6],[4,false,6],[3,false,4],[2,true,6],[3,true,6],[2,false,6,true]]
	var reverse_order := OS.get_cmdline_user_args().has("reverse")
	if reverse_order:
		cases.reverse()
	var results := {"device":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,
		"size":[int(size.x),int(size.y)],"step_hz":60,"substeps":2,"layout":"12x12 -> 23x23","rows":[],"complete":false,
		"render":RenderingServer.get_current_rendering_method(),"reverse":reverse_order,"unit":"ms"}
	var text := "布片       迭代       投影       整帧 P95       解算 P95       视口增量*       超时帧\n"
	var serial := 0
	for c: Array in cases:
		lab._set_shadows(c[1])
		lab.layout(c[0])
		cloth.iterations = c[2]
		cloth.demo_motion = c.size()==3
		var n := cloth.count
		lab.heading.text = "布料测试    %d / %d     ·     %d 片" % [serial+1,cases.size(),n]
		lab.foot.text = "正在对照关闭布料、静止布片和动态布片，请保持窗口大小不变。"
		cloth.show()
		for j in 72:
			if not cloth.demo_motion:
				_driver(cloth)
			cloth.step()
			await tree.process_frame
		var start := 10000*(1+serial)
		var pre := await _run_stage(lab,"off",36,100,start)
		var still := await _run_stage(lab,"draw",40,120,start)
		var run := await _run_stage(lab,"live",60,240,start)
		var post := await _run_stage(lab,"off",36,100,start)
		var end_state := cloth.device.snapshot
		if end_state.size()!=n*144*8 or view.get_texture().get_size()!=size:
			RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),false)
			return false
		var amplitude := 0.
		for i in range(4,end_state.size(),8):
			var p := Vector3(end_state[i],end_state[i+1],end_state[i+2])
			if not p.is_finite() or p.length()>3.:
				RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),false)
				return false
			amplitude = maxf(amplitude,absf(p.z))
		if amplitude<.05:
			RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),false)
			return false
		var valid: bool = run.kernel_n>=216 and run.viewport_n>=216 and pre.viewport_n>=90 and post.viewport_n>=90
		var base: float = .5*(pre.viewport50+post.viewport50)
		var diff: float = run.viewport50-base if valid else -1.
		var row := {"count":n,"shadows":c[1],"iterations":c[2],"timestamps_ok":valid,"before":pre,"frozen":still,
			"live":run,"after":post,"max_abs_z":amplitude,"viewport_delta":snappedf(diff,.0001)}
		row.external_drives = not cloth.demo_motion
		if not cloth.demo_motion:
			for j in n:
				cloth.drive(j,Vector3.ZERO,Vector3.ZERO)
			cloth.demo_motion = true
		results.rows.append(row)
		print("STATS ",n," shadow=",c[1]," iter=",c[2]," live=",run.frame95," gpu=",run.kernel95," delta=",diff," valid=",valid)
		var gpu := "%.3f" % run.kernel95 if valid else "缺测"
		var extra := "%+.3f" % diff if valid else "缺测"
		text += "%2d%s           %d           %s           %6.2f              %s              %s           %d / 240\n" % [n,"*" if c.size()>3 else " ",c[2],"开" if c[1] else "关",run.frame95,gpu,extra,run.misses]
		serial+=1
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),false)
	results.complete = true
	summary = text+"单位为毫秒。24* 表示逐片传入运动。视口增量为中位数差，受负载影响，不能与解算列直接相加。"
	return _save(results,output.path_join("timing.json"))

func _snapshot(cloth: Batch, tree: SceneTree) -> PackedFloat32Array:
	await tree.process_frame
	RenderingServer.call_on_render_thread(cloth.device.read_points.bind(cloth.count))
	await cloth.device.sampled
	return cloth.device.snapshot

func _position(data: PackedFloat32Array, j: int) -> Vector3:
	return Vector3(data[j*8+4],data[j*8+5],data[j*8+6])

func verify(lab: Node, output: String) -> bool:
	var tree := lab.get_tree()
	var cloth: Batch = lab.cloth
	lab.layout(2)
	cloth.demo_motion = false
	cloth.wind = Vector3(.7,.04,-3.5)
	var results := {}
	var base_a := PackedFloat32Array()
	var max_neighbor := 0.
	var response := 0.
	var pin := 0.
	for j in 2:
		cloth.restart()
		for i in 80:
			var dx := .16*sin(i*.093) if j==1 else 0.
			if not cloth.drive(1,Vector3(dx,0.,0.),Vector3.ZERO,Vector4(.0,-.06,-.24,.23)):
				return false
			cloth.step()
			await tree.process_frame
		var data := await _snapshot(cloth,tree)
		if data.size()!=24*144*8:
			return false
		if j==0:
			base_a = data
		else:
			for i in data.size()/8:
				var delta := _position(data,i).distance_to(_position(base_a,i))
				if i/144!=1:
					max_neighbor = maxf(max_neighbor,delta)
				elif i%144>=12:
					response = maxf(response,delta)
				else:
					var d := _position(data,i)-_position(base_a,i)
					pin = maxf(pin,d.distance_to(Vector3(.16*sin(79.*.093),0.,0.)))
	results.max_neighbor_m = max_neighbor
	results.response_m = response
	results.pin_error_m = pin
	if not cloth.drive(1,Vector3.ZERO,Vector3.ZERO):
		return false
	# Stop external drives and verify reset continuity on newly enabled instances.
	cloth.restart()
	cloth.set_count(0)
	cloth.set_count(96)
	cloth.demo_motion = true
	cloth.wind = Vector3(.55,.05,-4.3)
	lab.layout(4)
	var stream := FileAccess.open(output.path_join("trajectory.bin"),FileAccess.WRITE)
	if stream==null:
		return false
	var peak := 0.
	var frames := 0
	for i in 1220:
		if i in [79,312,785,985]:
			cloth.gust = .85
		cloth.iterations = 4 if i>=810 else 6
		cloth.step()
		await tree.process_frame
		if i in [79,910]:
			var image := lab.get_viewport().get_texture().get_image()
			if image.save_png(output.path_join("full_%d.png" % i))!=OK:
				return false
		if (i<360 and i%6==0) or (i>=360 and i%30==0) or i==1219:
			var data := await _snapshot(cloth,tree)
			if data.size()!=96*144*8:
				return false
			stream.store_32(i+1)
			stream.store_buffer(data.to_byte_array())
			frames+=1
			for j in data.size()/8:
				var p := _position(data,j)
				if not p.is_finite() or p.length()>3.:
					return false
				peak = maxf(peak,absf(p.z))
	stream.close()
	results.peak_m = peak
	results.frames = frames
	results.pass_all = max_neighbor<.0001 and response>.035 and pin<.0001 and peak>.15
	print("VERIFY ",results)
	return _save(results,output.path_join("sanity.json")) and results.pass_all
