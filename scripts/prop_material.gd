class_name PropMaterial
## Material för saker i världen som ska bli genomskinliga när de skymmer skeppet
## (Pace 15 steg 5). Se shaders/see_through_prop.gdshader.

const SHADER := preload("res://shaders/see_through_prop.gdshader")

static var _cache := {}


## Material med en färg (ruiner, hyddor, hamnen …).
static func colored(color: Color, roughness: float = 0.95, metallic: float = 0.0) -> ShaderMaterial:
	var key := "%s/%s/%s" % [color, roughness, metallic]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("roughness", roughness)
	m.set_shader_parameter("metallic", metallic)
	_cache[key] = m
	return m


## Material som tar färgen från modellens hörn (träd, stenar, buskar).
static func vertex_colored(roughness: float = 0.9) -> ShaderMaterial:
	var key := "vertex/%s" % roughness
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("use_vertex_color", true)
	m.set_shader_parameter("roughness", roughness)
	_cache[key] = m
	return m
