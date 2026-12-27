extends RefCounted
## Local Godot port of wrong-nebula/tinyNeDO, Apache-2.0. See NOTICE, PORT.md.
## 1 unit = 1 metre. One continuous indexed triangle mesh in world space.
const DIR := "res://addons/tinynedo/"
const WEIGHTS := DIR + "tiny_nedo_v2_w32.f32.bin"
const W_HASH := "2553ca0e93ca0bd74ee08b7f1185424c581b4afd8fac3e0b070708eeccc993e0"
const BIND := {
	"physics_prepare":"sim caps pos vel inert guess pred pins",
	"dat_ops":"dat caps pos vel guess update raw lg lu ls pred frac",
	"physics_vertex_grad":"sim caps pos vel inert guess grad rest acc",
	"physics_cloth_grad":"sim faces dm areas hinges kb vel guess acc",
	"grad_resolve":"grad acc",
	"nedo_reduce":"grad raw stats pool coarse_acc",
	"nedo_encode":"weights raw lg lu ls stats h0 v",
	"nedo_restrict":"cluster v coarse_acc",
	"nedo_coarse1":"weights inv cr cn coarse_acc ch",
	"nedo_coarse2":"weights cr cn ch co",
	"nedo_update_scalar":"weights row nbr h0 v dir pool cluster co",
	"nedo_finish":"weights raw ls update dir pool",
	"finish_step":"dat pos vel guess"
}
var rd: RenderingDevice
var buffers := {}
var kernels := {}
var owned: Array[RID] = []
var n: int
var nf: int
var nh: int
var nc: int
var groups: int
var density := 0.22
var bending := 0.0016
var stretch := 46.0
var area_stiffness := 72.0
var damping := 0.72
var friction := 0.32
var gravity := 9.81
var floor_y := 0.0
var iterations := 8
var substeps := 2
var air_drag := 0.23
var air_lift := 0.04
var wind := Vector3.ZERO
var sphere := Vector4(0,0,0,0)
var sphere_velocity := Vector3.ZERO
var debug_skip_neural := false
var rest_positions: PackedFloat32Array
var rest_vel: PackedFloat32Array
var neural_pc: PackedByteArray
var resolve_pc: PackedByteArray
var predict_pc := PackedInt32Array([0,0,0,0]).to_byte_array()
var accept_pc := PackedInt32Array([1,0,0,0]).to_byte_array()
var count := 0
var driven := false
var issue := ""

func _fail(msg: String) -> bool:
	issue = msg
	close()
	return false

func _make(name: String, size: int, data := PackedByteArray(), uniform := false) -> void:
	if data.is_empty():
		data.resize(maxi(size, 4))
	var rid := rd.uniform_buffer_create(data.size(), data) if uniform else rd.storage_buffer_create(data.size(), data)
	owned.push_back(rid)
	buffers[name] = rid

func _csr(adj: Array, row: String, nbr: String) -> void:
	var rows := PackedInt32Array([0])
	var near := PackedInt32Array()
	for d: Dictionary in adj:
		var ids: Array = d.keys()
		ids.sort()
		near.append_array(PackedInt32Array(ids))
		rows.append(near.size())
	_make(row, 0, rows.to_byte_array())
	_make(nbr, 0, near.to_byte_array())

func _graph(adj: Array) -> void:
	# Same max-16 BFS cluster policy as the upstream Godot stub.
	_csr(adj, "row", "nbr")
	var cluster := PackedInt32Array()
	cluster.resize(n)
	cluster.fill(-1)
	var inv := PackedFloat32Array()
	var coarse := []
	for i in n:
		if cluster[i] >= 0:
			continue
		var cid := inv.size()
		var q: Array[int] = [i]
		cluster[i] = cid
		var head := 0
		while head < q.size() and q.size() < 16:
			var curr := q[head]
			head += 1
			for j: int in adj[curr]:
				if cluster[j] < 0 and q.size() < 16:
					q.append(j)
					cluster[j] = cid
		inv.append(1.0/q.size())
		coarse.append({})
	nc = inv.size()
	for i in n:
		for j: int in adj[i]:
			coarse[cluster[i]][cluster[j]] = true
	_csr(coarse, "cr", "cn")
	_make("cluster",0,cluster.to_byte_array())
	_make("inv",0,inv.to_byte_array())

