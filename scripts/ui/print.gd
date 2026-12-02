extends RefCounted

const HEAD = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const TITLE = preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const OSD = preload("res://assets/fonts/VT323-Regular.ttf")
const SERIF = preload("res://assets/fonts/CormorantGaramond.ttf")
const BODY = preload("res://assets/fonts/overpass.ttf")
const MONO = preload("res://assets/fonts/plex_mono.ttf")
const PENCIL = preload("res://assets/fonts/caveat.ttf")
const DIGITAL = preload("res://assets/fonts/dseg14.ttf")
const PRINT = preload("res://assets/fonts/public_sans.ttf")
const IVORY := Color("#f3edd9")
const AMBER := Color("#f2b752")
const CYAN := Color("#7bcada")
const NAVY := Color("#101a27")
const RECORD := Color("#ea794f")
const INK := Color("#172633")
const NIGHT := Color("#101a27f5")
const PALE := IVORY
const PAPER := Color("#e7dfc6")
const MUTE := Color("#c2cccc")
const FAINT := Color("#869a9d")
const OCHRE := AMBER
const RUST := Color("#8a4e2f")

const GLYPH_SHEET := preload("res://assets/ui/broadcast_glyphs.svg")
const Meter := preload("res://scripts/ui/broadcast_meter.gd")
const GLYPHS := [
	"helm", "deck", "chart", "radio", "log", "bunk", "story", "notebook",
	"fleet", "menu", "watch", "papers", "sail", "wind", "compass", "speed",
	"sun", "tape", "back", "close", "play", "pause", "sound", "signal",
	"timer", "tiller", "book", "eye", "weather", "pressure", "position", "wave",
	"walk", "stations", "calendar", "clock", "right", "forward", "aft", "vane",
]
static var glyph_cache: Dictionary = {}


static func icon_texture(id: String) -> Texture2D:
	var key := "back" if id == "left" else id
	if glyph_cache.has(key):
		return glyph_cache[key]
	var cell := GLYPHS.find(key)
	if cell < 0:
		push_warning("Unknown broadcast glyph: " + key)
		return null
	var icon := AtlasTexture.new()
	icon.atlas = GLYPH_SHEET
	icon.region = Rect2((cell % 8) * 64, floori(cell / 8.0) * 64, 64, 64)
	icon.filter_clip = true
	glyph_cache[key] = icon
	return icon


static func glyph(parent: Control, id: String, tint: Color = IVORY, px: int = 24) -> TextureRect:
	var image := TextureRect.new()
	image.texture = icon_texture(id)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(px, px)
	image.size = image.custom_minimum_size
	image.self_modulate = tint
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


static func button_icon(b: Button, id: String, px: int = 22) -> void:
	b.icon = icon_texture(id)
	b.add_theme_constant_override("icon_max_width", px)
	b.add_theme_constant_override("h_separation", 8)


static func meter(parent: Control, id: String, value: float = 0.0, tint: Color = CYAN):
	var display := Meter.new()
	display.setup(id, value, tint)
	parent.add_child(display)
	return display

static func box(color: Color, edge: Color = Color.TRANSPARENT, width: int = 0, radius: int = 2) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = edge
	b.set_border_width_all(width)
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(0)
	return b

static func label(parent: Control, words: String, px: int = 18, color: Color = PALE, font: Font = BODY, wrap: bool = false) -> Label:
	var node := Label.new()
	node.text = words
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_color_override("font_color", color)
	node.add_theme_constant_override("line_spacing", 1)
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

static func button(parent: Control, words: String, cb: Callable, primary := false, paper := false) -> Button:
	var b := Button.new()
	b.text = words
	# Let the menu's ScrollContainer begin a swipe from a button.
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_override("font", HEAD)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_constant_override("outline_size", 0)
	# One leading tally and one baseline survive overscan and small phone sizes.
	var fill := Color("#233644") if not paper else Color("#efead6")
	var rail := Color("#668b93") if not paper else Color("#a7a18b")
	var ink := IVORY if not paper else INK
	if primary:
		fill = AMBER if not paper else INK
		ink = NAVY if not paper else IVORY
		rail = IVORY if not paper else Color("#ba7d40")
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var face := fill
		var edge := rail
		match state:
			"hover":
				face = fill.lightened(0.12) if not paper or primary else fill.darkened(0.05)
				edge = IVORY if not paper else RUST
			"pressed":
				face = fill.darkened(0.18)
			"disabled":
				face = Color("#24303a") if not paper else Color("#d2cdb8")
				edge = Color("#444f53") if not paper else Color("#aeab9d")
		var style := box(face, edge, 0, 0)
		style.border_width_left = 5 if primary else 2
		style.border_width_bottom = 2 if primary else 1
		style.content_margin_left = 13
		style.content_margin_right = 13
		b.add_theme_stylebox_override(state, style)
	var focus := box(Color.TRANSPARENT, RUST if paper else IVORY, 2, 0)
	focus.draw_center = false
	focus.set_expand_margin_all(2)
	b.add_theme_stylebox_override("focus", focus)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color",
			"icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:
		b.add_theme_color_override(state, ink)
	var disabled_ink := Color("#94a3ac") if not paper else Color("#67685d")
	b.add_theme_color_override("font_disabled_color", disabled_ink)
	b.add_theme_color_override("icon_disabled_color", disabled_ink)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

static func panel(parent: Control, tint: Color, edge := Color.TRANSPARENT, border := 0) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", box(tint, edge, border))
	parent.add_child(p)
	return p

static func place(c: Control, x: float, y: float, w: float, h: float, ax := 0.0, ay := 0.0) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h

static func inset(c: Control, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = -r
	c.offset_bottom = -b

static func vbox(parent: Control, gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	parent.add_child(v)
	return v

static func row(parent: Control, gap := 8) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", gap)
	parent.add_child(r)
	return r

static func rule(parent: Control, color: Color) -> void:
	var line := ColorRect.new()
	line.custom_minimum_size.y = 1.0
	line.color = color
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

static func wash(parent: Control, horizontal: bool, colors: PackedColorArray, stops: PackedFloat32Array) -> TextureRect:
	var gradient := Gradient.new()
	gradient.colors = colors
	gradient.offsets = stops
	var t := GradientTexture2D.new()
	t.gradient = gradient
	t.fill_from = Vector2.ZERO
	t.fill_to = Vector2.RIGHT if horizontal else Vector2.DOWN
	var rect := TextureRect.new()
	rect.texture = t
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect
