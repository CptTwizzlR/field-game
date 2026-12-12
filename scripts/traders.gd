extends Node3D
## Handlarna i hamnen (Pace 6 steg 3–5): en Dumpling per handlare i data/traders/ som har
## låsts upp av hamnens nivå. De står vid sina stånd (harbor.gd bygger stånden) med en
## butiksikon som guppar över huvudet. Noden är barn till hamnen, så platserna är hamnens.

const DumplingScript := preload("res://scripts/dumpling_crew.gd")

var harbor: Node3D        ## Hamnen (harbor.gd) – för hamnmodellens skala
var near_trader: Node3D = null   ## Handlaren man står vid (kan handla med ✕ / F), eller null
var _traders := {}        ## id -> Dumplingens nod
var _check := 0.0


func _ready() -> void:
	add_to_group("traders")
	Game.harbor_level_changed.connect(_sync)
	_sync.call_deferred()


## Ser till att precis de upplåsta handlarna står i hamnen.
func _sync() -> void:
	for t: TraderData in GameData.traders():
		var unlocked := Game.harbor_level >= t.unlock_level
		if unlocked and not _traders.has(t.id):
			_traders[t.id] = _add_trader(t)
		elif not unlocked and _traders.has(t.id):
			_traders[t.id].queue_free()
			_traders.erase(t.id)


## Vilken handlare man står vid (kollas några gånger i sekunden).
func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.2
	var ship := get_tree().get_first_node_in_group("player") as Node3D
	near_trader = null
	if ship == null:
		return
	var here := Vector2(ship.global_position.x, ship.global_position.z)
	for t: Node3D in _traders.values():
		if here.distance_to(Vector2(t.global_position.x, t.global_position.z)) < Balance.TRADER_REACH:
			near_trader = t


## Data för handlaren man står vid, eller null.
func near_data() -> TraderData:
	return GameData.trader(near_trader.get_meta("trader")) if near_trader else null


## Handlarens Dumpling, eller null.
func trader(id: String) -> Node3D:
	return _traders.get(id)


func _add_trader(t: TraderData) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Trader_" + t.id
	holder.set_meta("trader", t.id)
	holder.add_to_group("trader")
	add_child(holder)
	var local: Vector3 = t.stand * harbor.MODEL_SCALE
	var world := to_global(local)
	var main := harbor.get_parent()
	var ground: float = main.height_at(world.x, world.z) if main and main.has_method("height_at") else 0.0
	holder.global_position = Vector3(world.x, maxf(ground, 0.0), world.z)
	var crew := DumplingScript.new()
	# Står vänd ut mot vattnet (-Z i hamnen), som en handlare bakom disken
	crew.custom_crew = [{"role": "trader", "pos": Vector3.ZERO, "yaw": 0.0, "dough": t.color.lightened(0.35), "size": 4.0}]
	holder.add_child(crew)
	var icon := Sprite3D.new()
	icon.name = "Icon"
	icon.texture = UiTheme.icon("shop")
	icon.modulate = t.color
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.no_depth_test = true
	icon.fixed_size = true
	icon.pixel_size = 0.0008
	icon.render_priority = 2
	icon.position = Vector3(0, 1.35, 0)
	holder.add_child(icon)
	var tween := icon.create_tween().set_loops()
	tween.tween_property(icon, "position:y", 1.5, 0.7).set_trans(Tween.TRANS_SINE)
	tween.tween_property(icon, "position:y", 1.35, 0.7).set_trans(Tween.TRANS_SINE)
	# Hoppar fram när den kommer
	crew.scale = Vector3.ONE * 0.01
	crew.create_tween().tween_property(crew, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return holder
