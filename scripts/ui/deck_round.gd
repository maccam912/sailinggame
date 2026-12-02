extends VBoxContainer

signal adjusted

const S = preload("res://scripts/ui/print.gd")
const CHECKS := [
	["gland", "Bilge pump", "drains", "Press and release the pump handle until the sight tube runs dry."],
	["halyard", "Mast and halyard", "mast", "Salt has stiffened the halyard. Fit a canvas sleeve over the section where the braid is coming apart."],
	["headstay", "Bow shackle", "bow", "Push the brass pin through both eyes, then snap the wire keeper over its end."]
]
const IRON := Color("#80949b")
const DARK := Color("#172935")
const LINE := Color("#c7ad82")

var part := 0
var travel := 0.0
var keeper := 0.0
var strokes := 0
var strokes_needed := 2
var worn_section := 0
var selected_section := 0
var sleeved_section := -1
var note := ""
var drawing: Control
var indicator: Label

static func fitting_for(state: Dictionary) -> int:
	var preferred := posmod(int(state.get("day", 1)) - 1, CHECKS.size())
	if float(state.get("leak_rate", 0.0)) > 0 or state.get("weather", "") in ["Drizzle", "Trade showers", "Rain squalls"]:
		preferred = 0
	elif float(state.get("wind_knots", 0.0)) >= 23.0:
		preferred = 2
	var risk: Dictionary = state.get("deck_risk", {})
	var chosen := preferred
	for offset in range(1, CHECKS.size()):
		var index := (preferred + offset) % CHECKS.size()
		if float(risk.get(CHECKS[index][0], 0.0)) > float(risk.get(CHECKS[chosen][0], 0.0)):
			chosen = index
	return chosen

func setup(index: int, state: Dictionary = {}) -> void:
	part = index
	if part == 0 and (float(state.get("leak_rate", 0.0)) > 0 or float(state.get("wind_knots", 0.0)) >= 20):
		strokes_needed = 3
	var day := int(state.get("day", 1))
	worn_section = posmod(day + floori(day / 3.0) + int(state.get("seed", 0)), 3)
	var check: Array = CHECKS[part]
	S.label(self, check[3], 19, S.IVORY, S.BODY, true)
	drawing = Control.new()
	drawing.custom_minimum_size = Vector2(0, 142)
	drawing.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	drawing.focus_mode = Control.FOCUS_ALL
	drawing.tooltip_text = "Use left and right to inspect, then Space to sleeve." if part == 1 else "Press and release Space to operate."
	drawing.accessibility_name = check[1]
	drawing.accessibility_description = check[3]
	add_child(drawing)
	drawing.draw.connect(_draw_fitting)
	drawing.gui_input.connect(_handle_fitting)
	drawing.focus_entered.connect(drawing.queue_redraw)
	drawing.focus_exited.connect(_release_handle)
	indicator = S.label(self, "", 20, S.CYAN, S.OSD, true)
	_refresh()

func quality() -> float:
	match part:
		0: return float(strokes) / strokes_needed
		1: return 1.0 if sleeved_section == worn_section else 0.0
		2: return (travel + keeper) * 0.5
	return 0.0

func _refresh() -> void:
	match part:
		0:
			indicator.text = "BILGE CLEAR" if strokes == strokes_needed else ("LET THE HANDLE RETURN" if travel > 0 else "WATER IN SIGHT TUBE")
		1:
			if sleeved_section == worn_section:
				indicator.text = "CHAFE COVERED"
			elif not note.is_empty():
				indicator.text = note
			else:
				indicator.text = "CHOOSE THE WORN SECTION"
		2:
			indicator.text = "KEEPER LOCKED" if keeper > 0 else ("PIN SEATED  /  CLOSE THE KEEPER" if travel > 0 else "PIN IS BACKING OUT")
	drawing.accessibility_description = CHECKS[part][3] + " " + drawing.tooltip_text + " " + indicator.text
	drawing.queue_redraw()
	adjusted.emit()

func _release_handle() -> void:
	if part == 0 and travel > 0:
		travel = 0.0
		strokes = mini(strokes + 1, strokes_needed)
		_refresh()
	else:
		drawing.queue_redraw()

