class_name ClothLiteBatch
extends MultiMeshInstance3D
## One group of upright panels. +X right, +Y up, +Z towards the viewer, in metres.
## A sheet is 1.40 x 1.35 m before gathering. The top edge is attached to its mount.
## Use one node per visibility zone. Add it, await online, then place the sheets.

const Device = preload("res://addons/cloth_lite/device.gd")
const Fabric = preload("res://addons/cloth_lite/fabric.gdshader")
const FIXED := 1.0 / 60.0
signal online
@export_range(1,192) var capacity := 24
@export_range(3,10) var iterations := 6
@export var wind := Vector3(.5,0.,-3.5)
@export var auto_step := true
@export var demo_motion := false
@export var cloth_color := Color("#158e96")
@export var trim_enabled := true
@export var cloth_map: Texture2D
@export var shadow_casting := false
var device := Device.new()
var material := ShaderMaterial.new()
var wrapper := Texture2DRD.new()
var ready_for_use := false
var count := 0
var clock_s := 0.0
var gust := 0.0
var _drives := PackedFloat32Array()
var _dirty := false
var _clear_reset := false
var _reset := true
var _pending := 0.0
var _stopped := false
var _allocated := 0

func _ready() -> void:
	visible = false
	_allocated = clampi(capacity,1,192)
	_drives.resize(_allocated*12)
	var grid := PlaneMesh.new()
	grid.subdivide_width = 21
	grid.subdivide_depth = 21
	extra_cull_margin = 3.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = grid
	mm.instance_count = _allocated
	multimesh = mm
	for i in _allocated:
		mm.set_instance_custom_data(i,Color(fmod(i*.61803,1.),0.,0.,1.))
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3((i%6)*2.25,-(i/6)*1.95,0.)))
	count = _allocated
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_casting else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if DisplayServer.get_name()=="headless":
		return
	var code := FileAccess.get_file_as_string("res://addons/cloth_lite/step.comp")
	if code.is_empty():
		device.issue = "Missing step.comp. Include *.comp when exporting the project."
		online.emit.call_deferred()
		return
	RenderingServer.call_on_render_thread(device.initialize.bind(code,_allocated))
	await device.initialized
	if _stopped:
		return
	if device.issue.is_empty():
		wrapper.texture_rd_rid = device.atlas
		material.shader = Fabric
		material.set_shader_parameter("positions",wrapper)
		material.set_shader_parameter("atlas_rows",float(_allocated*12))
		material.set_shader_parameter("dye",cloth_color)
		material.set_shader_parameter("decorated",trim_enabled)
		if cloth_map!=null:
			material.set_shader_parameter("cloth_map",cloth_map)
			material.set_shader_parameter("use_map",true)
		material_override = material
		ready_for_use = true
		step()
		visible = true
	online.emit()

func set_count(n: int) -> void:
	n = clampi(n,0,_allocated)
	if n>count:
		for i in range(count,n):
			reset_sheet(i)
	count = n
	multimesh.visible_instance_count = n

func place(i: int, pose: Transform3D) -> void:
	if i>=0 and i<_allocated and pose.is_finite():
		multimesh.set_instance_transform(i,pose)

# Shift moves the pinned edge. Acceleration is in local m/s², e.g. opposite to the
# acceleration of a moving owner. Ball is local centre xyz and radius, 0 disables it.
func drive(i: int, shift: Vector3, acceleration: Vector3, ball := Vector4.ZERO) -> bool:
	if i<0 or i>=_allocated or not (shift.is_finite() and acceleration.is_finite() and ball.is_finite()):
		return false
	if shift.length()>.5 or ball.w<0. or ball.w>.55:
		return false
	var j := i*12
	for m in 3:
		_drives[j+m] = shift[m]
		_drives[j+4+m] = clampf(acceleration[m],-24.,24.)
	for m in 4:
		_drives[j+8+m] = ball[m]
	_dirty = true
	return true

func reset_sheet(i: int) -> void:
	if i>=0 and i<_allocated:
		_drives[i*12+3] = 1.
		_clear_reset = true
		_dirty = true

func restart() -> void:
	_reset = true
	_pending = 0.
	clock_s = 0.
	gust = 0.

func step(tag := -1) -> void:
	if not ready_for_use or count==0:
		return
	clock_s += FIXED
	var push := PackedFloat32Array([clock_s,clampi(iterations,3,10),float(_reset),float(demo_motion),
		wind.x,wind.y,wind.z,clampf(gust,-1.,1.)]).to_byte_array()
	var data := _drives.to_byte_array() if _dirty else PackedByteArray()
	RenderingServer.call_on_render_thread(device.advance.bind(count,push,data,tag))
	_dirty = false
	if _clear_reset:
		for i in _allocated:
			_drives[12*i+3] = 0.
		_clear_reset = false
		_dirty = true
	_reset = false
	gust *= .935

func _process(delta: float) -> void:
	if not auto_step or not ready_for_use or count==0 or not is_visible_in_tree():
		return
	_pending = minf(_pending+delta,2.*FIXED)
	while _pending>=FIXED:
		step()
		_pending -= FIXED

func shutdown() -> void:
	if _stopped:
		return
	_stopped = true
	ready_for_use = false
	visible = false
	material_override = null
	if material.shader!=null:
		material.set_shader_parameter("positions",null)
	if wrapper.texture_rd_rid.is_valid():
		wrapper.texture_rd_rid = RID()
	if DisplayServer.get_name()!="headless":
		RenderingServer.call_on_render_thread(device.release)

func _exit_tree() -> void:
	shutdown()