func setup(p: PackedVector3Array, ix: PackedInt32Array, pins: PackedInt32Array) -> bool:
	if rd != null:
		return _fail("Close the previous solver first")
	issue = ""
	n = p.size()
	nf = ix.size()/3
	if n < 3 or nf < 1 or ix.size()%3 != 0 or n > 65536 or nf > 131072 or density <= 0:
		return _fail("Expected an indexed triangle panel of positive density")
	if not FileAccess.file_exists(WEIGHTS) or FileAccess.get_sha256(WEIGHTS) != W_HASH:
		return _fail("Missing or different v2 weights")
	var weights := FileAccess.get_file_as_bytes(WEIGHTS)
	if weights.size() != 45088:
		return _fail("Incorrect weight count")
	rest_positions = PackedFloat32Array()
	rest_vel = PackedFloat32Array()
	rest_vel.resize(4*n)
	var adj := []
	var frac := PackedFloat32Array()
	for i in n:
		if not p[i].is_finite():
			return _fail("Non-finite input vertex")
		rest_positions.append_array(PackedFloat32Array([p[i].x,p[i].y,p[i].z,0.0]))
		var self_adj := {}
		self_adj[i] = true
		adj.append(self_adj)
		frac.append(1.0)
	for k in pins:
		if k < 0 or k >= n:
			return _fail("Pin index out of range")
		rest_vel[k*4+3] = 1.0
	var faces := PackedInt32Array()
	var dm := PackedFloat32Array()
	var areas := PackedFloat32Array()
	var hinges := PackedInt32Array()
	var kb := PackedFloat32Array()
	var edges := {}
	for f in nf:
		var a := ix[f*3]
		var b := ix[f*3+1]
		var c := ix[f*3+2]
		if mini(a,mini(b,c)) < 0 or maxi(a,maxi(b,c)) >= n:
			return _fail("Triangle index out of range")
		var e := p[b]-p[a]
		var v := p[c]-p[a]
		var x := e.length()
		var area := 0.5*e.cross(v).length()
		if area < 1e-10 or x < 1e-6:
			return _fail("Degenerate triangle")
		faces.append_array(PackedInt32Array([a,b,c,0]))
		areas.append(area)
		dm.append_array(PackedFloat32Array([1.0/x,0.0,-e.dot(v)/(2*area*x),x/(2*area)]))
		for j in 3:
			var u := ix[f*3+j]
			var w := ix[f*3+(j+1)%3]
			var other := ix[f*3+(j+2)%3]
			rest_positions[4*u+3] += area*density/3.0
			adj[u][w] = true
			adj[w][u] = true
			var edge := Vector2i(mini(u,w),maxi(u,w))
			if edges.has(edge):
				var prev: int = edges[edge]
				if prev < 0 or prev == other:
					return _fail("Non-manifold or duplicate triangle")
				hinges.append_array(PackedInt32Array([prev,other,edge.x,edge.y]))
				kb.append(bending*p[u].distance_to(p[w]))
				edges[edge] = -1
			else:
				edges[edge] = other
	for i in n:
		if rest_positions[i*4+3] <= 0:
			return _fail("Unused vertex")
	nh = kb.size()
	groups = ceili(n/64.0)
	rd = RenderingServer.create_local_rendering_device()
	if rd == null:
		return _fail("Requires a compute-capable Forward+ Vulkan device")
	_make("weights",0,weights)
	_make("sim",256,PackedByteArray(),true)
	_make("dat",128,PackedByteArray(),true)
	_make("caps",1552,PackedByteArray(),true)
	_make("pos",0,rest_positions.to_byte_array())
	_make("rest",0,rest_positions.to_byte_array())
	_make("vel",0,rest_vel.to_byte_array())
	_make("frac",0,frac.to_byte_array())
	_make("faces",0,faces.to_byte_array())
	_make("dm",0,dm.to_byte_array())
	_make("areas",0,areas.to_byte_array())
	_make("hinges",16,hinges.to_byte_array())
	_make("kb",4,kb.to_byte_array())
	_graph(adj)
	for name in ["inert","guess","pred","pins","grad","raw","lg","lu","update","dir"]:
		_make(name,n*16)
	for name in ["coarse_acc","ch","co"]:
		_make(name,nc*128)
	_make("acc",n*32)
	_make("stats",groups*16)
	_make("pool",128)
	_make("h0",128*n)
	_make("v",128*n)
	_make("ls",32)
	neural_pc = PackedInt32Array([n,groups,nc,0]).to_byte_array()
	resolve_pc = PackedInt32Array([n,0,0,0]).to_byte_array()
	for key: String in BIND:
		if not _compile(key):
			return _fail(issue)
	reset()
	return true

