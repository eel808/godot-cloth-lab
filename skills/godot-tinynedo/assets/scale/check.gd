extends SceneTree
const Scene = preload("res://main.tscn")
const Worker = preload("res://worker.gd")
func _initialize() -> void:
	var shader := load("res://panels.gdshader") as Shader
	if not shader or shader.get_shader_uniform_list().size() < 3 or not (Worker as Script).can_instantiate() or not Scene.can_instantiate():
		quit(1)
		return
	print("SHADERS_OK")
	quit()
