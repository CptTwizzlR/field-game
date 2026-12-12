class_name UiTheme
## HUD-tema i Dumpling-stil (Pace 24 steg 1): färger, typsnitt, paneler, skuggor och små
## animationer som all HUD använder. Från Ottos godkända mockup ("Field Game – HUD-mockup").
## Mockupen är ritad för 1600×900; spelet är 1280×720, så alla mått gånger S (0,8).

const S := 0.8

# --- Färger -------------------------------------------------------------------
const PANEL := Color("#241E36")          ## Mörk plommon (paneler)
const PANEL_ALPHA := 0.9
const DOUGH := Color("#FFF4E0")          ## Text
const TEXT2 := Color("#CFC6E6")          ## Sekundär text
const MUTED := Color("#8F86AD")          ## Dämpad (kompassens väderstreck)
const GOLD := Color("#F6C453")           ## Skatt, mål, guld
const PEACH := Color("#FFB4A2")          ## Skrov
const MATCHA := Color("#A8D5A2")         ## Hel, hamnön
const TARO := Color("#C3B1E1")           ## Cargo
const BLUE := Color("#8EC5FF")           ## Kanoner
const PLANK := Color("#E8C9A0")          ## Plankor
const WRECK := Color("#B7C0CC")          ## Vrakdelar
const DIM := Color("#9FE6EE")            ## Dimglas (Pace 25): glödande, dimmigt turkos
const DANGER := Color("#FF8A80")         ## Fiender
const BUTTON := Color("#3A3152")         ## Knappar i menyer
const BUTTON_HOVER := Color("#4A3F68")

# --- Mått ---------------------------------------------------------------------
const RADIUS := 26.0 * S                 ## Panelernas hörn
const RADIUS_BIG := 30.0 * S
const SHADOW := 6.0 * S                  ## Skuggan rakt nedåt
const PAD := 16.0 * S

## Små fönster (Pace 24 steg 10): HUD:en blir aldrig mindre än så här mycket av
## sin vanliga storlek, men förstoras högst MAX_UI_BOOST gånger och bara så länge
## ytan är minst MIN_HUD_SIZE (så att panelerna får plats).
const MIN_UI_SCALE := 0.7
## Uppmaningar (Pace 21 steg 7): efter så här många gånger visas bara knappen, utan text.
const LEARN_COUNT := 3
const MAX_UI_BOOST := 1.5
const MIN_HUD_SIZE := Vector2(1120, 620)

# --- Typsnitt (Fredoka för siffror och rubriker, Nunito för text) --------------
const FREDOKA := preload("res://assets/fonts/Fredoka.ttf")
const NUNITO := preload("res://assets/fonts/Nunito.ttf")

static var _fonts := {}
static var _theme: Theme


## Ett typsnitt i en viss vikt: "title" = Fredoka 600, "number" = Fredoka 700,
## "text" = Nunito 700, "bold" = Nunito 800.
static func font(kind: String = "text") -> Font:
	if not _fonts.has(kind):
		var base: FontFile = FREDOKA if kind in ["title", "number"] else NUNITO
		var weight: int = {"title": 600, "number": 700, "text": 700, "bold": 800}.get(kind, 700)
		var f := FontVariation.new()
		f.base_font = base
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[kind] = f
	return _fonts[kind]


## En rundad panel: mörk plommon, mjuk skugga rakt nedåt.
static func panel_style(radius: float = RADIUS, alpha: float = PANEL_ALPHA, pad: float = PAD) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(PANEL, alpha)
	st.set_corner_radius_all(int(radius))
	st.set_content_margin_all(pad)
	st.shadow_color = Color(0, 0, 0, 0.25)
	st.shadow_size = 1
	st.shadow_offset = Vector2(0, SHADOW)
	st.anti_aliasing = true
	return st


