class_name ButtonGlyph
extends Control
## Ritar en knappsymbol för HUD och menyer:
## - PS-knappar: "cross" (✕), "circle" (◯), "triangle" (△), "square" (▢)
## - "pill": avtryckare/knappar med text, t.ex. R2, L2, Options
## - "stick": en spak, med texten "L" eller "R"
## - "key": en tangent med text, t.ex. W eller Esc
## Symbolerna ritas med former i stället för tecken, så att de syns oavsett typsnitt.

const PS_COLORS := {
	"cross": Color(0.5, 0.7, 1.0),
	"circle": Color(1.0, 0.45, 0.5),
	"triangle": Color(0.4, 0.9, 0.75),
	"square": Color(1.0, 0.6, 0.85),
}
const GLYPH_HEIGHT := 30.0
const FONT_SIZE := 15

var kind := "key"
var text := ""


static func make(glyph_kind: String, glyph_text: String = "") -> ButtonGlyph:
	var g := ButtonGlyph.new()
	g.kind = glyph_kind
	g.text = glyph_text
	var width := GLYPH_HEIGHT
	if glyph_kind == "key" or glyph_kind == "pill":
		width = maxf(GLYPH_HEIGHT, 16.0 + glyph_text.length() * 9.0)
	g.custom_minimum_size = Vector2(width, GLYPH_HEIGHT)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 1.0
	var bg := Color(0.08, 0.08, 0.1, 0.95)
	var rim := Color(1, 1, 1, 0.55)
	match kind:
		"cross", "circle", "triangle", "square":
			draw_circle(c, r, bg)
			draw_arc(c, r, 0.0, TAU, 32, rim, 1.5, true)
			_draw_ps_shape(c, r * 0.45, PS_COLORS[kind])
		"stick":
			draw_circle(c, r, bg)
			draw_arc(c, r, 0.0, TAU, 32, rim, 1.5, true)
			draw_arc(c, r * 0.62, 0.0, TAU, 24, Color(1, 1, 1, 0.3), 1.0, true)
			_draw_text(text)
		_:
			# Tangent (kantig) eller avtryckare/knapp (rundad)
			var box := StyleBoxFlat.new()
			box.bg_color = bg if kind == "pill" else Color(0.92, 0.92, 0.9)
			box.border_color = rim
			box.set_border_width_all(1)
			box.set_corner_radius_all(int(size.y / 2.0) if kind == "pill" else 5)
			draw_style_box(box, Rect2(Vector2.ZERO, size))
			_draw_text(text, Color.WHITE if kind == "pill" else Color(0.1, 0.1, 0.1))


func _draw_ps_shape(c: Vector2, s: float, color: Color) -> void:
	var w := 2.5
	match kind:
		"cross":
			draw_line(c + Vector2(-s, -s), c + Vector2(s, s), color, w, true)
			draw_line(c + Vector2(-s, s), c + Vector2(s, -s), color, w, true)
		"circle":
			draw_arc(c, s, 0.0, TAU, 24, color, w, true)
		"triangle":
			var pts := PackedVector2Array([
				c + Vector2(0, -s), c + Vector2(s * 1.0, s * 0.75),
				c + Vector2(-s * 1.0, s * 0.75), c + Vector2(0, -s)])
			draw_polyline(pts, color, w, true)
		"square":
			draw_rect(Rect2(c - Vector2(s, s) * 0.85, Vector2(s, s) * 1.7), color, false, w)


func _draw_text(t: String, color: Color = Color.WHITE) -> void:
	var font := get_theme_default_font()
	var baseline := size.y / 2.0 + FONT_SIZE * 0.36
	draw_string(font, Vector2(0, baseline), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, color)
