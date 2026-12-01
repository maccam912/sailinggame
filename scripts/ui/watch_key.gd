extends Button
## Broadcast soft key. A long press explains the key without performing its action.
signal help_requested(words: String, area: Rect2)
const S = preload("res://scripts/ui/print.gd")
var pictogram: TextureRect
var description := ""
var due := false
var unread := false
var key_down := false
var explained := false
var hold_time := 0.0

func configure(key: String, symbol: String, caption: String, action: Callable) -> void:
	set_meta("nav_id",key)
	accessibility_name=caption
	accessibility_description=caption
	description=caption
	tooltip_text=caption
	focus_mode=Control.FOCUS_ALL
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var transparent:=StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
		add_theme_stylebox_override(state,transparent)
	pictogram=S.glyph(self,symbol,S.IVORY,31)
	pictogram.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pictogram.position=(size-Vector2(31,31))*.5
	resized.connect(_center_icon)
	button_down.connect(func():
		key_down=true
		explained=false
		hold_time=0.)
	button_up.connect(func(): key_down=false)
	pressed.connect(func():
		if not explained: action.call()
		explained=false)
	focus_entered.connect(func(): queue_redraw())
	focus_exited.connect(func(): queue_redraw())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			key_down=false
			hold_time=0.)
	_center_icon()

func _center_icon() -> void:
	if pictogram:
		S.place(pictogram,-15.5,-15.5,31,31,.5,.5)

func set_symbol(id: String) -> void:
	pictogram.texture=S.icon_texture(id)

func help_text(words: String) -> void:
	description=words
	tooltip_text=words
	accessibility_description=words

func _process(dt: float) -> void:
	if not key_down or explained: return
	hold_time+=dt
	if hold_time>=0.52:
		explained=true
		help_requested.emit(description,get_global_rect())

func _draw() -> void:
	var base:=Color("#0a101bdb")
	if is_hovered() or has_focus(): base=Color("#24384bee")
	if button_pressed: base=Color("#40525df2")
	var corners:=PackedVector2Array([Vector2(6,0),Vector2(size.x,0),Vector2(size.x-5,size.y),Vector2(0,size.y)])
	draw_colored_polygon(corners,base)
	var edge:=S.CYAN if has_focus() or is_hovered() else Color("#8da5ac")
	draw_line(Vector2(7,1),Vector2(size.x-1,1),Color(edge,.62),1.)
	if due or has_focus() or is_hovered():
		var color:=S.AMBER if due else S.CYAN
		draw_line(Vector2(1,size.y-2),Vector2(size.x-5,size.y-2),color,3.)
	if unread:
		var p:=Vector2(size.x-9,10)
		draw_circle(p,5,S.NAVY,true,-1,true)
		draw_circle(p,3.6,S.AMBER,true,-1,true)

static func fit_tooltip(panel:Panel,label:Label,words:String) -> void:
	var face:=label.get_theme_font("font")
	var px:=label.get_theme_font_size("font_size")
	var width:=clampf(ceilf(face.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)+2.,64.,320.)
	label.text=words
	label.position=Vector2(10,7)
	label.size=Vector2(width,0.)
	var lines:=maxi(1,label.get_line_count())
	var height:=lines*label.get_line_height()+(lines-1)*label.get_theme_constant("line_spacing")
	label.size=Vector2(width,height)
	panel.custom_minimum_size=Vector2(width+20,height+14)
	panel.size=panel.custom_minimum_size

func _make_custom_tooltip(words: String) -> Object:
	var tip:=Panel.new()
	tip.add_theme_stylebox_override("panel",S.box(S.NAVY,S.CYAN,1,0))
	var label:=S.label(tip,"",20,S.IVORY,S.HEAD,true)
	fit_tooltip(tip,label,words)
	return tip
