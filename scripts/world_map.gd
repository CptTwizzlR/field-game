extends Node
## Kartbilden över hela världen (Pace 8), som både minikartan och den stora kartan visar.
##
## Bilden ritas en gång, några rader i taget per bildruta (så att spelet inte hackar):
## - land i biomens färg (Pace 9 steg 22), med skuggning så att berg och dyner syns
## - vatten: ljusare i grunt vatten, mörkare på djupet, tjockt vatten grönbrunt
## - gamla vägar som bruna linjer, lava som orange
## Pixel (0, 0) är världens nordvästra hörn (-limit, -limit).

signal finished

const SIZE := 384                 ## Bildens bredd/höjd i pixlar (ca 5 m per pixel)
const BUILD_BUDGET_USEC := 3000   ## Högst så här mycket tid per bildruta
const SHALLOW := Color(0.36, 0.55, 0.6)
const DEEP := Color(0.12, 0.24, 0.32)
const HEAVY := Color(0.33, 0.32, 0.17)
const ROAD := Color(0.42, 0.33, 0.22)

var world: Node
var roads: Node   ## settlements.gd (vägarna)
var image: Image
var texture: ImageTexture
var done := false

var _row := 0
var _heights := PackedFloat32Array()


func _ready() -> void:
	image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	image.fill(DEEP)
	texture = ImageTexture.create_from_image(image)
	_heights.resize(SIZE * SIZE)


## Världskoordinat (x, z) → position i bilden (0–1).
func world_to_uv(p: Vector2) -> Vector2:
	var size := WorldScale.WORLD_SIZE
	return (p + Vector2.ONE * size / 2.0) / size


## Ritar hela kartan direkt (används av tester).
func build_all_now() -> void:
	while not done:
		_build_row()


func _process(_delta: float) -> void:
	if done:
		return
	var start := Time.get_ticks_usec()
	while not done and Time.get_ticks_usec() - start < BUILD_BUDGET_USEC:
		_build_row()
	texture.update(image)


func _build_row() -> void:
	var step := WorldScale.WORLD_SIZE / SIZE
	var half := WorldScale.WORLD_SIZE / 2.0
	var z := -half + (_row + 0.5) * step
	for px in SIZE:
		var x := -half + (px + 0.5) * step
		var h: float = world.height_at(x, z)
		_heights[_row * SIZE + px] = h
		image.set_pixel(px, _row, _color(x, z, h))
	# Skuggning: ljus från nordväst, räknat mot raden ovanför
	if _row > 0:
		for px in range(1, SIZE):
			var h: float = _heights[_row * SIZE + px]
			if h <= 0.5:
				continue
			var slope := h - _heights[(_row - 1) * SIZE + px - 1]
			var c := image.get_pixel(px, _row)
			image.set_pixel(px, _row, c.lightened(clampf(slope * 0.06, 0.0, 0.25)) if slope > 0.0
					else c.darkened(clampf(-slope * 0.08, 0.0, 0.35)))
	_row += 1
	if _row >= SIZE:
		_draw_roads()
		done = true
		texture.update(image)
		finished.emit()


func _color(x: float, z: float, h: float) -> Color:
	if h < 0.0:
		if world.water_at(x, z) == "heavy":
			return HEAVY
		return SHALLOW.lerp(DEEP, clampf(-h / 3.5, 0.0, 1.0))
	if world.is_lava(x, z):
		return world.LAVA_COLOR
	return world.biome_color(x, z, h)


func _draw_roads() -> void:
	if roads == null:
		return
	for road in roads.roads:
		for i in road.size() - 1:
			var a := world_to_uv(road[i]) * SIZE
			var b := world_to_uv(road[i + 1]) * SIZE
			var n := int(a.distance_to(b)) + 1
			for k in n + 1:
				var p := a.lerp(b, float(k) / n)
				if p.x >= 0 and p.y >= 0 and p.x < SIZE and p.y < SIZE \
						and _heights[int(p.y) * SIZE + int(p.x)] > 0.3:
					image.set_pixelv(Vector2i(p), ROAD)
