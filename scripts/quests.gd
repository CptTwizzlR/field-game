extends Node
## Uppdragen i världen (Pace 22). Lyssnar på Game.quests_changed:
## - ger varje nytt aktivt uppdrag en plats (seedad slump, inom uppdragets avstånd från
##   hamnen): på land för "find", var som helst för "hunt", på en strand för "deliver"
## - det fästa uppdraget blir målet i mål-systemet (Pace 21), med markör på kompass och karta
## - Hitta (steg 4): en nedgrävd kista (grupp "quest_site") på uppdragets plats. Målet är
##   ett ungefärligt område (en ring) och en ritad skattkarta (treasure_map.gd) visas.
##   Gräver man upp kistan är uppdraget klart.
## - Jaga (steg 5): en egen pirat (grupp "quest_enemy") patrullerar runt uppdragets plats,
##   med uppdragets ikon svävande över sig. Den syns alltid på kartorna och är målet.
##   Sänker man den är uppdraget klart.
## Uppdragstypen Leverera fylls på i steg 6 (Dumpling på stranden).

var main: Node3D   ## main.gd: världen, hamnen och hindren


func _ready() -> void:
	add_to_group("quests")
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
	_sync_sites()
	_sync_enemies()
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
			var goal := {"id": id, "icon": data.icon, "color": data.color, "text": data.title, "target": target}
			if data.type == "hunt":  # målet följer piraten
				var enemy := quest_enemy(q.id)
				if enemy:
					goal.node = enemy
			if data.type == "find":  # bara ungefär var: en ring och en skattkarta
				goal.target = area_center(q)
				goal.radius = Balance.QUEST_FIND_FUZZ
				goal.map = true
			if Game.goal.get("id", "") != id or Game.goal.get("target") != goal.target \
					or Game.goal.get("node") != goal.get("node"):
				Game.set_goal(goal)
			return
	if str(Game.goal.get("id", "")).begins_with("quest:"):
		Game.clear_goal()


## Hitta-uppdragens kistor: en per aktivt uppdrag; släppta uppdrags kistor tas bort.
func _sync_sites() -> void:
	var have := {}
	for site in get_tree().get_nodes_in_group("quest_site"):
		var id: String = site.get_meta("quest")
		if Game.active_quest(id).is_empty():
			site.remove_from_group("treasure_site")
			site.queue_free()
		else:
			have[id] = true
	for q in Game.quests_active:
		var data := GameData.quest(q.id)
		if data.type != "find" or have.has(q.id) or q.target.is_empty():
			continue
		var x: float = q.target[0]
		var z: float = q.target[1]
		var site: Node3D = main._add_site(Vector3(x, main.height_at(x, z), z), maxi(data.amount, 1))
		site.collected.disconnect(main._on_treasure_collected)  # ingen ny vanlig skatt efteråt
		site.add_to_group("quest_site")
		site.set_meta("quest", q.id)
		site.collected.connect(func(_s: Node3D) -> void: Game.complete_quest(q.id))


## Jaga-uppdragens pirater: en per aktivt uppdrag; släppta uppdrags pirater seglar bort.
func _sync_enemies() -> void:
	for enemy in get_tree().get_nodes_in_group("quest_enemy"):
		if Game.active_quest(enemy.get_meta("quest")).is_empty():
			enemy.remove_from_group("quest_enemy")
			enemy.remove_from_group("enemy")
			enemy.queue_free()
	for q in Game.quests_active:
		var data := GameData.quest(q.id)
		if data.type != "hunt" or quest_enemy(q.id) != null or q.target.is_empty():
			continue
		var x: float = q.target[0]
		var z: float = q.target[1]
		var pos := Vector3(x, maxf(main.height_at(x, z), main.WATER_LEVEL) + 1.5, z)
		var yaw := SeededRandom.make("quest_enemy:" + q.id).randf() * TAU
		var enemy: RigidBody3D = main._create_enemy(pos, yaw, data.hunt_difficulty)
		enemy.add_to_group("quest_enemy")
		enemy.set_meta("quest", q.id)
		enemy.set_meta("quest_color", data.color)
		enemy.sleep_distance = maxf(enemy.sleep_distance, 400.0)
		_add_quest_icon(enemy, data)
		var id: String = q.id
		enemy.sunk.connect(func(_e: RigidBody3D) -> void: Game.complete_quest(id))


## Den här piraten är uppdragets: uppdragets ikon i en rund bricka svävar över skeppet.
func _add_quest_icon(enemy: Node3D, data: QuestData) -> void:
	var icon := Sprite3D.new()
	icon.texture = UiTheme.icon(data.icon)
	icon.modulate = data.color
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.no_depth_test = true
	icon.fixed_size = true
	icon.pixel_size = 0.0009
	icon.render_priority = 2
	icon.position = Vector3(0, 6.0 * enemy._s, 0)
	enemy.add_child(icon)
	# Ikonen gungar lite upp och ned
	var tween := icon.create_tween().set_loops()
	tween.tween_property(icon, "position:y", icon.position.y + 0.4, 0.8).set_trans(Tween.TRANS_SINE)
	tween.tween_property(icon, "position:y", icon.position.y, 0.8).set_trans(Tween.TRANS_SINE)


## Jaga-uppdragets pirat, eller null.
func quest_enemy(id: String) -> Node3D:
	for enemy in get_tree().get_nodes_in_group("quest_enemy"):
		if enemy.get_meta("quest") == id and not enemy.is_queued_for_deletion() and not enemy._sinking:
			return enemy
	return null


## Skattkartans mitt: en bit från kistan (seedad efter uppdraget), så att kistan ligger
## någonstans inne i ringen men inte mitt i.
func area_center(q: Dictionary) -> Vector2:
	var rng := SeededRandom.make("quest_area:%s:%s" % [q.id, q.target])
	var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.2, 0.7) * Balance.QUEST_FIND_FUZZ
	return Vector2(q.target[0], q.target[1]) + off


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
