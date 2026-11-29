class_name Ruins
## Platshållare för ruiner, vrak och rost (Pace 9). Byts mot Blender-modeller i Pace 5.
## Varje sak är en StaticBody3D med kollision, byggd av enkla former.
##
## Sorter:
## - "wall":      raserad stenmur
## - "tank":      rostig tank/silo, ibland vält
## - "container": rostig container
## - "tower":     tornruin med trasig topp
## - "wreck":     skeppsvrak, halvt nedsjunket (på stranden eller i grunt vatten)

const KINDS_LAND := ["wall", "wall", "tank", "container", "container", "tower"]
const VIEW_DISTANCE := 350.0  ## Ruiner längre bort än så ritas inte (dimman döljer dem ändå)

static var _mats := {}


static func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var colors := {
		"stone": Color(0.38, 0.36, 0.33), "dark_stone": Color(0.27, 0.26, 0.25),
		"rust": Color(0.4, 0.2, 0.1), "dark_rust": Color(0.26, 0.15, 0.09),
		"rust_light": Color(0.48, 0.28, 0.15), "old_wood": Color(0.3, 0.24, 0.18),
		"rot_wood": Color(0.22, 0.2, 0.17),
	}
	var m := StandardMaterial3D.new()
	m.albedo_color = colors[key]
	m.roughness = 0.95
	if key.contains("rust"):
		m.metallic = 0.25
	_mats[key] = m
	return m


## Bygger en ruin av en viss sort. Returnerar kroppen och dess ungefärliga storlek (radie).
static func build(kind: String, rng: RandomNumberGenerator) -> Array:
	var body := StaticBody3D.new()
	body.name = "Ruin_" + kind
	var size := 2.0
	match kind:
		"wall":
			# 2–4 murbitar i olika höjd, med glipor (raserad)
			var pieces := rng.randi_range(2, 4)
			for i in pieces:
				var h := rng.randf_range(0.8, 3.2)
				var w := rng.randf_range(1.2, 2.6)
				_box(body, Vector3(w, h, 0.6), Vector3(i * 2.8 - pieces * 1.4, h / 2.0 - 0.3, rng.randf_range(-0.3, 0.3)),
						Vector3(0, rng.randf_range(-0.15, 0.15), rng.randf_range(-0.08, 0.08)),
						"stone" if rng.randf() < 0.7 else "dark_stone")
			size = pieces * 1.5
		"tank":
			var r := rng.randf_range(1.2, 2.2)
			var h := rng.randf_range(2.5, 5.0)
			var tilted := rng.randf() < 0.35
			var rot := Vector3(0, 0, deg_to_rad(80)) if tilted else Vector3.ZERO
			var y := r * 0.8 if tilted else h / 2.0 - 0.2
			_cylinder(body, r, h, Vector3(0, y, 0), rot, "rust")
			_cylinder(body, r * 1.02, 0.25, Vector3(0, y + (0.0 if tilted else h * 0.25), 0), rot, "dark_rust")
			size = maxf(r, h / 2.0 if tilted else r) + 0.5
		"container":
			var tilt := rng.randf_range(-0.12, 0.12)
			_box(body, Vector3(2.4, 2.4, 6.0), Vector3(0, 1.0, 0), Vector3(tilt, 0, tilt * 0.5),
					"rust" if rng.randf() < 0.5 else "rust_light")
			# Ibland en till container ovanpå, snett
			if rng.randf() < 0.3:
				_box(body, Vector3(2.4, 2.4, 6.0), Vector3(0.4, 3.3, 0.5), Vector3(0, 0.4, 0.1), "dark_rust")
			size = 3.2
		"tower":
			var r := rng.randf_range(1.5, 2.4)
			var h := rng.randf_range(6.0, 11.0)
			_cylinder(body, r, h, Vector3(0, h / 2.0 - 0.3, 0), Vector3.ZERO, "stone")
			# Trasig topp: några lösa block
			for i in 3:
				var a := i * TAU / 3.0 + rng.randf()
				_box(body, Vector3(0.9, rng.randf_range(0.6, 1.6), 0.9),
						Vector3(cos(a) * r * 0.7, h - 0.2, sin(a) * r * 0.7), Vector3.ZERO, "dark_stone")
			size = r + 0.5
		"wreck":
			# Halvt nedsjunket skrov med slagsida, avbruten mast
			var hull := Node3D.new()
			hull.rotation = Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(0.25, 0.5))
			hull.position.y = -0.6
			body.add_child(hull)
			_box(hull, Vector3(3.2, 1.8, 9.0), Vector3(0, 0.6, 0), Vector3.ZERO, "old_wood")
			_box(hull, Vector3(3.4, 0.3, 9.0), Vector3(0, 1.5, 0), Vector3.ZERO, "rot_wood")
			var bow := PrismMesh.new()
			bow.size = Vector3(3.2, 2.0, 1.8)
			bow.material = _mat("old_wood")
			var bow_node := MeshInstance3D.new()
			bow_node.mesh = bow
			bow_node.position = Vector3(0, 0.6, -5.4)
			bow_node.rotation_degrees = Vector3(-90, 0, 0)
			bow_node.visibility_range_end = VIEW_DISTANCE
			hull.add_child(bow_node)
			_cylinder(hull, 0.15, rng.randf_range(2.0, 4.0), Vector3(0, 2.8, -0.5), Vector3(0.3, 0, 0.4), "rot_wood")
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(3.2, 1.8, 10.0)
			col.shape = box
			col.position = Vector3(0, 0.6, -0.5)
			hull.add_child(col)
			size = 5.5
	return [body, size]


static func _box(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(mat)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation = rot
	node.visibility_range_end = VIEW_DISTANCE
	parent.add_child(node)
	if parent is StaticBody3D:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = pos
		col.rotation = rot
		parent.add_child(col)


static func _cylinder(parent: Node3D, r: float, h: float, pos: Vector3, rot: Vector3, mat: String) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	mesh.radial_segments = 12
	mesh.material = _mat(mat)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation = rot
	node.visibility_range_end = VIEW_DISTANCE
	parent.add_child(node)
	if parent is StaticBody3D:
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = r
		shape.height = h
		col.shape = shape
		col.position = pos
		col.rotation = rot
		parent.add_child(col)
