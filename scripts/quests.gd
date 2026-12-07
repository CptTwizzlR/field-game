extends Node
## Uppdragen i världen (Pace 22). Lyssnar på Game.quests_changed:
## - ger varje nytt aktivt uppdrag en plats (seedad slump, inom uppdragets avstånd från
##   hamnen): på land för "find", var som helst för "hunt", på en strand för "deliver"
## - det fästa uppdraget blir målet i mål-systemet (Pace 21), med markör på kompass och karta
## Uppdragstyperna fylls på i steg 4–6 (skattkarta, pirat, Dumpling på stranden).

var main: Node3D   ## main.gd: världen, hamnen och hindren


func _ready() -> void:
	Game.quests_changed.connect(_sync)
	_sync.call_deferred()


## Placerar ut nya uppdrag och uppdaterar målet efter det fästa uppdraget.
func _sync() -> void:
	var placed := false
	for q in Game.quests_active:
		if q.target.is_empty():
			var p := place(GameData.quest(q.id))
			q.target = [p.x, p.y]
			placed = true
	_update_goal()
	if placed and not OS.get_cmdline_user_args().has("--no-save"):
		SaveGame.save(Game)


## Det fästa uppdraget blir målet; utan fäst uppdrag släpps ett gammalt uppdragsmål.
func _update_goal() -> void:
	for q in Game.quests_active:
		if q.pinned:
			var data := GameData.quest(q.id)
			var target := Vector2(q.target[0], q.target[1])
			var id: String = "quest:" + q.id
			if Game.goal.get("id", "") != id or Game.goal.get("target") != target:
				Game.set_goal({"id": id, "icon": data.icon, "color": data.color, "text": data.title, "target": target})
			return
	if str(Game.goal.get("id", "")).begins_with("quest:"):
		Game.clear_goal()


## En plats för uppdraget (x, z) som passar typen.
func place(q: QuestData) -> Vector2:
	var rng := SeededRandom.stream("quests")
	var world = main.world
	var home: Vector2 = main.HARBOR_POS
	var p := home
	for attempt in 400:
		p = home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(q.distance.x, q.distance.y)
		var limit: float = WorldScale.world_limit() - main.SPAWN_EDGE_MARGIN
		if absf(p.x) > limit or absf(p.y) > limit or world.on_home_island(p.x, p.y, 25.0) \
				or main._near_obstacle(p.x, p.y) or not world.is_good_spot(p.x, p.y, 25.0):
			continue
		var h: float = main.height_at(p.x, p.y)
		match q.type:
			"find":
				if h >= 0.8:
					return p
			"deliver":
				if h >= 0.4 and h <= 1.4:  # en strand
					return p
			_:
				return p
	return p
