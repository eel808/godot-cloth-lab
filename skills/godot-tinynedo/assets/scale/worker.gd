extends RefCounted
## One independent local device, or one batched solver recorded on Godot's render thread.
const Solver = preload("res://addons/tinynedo/solver.gd")
signal prepared
signal finished
var s := Solver.new()
var dim: int
var amount: int
var first: int
var pins := PackedInt32Array()
var rest := PackedVector3Array()
var img := RID()
var heat := RID()
var bind := RID()
var shader := RID()
var issue := ""
var timings := {}
var last_targets := PackedVector3Array()
var pin_error := 0.0
var motion := 0.0
var final_positions := PackedVector3Array()
var direct: bool
var checks := 0
var baseline := 0
var rms := 0.0

func configure(side: int, number: int, offset: int, on_device: bool) -> void:
	dim = side
	amount = number
	first = offset
	direct = on_device
	s.direct = direct
	s.islands = amount
	s.iterations = 6
	s.substeps = 1
	s.wind = Vector3(.55,.05,-1.1)
	s.sphere = Vector4(.0,.82,-.34,.295)
	var ix := PackedInt32Array()
	for panel in amount:
		for y in dim:
			for x in dim:
				var u := x/float(dim-1)
				var v := y/float(dim-1)
				var k := rest.size()
				if y == 0 and x in [0,dim/3,2*dim/3,dim-1]:
					pins.append(k)
				rest.append(Vector3((u-.5)*1.4,1.61-1.35*v,.22*v+.021*sin(TAU*u*3.)))
				if y < dim-1 and x < dim-1:
					ix.append_array(PackedInt32Array([k,k+1,k+dim,k+dim,k+1,k+dim+1]))
	if not s.setup(rest,ix,pins):
		issue = s.issue
	elif direct:
		_prepare_image()
	if direct:
		prepared.emit.call_deferred()

func _prepare_image() -> void:
	var rd := s.rd
	var fmt := RDTextureFormat.new()
	fmt.width = dim
	fmt.height = dim*amount
	fmt.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	img = rd.texture_create(fmt,RDTextureView.new(),[s.rest_positions.to_byte_array()])
	var source := RDShaderSource.new()
	source.source_compute = """#version 450
layout(local_size_x=64) in;
layout(set=0, binding=0, std430) readonly buffer Positions {vec4 p[];};
layout(set=0, binding=1, rgba32f) uniform writeonly image2D target;
void main(){
    uint i=gl_GlobalInvocationID.x;
    uint w=uint(imageSize(target).x);
    if(i < uint(imageSize(target).y)*w) imageStore(target,ivec2(i%w,i/w),p[i]);
}"""
	var code := rd.shader_compile_spirv_from_source(source)
	if not code.compile_error_compute.is_empty() or not img.is_valid():
		issue = "Image creation "+code.compile_error_compute
		return
	shader = rd.shader_create_from_spirv(code)
	heat = rd.compute_pipeline_create(shader)
	var u := RDUniform.new()
	u.binding = 0
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.add_id(s.buffers.pos)
	var w := RDUniform.new()
	w.binding = 1
	w.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	w.add_id(img)
	bind = rd.uniform_set_create([u,w],shader,0)
	if not heat.is_valid() or not bind.is_valid():
		issue = "Texture write pipeline"

func _submit_image() -> void:
	var list := s.rd.compute_list_begin()
	s.rd.compute_list_bind_compute_pipeline(list,heat)
	s.rd.compute_list_bind_uniform_set(list,bind,0)
	s.rd.compute_list_dispatch(list,s.groups,1,1)
	s.rd.compute_list_end()

func _poll_gpu() -> void:
	var rd := s.rd
	var start := 0
	var index := -1
	for i in rd.get_captured_timestamps_count():
		var label := rd.get_captured_timestamp_name(i)
		if label.begins_with("cloth_b_"):
			index = int(label.trim_prefix("cloth_b_"))
			start = rd.get_captured_timestamp_gpu_time(i)
		if index >= 0 and start > 0 and label == "cloth_e_"+str(index):
			var diff := rd.get_captured_timestamp_gpu_time(i)-start
			if diff > 0:
				timings[index] = diff/1.e6

func step(f: int, perturb := false) -> PackedVector3Array:
	if not issue.is_empty():
		return PackedVector3Array()
	if direct:
		_poll_gpu()
		s.rd.capture_timestamp("cloth_b_"+str(f))
	var phase := TAU*f/120.0
	var target := PackedVector3Array()
	for j in pins.size():
		var k := pins[j]
		var unit := first+k/(dim*dim)
		var phi := unit*1.41
		var dx := .075*(sin(phase+phi)-sin(phi))
		var dz := .11*(cos(phase+phi)-cos(phi))
		if perturb and unit == 1:
			dx += .12*sin(phase*1.7)
		target.append(rest[k]+Vector3(dx,.016*sin(phase*2+phi),dz))
	last_targets = target
	var t := float(f)/60.
	s.sphere = Vector4(sin(2.*t)*.29,.82,-.34+.33*(1.-cos(3.14*t)),.295)
	s.sphere_velocity = Vector3(.58*cos(2.*t),0.,1.0362*sin(3.14*t))
	if not s.set_pin_targets(pins,target):
		issue = "Pin targets rejected"
		return PackedVector3Array()
	var result := s.step(1.0/60.0)
	if not s.issue.is_empty():
		issue = s.issue
	if direct:
		_submit_image()
		s.rd.capture_timestamp("cloth_e_"+str(f))
	return result

func verify(v: PackedVector3Array) -> void:
	if v.size()!=rest.size():
		issue = "Readback size"
		return
	for j in pins.size():
		pin_error = maxf(pin_error,last_targets[j].distance_to(v[pins[j]]))
	for j in v.size():
		if not v[j].is_finite() or v[j].length() > 5.0 or v[j].distance_to(Vector3(s.sphere.x,s.sphere.y,s.sphere.z)) < .2948:
			issue = "Invalid position or sphere penetration"
			return
		if j% (dim*dim) >= dim:
			motion = maxf(motion,v[j].distance_to(rest[j]))
	final_positions = v
	checks += 1

func _inspect_texture() -> void:
	_poll_gpu()
	var data := s.rd.texture_get_data(img,0).to_float32_array()
	var output := PackedVector3Array()
	for k in range(0,data.size(),4):
		output.append(Vector3(data[k],data[k+1],data[k+2]))
	verify(output)
	rms = s.update_rms()
	finished.emit.call_deferred()

func shutdown() -> void:
	if direct and s.rd:
		for rid: RID in [bind,heat,shader,img]:
			if rid.is_valid():
				s.rd.free_rid(rid)
	s.close()
	if direct:
		finished.emit.call_deferred()
