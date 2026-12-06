extends Node3D
## Spår av människor (Pace 9) – enkla platshållare som byts mot Blender-modeller i Pace 5:
## - gamla vägar från hamnen till övergivna platser (målas in i markens färg)
## - övergivna hyddor i små klungor vid platserna
## - trasiga staket längs delar av vägarna
## - gamla bryggor längs kusten
## - skyltar med ortnamn vid vägarna
##
## Vägarna planeras först (plan_roads), innan terrängen byggs, så att världen kan
## färga marken. Resten byggs sedan med build().

const PLACE_NAMES := ["Övergivna byn", "Gamla gruvan", "Fyren", "Sågverket", "Kapellet",
		"Fiskeläget", "Torpet", "Smedjan"]
const PLACE_COUNT := 6
const ROAD_WIDTH := 1.8          ## Halva vägens bredd (m)
const PIER_COUNT := 8
const VIEW_DISTANCE := WorldScale.VIEW_MAX  ## Ritas så långt man ser helt utzoomad

var world: Node
var start := Vector2.ZERO          ## Vägarna börjar här (vid hamnen)
var places: Array[Dictionary] = [] ## {"name", "pos"}
var roads: Array[PackedVector2Array] = []
## Anropas med (x, z, storlek) för varje sak som byggs, så att annat inte hamnar ovanpå.
var on_placed: Callable = func(_x: float, _z: float, _size: float) -> void: pass

var _rng := RandomNumberGenerator.new()
var _mats := {}


# --- Vägar ---------------------------------------------------------------------

## Väljer platser och drar vägar dit från `start`. Körs innan terrängen byggs.
func plan_roads() -> void:
	_rng.seed = 1848
	var names := PLACE_NAMES.duplicate()
	var tries := 0
	while places.size() < PLACE_COUNT and tries < 1500:
		tries += 1
		var p: Vector2 = world.random_land_point(_rng, 1.0)
		if p == Vector2.INF:
			continue
		var d := p.distance_to(start)
		if d < 250.0 or d > 750.0 or _near_place(p, 250.0):
			continue
		var road := _make_road(start, p)
		if road.is_empty():
			continue
		roads.append(road)
		places.append({"name": names.pop_at(_rng.randi() % names.size()), "pos": p})
	# Några vägar mellan platserna också
	for i in places.size():
		var a: Vector2 = places[i].pos
		var b: Vector2 = places[(i + 1) % places.size()].pos
		if a.distance_to(b) < 450.0:
			var road := _make_road(a, b)
			if not road.is_empty():
				roads.append(road)


func _near_place(p: Vector2, dist: float) -> bool:
	for place in places:
		if p.distance_to(place.pos) < dist:
			return true
	return false


