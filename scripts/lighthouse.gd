extends StaticBody3D
## En fyr (Pace 25): vitt torn med röda band, ett galleri och en lykta överst. Släckt är
## lyktan mörk; tänd lyser den varmt (ljuset som sveper kommer i steg 4).
## Platshållare av enkla former tills Blender-modellen finns.

const HEIGHT := 7.0      ## Tornets höjd (m) – syns på håll i dumplingskala
const RADIUS := 0.9

var data: LighthouseData
var _lamp_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("lighthouse")
	collision_layer = 1 << (WorldScale.LAYER_SOLID - 1)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS * 1.1
	cyl.height = HEIGHT
	shape.shape = cyl
	shape.position.y = HEIGHT / 2.0
	add_child(shape)
	var white := _mat(Color(0.95, 0.93, 0.88))
	var red := _mat(Color(0.78, 0.25, 0.2))
	# Tornet: smalnar av uppåt, med två röda band
	_cyl(RADIUS * 0.7, RADIUS, HEIGHT, HEIGHT / 2.0, white)
	for y in [HEIGHT * 0.3, HEIGHT * 0.62]:
		_cyl(RADIUS * (1.0 - 0.3 * y / HEIGHT) + 0.02, RADIUS * (1.0 - 0.3 * (y - 0.6) / HEIGHT) + 0.02, 0.6, y, red)
	# Galleri, lykta och tak
	_cyl(RADIUS * 0.95, RADIUS * 0.95, 0.15, HEIGHT + 0.05, _mat(Color(0.25, 0.22, 0.22)))
	_lamp_mat = _mat(Color(0.2, 0.22, 0.26))
	_cyl(RADIUS * 0.5, RADIUS * 0.5, 0.8, HEIGHT + 0.55, _lamp_mat)
	var roof := CylinderMesh.new()
	roof.top_radius = 0.02
	roof.bottom_radius = RADIUS * 0.65
	roof.height = 0.6
	roof.material = red
	var rn := MeshInstance3D.new()
	rn.mesh = roof
	rn.position.y = HEIGHT + 1.25
	add_child(rn)
	Game.lighthouses_changed.connect(_update)
	_update()


func is_lit() -> bool:
	return data != null and Game.lighthouses_lit.has(data.id)


## Släckt: mörk lykta. Tänd: varmt, självlysande.
func _update() -> void:
	var lit := is_lit()
	_lamp_mat.albedo_color = Color(1.0, 0.85, 0.45) if lit else Color(0.2, 0.22, 0.26)
	_lamp_mat.emission_enabled = lit
	_lamp_mat.emission = Color(1.0, 0.8, 0.4)
	_lamp_mat.emission_energy_multiplier = 3.0


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m


func _cyl(top: float, bottom: float, h: float, y: float, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = h
	mesh.radial_segments = 14
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position.y = y
	add_child(node)
