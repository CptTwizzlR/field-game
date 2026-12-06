extends Node3D
## Träd, buskar och stenar per biom (Pace 9) – enkla platshållare som byts mot
## Blender-modeller i Pace 5.
##
## Världen delas i rutor (TILE_SIZE). I varje ruta läggs saker ut på ett glest,
## slumpat rutnät beroende på biomen där. Varje sort i en ruta är EN MultiMesh,
## så att webben klarar tusentals saker med få ritanrop. Stora saker (träd, kaktusar,
## stenar) har kollision, små (buskar, vass) kan man köra igenom.
## Rutorna nära hamnen byggs direkt, resten några i taget per bildruta.

const TILE_SIZE := 128.0
const CELL := 9.0                  ## Rutnätet som saker läggs ut på (m)
## Ritas till dimman är tät (avståndet räknas till rutans mitt, därför + halva diagonalen).
const VIEW_DISTANCE := WorldScale.FOG_END + TILE_SIZE * 0.71
const BUILD_BUDGET_USEC := 4000    ## Högst så här mycket tid per bildruta går åt till bygget
const MAX_SLOPE := 28.0

## Vad som växer var: biom -> [[sort, sannolikhet per ruta i rutnätet], ...]
const SPAWN := {
	"grass": [["tree", 0.22], ["bush", 0.22], ["pebble", 0.06]],
	"desert": [["cactus", 0.08], ["desert_rock", 0.05], ["pebble", 0.06]],
	"swamp": [["dead_tree", 0.12], ["reeds", 0.35]],
	"snow": [["pine", 0.3], ["pebble", 0.03]],
	"mountain": [["boulder", 0.12], ["pine", 0.05], ["pebble", 0.1]],
	"volcano": [["lava_rock", 0.12]],
}
## Kollision per sort: [radie, höjd] för en cylinder. Sorter som bara finns i
## CAMERA_ONLY kan skeppet köra igenom, men kameran klipper inte igenom dem.
## Dumplingskala: buskar och småstenar är hinder för en dumplingbåt, vass kör man igenom.
const CAMERA_ONLY := {"reeds": [0.4, 1.6]}
const COLLIDERS := {
	"tree": [0.35, 3.0], "cactus": [0.35, 2.6], "dead_tree": [0.3, 3.0], "pine": [0.4, 3.5],
	"desert_rock": [1.0, 1.4], "boulder": [1.6, 2.4], "lava_rock": [0.9, 1.2],
	"bush": [0.75, 0.9],
}

var world: Node
## Anropas för varje plats: returnerar true om något annat redan står där (hamn, ruin, skatt …).
var is_blocked: Callable = func(_x: float, _z: float) -> bool: return false
var home := Vector2.ZERO
var count := 0  ## Antal utlagda saker

var _meshes := {}
var _material: Material
var _queue: Array[Vector2] = []


func build(near_radius: float) -> void:
	_material = PropMaterial.vertex_colored(0.9)  # blir genomskinligt när det skymmer skeppet
	var n := int(ceil(WorldScale.WORLD_SIZE / TILE_SIZE))
	var start := -n * TILE_SIZE / 2.0
	for tz in n:
		for tx in n:
			_queue.append(Vector2(start + tx * TILE_SIZE, start + tz * TILE_SIZE))
	_queue.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(home) < b.distance_to(home))
	while not _queue.is_empty() and (_queue[0] + Vector2.ONE * TILE_SIZE / 2.0).distance_to(home) < near_radius:
		_build_tile(_queue.pop_front())


func build_all_now() -> void:
	while not _queue.is_empty():
		_build_tile(_queue.pop_front())


func _process(_delta: float) -> void:
	var start := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - start < BUILD_BUDGET_USEC:
		_build_tile(_queue.pop_front())