func _compile(key: String) -> bool:
	var src := FileAccess.get_file_as_string(DIR+"kernels/"+key+".comp").replace("\r\n","\n")
	# Use the supplied f32 weights. Remove half storage requirements for Godot.
	for ext in ["GL_EXT_shader_16bit_storage","GL_EXT_shader_explicit_arithmetic_types_float16"]:
		src = src.replace("#extension "+ext+" : require","")
	src = src.replace("float16_t","float")
	src = src.replace("uint op_mode;", "uint op_mode; uint pad1; uint pad2; uint pad3;")
	src = src.replace("uniform ResolvePC {\n    uint num_verts;", "uniform ResolvePC {\n    uint num_verts; uint pad1; uint pad2; uint pad3;")
	var shader_src := RDShaderSource.new()
	shader_src.source_compute = src
	var code := rd.shader_compile_spirv_from_source(shader_src)
	if not code.compile_error_compute.is_empty():
		issue = key+" "+code.compile_error_compute
		return false
	var shader := rd.shader_create_from_spirv(code)
	if not shader.is_valid():
		issue = key+" shader creation failed"
		return false
	owned.append(shader)
	var pipe := rd.compute_pipeline_create(shader)
	owned.append(pipe)
	var bindings: Array[RDUniform] = []
	for name in BIND[key].split(" "):
		var u := RDUniform.new()
		u.binding = bindings.size()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER if name in ["sim","dat","caps"] else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.add_id(buffers[name])
		bindings.append(u)
	var bind := rd.uniform_set_create(bindings,shader,0)
	owned.append(bind)
	if not (pipe.is_valid() and bind.is_valid()):
		issue = key+" pipeline or binding failed"
		return false
	kernels[key] = [pipe,bind]
	return true

func _put(key: String, b: PackedByteArray) -> void:
	rd.buffer_update(buffers[key],0,b.size(),b)

func set_pin_targets(indices: PackedInt32Array, targets: PackedVector3Array) -> bool:
	if rd == null or indices.size() != targets.size():
		return false
	var packed := PackedFloat32Array()
	packed.resize(n*4)
	for j in indices.size():
		var i := indices[j]
		if i < 0 or i >= n or rest_vel[4*i+3] < 0.5 or not targets[j].is_finite():
			return false
		packed[4*i] = targets[j].x
		packed[4*i+1] = targets[j].y
		packed[4*i+2] = targets[j].z
		packed[4*i+3] = 1.0
	_put("pins",packed.to_byte_array())
	driven = not indices.is_empty()
	return true

func reset() -> void:
	driven = false
	_put("pos",rest_positions.to_byte_array())
	_put("vel",rest_vel.to_byte_array())
	var zero := PackedByteArray()
	zero.resize(16*n)
	_put("lg",zero)
	_put("lu",zero)
	_put("ls",PackedFloat32Array([-9.21034037,-9.21034037,-9.21034037,0,-9.21034037,-9.21034037,-9.21034037,0]).to_byte_array())
	count = 0

