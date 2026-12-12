extends Node3D
## Dumplings-besättningen på däck (Pace 19). Modellerna kommer från Blender (Pace 5 steg 2,
## assets/models/dumpling.glb, byggd med tools/blender/dumpling.py).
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
var kind := "dumpling"     ## Piratsortens besättning: dumpling, cat, gull eller frog (Pace 23)
var kind_colors: Array[Color] = []  ## Sortens färger (från data/enemies/), tomt = PIRATE_PALETTES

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
		if not kind_colors.is_empty():
			# Piratsortens egna färger (data/enemies/), olika för varje på däck
			merged.dough = kind_colors[(absi(pirate_palette) + index) % kind_colors.size()]
		else:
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


## Var kaptenshatten sitter på djuren (meter upp/ner från Dumplingens knut), Pace 23.
const HAT_LIFT := {"dumpling": 0.0, "cat": 0.01, "gull": 0.024, "frog": -0.028}

## Blender-modellen: kroppen (med ansikte), kaptenshatten, smörpaketet och djuren. Materialen
## "dough", "fold" och "hat" färgas om per Dumpling, resten behåller sin färg.
const DumplingModel := preload("res://assets/models/dumpling.glb")
static var _model_parts := {}  # objektnamn -> [{arrays, material}] (läses in en gång)


static func _model_part(part: String) -> Array:
	if _model_parts.is_empty():
		var scene := DumplingModel.instantiate()
		for src: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var surfaces := []
			for i in src.mesh.get_surface_count():
				var m := src.mesh.surface_get_material(i) as BaseMaterial3D
				surfaces.append({"arrays": src.mesh.surface_get_arrays(i),
						"material": m.resource_name if m else "", "color": m.albedo_color if m else Color.WHITE})
			_model_parts[String(src.name)] = surfaces
		scene.free()
	return _model_parts.get(part, [])


## Delarna samlas per Dumpling i en SurfaceTool och blir till en modell – så att varje
## Dumpling bara kostar ett ritanrop i stället för ett per material.
var _tools := {}  # förälder-nod -> SurfaceTool


## Lägger till en del av Blender-modellen med punktfärger. `colors` byter färg på material
## (t.ex. {"dough": rosa}); övriga material behåller färgen från Blender. `lift` flyttar
## delen uppåt (t.ex. hatten på ett djur).
func _part(parent: Node3D, part: String, colors: Dictionary, lift := 0.0) -> void:
	if not _tools.has(parent):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[parent] = st
	var tool: SurfaceTool = _tools[parent]
	for surface in _model_part(part):
		var arrays: Array = surface.arrays
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var color: Color = colors.get(surface.material, surface.color)
		var lin := color.srgb_to_linear()  # punktfärger tolkas som linjära
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			tool.set_color(lin)
			tool.set_normal(normals[i])
			tool.add_vertex(verts[i] + Vector3(0, lift, 0))


## Gör om de insamlade delarna till en modell per förälder-nod.
func _finish_parts() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	for parent in _tools:
		var tool: SurfaceTool = _tools[parent]
		var mesh := tool.commit()
		mesh.surface_set_material(0, mat)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		if pirate:
			node.visibility_range_end = PIRATE_VIEW_DISTANCE  # små detaljer – bara nära
		parent.add_child(node)
	_tools.clear()


## En Dumpling: bao-kroppen från Blender (ansiktet framtill, -Z) i sin degfärg, och kaptenen
## får trekantshatten. Allt sitter på en "kropps"-nod som kan plattas till och studsa.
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
		_part(body, "butter", {})  # ett smörpaket med pappersomslag (lite surt – vaktar fyrarna)
	else:
		# Piratsorternas djur (Pace 23) eller en Dumpling – pälsen/degen i sin färg
		var model := kind if HAT_LIFT.has(kind) else "dumpling"
		var dough: Color = info.get("dough", DOUGH)
		_part(body, model, {"dough": dough, "fold": dough.darkened(0.1 if model == "dumpling" else 0.22)})
		if info.get("hat", false):  # kaptenens trekantshatt på knuten
			_part(body, "hat", {"hat": info.get("hat_color", Color(0.08, 0.07, 0.07))}, HAT_LIFT[model])
	if index >= 0:  # ersätter en befintlig (kaptenen när valet ändras)
		_dumplings[index] = root
		_bodies[index] = body
		return
	_dumplings.append(root)
	_bodies.append(body)
	_squish.append(0.0)
	_squish_vel.append(0.0)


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
