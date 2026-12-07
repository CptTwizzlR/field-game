extends Node3D
## Dumplings-besättningen på däck (Pace 19) – enkla platshållare tills Blender-modellerna
## finns (Pace 5).
##
## Fyra Dumplings: kaptenen (spelaren) vid rodret, en vid seglet, en vid kanonerna och en
## utkik i fören. En Dumpling är en rund, mjuk bao: lite tillplattad kropp, veck som samlas
## i en knut på toppen och ett enkelt ansikte (två prickar och en liten mun). De andas lite,
## lutar sig utåt i svängar och vickar till vid smällar. Utkiken vänder sig och spanar.
##
## Noden är barn till skeppet och använder riktiga mått (meter), inte skeppets modellskala.
## En Dumpling är ca 15 cm bred och 12 cm hög.

const LEAN_AMOUNT := 0.05   ## Hur mycket de lutar sig i svängar (rad per rad/s × m/s)
const MAX_LEAN := 0.45
## Squish (Pace 19 steg 2): hur mjuka de är. Fjädern drar tillbaka till rund form och
## studsar över lite – högre STIFFNESS = snabbare studs, lägre DAMPING = mer gungigt.
const SQUISH_STIFFNESS := 260.0
const SQUISH_DAMPING := 9.0
const SQUISH_BUMP := 3.2      ## Hur hårt en smäll plattar till dem
const SQUISH_TURN := 0.8      ## Hur mycket de plattas till i svängar (per radian lutning)
const BREATH := 0.035         ## Andning när skeppet står still (andel)
const DOUGH := Color(0.96, 0.9, 0.78)  ## Vanlig degfärg

## Kaptenens utseende väljs på startskärmen (Pace 19 steg 4): färg och storlek, bara utseende.
const CAPTAIN_COLORS := [
	{"id": "dough", "name": "Deg", "color": DOUGH},
	{"id": "pink", "name": "Rosa", "color": Color(0.98, 0.74, 0.78)},
	{"id": "matcha", "name": "Matcha", "color": Color(0.72, 0.84, 0.58)},
	{"id": "taro", "name": "Taro", "color": Color(0.8, 0.71, 0.93)},
	{"id": "pumpkin", "name": "Pumpa", "color": Color(0.98, 0.7, 0.4)},
	{"id": "sesame", "name": "Sesam", "color": Color(0.42, 0.4, 0.42)},
]
const CAPTAIN_SIZES := [
	{"id": "small", "name": "Liten", "size": 0.85},
	{"id": "medium", "name": "Mellan", "size": 1.0},
	{"id": "large", "name": "Stor", "size": 1.2},
]


## Färg och storlek för ett kaptensval {"color": id, "size": id} (okända id = standard).
static func captain_look(choice: Dictionary) -> Dictionary:
	var color: Color = DOUGH
	var size := 1.0
	for c in CAPTAIN_COLORS:
		if c.id == choice.get("color", ""):
			color = c.color
	for s in CAPTAIN_SIZES:
		if s.id == choice.get("size", ""):
			size = s.size
	return {"dough": color, "size": size}


## Piraternas Dumplings (Pace 19 steg 5): mörkare, slitna färger så att de skiljer sig från
## spelarens besättning. Varje fiende får en av färgsättningarna (kapten, segel, kanon, utkik).
const PIRATE_PALETTES := [
	[Color(0.62, 0.3, 0.26), Color(0.45, 0.43, 0.46), Color(0.5, 0.52, 0.34), Color(0.36, 0.33, 0.4)],
	[Color(0.4, 0.38, 0.42), Color(0.6, 0.46, 0.3), Color(0.55, 0.3, 0.3), Color(0.44, 0.5, 0.42)],
	[Color(0.46, 0.52, 0.36), Color(0.36, 0.33, 0.4), Color(0.62, 0.3, 0.26), Color(0.55, 0.5, 0.42)],
]
const PIRATE_HAT := Color(0.25, 0.08, 0.07)   ## Piratkaptenens hatt: mörkröd
const PIRATE_VIEW_DISTANCE := WorldScale.DETAIL_DISTANCE  ## Ritas bara nära kameran

var pirate := false        ## true = besättning på ett fiendeskepp
var pirate_palette := 0    ## Vilken färgsättning (index i PIRATE_PALETTES, räknas runt)
var butter := false        ## Smörpaket i stället för Dumplings (Smörets skepp, Pace 25)
const BUTTER := Color(0.98, 0.88, 0.45)
const BUTTER_PAPER := Color(0.97, 0.95, 0.9)

