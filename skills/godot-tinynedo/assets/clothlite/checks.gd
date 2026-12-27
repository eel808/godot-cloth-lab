extends SceneTree
func _initialize() -> void:
	var shader := load("res://addons/cloth_lite/fabric.gdshader") as Shader
	var scene := load("res://main.tscn") as PackedScene
	if not shader or shader.get_shader_uniform_list().size()<4 or not scene or not scene.can_instantiate():
		quit(1)
		return
	print("SHADERS_OK")
	quit()
