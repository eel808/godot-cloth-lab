extends RefCounted
## All RD work is scheduled on the main rendering device, on its render thread.
signal initialized
signal sampled
signal disposed
var rd: RenderingDevice
var atlas := RID()
var pipeline := RID()
var bindings := RID()
var state := RID()
var inputs := RID()
var shader := RID()
var issue := ""
var samples := {}
var snapshot := PackedFloat32Array()
var closed := false

func initialize(source: String, capacity: int) -> void:
	rd = RenderingServer.get_rendering_device()
	if rd == null:
		issue = "This node requires the Forward+ Vulkan renderer."
	else:
		_build(source,capacity)
	initialized.emit.call_deferred()

func _build(source: String, capacity: int) -> void:
	var code := RDShaderSource.new()
	code.source_compute = source
	var binary := rd.shader_compile_spirv_from_source(code)
	if not binary.compile_error_compute.is_empty():
		issue = binary.compile_error_compute
		return
	shader = rd.shader_create_from_spirv(binary)
	if not shader.is_valid():
		issue = "Shader unavailable"
		return
	pipeline = rd.compute_pipeline_create(shader)
	var fmt := RDTextureFormat.new()
	fmt.width = 24
	fmt.height = 12*capacity
	fmt.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	atlas = rd.texture_create(fmt,RDTextureView.new())
	state = rd.storage_buffer_create(144*32*capacity)
	var zero := PackedByteArray()
	zero.resize(capacity*48)
	inputs = rd.storage_buffer_create(zero.size(),zero)
	if not (atlas.is_valid() and pipeline.is_valid() and inputs.is_valid() and state.is_valid()):
		issue = "GPU allocation failed"
		return
	var desc: Array[RDUniform] = []
	for id: RID in [state,atlas,inputs]:
		var item := RDUniform.new()
		item.binding = desc.size()
		item.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if item.binding==1 else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		item.add_id(id)
		desc.append(item)
	bindings = rd.uniform_set_create(desc,shader,0)
	if not bindings.is_valid():
		issue = "Could not bind the position atlas."

func advance(n: int, push: PackedByteArray, drives: PackedByteArray, tag: int) -> void:
	if closed or not issue.is_empty():
		return
	if tag>=0:
		_poll()
		rd.capture_timestamp("cl_s_"+str(tag))
	if not drives.is_empty():
		rd.buffer_update(inputs,0,drives.size(),drives)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,pipeline)
	rd.compute_list_bind_uniform_set(list,bindings,0)
	rd.compute_list_set_push_constant(list,push,push.size())
	rd.compute_list_dispatch(list,n,1,1)
	rd.compute_list_end()
	if tag>=0:
		rd.capture_timestamp("cl_f_"+str(tag))

func _poll() -> void:
	var key := -1
	var first := 0
	for i in rd.get_captured_timestamps_count():
		var label := rd.get_captured_timestamp_name(i)
		if label.begins_with("cl_s_"):
			first = rd.get_captured_timestamp_gpu_time(i)
			key = label.trim_prefix("cl_s_").to_int()
		elif key>=0 and first>0 and label=="cl_f_"+str(key):
			var diff := rd.get_captured_timestamp_gpu_time(i)-first
			if diff>0:
				samples[key] = float(diff)/1000000.0
			key = -1

# Called only by explicit diagnostics outside the timed loop.
func read_points(n: int) -> void:
	if not closed:
		snapshot = rd.buffer_get_data(state,0,n*144*32).to_float32_array()
	sampled.emit.call_deferred()

func release() -> void:
	if not closed and rd!=null:
		for id: RID in [bindings,pipeline,shader,atlas,inputs,state]:
			if id.is_valid():
				rd.free_rid(id)
	closed = true
	disposed.emit.call_deferred()