func _build_tile(origin: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(origin)
	var transforms := {}  # sort -> Array[Transform3D]
	var cells := int(TILE_SIZE / CELL)
	for cz in cells:
		for cx in cells:
			var x := origin.x + (cx + rng.randf()) * CELL
			var z := origin.y + (cz + rng.randf()) * CELL
			var roll := rng.randf()
			var h: float = world.height_at(x, z)
			if h < 0.6:
				continue  # inte i vattnet eller på stranden
			var biome: String = world.biome_at(x, z)
			var kind := ""
			var acc := 0.0
			for entry in SPAWN.get(biome, []):
				acc += entry[1]
				if roll < acc:
					kind = entry[0]
					break
			if kind == "" or world.is_lava(x, z) or world.slope_at(x, z) > MAX_SLOPE or is_blocked.call(x, z):
				continue
			var s := rng.randf_range(0.7, 1.3)
			if kind == "pebble":
				# Småsten = ett litet exemplar av biomens stenblock (samma modell, färre ritanrop)
				# Egen grupp ("pebble:…"), så att småstenarna kan sluta ritas långt bort
				kind = "pebble:" + ("desert_rock" if biome == "desert" else "boulder")
				s = rng.randf_range(0.16, 0.24) * (1.4 if kind == "pebble:desert_rock" else 1.0)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
			if kind == "dead_tree":
				basis = basis.rotated(Vector3(1, 0, 0), rng.randf_range(-0.15, 0.15))  # lutar lite
			if not transforms.has(kind):
				transforms[kind] = []
			transforms[kind].append(Transform3D(basis, Vector3(x, h - 0.1, z)))
	if transforms.is_empty():
		return
	place(transforms, "Vegetation_%d_%d" % [int(origin.x), int(origin.y)])


## Lägger ut saker på givna platser: sort -> lista med Transform3D (en MultiMesh per sort,
## med kollision som för de slumpade). Används för rutorna och för hamnöns handplacerade
## träd och stenar (Pace 20 steg 3).
func place(transforms: Dictionary, group_name: String) -> void:
	if _material == null:
		_material = PropMaterial.vertex_colored(0.9)
	var body := StaticBody3D.new()
	body.name = group_name
	var soft := StaticBody3D.new()  # buskar/vass: bara kameran krockar med dem
	soft.collision_layer = 1 << (WorldScale.LAYER_CAMERA_ONLY - 1)
	soft.collision_mask = 0
	for kind in transforms:
		var list: Array = transforms[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(kind)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		# Små saker bara nära kameran (syns ändå inte långt uppifrån), resten till dimman
		node.visibility_range_end = WorldScale.DETAIL_DISTANCE if _is_small(kind) else VIEW_DISTANCE
		add_child(node)
		count += list.size()
		var base_kind: String = kind.trim_prefix("pebble:")  # småsten krockar som ett litet stenblock
		if COLLIDERS.has(base_kind) or CAMERA_ONLY.has(base_kind):
			var c: Array = COLLIDERS.get(base_kind, CAMERA_ONLY.get(base_kind))
			var target := body if COLLIDERS.has(base_kind) else soft
			for t: Transform3D in list:
				var s := t.basis.get_scale().x
				var col := CollisionShape3D.new()
				var shape := CylinderShape3D.new()
				shape.radius = c[0] * s
				shape.height = c[1] * s
				col.shape = shape
				col.position = t.origin + Vector3.UP * c[1] * s / 2.0
				target.add_child(col)
	for b in [body, soft]:
		if b.get_child_count() > 0:
			add_child(b)
		else:
			b.free()


## Små saker som bara ritas nära kameran (WorldScale.DETAIL_DISTANCE).
func _is_small(kind: String) -> bool:
	return kind in ["bush", "reeds"] or kind.begins_with("pebble:")


# --- Modeller (byggs av enkla former, med färg i hörnen) ---------------------------

func _mesh(kind: String) -> Mesh:
	if kind.begins_with("pebble:"):
		return _mesh(kind.trim_prefix("pebble:"))  # samma modell som stenblocket, fast liten
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color(0.36, 0.26, 0.17)
	match kind:
		"tree":
			_add(st, _cyl(0.22, 0.3, 2.6), Vector3(0, 1.3, 0), trunk)
			_add(st, _sphere(1.6, 2.4), Vector3(0, 3.4, 0), Color(0.24, 0.42, 0.18))
			_add(st, _sphere(1.1, 1.6), Vector3(0.7, 2.9, 0.4), Color(0.28, 0.46, 0.2))
		"bush":
			_add(st, _sphere(0.9, 1.0), Vector3(0, 0.4, 0), Color(0.27, 0.4, 0.17))
			_add(st, _sphere(0.6, 0.7), Vector3(0.6, 0.3, 0.3), Color(0.3, 0.44, 0.19))
		"cactus":
			var green := Color(0.3, 0.45, 0.24)
			_add(st, _cyl(0.28, 0.32, 2.6), Vector3(0, 1.3, 0), green)
			_add(st, _cyl(0.18, 0.18, 1.0), Vector3(0.5, 1.6, 0), green)
			_add(st, _cyl(0.18, 0.18, 0.5), Vector3(0.3, 1.2, 0), green, Vector3(0, 0, PI / 2))
			_add(st, _cyl(0.16, 0.16, 0.8), Vector3(-0.45, 1.9, 0), green)
			_add(st, _cyl(0.16, 0.16, 0.45), Vector3(-0.25, 1.55, 0), green, Vector3(0, 0, PI / 2))
		"desert_rock":
			_add(st, _sphere(1.2, 1.4, 6, 3), Vector3(0, 0.4, 0), Color(0.6, 0.47, 0.32))
		"dead_tree":
			var grey := Color(0.32, 0.29, 0.24)
			_add(st, _cyl(0.15, 0.25, 3.2), Vector3(0, 1.6, 0), grey)
			_add(st, _cyl(0.06, 0.1, 1.4), Vector3(0.45, 2.6, 0), grey, Vector3(0, 0, -0.8))
			_add(st, _cyl(0.05, 0.09, 1.1), Vector3(-0.35, 2.2, 0.1), grey, Vector3(0.2, 0, 0.9))
		"reeds":
			for i in 6:
				var a := i * 1.1
				_add(st, _cyl(0.025, 0.04, 1.4 + (i % 3) * 0.3), Vector3(cos(a) * 0.3, 0.7, sin(a) * 0.3),
						Color(0.5, 0.48, 0.25), Vector3(cos(a) * 0.12, 0, sin(a) * 0.12))
		"pine":
			_add(st, _cyl(0.15, 0.22, 1.4), Vector3(0, 0.7, 0), trunk)
			var green := Color(0.16, 0.28, 0.2)
			var snow := Color(0.86, 0.88, 0.92)
			_add(st, _cyl(0.0, 1.4, 1.8), Vector3(0, 1.9, 0), green)
			_add(st, _cyl(0.0, 1.1, 1.5), Vector3(0, 2.8, 0), green)
			_add(st, _cyl(0.0, 0.75, 1.2), Vector3(0, 3.6, 0), snow)
		"boulder":
			_add(st, _sphere(1.8, 2.2, 7, 4), Vector3(0, 0.6, 0), Color(0.45, 0.44, 0.42))
			_add(st, _sphere(1.0, 1.2, 6, 3), Vector3(1.3, 0.3, 0.5), Color(0.4, 0.39, 0.37))
		"lava_rock":
			_add(st, _sphere(1.0, 1.1, 6, 3), Vector3(0, 0.3, 0), Color(0.1, 0.09, 0.09))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _material)
	_meshes[kind] = mesh
	return mesh


func _cyl(top: float, bottom: float, height: float) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 7
	m.rings = 1
	return m


func _sphere(radius: float, height: float, segments: int = 8, rings: int = 4) -> Mesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = segments
	m.rings = rings
	return m


## Lägger till en form i den gemensamma modellen, med färg i hörnen (sRGB → linjär).
func _add(st: SurfaceTool, shape: Mesh, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> void:
	var arrays := shape.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var xf := Transform3D(Basis.from_euler(rot), pos)
	var lin := color.srgb_to_linear()
	for i in indices:
		st.set_color(lin)
		st.add_vertex(xf * verts[i])