## En slingrande väg mellan två punkter. Tom om den går för mycket i vatten, lava eller branter.
func _make_road(a: Vector2, b: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	var steps := 7
	for i in range(1, steps):
		var t := float(i) / steps
		pts.append(a.lerp(b, t) + side * _rng.randf_range(-35.0, 35.0))
	pts.append(b)
	# Kolla vägen var 8:e meter
	var samples := 0
	var bad := 0
	for i in pts.size() - 1:
		var seg_len := pts[i].distance_to(pts[i + 1])
		for k in int(seg_len / 8.0):
			var p := pts[i].lerp(pts[i + 1], k * 8.0 / seg_len)
			samples += 1
			if world.height_at(p.x, p.y) < 0.3 or world.slope_at(p.x, p.y) > 25.0:
				bad += 1
			if world.is_lava(p.x, p.y):
				return PackedVector2Array()
	if samples == 0 or float(bad) / samples > 0.2:
		return PackedVector2Array()
	return pts


## Hur långt det är till närmaste väg (m). Används för markfärg och underlag.
func road_distance(x: float, z: float, segments: Array = []) -> float:
	var p := Vector2(x, z)
	var best := INF
	if segments.is_empty():
		for road in roads:
			for i in road.size() - 1:
				best = minf(best, _seg_dist(p, road[i], road[i + 1]))
	else:
		for seg in segments:
			best = minf(best, _seg_dist(p, seg[0], seg[1]))
	return best


## Vägbitar som ligger inom `margin` m från en rektangel (för att terrängbitar ska slippa kolla alla).
func segments_near(origin: Vector2, size: float, margin: float) -> Array:
	var rect := Rect2(origin - Vector2.ONE * margin, Vector2.ONE * (size + margin * 2.0))
	var result := []
	for road in roads:
		for i in road.size() - 1:
			var seg_rect := Rect2(road[i], Vector2.ZERO).expand(road[i + 1])
			if rect.intersects(seg_rect.grow(0.1)):
				result.append([road[i], road[i + 1]])
	return result


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


# --- Byggnader och annat ---------------------------------------------------------

func build() -> void:
	for place in places:
		_build_place(place)
	for road in roads:
		_build_fences(road)
	_build_piers()
	_sign(start + (roads[0][1] - start).normalized() * 10.0 if not roads.is_empty() else start,
			"Vägen inåt landet")


func _mat(color: Color) -> Material:
	return PropMaterial.colored(color)  # blir genomskinligt när det skymmer skeppet


func _box(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, color: Color, collide := false,
		view_distance: float = VIEW_DISTANCE) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation = rot
	node.visibility_range_end = view_distance
	parent.add_child(node)
	if collide and parent is StaticBody3D:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = pos
		col.rotation = rot
		parent.add_child(col)


## En övergiven plats: 2–4 hyddor runt vägens slut, och en skylt med namnet.
func _build_place(place: Dictionary) -> void:
	var center: Vector2 = place.pos
	var huts := _rng.randi_range(2, 4)
	for i in huts:
		for attempt in 12:
			var p := center + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(10.0, 30.0)
			if world.height_at(p.x, p.y) > 0.8 and world.slope_at(p.x, p.y) < 14.0 \
					and road_distance(p.x, p.y) > 5.0:
				_hut(p)
				break
	_sign(center + Vector2(4, 4), place.name)


## Övergiven hydda: väggar, mörk dörr, ibland ett rasat tak.
func _hut(p: Vector2) -> void:
	var body := StaticBody3D.new()
	body.name = "Hut"
	body.position = Vector3(p.x, world.height_at(p.x, p.y) - 0.2, p.y)
	body.rotation.y = _rng.randf() * TAU
	var wall := Color(0.42, 0.34, 0.26) if _rng.randf() < 0.6 else Color(0.5, 0.48, 0.44)
	var w := _rng.randf_range(3.5, 5.0)
	var d := _rng.randf_range(3.0, 4.0)
	_box(body, Vector3(w, 2.4, d), Vector3(0, 1.2, 0), Vector3.ZERO, wall, true)
	_box(body, Vector3(0.9, 1.7, 0.05), Vector3(0, 0.85, d / 2.0 + 0.03), Vector3.ZERO, Color(0.12, 0.1, 0.08))
	var roof := Color(0.3, 0.22, 0.18)
	if _rng.randf() < 0.35:
		# Rasat tak: en takhalva som lutar ner mot marken
		_box(body, Vector3(w + 0.4, 0.15, d * 0.7), Vector3(0.3, 2.0, 0.6), Vector3(0.5, 0, 0.15), roof)
	else:
		_box(body, Vector3(w + 0.4, 0.15, d * 0.65), Vector3(0, 2.75, -d * 0.25), Vector3(-0.45, 0, 0), roof)
		_box(body, Vector3(w + 0.4, 0.15, d * 0.65), Vector3(0, 2.75, d * 0.25), Vector3(0.45, 0, 0), roof)
	add_child(body)
	on_placed.call(p.x, p.y, maxf(w, d) * 0.7)


## Trasiga staket längs en del av vägen, på ena sidan.
func _build_fences(road: PackedVector2Array) -> void:
	var post_color := Color(0.38, 0.3, 0.22)
	for i in road.size() - 1:
		if _rng.randf() > 0.35:
			continue  # staket bara längs vissa bitar
		var a := road[i]
		var b := road[i + 1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x) * (3.2 if _rng.randf() < 0.5 else -3.2)
		var length := a.distance_to(b)
		var node := StaticBody3D.new()  # stolparna är hinder för en dumplingbåt
		node.name = "Fence"
		add_child(node)
		var k := 6.0
		while k < length - 6.0:
			var p := a + dir * k + side
			var h: float = world.height_at(p.x, p.y)
			if h > 0.5 and _rng.randf() > 0.15:  # några stolpar saknas
				var lean := Vector3(_rng.randf_range(-0.15, 0.15), 0, _rng.randf_range(-0.15, 0.15))
				# Staketen är små detaljer: ritas bara nära kameran
				_box(node, Vector3(0.14, 1.2, 0.14), Vector3(p.x, h + 0.5, p.y), lean, post_color, true,
						WorldScale.DETAIL_DISTANCE)
				if _rng.randf() > 0.3:  # och några slanor
					var q := p + dir * 1.5
					_box(node, Vector3(0.08, 0.1, 3.0), Vector3(q.x, h + 0.8, q.y),
							Vector3(0, atan2(dir.x, dir.y), _rng.randf_range(-0.1, 0.1)), post_color, false,
							WorldScale.DETAIL_DISTANCE)
			k += 3.0


## Gamla bryggor längs kusten: ett plankdäck på stolpar ut i vattnet, ibland trasigt.
func _build_piers() -> void:
	var limit: float = WorldScale.world_limit() * 0.75
	var placed := 0
	for attempt in 4000:
		if placed >= PIER_COUNT:
			break
		var p := Vector2(_rng.randf_range(-limit, limit), _rng.randf_range(-limit, limit))
		var h: float = world.height_at(p.x, p.y)
		if absf(h - 0.3) > 0.25 or p.distance_to(start) < 80.0 or world.on_home_island(p.x, p.y, 12.0):
			continue  # precis vid strandkanten, inte vid hamnen eller på hamnön
		# Riktning ut mot vattnet: åt det håll marken sluttar nedåt
		var gx: float = world.height_at(p.x + 3.0, p.y) - world.height_at(p.x - 3.0, p.y)
		var gz: float = world.height_at(p.x, p.y + 3.0) - world.height_at(p.x, p.y - 3.0)
		var out := -Vector2(gx, gz).normalized()
		if out == Vector2.ZERO:
			continue
		var body := StaticBody3D.new()
		body.name = "Pier"
		body.position = Vector3(p.x, 0.0, p.y)
		body.rotation.y = atan2(out.x, out.y)
		var wood := Color(0.36, 0.28, 0.2)
		var length := _rng.randf_range(8.0, 14.0)
		var broken := _rng.randf() < 0.4
		var deck_len := length * (0.6 if broken else 1.0)
		_box(body, Vector3(2.4, 0.18, deck_len), Vector3(0, 0.55, deck_len / 2.0), Vector3.ZERO, wood)
		var z := 1.0
		while z < length:
			for x in [-1.0, 1.0]:
				_box(body, Vector3(0.22, 3.5, 0.22), Vector3(x, -1.0, z), Vector3.ZERO, Color(0.25, 0.2, 0.15))
			z += 3.0
		add_child(body)
		placed += 1


## Skylt: stolpe med en bräda och ett namn.
func _sign(p: Vector2, text: String) -> void:
	var h: float = world.height_at(p.x, p.y)
	if h < 0.3:
		return
	var node := StaticBody3D.new()
	node.name = "Sign"
	node.position = Vector3(p.x, h, p.y)
	add_child(node)
	_box(node, Vector3(0.15, 2.0, 0.15), Vector3(0, 1.0, 0), Vector3.ZERO, Color(0.35, 0.27, 0.2), true)
	_box(node, Vector3(1.8, 0.6, 0.08), Vector3(0, 1.8, 0), Vector3(0, 0, 0.06), Color(0.5, 0.4, 0.28))
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.outline_size = 12
	label.pixel_size = 0.008
	label.modulate = Color(0.95, 0.9, 0.8)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 2.5, 0)
	label.visibility_range_end = 60.0  # syns när man kommer nära
	node.add_child(label)
	on_placed.call(p.x, p.y, 1.0)
