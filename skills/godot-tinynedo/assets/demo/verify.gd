extends SceneTree
const Solver = preload("res://addons/tinynedo/solver.gd")

func _initialize() -> void:
	var s := Solver.new()
	var v := PackedVector3Array([Vector3(-0.05,1,0),Vector3(0.05,1,0),Vector3(-0.05,1,0.1),Vector3(0.05,1,0.1)])
	var ix := PackedInt32Array([0,1,2,2,1,3])
	if s.setup(v,ix,PackedInt32Array([4])):
		quit(4)
		return
	if not s.setup(v,ix,PackedInt32Array([0,1])):
		printerr(s.issue)
		quit(1)
		return
	var p: PackedVector3Array
	var q: PackedVector3Array
	for j in 14:
		p = s.step(1.0/60.0)
	var rms := s.update_rms()
	s.reset()
	s.debug_skip_neural = true
	for j in 14:
		q = s.step(1.0/60.0)
	print("ABLATION neural=",p," predictor_only=",q," rms=",rms)
	s.close()
	if p.size() == 4 and q.size() == 4 and p[2].distance_to(q[2]) > 0.005 and p[0] == v[0] and rms > 0:
		print("TINY_TEST_PASS")
		quit(0)
	else:
		quit(2)
