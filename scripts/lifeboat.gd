extends Node3D
## Barnvänlig sjunkning (Pace 23 steg 6): när ett piratskepp sjunker hoppar besättningen i
## en liten livbåt och paddlar iväg – ingen dör. Båten ror bort från spelaren en stund,
## gungar på vågorna och krymper sedan bort långt borta.
##
## Skapas av main.gd (_on_enemy_sunk) där skeppet sjönk. Mått i meter (dumplingskala).

const DumplingCrewScript := preload("res://scripts/dumpling_crew.gd")

var main: Node3D           ## För markens höjd (main.height_at) och vattenytan
var away_from := Vector3.ZERO  ## Spelarens plats: båten ror bort härifrån
var crew_kind := "dumpling"    ## Besättningens sort (dumpling, cat, gull, frog)
var crew_colors: Array[Color] = []
var butter := false        ## Smörets besättning (smörpaket)
var deck_height := 0.25    ## Varifrån de hoppar (skeppets däck, m över båten)

var _time := 0.0
var _dir := Vector3.FORWARD
var _boat: Node3D
var _oars: Array[Node3D] = []
var _crew: Node3D
var _leaving := false


func _ready() -> void:
	add_to_group("lifeboat")
	var away := global_position - away_from
	away.y = 0.0
	_dir = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	rotation.y = atan2(-_dir.x, -_dir.z)  # fören (-Z) bort från spelaren
	_boat = Node3D.new()
	add_child(_boat)
	_build_boat()
	_add_crew()


## En liten roddbåt: skrov, reling, en toft och två åror.
func _build_boat() -> void:
	var wood := _mat(Color(0.55, 0.38, 0.22))
	var dark := _mat(Color(0.36, 0.25, 0.15))
	_box(Vector3(0.34, 0.08, 0.62), Vector3(0, 0.0, 0), wood)          # botten
	for x in [-0.16, 0.16]:
		_box(Vector3(0.04, 0.1, 0.62), Vector3(x, 0.06, 0), dark)     # sidorna
	for z in [-0.3, 0.3]:
		_box(Vector3(0.34, 0.1, 0.04), Vector3(0, 0.06, z), dark)     # för och akter
	_box(Vector3(0.3, 0.03, 0.08), Vector3(0, 0.08, 0.05), wood)      # toften
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(0.18 * side, 0.1, 0.05)
		_boat.add_child(pivot)
		var oar := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.36, 0.018, 0.018)
		oar.mesh = mesh
		oar.material_override = wood
		oar.position = Vector3(0.16 * side, -0.04, 0)
		oar.rotation.z = 0.35 * side
		pivot.add_child(oar)
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, 0.012, 0.06)
		blade.mesh = bm
		blade.material_override = wood
		blade.position = Vector3(0.18 * side, 0, 0)
		oar.add_child(blade)
		_oars.append(pivot)


## Besättningen (tre av dem) hoppar ner i båten från däck, en i taget.
func _add_crew() -> void:
	_crew = DumplingCrewScript.new()
	_crew.pirate = true
	_crew.kind = crew_kind
	_crew.butter = butter
	var colors: Array = crew_colors if not crew_colors.is_empty() else [Color(0.62, 0.3, 0.26), Color(0.45, 0.43, 0.46), Color(0.5, 0.52, 0.34)]
	var seats := [Vector3(0, 0.05, 0.2), Vector3(0, 0.05, -0.06), Vector3(0, 0.05, -0.2)]
	for i in Balance.LIFEBOAT_CREW:
		_crew.custom_crew.append({"role": "boat%d" % i, "pos": seats[i % seats.size()], "yaw": 0.0,
				"dough": colors[i % colors.size()], "size": 0.85, "hat": i == 0, "hat_color": Color(0.25, 0.08, 0.07)})
	_boat.add_child(_crew)
	# Hopp: från däckets höjd i en båge ner till sin plats, en i taget
	for i in _crew.get_child_count():
		var d: Node3D = _crew.get_child(i)
		var seat := d.position
		d.position = seat + Vector3(0, deck_height, 0.15)
		d.scale *= 0.01
		var t := create_tween()
		t.tween_interval(0.15 + i * 0.22)
		t.tween_property(d, "scale", Vector3.ONE * 0.85, 0.12)
		t.tween_property(d, "position", seat + Vector3(0, deck_height * 0.6 + 0.12, 0.08), 0.18).set_ease(Tween.EASE_OUT)
		t.tween_property(d, "position", seat, 0.2).set_ease(Tween.EASE_IN)


func _process(delta: float) -> void:
	_time += delta
	var rowing := _time > 0.8  # när alla hoppat i
	if rowing:
		global_position += _dir * Balance.LIFEBOAT_SPEED * delta
	# Följ vattnet (eller marken) och gunga
	if main:
		var h: float = main.height_at(global_position.x, global_position.z)
		var target := maxf(h, main.WATER_LEVEL) + 0.03
		global_position.y = lerpf(global_position.y, target, 1.0 - exp(-6.0 * delta))
	_boat.rotation.z = sin(_time * 2.4) * 0.08
	_boat.rotation.x = sin(_time * 1.7 + 1.0) * 0.05
	# Årorna går runt
	for i in _oars.size():
		var side := -1.0 if i == 0 else 1.0
		var a := _time * 5.0 if rowing else 0.0
		_oars[i].rotation = Vector3(sin(a) * 0.5, cos(a) * 0.45 * side, 0)
	if _time > Balance.LIFEBOAT_SECONDS and not _leaving:
		_leaving = true
		var t := create_tween()
		t.tween_property(self, "scale", Vector3.ONE * 0.01, 1.0)
		t.tween_callback(queue_free)


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	_boat.add_child(mi)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m
