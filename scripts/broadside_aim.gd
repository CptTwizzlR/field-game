extends Node3D
## Siktet för bredsidan (Pace 16): medan man håller in L2/R2 (Q/E) visas kulornas bana ut
## från skeppets sida som prickar, och en ring där de landar. Banan räknas med samma fysik
## som kanonkulorna (cannonball.gd), så siktet visar exakt vart skottet går.

var ship: RigidBody3D
var lift := {-1: Balance.AIM_LIFT, 1: Balance.AIM_LIFT}   ## Fart uppåt per sida (ger räckvidden)
var distance := {-1: Balance.AIM_DEFAULT_RANGE, 1: Balance.AIM_DEFAULT_RANGE}  ## Siktets avstånd (m)

var _dots := {}    # sida -> nod med prickarna
var _ring := {}    # sida -> landningsringen
var _shown := {-1: false, 1: false}
var landing := {-1: Vector3.ZERO, 1: Vector3.ZERO}   ## Var kulorna landar (för tester)


func _ready() -> void:
	top_level = true  # i världskoordinater, följer inte skeppets lutning
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Balance.AIM_COLOR
	mat.no_depth_test = true  # syns även genom vågor och gräs
	for side in [-1, 1]:
		var dot := SphereMesh.new()
		dot.radius = 0.13
		dot.height = 0.26
		dot.radial_segments = 6
		dot.rings = 3
		dot.material = mat
		var dots := Node3D.new()
		dots.visible = false
		add_child(dots)
		for i in Balance.AIM_DOTS:
			var d := MeshInstance3D.new()
			d.mesh = dot
			d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dots.add_child(d)
		_dots[side] = dots
		var torus := TorusMesh.new()
		torus.inner_radius = 0.75
		torus.outer_radius = 0.95
		torus.rings = 24
		torus.ring_segments = 6
		torus.material = mat
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		_ring[side] = ring


## Visar eller gömmer siktet för en sida (anropas varje fysiksteg). `strength` 0–1 =
## hur hårt avtryckaren är intryckt: avståndet glider mjukt mot motsvarande räckvidd.
## `smooth` = glid mjukt (avtryckarens tryck); utan glider siktet inte (Q/E växer redan jämnt).
func show_side(side: int, shown: bool, strength: float = -1.0, delta: float = 1.0 / 60.0, smooth: bool = true) -> void:
	var goal := Balance.AIM_DEFAULT_RANGE if strength < 0.0 \
			else lerpf(Balance.AIM_MIN_RANGE, Balance.AIM_MAX_RANGE, clampf(strength, 0.0, 1.0))
	if shown and not _shown[side]:
		distance[side] = goal  # börjar där trycket säger, glider sedan mjukt
	_shown[side] = shown
	if shown:
		distance[side] = lerpf(distance[side], goal, 1.0 - exp(-Balance.AIM_SMOOTH * delta)) if smooth else goal
		lift[side] = _lift_for(side, distance[side])
	_dots[side].visible = shown
	_ring[side].visible = shown
	if shown:
		_update_side(side)


## Fart uppåt som behövs för att kulan ska landa `dist` meter ut från sidan: flygtiden
## ges av farten i sidled, och höjden av var kanonen sitter och marken där kulan landar.
func _lift_for(side: int, dist: float) -> float:
	var world := get_tree().get_first_node_in_group("world")
	var flat: Vector3 = ship.launch_velocity(side, 0.0)
	flat.y = 0.0
	var speed := maxf(flat.length(), 1.0)
	var origin: Vector3 = ship.cannon_origin(side)
	var target := origin + flat.normalized() * dist
	var ground: float = maxf(world.height_at(target.x, target.z), 0.0) if world else 0.0
	var t := dist / speed
	return (ground - origin.y + 0.5 * 9.8 * t * t) / t


## Räknar ut banan (samma steg som kanonkulan) och lägger ut prickar och ring.
func _update_side(side: int) -> void:
	var world := get_tree().get_first_node_in_group("world")
	var pos: Vector3 = ship.cannon_origin(side)
	var vel: Vector3 = ship.launch_velocity(side, lift[side])
	var dt := 1.0 / 60.0
	var points: Array[Vector3] = [pos]
	for i in 600:  # högst 10 s
		vel.y -= 9.8 * dt
		pos += vel * dt
		var ground: float = maxf(world.height_at(pos.x, pos.z), 0.0) if world else 0.0
		points.append(pos)
		if pos.y <= ground:
			pos.y = ground
			break
	landing[side] = pos
	var dots: Node3D = _dots[side]
	for i in Balance.AIM_DOTS:
		var t := float(i + 1) / float(Balance.AIM_DOTS + 1)
		var f := t * (points.size() - 1)
		var k := mini(int(f), points.size() - 2)
		var p: Vector3 = points[k].lerp(points[k + 1], f - k)  # jämnt utspridda prickar
		(dots.get_child(i) as Node3D).global_position = p
	_ring[side].global_position = pos + Vector3.UP * 0.05