## Varje Dumpling: roll, plats på däck (m), riktning (rad), degfärg, storlek (1 = vanlig)
## och ev. kaptenshatt. Färg och storlek är bara utseende (Pace 19 steg 3).
const CREW := [
	{"role": "captain", "pos": Vector3(0.0, 0.32, 0.3), "yaw": 0.0, "dough": DOUGH, "size": 1.0, "hat": true},
	{"role": "sail", "pos": Vector3(0.11, 0.15, -0.02), "yaw": -0.6, "dough": Color(0.98, 0.74, 0.78), "size": 0.85},
	{"role": "cannon", "pos": Vector3(-0.13, 0.15, 0.08), "yaw": PI / 2.0, "dough": Color(0.72, 0.84, 0.58), "size": 1.15},
	{"role": "lookout", "pos": Vector3(0.0, 0.15, -0.46), "yaw": 0.0, "dough": Color(0.8, 0.71, 0.93), "size": 0.75},
]

var ship: RigidBody3D
var custom_crew: Array = []  ## Egna Dumplings i stället för CREW (t.ex. en på en strand, Pace 22)
var _dumplings: Array[Node3D] = []
var _bodies: Array[Node3D] = []
var _lean := 0.0
var _squish: Array[float] = []      # nuvarande tillplattning per Dumpling (0 = rund)
var _squish_vel: Array[float] = []
var _time := 0.0
var _mats := {}


func _ready() -> void:
	if not custom_crew.is_empty():
		for info in custom_crew:
			_add_dumpling(info)
		_finish_parts()
		return
	for i in CREW.size():
		_add_dumpling(_with_captain(CREW[i], i))
	_finish_parts()
	if not pirate:
		Game.captain_changed.connect(_rebuild_captain)


## Kaptenen (första i CREW) får färgen och storleken som valts på startskärmen.
## Pirater får i stället sin färgsättning.
func _with_captain(info: Dictionary, index: int) -> Dictionary:
	if pirate:
		var merged := info.duplicate()
		var palette: Array = PIRATE_PALETTES[absi(pirate_palette) % PIRATE_PALETTES.size()]
		merged.dough = palette[index]
		merged.hat_color = PIRATE_HAT
		return merged
	if info.role != "captain":
		return info
	var merged := info.duplicate()
	merged.merge(captain_look(Game.captain), true)
	return merged


## Bygger om kaptenen när valet ändras (startskärmen visar valet direkt på skeppet).
func _rebuild_captain() -> void:
	_dumplings[0].queue_free()
	_add_dumpling(_with_captain(CREW[0], 0), 0)
	_finish_parts()


func _mat(color: Color) -> StandardMaterial3D:
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_mats[color] = m
	return _mats[color]


## Delarna samlas per Dumpling i en SurfaceTool och blir till en modell – så att varje
## Dumpling bara kostar ett ritanrop i stället för ett per del.
var _tools := {}  # förälder-nod -> SurfaceTool


