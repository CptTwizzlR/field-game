extends Node3D
## Main questens fyrar (Pace 25). Världen delas i 4 områden – sektorer runt hamnön,
## medsols från fastlandsriktningen i Balance.AREA_ORDER (Smör först). Varje fyr i
## data/lighthouses/ får en plats: riktning och avstånd från hamnön, flyttad till närmaste
## bra kustplats. Bara fyrarna i Balance.LIGHTHOUSE_OPEN_AREAS byggs ut i världen; de andra
## syns som grå och låsta på kartan.

const LighthouseScript := preload("res://scripts/lighthouse.gd")

var main: Node3D           ## main.gd: världen och hindren
var spots := {}            ## LighthouseData.id -> plats (x, z)
var _center := Vector2.ZERO
var _base := 0.0           ## Fastlandsriktningens vinkel (mitten av Smörets område)


## Räknar ut alla 16 platser. Anropas av main innan vegetationen, så att ingenting
## växer där fyrarna står.
func plan() -> void:
	add_to_group("lighthouses")
	_center = main.world.HOME_ISLAND.center
	_base = main.world._toward_mainland().angle()
	for lh: LighthouseData in GameData.lighthouses():
		var p := _find_spot(lh)
		spots[lh.id] = p
		if is_open(lh):
			main._obstacles.append(Vector3(p.x, 4.0, p.y))


## Bygger fyrarna i de öppna områdena.
func build() -> void:
	for lh: LighthouseData in GameData.lighthouses():
		if not is_open(lh):
			continue
		var p: Vector2 = spots[lh.id]
		var node := LighthouseScript.new()
		node.data = lh
		node.position = Vector3(p.x, main.height_at(p.x, p.y), p.y)
		add_child(node)


func is_open(lh: LighthouseData) -> bool:
	return Balance.LIGHTHOUSE_OPEN_AREAS.has(lh.area)


## Områdets mittvinkel (rad).
func area_angle(area: String) -> float:
	return _base + Balance.AREA_ORDER.find(area) * TAU / Balance.AREA_ORDER.size()


## Vilket område en plats (x, z) ligger i.
func area_at(p: Vector2) -> String:
	var n := Balance.AREA_ORDER.size()
	var rel := fposmod((p - _center).angle() - _base + PI / n, TAU)
	return Balance.AREA_ORDER[int(rel / (TAU / n)) % n]


## Närmaste bra kustplats (låg, flack mark nära vattnet) runt fyrens tänkta plats.
## Hittas ingen tas närmaste land, och annars den tänkta platsen.
func _find_spot(lh: LighthouseData) -> Vector2:
	var world = main.world
	var limit: float = WorldScale.world_limit() - main.SPAWN_EDGE_MARGIN
	var want := _center + Vector2.from_angle(area_angle(lh.area) + lh.angle) * lh.distance
	want = want.clamp(Vector2.ONE * -limit, Vector2.ONE * limit)
	var best := Vector2.INF
	var best_land := Vector2.INF
	for ring in range(0, 25):
		var r := ring * 6.0
		var steps := maxi(1, ring * 6)
		for k in steps:
			var p := want + Vector2.from_angle(TAU * k / steps) * r
			if absf(p.x) > limit or absf(p.y) > limit:
				continue
			var h: float = main.height_at(p.x, p.y)
			if h < 0.6 or world.on_home_island(p.x, p.y, 20.0) or main._near_obstacle(p.x, p.y):
				continue
			if not world.is_good_spot(p.x, p.y, 22.0):
				continue
			if best_land == Vector2.INF:
				best_land = p
			if h < 3.0 and _near_water(p):
				best = p
				break
		if best != Vector2.INF:
			break
	if best != Vector2.INF:
		return best
	return best_land if best_land != Vector2.INF else want


func _near_water(p: Vector2) -> bool:
	for k in 8:
		var q := p + Vector2.from_angle(TAU * k / 8.0) * 12.0
		if main.height_at(q.x, q.y) < 0.0:
			return true
	return false


## Alla fyrar som listor för kartan: [{data, pos, lit, open}].
func all() -> Array:
	var list := []
	for lh: LighthouseData in GameData.lighthouses():
		list.append({"data": lh, "pos": spots.get(lh.id, Vector2.ZERO),
				"lit": Game.lighthouses_lit.has(lh.id), "open": is_open(lh)})
	return list
