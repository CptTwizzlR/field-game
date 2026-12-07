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
## - Leverera (steg 6): lasten lastas i hamnen (den tar plats i lastrummet men lämnas inte
##   in), och en Dumpling (grupp "quest_receiver") väntar på en strand med lastens ikon
##   svävande över sig. Kör fram till den så lämnas lasten över och uppdraget är klart.
##   Sjunker skeppet får lasten hämtas i hamnen igen.
## - Uppdragsgivare (steg 7): Dumplings på hamnön (grupp "quest_giver") med ett "!" över
##   sig har ett eget uppdrag (QuestData.giver = "dumpling_<färg>"). Kör fram och tryck
##   Interact så tas det. Medan det pågår svävar uppdragets ikon över dem; klart = inget.

var main: Node3D   ## main.gd: världen, hamnen och hindren
const DumplingScript := preload("res://scripts/dumpling_crew.gd")
var _check := 0.0
signal giver_changed           ## Närmaste uppdragsgivare ändrades (HUD:en visar uppmaningen)
var near_giver: Node3D = null  ## Uppdragsgivaren man står vid (med ett uppdrag att ge), eller null
const GIVER_COLORS := {"dumpling_pink": Color(0.98, 0.74, 0.78), "dumpling_taro": Color(0.8, 0.71, 0.93),
		"dumpling_matcha": Color(0.72, 0.84, 0.58)}


func _ready() -> void:
	add_to_group("quests")
	Game.quests_changed.connect(_sync)
	# Main questen (Pace 25 steg 8): nästa fyr blir målet när inget uppdrag är fäst
	Game.lighthouses_changed.connect(_update_goal)
	Game.inventory_changed.connect(_update_goal)
	_add_givers.call_deferred()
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
	_sync_receivers()
	_update_givers()
	_update_goal()
	if placed and not OS.get_cmdline_user_args().has("--no-save"):
		SaveGame.save(Game)


## Det fästa uppdraget blir målet. Utan fäst uppdrag pekar main questen ut nästa fyr
## (Pace 25 steg 8); annars släpps ett gammalt uppdrags- eller fyrmål.
func _update_goal() -> void:
	for q in Game.quests_active:
		if q.pinned:
			var data := GameData.quest(q.id)
			var target := Vector2(q.target[0], q.target[1])
			var id: String = "quest:" + q.id
			var goal := {"id": id, "icon": data.icon, "color": data.color, "text": data.title, "target": target}
			if data.type == "deliver":
				if int(q.progress) == 0:  # först: hämta lasten i hamnen
					goal.target = main.HARBOR_POS
					goal.icon = data.cargo
				else:
					var receiver := quest_receiver(q.id)
					if receiver:
						goal.target = Vector2(receiver.position.x, receiver.position.z)
			if data.type == "hunt":  # målet följer piraten
				var enemy := quest_enemy(q.id)
				if enemy:
					goal.node = enemy
			if data.type == "find":  # bara ungefär var: en ring och en skattkarta
				goal.target = area_center(q)
				goal.radius = Balance.QUEST_FIND_FUZZ
				goal.map = true
			if Game.goal.get("id", "") != id or Game.goal.get("target") != goal.target \
					or Game.goal.get("icon") != goal.icon \
					or Game.goal.get("node") != goal.get("node"):
				Game.set_goal(goal)
			return
	var lh_goal := main_quest_goal()
	if not lh_goal.is_empty():
		if Game.goal.get("id", "") != lh_goal.id:
			Game.set_goal(lh_goal)
		return
	var old := str(Game.goal.get("id", ""))
	if old.begins_with("quest:") or old.begins_with("lighthouse:"):
		Game.clear_goal()


## Main questens mål: nästa släckta fyr i ett öppet område (billigast först), när main
## questen har börjat – man har dimglas eller har redan tänt en fyr. Annars {}.
func main_quest_goal() -> Dictionary:
	var lighthouses := get_tree().get_first_node_in_group("lighthouses")
	if lighthouses == null or lighthouses.spots.is_empty():
		return {}
	if Game.materials.get("dimglass", 0) <= 0 and Game.lighthouses_lit.is_empty():
		return {}
	var best: LighthouseData = null
	for lh: LighthouseData in GameData.lighthouses():
		if not lighthouses.is_open(lh) or Game.lighthouses_lit.has(lh.id):
			continue
		if best == null or lh.cost_step < best.cost_step or (lh.cost_step == best.cost_step and lh.id < best.id):
			best = lh
	if best == null:
		return {}
	return {"id": "lighthouse:" + best.id, "icon": "lighthouse", "color": UiTheme.GOLD,
			"text": "Tänd fyren", "target": lighthouses.spots[best.id]}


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


## Leverera-uppdragens Dumplings: en per aktivt uppdrag, på stranden vid uppdragets plats.
func _sync_receivers() -> void:
	for r in get_tree().get_nodes_in_group("quest_receiver"):
		if Game.active_quest(r.get_meta("quest")).is_empty():
			r.remove_from_group("quest_receiver")
			r.queue_free()
	for q in Game.quests_active:
		var data := GameData.quest(q.id)
		if data.type != "deliver" or quest_receiver(q.id) != null or q.target.is_empty():
			continue
		var x: float = q.target[0]
		var z: float = q.target[1]
		var to_harbor: Vector2 = (main.HARBOR_POS - Vector2(x, z)).normalized()
		var r := make_dumpling(Vector3(x, main.height_at(x, z), z), atan2(-to_harbor.x, -to_harbor.y),
				data.color, data.cargo)
		r.add_to_group("quest_receiver")
		r.set_meta("quest", q.id)
		add_child(r)


## En Dumpling som står på marken och tittar åt ett håll, med en ikon som svävar över
## (vad den vill ha eller har). Används av Leverera (och uppdragsgivarna i steg 7).
func make_dumpling(pos: Vector3, yaw: float, dough: Color, icon_name: String) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	var crew := DumplingScript.new()
	crew.custom_crew = [{"role": "quest", "pos": Vector3.ZERO, "yaw": yaw, "dough": dough.lightened(0.35), "size": 4.0}]
	holder.add_child(crew)
	var icon := Sprite3D.new()
	icon.texture = UiTheme.icon(icon_name)
	icon.modulate = dough
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.no_depth_test = true
	icon.fixed_size = true
	icon.pixel_size = 0.0008
	icon.render_priority = 2
	icon.position = Vector3(0, 0.95, 0)
	icon.name = "Icon"
	holder.add_child(icon)
	var tween := icon.create_tween().set_loops()
	tween.tween_property(icon, "position:y", 1.1, 0.7).set_trans(Tween.TRANS_SINE)
	tween.tween_property(icon, "position:y", 0.95, 0.7).set_trans(Tween.TRANS_SINE)
	return holder


## Leverera-uppdragets Dumpling, eller null.
func quest_receiver(id: String) -> Node3D:
	for r in get_tree().get_nodes_in_group("quest_receiver"):
		if r.get_meta("quest") == id and not r.is_queued_for_deletion():
			return r
	return null


## Uppdragsgivarna på hamnön: en Dumpling per givare i datan, på seedade platser på ön,
## vända mot hamnen.
func _add_givers() -> void:
	var rng := SeededRandom.stream("quest_givers")
	var island: Dictionary = main.world.HOME_ISLAND
	var givers: Array[String] = []
	for q: QuestData in GameData.quests():
		if q.giver.begins_with("dumpling_") and not givers.has(q.giver):
			givers.append(q.giver)
	givers.sort()
	var placed: Array[Vector2] = []
	for i in givers.size():
		var p: Vector2 = island.center
		for attempt in 200:
			var a := TAU * (i + rng.randf() * 0.6) / givers.size()
			p = island.center + Vector2.from_angle(a) * island.radius * rng.randf_range(0.3, 0.75)
			var h: float = main.height_at(p.x, p.y)
			if h < 1.0 or p.distance_to(main.HARBOR_POS) < 8.0 or main._near_obstacle(p.x, p.y) \
					or placed.any(func(o: Vector2) -> bool: return o.distance_to(p) < 8.0):
				continue
			break
		placed.append(p)
		var face: Vector2 = (main.HARBOR_POS - p).normalized()
		var g := make_dumpling(Vector3(p.x, main.height_at(p.x, p.y), p.y), atan2(-face.x, -face.y),
				GIVER_COLORS.get(givers[i], UiTheme.DOUGH).darkened(0.2), "exclaim")
		g.add_to_group("quest_giver")
		g.set_meta("giver", givers[i])
		add_child(g)
	_update_givers()


