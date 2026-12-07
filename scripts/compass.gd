extends Control
## Kompass överst i mitten (Pace 8, ny stil i Pace 24 steg 4): en rundad list med väderstrecken
## åt det håll kameran tittar, och markörer i runda brickor – hamnön (matcha) och målet (guld).
## Ligger en markör bakom en hamnar den vid kanten av listen.

const SPAN := PI * 0.6   ## Hur stor vinkel kompassen visar åt varje håll
const LABELS := {0: "N", 45: "NÖ", 90: "Ö", 135: "SÖ", 180: "S", 225: "SV", 270: "V", 315: "NV"}
const BAR_H := 52.0 * UiTheme.S
const BADGE := 30.0 * UiTheme.S  ## Markörernas storlek

var player: Node3D
var harbor := Vector2.ZERO
var goal: Node = null    ## Mål-rutan (hud_goal.gd) – målets plats visas som guldmarkör
var _bar_style := UiTheme.panel_style(BAR_H / 2.0)
var _markers := {}  # "harbor"/"goal" -> ikonbricka som flyttas längs listen


func _ready() -> void:
	custom_minimum_size = Vector2(460, 52) * UiTheme.S
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m in [["harbor", "harbor", UiTheme.MATCHA], ["goal", "treasure", UiTheme.GOLD]]:
		var badge := UiTheme.icon_badge(m[1], m[2], 30.0)
		var st: StyleBoxFlat = badge.get_theme_stylebox("panel")
		st.set_border_width_all(int(3 * UiTheme.S))
		st.border_color = UiTheme.PANEL
		badge.visible = false
		add_child(badge)
		_markers[m[0]] = badge


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var w := size.x
	var mid := w / 2.0
	var inner := mid - 28.0 * UiTheme.S
	draw_style_box(_bar_style, Rect2(0, 0, w, BAR_H))
	var f := -cam.global_basis.z
	var heading := atan2(f.x, -f.z)  # 0 = norr (-Z), positivt = österut (+X)
	var font := UiTheme.font("title")
	# Väderstreck och prickar emellan
	for deg in range(0, 360, 15):
		var rel := wrapf(deg_to_rad(deg) - heading, -PI, PI)
		if absf(rel) > SPAN:
			continue
		var x := mid + rel / SPAN * inner
		var fade := 1.0 - smoothstep(0.75, 1.0, absf(rel) / SPAN)  # tonar ut mot kanterna
		if deg % 45 == 0:
			var text: String = LABELS[deg]
			var north := deg == 0
			var size_px := int((22.0 if north else 18.0) * UiTheme.S * 1.1)
			var color := UiTheme.DOUGH if north else UiTheme.MUTED
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
			draw_string(font, Vector2(x - tw / 2.0, BAR_H / 2.0 + size_px * 0.36), text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(color, fade))
		else:
			draw_circle(Vector2(x, BAR_H / 2.0), 2.0 * UiTheme.S, Color(UiTheme.MUTED, 0.8 * fade))
	if player == null:
		return
	var here := Vector2(player.global_position.x, player.global_position.z)
	# Hamnön och målet (om målet inte redan är hamnön)
	_place(_markers.harbor, harbor - here, heading, mid, inner)
	var has_goal: bool = goal != null and goal._target != Vector2.INF and goal._target.distance_to(harbor) > 1.0
	_markers.goal.visible = has_goal
	if has_goal:
		# Markören har målets ikon och färg (Pace 21 steg 1)
		var badge: PanelContainer = _markers.goal
		var icon_rect: TextureRect = badge.get_child(0)
		if icon_rect.get_meta("icon", "") != goal.icon_name:
			icon_rect.set_meta("icon", goal.icon_name)
			icon_rect.texture = UiTheme.icon(goal.icon_name)
			icon_rect.modulate = goal.color.darkened(0.78)
			(badge.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = goal.color
		_place(_markers.goal, goal._target - here, heading, mid, inner)


## Flyttar en markör (rund bricka som sticker upp över listen) åt hållet `to`.
func _place(marker: Control, to: Vector2, heading: float, mid: float, inner: float) -> void:
	var rel := wrapf(atan2(to.x, -to.y) - heading, -PI, PI)
	var x := mid + clampf(rel / SPAN, -1.0, 1.0) * inner
	marker.visible = true
	marker.position = Vector2(x, 0.0) - marker.size / 2.0