func _part(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> void:
	if not _tools.has(parent):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[parent] = st
	var tool: SurfaceTool = _tools[parent]
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var xf := Transform3D(Basis.from_euler(rot), pos)
	var lin := color.srgb_to_linear()  # punktfärger tolkas som linjära
	for i in indices:
		tool.set_color(lin)
		tool.add_vertex(xf * verts[i])


## Gör om de insamlade delarna till en modell per förälder-nod.
func _finish_parts() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	for parent in _tools:
		var tool: SurfaceTool = _tools[parent]
		tool.generate_normals()
		var mesh := tool.commit()
		mesh.surface_set_material(0, mat)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		if pirate:
			node.visibility_range_end = PIRATE_VIEW_DISTANCE  # små detaljer – bara nära
		parent.add_child(node)
	_tools.clear()


func _sphere(r: float, h: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 10
	m.rings = 5
	return m


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 8
	return m


## En Dumpling av enkla former: bao-kropp, veck som möts i en knut på toppen och ett
## ansikte framtill (-Z). Allt sitter på en "kropps"-nod som kan plattas till och studsa.
func _add_dumpling(info: Dictionary, index: int = -1) -> void:
	var root := Node3D.new()
	root.name = "Dumpling_" + info.role
	root.position = info.pos
	root.rotation.y = info.yaw
	root.scale = Vector3.ONE * float(info.get("size", 1.0))
	add_child(root)
	var body := Node3D.new()  # skalas och vrids (andning, utkikens spaning)
	root.add_child(body)
	if butter:
		_add_butter(body)
		_dumplings.append(root)
		_bodies.append(body)
		_squish.append(0.0)
		_squish_vel.append(0.0)
		return
	var dough: Color = info.get("dough", DOUGH)
	var fold := dough.darkened(0.12)
	# Kroppen: en tillplattad boll
	_part(body, _sphere(0.075, 0.11), Vector3(0, 0.055, 0), dough)
	# Vecken: åtta avlånga bullar runt toppen som lutar in mot mitten
	for k in 8:
		var a := TAU * k / 8.0
		var dir := Vector3(sin(a), 0, cos(a))
		var rot := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.75)  # luta in mot mitten
		_part(body, _sphere(0.016, 0.05), dir * 0.032 + Vector3(0, 0.1, 0), fold, rot.get_euler())
	_part(body, _sphere(0.017, 0.028), Vector3(0, 0.122, 0), fold)  # knuten
	# Ansiktet framtill: två ögonprickar, en liten mun och rosa kinder
	for x in [-0.022, 0.022]:
		_part(body, _sphere(0.008, 0.014), Vector3(x, 0.064, -0.071), Color(0.08, 0.06, 0.05))
	_part(body, _sphere(0.007, 0.006), Vector3(0, 0.047, -0.074), Color(0.35, 0.12, 0.1))
	for x in [-0.042, 0.042]:
		_part(body, _sphere(0.011, 0.006), Vector3(x, 0.05, -0.062), Color(0.98, 0.62, 0.6),
				Vector3(PI / 2.0 - 0.6, 0, x * -8.0))
	if info.get("hat", false):  # kaptenens trekantshatt på knuten
		var hat: Color = info.get("hat_color", Color(0.08, 0.07, 0.07))
		_part(body, _cyl(0.06, 0.06, 0.012), Vector3(0, 0.13, 0), hat)
		_part(body, _cyl(0.03, 0.035, 0.04), Vector3(0, 0.155, 0), hat)
	if index >= 0:  # ersätter en befintlig (kaptenen när valet ändras)
		_dumplings[index] = root
		_bodies[index] = body
		return
	_dumplings.append(root)
	_bodies.append(body)
	_squish.append(0.0)
	_squish_vel.append(0.0)


## Ett smörpaket: ett gult block med ett vitt pappersomslag runt mitten och samma
## enkla ansikte som Dumplings (lite surt – de vaktar fyrarna).
func _add_butter(body: Node3D) -> void:
	var block := BoxMesh.new()
	block.size = Vector3(0.12, 0.1, 0.09)
	_part(body, block, Vector3(0, 0.05, 0), BUTTER)
	var paper := BoxMesh.new()
	paper.size = Vector3(0.124, 0.104, 0.045)
	_part(body, paper, Vector3(0, 0.05, 0.012), BUTTER_PAPER)
	for x in [-0.024, 0.024]:
		_part(body, _sphere(0.008, 0.014), Vector3(x, 0.066, -0.046), Color(0.08, 0.06, 0.05))
	var mouth := BoxMesh.new()
	mouth.size = Vector3(0.022, 0.004, 0.004)
	_part(body, mouth, Vector3(0, 0.045, -0.046), Color(0.35, 0.12, 0.1))


func _process(delta: float) -> void:
	_time += delta
	if ship == null:
		return
	if pirate and ship.freeze:
		return  # fiendeskeppet sover långt bort – ingen idé att animera
	# Luta utåt i svängar: mer ju fortare man svänger och kör
	var yaw_rate := ship.angular_velocity.dot(ship.global_basis.y)
	var speed := ship.linear_velocity.length()
	var target := clampf(yaw_rate * speed * LEAN_AMOUNT, -MAX_LEAN, MAX_LEAN)
	_lean = lerpf(_lean, target, 1.0 - exp(-6.0 * delta))
	var still := 1.0 - clampf(speed / 1.5, 0.0, 1.0)  # andas mest när skeppet står still
	for i in _dumplings.size():
		var d := _dumplings[i]
		d.rotation.z = _lean * (0.8 + 0.1 * i)
		# Fjäder: drar mot svängens tillplattning och studsar tillbaka efter smällar
		var goal := absf(_lean) * SQUISH_TURN
		var acc := -SQUISH_STIFFNESS * (_squish[i] - goal) - SQUISH_DAMPING * _squish_vel[i]
		_squish_vel[i] += acc * delta
		_squish[i] = clampf(_squish[i] + _squish_vel[i] * delta, -0.35, 0.45)
		# Andas: svag pulsering, i olika takt
		var breath := sin(_time * 2.2 + i * 1.3) * BREATH * (0.3 + 0.7 * still)
		var sq := _squish[i] - breath
		# Platt = lägre och bredare (ungefär samma volym), sträckt = högre och smalare
		_bodies[i].scale = Vector3(1.0 + sq * 0.6, 1.0 - sq, 1.0 + sq * 0.6)
	# Utkiken vänder sig åt sidorna och spanar
	_bodies[3].rotation.y = sin(_time * 0.6) * 0.8


## Anropas av skeppet vid en smäll eller landning: alla Dumplings plattas till, studsar
## tillbaka, vickar till och hoppar lite.
func bump(strength: float) -> void:
	for i in _dumplings.size():
		_squish_vel[i] += SQUISH_BUMP * (0.6 + strength) * randf_range(0.85, 1.15)
		var d := _dumplings[i]
		var base_y: float = CREW[i].pos.y
		var tween := create_tween()
		tween.tween_interval(randf() * 0.08)
		tween.tween_property(d, "position:y", base_y + 0.04 + strength * 0.06, 0.08)
		tween.parallel().tween_property(d, "rotation:x", randf_range(-0.4, 0.4) * strength, 0.08)
		tween.tween_property(d, "position:y", base_y, 0.18)
		tween.parallel().tween_property(d, "rotation:x", 0.0, 0.25)