func _handle_fitting(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			drawing.grab_focus()
			_press_fitting(event.position)
		else:
			_release_handle()
		drawing.accept_event()
	elif event is InputEventKey and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_RIGHT:
				if part != 1 or not event.pressed: return
				selected_section = posmod(selected_section + (1 if event.keycode == KEY_RIGHT else -1), 3)
				note = "SECTION %d  /  %s" % [selected_section + 1, "LOOSE FIBRES" if selected_section == worn_section else "TIGHT BRAID"]
				_refresh()
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if event.pressed:
					var points := [_handle_tip(), _rope_center(selected_section), _pin_end() if travel == 0 else _hinge()]
					_press_fitting(points[part])
				else:
					_release_handle()
			_: return
		drawing.accept_event()

func _press_fitting(at: Vector2) -> void:
	match part:
		0:
			if strokes < strokes_needed and at.distance_to(_handle_tip()) <= 40:
				travel = 1.0
		1:
			for i in 3:
				var offset := at - _rope_center(i)
				if absf(offset.x) > drawing.size.x * 0.14 or absf(offset.y) > 34: continue
				selected_section = i
				sleeved_section = i
				travel = 0.66 if i == worn_section else 0.24
				note = "BRAID IS SOUND THERE  /  LOOK FOR LOOSE FIBRES"
				break
		2:
			if travel == 0 and at.distance_to(_pin_end()) <= 34:
				travel = 1.0
			elif travel > 0 and at.distance_to(_hinge()) <= 35:
				keeper = 1.0
	_refresh()

func _handle_pivot() -> Vector2:
	return Vector2(drawing.size.x * 0.25, 88)

func _handle_tip() -> Vector2:
	return _handle_pivot() + Vector2(94, -56).rotated(travel * 0.85)

func _rope_center(index: int) -> Vector2:
	return Vector2(drawing.size.x * (0.20 + index * 0.30), 70)

func _shackle_center() -> Vector2:
	return Vector2(drawing.size.x * 0.46, 73)

func _pin_end() -> Vector2:
	return _shackle_center() + Vector2(110.0 - travel * 70.0, -9)

func _hinge() -> Vector2:
	return _shackle_center() + Vector2(36, -29)

func _caption(at: Vector2, words: String, width: float) -> void:
	drawing.draw_string(S.HEAD, at, words, HORIZONTAL_ALIGNMENT_CENTER, width, 16, S.IVORY)

func _draw_fitting() -> void:
	var width := drawing.size.x
	drawing.draw_rect(Rect2(Vector2.ZERO, drawing.size), DARK)
	match part:
		0: _draw_pump(width)
		1: _draw_halyard(width)
		2: _draw_shackle()
	if drawing.has_focus():
		drawing.draw_rect(Rect2(Vector2.ONE, drawing.size - Vector2.ONE * 2), S.CYAN, false, 2)

func _draw_pump(width: float) -> void:
	var pivot := _handle_pivot()
	var tip := _handle_tip()
	drawing.draw_rect(Rect2(pivot - Vector2(24, 11), Vector2(48, 34)), IRON)
	drawing.draw_line(pivot, tip, S.AMBER, 8, true)
	drawing.draw_circle(pivot, 8, DARK, true, -1, true)
	drawing.draw_line(tip - Vector2(11, 0), tip + Vector2(13, 0), S.IVORY, 13, true)
	var tube := Rect2(width * 0.74, 18, 38, 90)
	var remaining := (strokes_needed - strokes - travel * 0.65) / strokes_needed
	var depth := maxf(0, (tube.size.y - 8) * remaining)
	drawing.draw_rect(Rect2(tube.position.x + 4, tube.end.y - 4 - depth, tube.size.x - 8, depth), Color("#398d9c"))
	drawing.draw_rect(tube, IRON, false, 2)
	for i in 5:
		var y := tube.position.y + 7 + i * 19
		drawing.draw_line(Vector2(tube.position.x, y), Vector2(tube.position.x + 9, y), S.IVORY, 1)
	_caption(Vector2(tube.get_center().x - 58, 131), "BILGE LEVEL", 116)

func _draw_halyard(width: float) -> void:
	drawing.draw_line(Vector2(12, 70), Vector2(width - 12, 70), LINE, 15, true)
	for x in range(16, int(width) - 17, 10):
		drawing.draw_line(Vector2(x, 64), Vector2(x + 6, 76), Color("#866847"), 2, true)
	for i in 3:
		var mid := _rope_center(i)
		if i == worn_section:
			for strand in 13:
				var root_point := mid + Vector2((strand - 6) * 3, 0)
				var side := -1 if strand % 3 != 0 else 1
				var fray := root_point + Vector2(7 + (strand % 3) * 2, side * (10 + (strand % 4) * 4))
				drawing.draw_line(root_point, fray, S.IVORY, 2, true)
		if sleeved_section == i:
			drawing.draw_rect(Rect2(mid - Vector2(24, 10), Vector2(48, 20)), Color("#8d7857"))
			for dx in [-18, 18]:
				drawing.draw_line(mid + Vector2(dx, -10), mid + Vector2(dx, 10), S.IVORY, 2)
		if drawing.has_focus() and i == selected_section:
			drawing.draw_rect(Rect2(mid - Vector2(width * 0.13, 31), Vector2(width * 0.26, 62)), S.CYAN, false, 1)
		_caption(mid + Vector2(-28, 54), str(i + 1), 56)

func _draw_shackle() -> void:
	var center := _shackle_center()
	var pin := _pin_end()
	var hinge := _hinge()
	drawing.draw_arc(center, 34, 0, PI, 36, IRON, 10, true)
	for side: float in [-1.0, 1.0]:
		var eye := center + Vector2(34 * side, -9)
		drawing.draw_line(eye, eye + Vector2(0, 10), IRON, 10, true)
		drawing.draw_circle(eye, 10, IRON, true, -1, true)
		drawing.draw_circle(eye, 5, DARK, true, -1, true)
	drawing.draw_line(pin - Vector2(78, 0), pin, S.AMBER, 7, true)
	drawing.draw_circle(pin, 9, S.AMBER, true, -1, true)
	drawing.draw_circle(pin, 4, DARK, true, -1, true)
	var end := hinge + Vector2(14, -20).rotated(keeper * 2.46)
	drawing.draw_line(hinge, end, S.IVORY, 5, true)
	drawing.draw_circle(hinge, 5, IRON, true, -1, true)
	_caption(Vector2(center.x - 70, 131), "BOW SHACKLE", 140)