## Givarens uppdrag (det första i ordning som inte är klart), eller null.
func giver_quest(giver: Node3D) -> QuestData:
	var best: QuestData = null
	for q: QuestData in GameData.quests():
		if q.giver == giver.get_meta("giver") and not Game.quests_done.has(q.id):
			if best == null or q.order < best.order:
				best = q
	return best


## Ikonen över varje givare: "!" i guld om den har ett uppdrag att ge, uppdragets ikon
## medan det pågår, ingenting när det är klart.
func _update_givers() -> void:
	for g in get_tree().get_nodes_in_group("quest_giver"):
		var icon: Sprite3D = g.get_node("Icon")
		var q := giver_quest(g)
		icon.visible = q != null
		if q == null:
			continue
		var active := not Game.active_quest(q.id).is_empty()
		icon.texture = UiTheme.icon(q.icon if active else "exclaim")
		icon.modulate = q.color if active else UiTheme.GOLD


## Pratar med givaren man står vid: tar dess uppdrag. false om platserna är fulla.
func talk() -> bool:
	if near_giver == null:
		return false
	var q := giver_quest(near_giver)
	if q == null or not Game.active_quest(q.id).is_empty():
		return false
	if not Game.accept_quest(q.id):
		return false
	Game.rumble(0.3, 0.2, 0.2)
	var g := near_giver
	var t := g.create_tween()
	t.tween_property(g, "position:y", g.position.y + 0.25, 0.15)
	t.tween_property(g, "position:y", g.position.y, 0.2)
	_set_near(null)
	return true


func _set_near(g: Node3D) -> void:
	if g != near_giver:
		near_giver = g
		giver_changed.emit()


## Uppdragsgivare i närheten och Leverera: lasta i hamnen och lämna över hos Dumplingen
## (kollas några gånger i sekunden).
func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.25
	var ship := get_tree().get_first_node_in_group("player") as Node3D
	if ship == null:
		return
	var here := Vector2(ship.global_position.x, ship.global_position.z)
	var near: Node3D = null
	for g in get_tree().get_nodes_in_group("quest_giver"):
		var q := giver_quest(g)
		if q and Game.active_quest(q.id).is_empty() \
				and here.distance_to(Vector2(g.position.x, g.position.z)) < Balance.QUEST_GIVER_REACH:
			near = g
	_set_near(near)
	for q in Game.quests_active.duplicate():
		var data := GameData.quest(q.id)
		if data.type != "deliver":
			continue
		if int(q.progress) == 0:
			if Game.player_on_island and Game.cargo_space_left() >= data.amount:
				Game.load_quest_cargo(q.id)
		else:
			var r := quest_receiver(q.id)
			if r and Vector2(r.position.x - ship.global_position.x, r.position.z - ship.global_position.z).length() \
					< Balance.QUEST_DELIVER_REACH:
				_hand_over(r)
				Game.complete_quest(q.id)


## Dumplingen tar emot lasten: hoppar till av glädje och ikonen blir en bock.
func _hand_over(r: Node3D) -> void:
	r.remove_from_group("quest_receiver")
	var icon: Sprite3D = r.get_node("Icon")
	icon.texture = UiTheme.icon("check")
	icon.modulate = UiTheme.MATCHA
	var t := r.create_tween()
	t.tween_property(r, "position:y", r.position.y + 0.25, 0.15)
	t.tween_property(r, "position:y", r.position.y, 0.2)
	t.tween_property(r, "position:y", r.position.y + 0.15, 0.12)
	t.tween_property(r, "position:y", r.position.y, 0.15)
	t.tween_interval(1.5)
	t.tween_property(r, "scale", Vector3.ONE * 0.01, 0.4)
	t.tween_callback(r.queue_free)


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