func _params(dt: float) -> void:
	var sim := PackedInt32Array([n,nf,nh,0]).to_byte_array()
	var bulk := area_stiffness+stretch
	sim.append_array(PackedFloat32Array([dt,gravity,damping,stretch,bulk,(-bulk-stretch)*5e9,0.007,8000,friction,0.01,0,0]).to_byte_array())
	sim.resize(96)
	sim.append_array(PackedFloat32Array([sphere.x,sphere.y,sphere.z,sphere.w,sphere_velocity.x,sphere_velocity.y,sphere_velocity.z,24000]).to_byte_array())
	sim.resize(224)
	if driven:
		sim.encode_u32(220,1)
	sim.append_array(PackedFloat32Array([wind.x,wind.y,wind.z,air_drag,1,1,air_lift,floor_y]).to_byte_array())
	_put("sim",sim)
	var dat := PackedInt32Array([n,nf]).to_byte_array()
	dat.append_array(PackedFloat32Array([dt,0.9,0.10,sphere.w,floor_y,0,sphere.x,sphere.y,sphere.z,0]).to_byte_array())
	dat.resize(128)
	_put("dat",dat)

func _dispatch(list: int, key: String, size: int, pc := PackedByteArray()) -> void:
	var pair: Array = kernels[key]
	rd.compute_list_bind_compute_pipeline(list,pair[0])
	rd.compute_list_bind_uniform_set(list,pair[1],0)
	if not pc.is_empty():
		rd.compute_list_set_push_constant(list,pc,pc.size())
	rd.compute_list_dispatch(list,size,1,1)
	rd.compute_list_add_barrier(list)

func step(seconds: float) -> PackedVector3Array:
	if rd == null or seconds <= 0.0 or seconds > 1.0/30.0 or substeps < 1 or iterations < 1:
		issue = "Bad solver state, time step or iteration count"
		return PackedVector3Array()
	_params(seconds / substeps)
	var list := rd.compute_list_begin()
	for sub in substeps:
		_dispatch(list,"physics_prepare",groups)
		_dispatch(list,"dat_ops",groups,predict_pc)
		if not debug_skip_neural:
			for j in iterations:
				_dispatch(list,"physics_vertex_grad",groups)
				_dispatch(list,"physics_cloth_grad",ceili(maxi(nf,nh)/64.0))
				_dispatch(list,"grad_resolve",groups,resolve_pc)
				_dispatch(list,"nedo_reduce",groups,neural_pc)
				_dispatch(list,"nedo_encode",groups,neural_pc)
				_dispatch(list,"nedo_restrict",ceili(n/2.0),neural_pc)
				_dispatch(list,"nedo_coarse1",nc,neural_pc)
				_dispatch(list,"nedo_coarse2",nc,neural_pc)
				_dispatch(list,"nedo_update_scalar",groups,neural_pc)
				_dispatch(list,"nedo_finish",groups,neural_pc)
				_dispatch(list,"dat_ops",groups,accept_pc)
		_dispatch(list,"finish_step",groups)
	rd.compute_list_end()
	rd.submit()
	rd.sync()
	var out := rd.buffer_get_data(buffers.pos).to_float32_array()
	var points := PackedVector3Array()
	if out.size() != 4*n:
		issue = "Unexpected device readback size"
		return points
	points.resize(n)
	for i in n:
		var v := Vector3(out[4*i],out[4*i+1],out[4*i+2])
		if not v.is_finite() or v.length_squared() > 1.0e8:
			issue = "Invalid position at %d" % i
			return PackedVector3Array()
		points[i] = v
	count += 1
	return points

func update_rms() -> float:
	var u := rd.buffer_get_data(buffers.update).to_float32_array()
	var total := 0.0
	for i in n:
		total += Vector3(u[i*4],u[i*4+1],u[i*4+2]).length_squared()
	return sqrt(total/n)

func close() -> void:
	if rd != null:
		owned.reverse()
		for rid in owned:
			if rid.is_valid():
				rd.free_rid(rid)
		rd.free()
		rd = null
	owned.clear()
	kernels.clear()
	buffers.clear()
