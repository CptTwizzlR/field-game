extends Node3D
## En kanonkula från bredsidan. Flyger i en båge (gravitation) och kollar varje
## fysiksteg om den träffat något på vägen (med en liten sfär, så att den inte
## måste pricka exakt). Träffar den ett skepp som
## kan ta skada (take_damage) så skadas det. I vattnet blir det ett plask.

@export var damage := Balance.CANNONBALL_DAMAGE  ## Sätts av skeppet som skjuter
@export var gravity := 9.8
@export var max_lifetime := 4.0
@export var water_level := 0.0

var velocity := Vector3.ZERO
var shooter: Node3D   ## Skeppet som sköt – kulan träffar inte sitt eget skepp
@export var hit_radius := 0.3
var _age := 0.0
var _query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.18
	mesh.height = 0.36
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.1, 0.1)
	mat.metallic = 0.6
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	add_child(node)
	_puff.call_deferred(Color(0.85, 0.85, 0.8, 0.7), 0.9)  # krutrök vid kanonen


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > max_lifetime:
		queue_free()
		return
	velocity.y -= gravity * delta
	var from := global_position
	var to := from + velocity * delta
	var target := _sweep(from, to)
	if target:
		if target.has_method("take_damage"):
			target.take_damage(damage, shooter)
			_puff(Color(1.0, 0.6, 0.2, 0.9), 1.4)  # träff!
		else:
			_puff(Color(0.6, 0.55, 0.45, 0.7), 0.8)  # i marken
		queue_free()
		return
	if to.y < water_level:
		global_position = Vector3(to.x, water_level, to.z)
		_puff(Color(0.9, 0.95, 1.0, 0.75), 1.1)  # plask
		queue_free()
		return
	global_position = to


## Sveper en liten sfär från `from` till `to`. Returnerar det den träffade, eller null.
## Vid träff flyttas kulan till träffpunkten.
func _sweep(from: Vector3, to: Vector3) -> Object:
	if _query.shape == null:
		var sphere := SphereShape3D.new()
		sphere.radius = hit_radius
		_query.shape = sphere
		if shooter is CollisionObject3D:
			_query.exclude = [shooter.get_rid()]
		_query.collision_mask = WorldScale.LAYER_SOLID  # flyger genom buskar och vass
	var space := get_world_3d().direct_space_state
	_query.transform = Transform3D(Basis.IDENTITY, from)
	_query.motion = to - from
	var fractions := space.cast_motion(_query)
	if fractions.is_empty() or fractions[1] >= 1.0:
		return null
	_query.transform.origin = from + (to - from) * fractions[1]
	_query.motion = Vector3.ZERO
	var info := space.get_rest_info(_query)
	if info.is_empty():
		return null
	global_position = _query.transform.origin
	return instance_from_id(info.collider_id)


## Ett litet moln som växer och tonar bort (rök, plask eller träff).
func _puff(color: Color, size: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(node)
	node.global_position = global_position
	node.scale = Vector3.ONE * 0.3
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "scale", Vector3.ONE * size * 2.0, 0.5)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tween.chain().tween_callback(node.queue_free)
