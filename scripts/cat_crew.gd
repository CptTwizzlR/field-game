extends Node3D
## Kattbesättningen på däck (Pace 13) – enkla platshållare tills Blender-modellerna finns (Pace 5).
##
## Fyra katter: kaptenen (spelaren) vid rodret, en vid seglet, en vid kanonerna och en utkik
## i fören. De sitter/står still och andas lite, lutar sig utåt i svängar och vickar till
## vid smällar. Utkiken vrider på huvudet och spanar.
##
## Noden är barn till skeppet och använder riktiga mått (meter), inte skeppets modellskala.
## Katterna är ca 30 cm långa – lite mindre än en riktig katt, så att fyra får plats.

const LEAN_AMOUNT := 0.05   ## Hur mycket de lutar sig i svängar (rad per rad/s × m/s)
const MAX_LEAN := 0.45

## Varje katt: roll, plats på däck (m), riktning (rad), päls, ev. detalj, sittande/stående.
const CREW := [
	{"role": "captain", "pos": Vector3(0.0, 0.32, 0.3), "yaw": 0.0, "fur": Color(0.85, 0.5, 0.2), "hat": true, "sit": false},
	{"role": "sail", "pos": Vector3(0.11, 0.15, -0.02), "yaw": -0.6, "fur": Color(0.55, 0.55, 0.58), "sit": false},
	{"role": "cannon", "pos": Vector3(-0.13, 0.15, 0.08), "yaw": PI / 2.0, "fur": Color(0.15, 0.14, 0.14), "sit": true},
	{"role": "lookout", "pos": Vector3(0.0, 0.15, -0.46), "yaw": 0.0, "fur": Color(0.92, 0.9, 0.86), "sit": true},
]

var ship: RigidBody3D
var _cats: Array[Node3D] = []
var _heads: Array[Node3D] = []
var _lean := 0.0
var _time := 0.0
var _mats := {}


func _ready() -> void:
	for info in CREW:
		_add_cat(info)
	_finish_parts()


func _mat(color: Color) -> StandardMaterial3D:
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_mats[color] = m
	return _mats[color]


## Delarna samlas per katt i två SurfaceTools (kropp och huvud) och blir till två
## modeller – så att varje katt bara kostar två ritanrop i stället för ett per del.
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


## En katt av enkla former: kropp, huvud med öron och nos, svans – och kaptenshatt.
func _add_cat(info: Dictionary) -> void:
	var cat := Node3D.new()
	cat.name = "Cat_" + info.role
	cat.position = info.pos
	cat.rotation.y = info.yaw
	add_child(cat)
	var fur: Color = info.fur
	var sit: bool = info.sit
	# Kropp: liggande ägg när den står, upprätt när den sitter
	if sit:
		_part(cat, _sphere(0.07, 0.17), Vector3(0, 0.08, 0.02), fur)
	else:
		_part(cat, _sphere(0.065, 0.28), Vector3(0, 0.1, 0.02), fur, Vector3(PI / 2.0, 0, 0))
		for leg in [Vector3(-0.04, 0.03, -0.08), Vector3(0.04, 0.03, -0.08), Vector3(-0.04, 0.03, 0.1), Vector3(0.04, 0.03, 0.1)]:
			_part(cat, _cyl(0.015, 0.015, 0.07), leg, fur)
	# Huvud med öron och nos
	var head := Node3D.new()
	head.position = Vector3(0, 0.2 if sit else 0.16, -0.03 if sit else -0.13)
	cat.add_child(head)
	_part(head, _sphere(0.055, 0.1), Vector3.ZERO, fur)
	for x in [-0.03, 0.03]:
		_part(head, _cyl(0.0, 0.02, 0.045), Vector3(x, 0.055, 0.005), fur)
	_part(head, _sphere(0.012, 0.02), Vector3(0, -0.005, -0.052), Color(0.9, 0.55, 0.6))
	for x in [-0.02, 0.02]:  # ögon
		_part(head, _sphere(0.009, 0.018), Vector3(x, 0.015, -0.047), Color(0.1, 0.1, 0.05))
	if info.get("hat", false):  # kaptenens trekantshatt
		_part(head, _cyl(0.07, 0.07, 0.015), Vector3(0, 0.05, 0), Color(0.08, 0.07, 0.07))
		_part(head, _cyl(0.035, 0.04, 0.045), Vector3(0, 0.075, 0), Color(0.08, 0.07, 0.07))
	# Svans
	_part(cat, _cyl(0.012, 0.016, 0.16), Vector3(0, 0.1, 0.15), fur, Vector3(-0.9, 0, 0))
	_cats.append(cat)
	_heads.append(head)


func _process(delta: float) -> void:
	_time += delta
	if ship == null:
		return
	# Luta utåt i svängar: mer ju fortare man svänger och kör
	var yaw_rate := ship.angular_velocity.dot(ship.global_basis.y)
	var speed := ship.linear_velocity.length()
	var target := clampf(yaw_rate * speed * LEAN_AMOUNT, -MAX_LEAN, MAX_LEAN)
	_lean = lerpf(_lean, target, 1.0 - exp(-6.0 * delta))
	for i in _cats.size():
		var cat := _cats[i]
		cat.rotation.z = _lean * (0.8 + 0.1 * i)
		# Andas: lite upp och ner, i olika takt
		cat.scale = Vector3.ONE * (1.0 + sin(_time * 2.0 + i * 1.3) * 0.02)
	# Utkiken spanar åt sidorna
	_heads[3].rotation.y = sin(_time * 0.6) * 0.8


## Anropas av skeppet vid en smäll: alla vickar till och hoppar lite.
func bump(strength: float) -> void:
	for i in _cats.size():
		var cat := _cats[i]
		var base_y: float = CREW[i].pos.y
		var tween := create_tween()
		tween.tween_interval(randf() * 0.08)
		tween.tween_property(cat, "position:y", base_y + 0.04 + strength * 0.06, 0.08)
		tween.parallel().tween_property(cat, "rotation:x", randf_range(-0.4, 0.4) * strength, 0.08)
		tween.tween_property(cat, "position:y", base_y, 0.18)
		tween.parallel().tween_property(cat, "rotation:x", 0.0, 0.25)
