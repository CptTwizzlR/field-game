extends Node3D
## Skeppets delar syns på skeppet (Pace 10 steg 7) – enkla former och färger tills riktiga
## Blender-modeller finns:
##   däck:     sanddäck = breda däck i sandfärg, dubbdäck = dubbar runt hjulet
##   segel:    storsegel och stormsegel färgar seglet i sortens färg
##   skrov:    platt skrov = flytbrädor längs sidorna, kölskrov = en köl under skeppet
##   pansar:   järnplåtar längs sidorna (fler för varje nivå)
##   ramm:     en järnspets i fören (större för varje nivå)
##   lastrum:  lådor på däck (en till för varje nivå)
##   drivlina: mässingskugghjul vid bakhjulen (större för varje nivå)
##   roder:    rodret blir större för varje nivå
##
## Noden är barn till skeppets modell, så måtten är modellens (samma som i Blender:
## däcket på höjden 0,76, fören mot -Z och aktern mot +Z). Bara spelarens skepp.

const IRON := Color(0.32, 0.33, 0.36)
const BRASS := Color(0.86, 0.66, 0.3)
const CRATE := Color(0.62, 0.45, 0.27)
const DECK_Y := 0.76
const SAIL_TINT := 0.45   ## Hur mycket seglet tar sortens färg

var ship: Node3D          ## Skeppet (ship.gd)
var _tire_nodes: Array[Node3D] = []
var _mats := {}


func _ready() -> void:
	Game.upgrades_changed.connect(rebuild)
	rebuild()


## Bygger om allt efter delarnas nivåer och sorter.
func rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for n in _tire_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_tire_nodes.clear()
	_tires(Game.ship_parts.get("tires", ""))
	_sail(Game.ship_parts.get("sail", ""))
	_hull(Game.ship_parts.get("hull", ""))
	_armor(Game.ship_slots.armor)
	_ram(Game.ship_slots.ram)
	_cargo(Game.ship_slots.cargo_hold)
	_drivetrain(Game.ship_slots.drivetrain)
	_rudder(Game.ship_slots.rudder)


func _mat(color: Color) -> StandardMaterial3D:
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.6
		_mats[color] = m
	return _mats[color]


func _add(mesh: Mesh, pos: Vector3, color: Color, rot := Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation = rot
	node.material_override = _mat(color)
	parent.add_child(node)
	return node


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _cyl(top: float, bottom: float, h: float, segs := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	return c


func _part_color(id: String) -> Color:
	var p := GameData.ship_part(id)
	return p.color if p else Color.WHITE


## Däcken: läggs på varje hjul (snurrar med det). Hjulets mått är modellens: radie 0,45 och
## bredd 0,3, skalat som hjulet.
func _tires(id: String) -> void:
	if id == "" or id == GameData.default_ship_parts().get("tires", ""):
		return
	for spin: Node3D in ship._wheel_spin:
		var wheel: Node3D = spin.get_child(0)
		var holder := Node3D.new()
		holder.scale = wheel.scale
		spin.add_child(holder)
		_tire_nodes.append(holder)
		if id == "tires_sand":  # breda, mjuka däck i sandfärg
			_add(_cyl(0.47, 0.47, 0.46, 18), Vector3.ZERO, _part_color(id), Vector3(0, 0, PI / 2.0), holder)
		else:  # dubbdäck: dubbar runt hjulet
			for k in 12:
				var a := TAU * k / 12.0
				var dir := Vector3(0, cos(a), sin(a))
				for x in [-0.08, 0.08]:
					var stud := _add(_cyl(0.0, 0.045, 0.09, 6), Vector3(x, 0, 0) + dir * 0.47, IRON, Vector3.ZERO, holder)
					stud.basis = Basis(Quaternion(Vector3.UP, dir))


## Seglet tar sortens färg (storsegel, stormsegel); vanligt segel behåller skeppets färg.
func _sail(id: String) -> void:
	var key := "sail/"
	if not ship._part_mats.has(key):
		return
	var color: Color = ship.sail_color
	if id != "" and id != GameData.default_ship_parts().get("sail", ""):
		color = color.lerp(_part_color(id), SAIL_TINT)
	(ship._part_mats[key] as StandardMaterial3D).set_meta("base_color", color)
	ship.update_damage_look()


## Skrovet: platt skrov = flytbrädor längs sidorna, kölskrov = en köl under skeppet.
func _hull(id: String) -> void:
	var color := _part_color(id)
	if id == "hull_flat":
		for side in [-1.0, 1.0]:
			_add(_box(Vector3(0.28, 0.07, 3.6)), Vector3(side * 1.28, 0.05, -0.3), color)
	elif id == "hull_keel":
		_add(_box(Vector3(0.12, 0.42, 3.4)), Vector3(0, -0.45, -0.2), color)
		_add(_box(Vector3(0.26, 0.12, 1.2)), Vector3(0, -0.66, 0.1), IRON)  # tyngd längst ned


## Pansar: järnplåtar längs sidorna, två till per sida för varje nivå.
func _armor(level: int) -> void:
	var count := (level - 1) * 2
	for i in count:
		var z := -1.2 + 2.2 * (i + 0.5) / maxf(count, 1.0)
		for side in [-1.0, 1.0]:
			_add(_box(Vector3(0.05, 0.34, 2.0 / maxf(count, 1.0))), Vector3(side * 1.23, 0.5, z), IRON)
			_add(_cyl(0.025, 0.025, 0.02, 6), Vector3(side * 1.26, 0.62, z), BRASS, Vector3(0, 0, PI / 2.0))


## Rammen: en järnspets i fören, större för varje nivå.
func _ram(level: int) -> void:
	var length := 0.3 + 0.2 * level
	var radius := 0.08 + 0.04 * level
	_add(_cyl(0.0, radius, length, 10), Vector3(0, 0.32, -3.35 - length / 2.0), IRON, Vector3(-PI / 2.0, 0, 0))
	_add(_cyl(radius * 1.2, radius * 1.2, 0.06, 10), Vector3(0, 0.32, -3.35), BRASS, Vector3(-PI / 2.0, 0, 0))


## Lastrummet: en låda till på däck för varje nivå.
func _cargo(level: int) -> void:
	for i in level - 1:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := 0.2 + 0.5 * floori(i / 2.0)
		_add(_box(Vector3(0.34, 0.3, 0.34)), Vector3(side * 0.72, DECK_Y + 0.15, z), CRATE, Vector3(0, 0.2 * side, 0))
		_add(_box(Vector3(0.36, 0.05, 0.36)), Vector3(side * 0.72, DECK_Y + 0.31, z), CRATE.darkened(0.25), Vector3(0, 0.2 * side, 0))


## Drivlinan: mässingskugghjul vid bakhjulen, större för varje nivå.
func _drivetrain(level: int) -> void:
	if level < 2:
		return
	var r := 0.12 + 0.05 * level
	for side in [-1.0, 1.0]:
		_add(_cyl(r, r, 0.05, 10), Vector3(side * 1.24, 0.5, 1.0), BRASS, Vector3(0, 0, PI / 2.0))
		_add(_cyl(r * 0.4, r * 0.4, 0.07, 8), Vector3(side * 1.25, 0.5, 1.0), IRON, Vector3(0, 0, PI / 2.0))


## Rodret blir större för varje nivå.
func _rudder(level: int) -> void:
	for node: Node3D in ship._part_nodes.get("rudder", []):
		node.scale = Vector3.ONE * (1.0 + 0.15 * (level - 1))
