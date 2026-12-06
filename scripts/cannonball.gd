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
@export var hit_radius := 0.12  ## Generös, men mindre än skeppet (dumplingskala) så att man kan sikta på delar
var _age := 0.0
var _query := PhysicsShapeQueryParameters3D.new()
var _zone_query := PhysicsShapeQueryParameters3D.new()  # skeppens träffzoner (Pace 17)
var _hit_point := Vector3.ZERO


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
		if target is Area3D:  # en träffzon (mast, segel, hjul) – skeppet är föräldern
			target = target.get_parent()
		if target.has_method("take_damage"):
			target.take_damage(damage, shooter, _hit_point)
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
## Vid träff flyttas kulan till träffpunkten. Två svep: fasta saker (skrov, mark, hus)
## och skeppens träffzoner (mast, segel, hjul) – den närmaste träffen gäller.
func _sweep(from: Vector3, to: Vector3) -> Object:
	if _query.shape == null:
		var sphere := SphereShape3D.new()
		sphere.radius = hit_radius
		_query.shape = sphere
		_zone_query.shape = sphere
		var exclude: Array[RID] = []
		if shooter is CollisionObject3D:
			exclude.append(shooter.get_rid())
			var own_zone := shooter.get_node_or_null("HitZones")
			if own_zone:
				exclude.append(own_zone.get_rid())
		_query.exclude = exclude
		_zone_query.exclude = exclude
		_query.collision_mask = WorldScale.LAYER_SOLID  # flyger genom buskar och vass
		_zone_query.collision_mask = 1 << (WorldScale.LAYER_HITZONE - 1)
		_zone_query.collide_with_areas = true
		_zone_query.collide_with_bodies = false
	var space := get_world_3d().direct_space_state
	var best := 2.0
	var best_query: PhysicsShapeQueryParameters3D = null
	for q in [_query, _zone_query]:
		q.transform = Transform3D(Basis.IDENTITY, from)
		q.motion = to - from
		var fractions := space.cast_motion(q)
		if not fractions.is_empty() and fractions[1] < 1.0 and fractions[1] < best:
			best = fractions[1]
			best_query = q
	if best_query == null:
		return null
	best_query.transform.origin = from + (to - from) * best
	best_query.motion = Vector3.ZERO
	var info := space.get_rest_info(best_query)
	if info.is_empty():
		return null
	global_position = best_query.transform.origin
	_hit_point = info.point  # själva kontaktpunkten – avgör vilken del som träffas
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