## En rund bricka (t.ex. bakom en ikon) i en färg.
static func badge_style(color: Color, radius: float = 999.0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = color
	st.set_corner_radius_all(int(radius))
	st.anti_aliasing = true
	return st


## Temat som alla HUD-delar och menyer använder.
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font("bold")
	t.default_font_size = int(16 * S * 1.1)
	t.set_color("font_color", "Label", DOUGH)
	t.set_stylebox("panel", "PanelContainer", panel_style())
	# Knappar: rundade, mjuka, guldram när de är markerade (handkontroll/tangentbord)
	var normal := badge_style(BUTTON, 18 * S)
	normal.set_content_margin_all(10 * S)
	normal.content_margin_left = 20 * S
	normal.content_margin_right = 20 * S
	var hover := normal.duplicate()
	hover.bg_color = BUTTON_HOVER
	var focus := normal.duplicate()
	focus.bg_color = BUTTON_HOVER
	focus.set_border_width_all(3)
	focus.border_color = GOLD
	var pressed := normal.duplicate()
	pressed.bg_color = GOLD.darkened(0.35)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", normal)
	t.set_font("font", "Button", font("title"))
	t.set_font_size("font_size", "Button", int(20 * S * 1.1))
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		t.set_color(c, "Button", DOUGH)
	t.set_color("font_disabled_color", "Button", Color(DOUGH, 0.4))
	# Mätare (skrovet m.m.): rundade
	var bar_bg := badge_style(Color(DOUGH, 0.14), 10 * S)
	var bar_fill := badge_style(PEACH, 10 * S)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	_theme = t
	return t


## Sätter temat på alla Control-noder direkt under en nod (t.ex. ett CanvasLayer, där temat
## annars inte ärvs nedåt).
static func apply(parent: Node) -> void:
	for c in parent.get_children():
		if c is Control and c.theme == null:
			c.theme = theme()


## En etikett i temats stil.
static func label(text: String, kind: String = "text", size: float = 16.0, color: Color = DOUGH) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", int(size * S * 1.1))
	l.add_theme_color_override("font_color", color)
	return l


# --- Ikoner (Pace 24 steg 2) -----------------------------------------------------

## Rundade linjeikoner i assets/ui/ (vita – färgas med modulate): treasure, barrel, crate, sack,
## plank, wreck, harbor, hull, cannon.
const ICONS := ["treasure", "barrel", "crate", "sack", "plank", "wreck", "harbor", "hull", "cannon",
		"board", "map", "pin", "check", "exclaim", "book", "dimglass", "shard", "lighthouse",
		"wheel", "gear", "sail", "rudder", "shield", "ram", "shop", "build"]

## Färgen en sak har i HUD:en (skatt guld, cargo taro, plankor och vrakdelar egna färger).
const ITEM_COLORS := {"treasure": GOLD, "barrel": TARO, "crate": TARO, "sack": TARO,
		"plank": PLANK, "wreck": WRECK, "dimglass": DIM, "harbor": MATCHA, "hull": PEACH, "cannon": BLUE}


static func icon(name: String) -> Texture2D:
	return load("res://assets/ui/%s.svg" % name)


## En ikon som nod, i en viss storlek och färg.
static func icon_rect(name: String, size: float = 26.0, color: Color = DOUGH) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2.ONE * size * S
	r.modulate = color
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## En ikon i en rund (eller rundad) färgad bricka, med mörk ikon – som i mockupen.
static func icon_badge(name: String, color: Color, size: float = 48.0, radius: float = 999.0) -> PanelContainer:
	var badge := PanelContainer.new()
	var st := badge_style(color, radius)
	st.set_content_margin_all(size * S * 0.22)
	badge.add_theme_stylebox_override("panel", st)
	badge.custom_minimum_size = Vector2.ONE * size * S
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(icon_rect(name, size * 0.62, color.darkened(0.78)))
	return badge


# --- Animationer --------------------------------------------------------------

## Liten studs (t.ex. när ett värde ändras).
static func bounce(node: Control, amount: float = 0.18) -> void:
	node.pivot_offset = node.size / 2.0
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector2.ONE * (1.0 + amount), 0.08).set_trans(Tween.TRANS_BACK)
	tw.tween_property(node, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Tonar en nod till en genomskinlighet.
static func fade(node: CanvasItem, alpha: float, seconds: float = 0.3) -> Tween:
	var tw := node.create_tween()
	tw.tween_property(node, "modulate:a", alpha, seconds)
	return tw


# --- Menyer (Pace 24 steg 9): samma panel, titel och mörkläggning överallt ---------

## Halvgenomskinlig plommonfärgad slöja bakom en meny.
static func menu_dim() -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(PANEL.darkened(0.6), 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	return dim


## Menyernas panel: som HUD-panelerna men större hörn, mer luft och en tunn ljus kant.
static func menu_panel(pad: float = 30.0 * S) -> StyleBoxFlat:
	var st := panel_style(RADIUS_BIG, 0.97, pad)
	st.border_color = Color(TARO, 0.25)
	st.set_border_width_all(2)
	return st


## Titel med en färgad ikonbricka framför (ingen ikon om `icon` är tom).
static func menu_title(text: String, icon_name: String = "", color: Color = GOLD) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(14 * S))
	if icon_name != "":
		var badge := icon_badge(icon_name, color, 54.0)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(badge)
	row.add_child(label(text, "title", 40, DOUGH))
	return row


## En ikon med ett antal bredvid, t.ex. skatt 12 (hamnmenyn och liknande).
static func icon_count(name: String, count: int, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(6 * S))
	var badge := icon_badge(name, color, 40.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var l := label(str(count), "number", 24, DOUGH if count > 0 else MUTED)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row
