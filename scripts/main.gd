extends Node3D
## Bygger startvärlden i kod: himmel, ljus, ett fält, några hinder och spelaren.
## Byt gärna ut delar mot riktiga scener/modeller från Blender allteftersom.

const PlayerScript := preload("res://scripts/player.gd")


func _ready() -> void:
	_add_environment()
	_add_sun()
	_add_field()
	_add_obstacles()
	_add_player()


func _add_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _add_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)


func _add_field() -> void:
	var size := Vector3(100, 1, 100)
	var ground := StaticBody3D.new()
	ground.name = "Field"
	ground.position = Vector3(0, -0.5, 0)

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	ground.add_child(shape)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.6, 0.25)  # gräsgrön
	box_mesh.material = mat
	mesh.mesh = box_mesh
	ground.add_child(mesh)

	add_child(ground)


func _add_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 12:
		var s := Vector3(rng.randf_range(1, 3), rng.randf_range(1, 4), rng.randf_range(1, 3))
		var pos := Vector3(rng.randf_range(-30, 30), s.y / 2.0, rng.randf_range(-30, 30))
		if pos.length() < 5:
			continue  # håll startpunkten fri
		_add_box(pos, s, Color(0.55, 0.45, 0.35))


func _add_box(pos: Vector3, s: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = s
	shape.shape = box_shape
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box_mesh.material = mat
	mesh.mesh = box_mesh
	body.add_child(mesh)
	add_child(body)


func _add_player() -> void:
	var player := CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PlayerScript)
	player.position = Vector3(0, 1, 0)
	add_child(player)
