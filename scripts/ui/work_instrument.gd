extends Control

signal adjusted(value: float)
signal worked
const Sights = preload("res://scripts/voyage/sights.gd")
const S = preload("res://scripts/ui/print.gd")
const BACK := Color("#14252f")
const BRASS := Color("#dfb46e")
const WHITE := Color("#f3edd9")
const GRID := Color("#76909b")
const PLATE := Color("#314855")
var kind := "trim"
var variant := ""
var value := 0.2
var target := 0.65
var dragging := false
var last_at := Vector2.ZERO
var step := 0
var t := 0.0
var star_sight := false
var observation := {}
var observing_state := {}
var measurement_scores: Array[float]=[]
var day := 1
const RADIO_MEMORIES := ["WEATHER", "RACE NET", "TIME"]
const RADIO_MHZ := [8.040, 8.294, 10.000]
var radio_weather := ""
var radio_time := ""
var reef_gripped := false
var turns_needed := 1

func setup(skill: String, action: String, state: Dictionary, telemetry: Dictionary) -> void:
	kind = skill
	variant = action
	day = state.get("day", 1)
	star_sight = "star" in action
	match kind:
		"trim":
			target = clampf(telemetry.get("ideal_sheet", 0.46), 0.08, 0.94)
			value = state.get("trim", 0.5)
		"vane":
			var course: float = state.get("course", 178.0)
			var heading: float = telemetry.get("heading", state.get("heading", course))
			target = fposmod(heading, 360.0) / 360.0
			value = fposmod(course, 360.0) / 360.0 if state.get("vane", false) else target
		"radio":
			target = 0.5
			value = target
			radio_weather = "%s  /  %d kn  /  %d hPa" % [state.get("weather", "Sea report"), roundi(state.get("wind_knots", 0.0)), roundi(state.get("pressure", 1013))]
			radio_time = "At the tone  /  " + str(Sights.working(state, "current").chronometer)
		"sight":
			observing_state=state.duplicate(false)
			observation=Sights.working(observing_state,action)
			target = 0.4 + sin(day * 1.7) * 0.10
			value = 0.84
			turns_needed = 3 if star_sight else 1
		"reef","repair":
			value = 0.0
			target = 1.0
	accessibility_name = {"radio":"HF receiver", "vane":"Vane bearing", "trim":"Mainsheet winch"}.get(kind, kind.capitalize())
	accessibility_description = instruction()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(380, 202)
	queue_redraw()

func instruction() -> String:
	match kind:
		"trim": return "Turn the winch until the ribbons fly together. Drag below it to ease."
		"vane": return "Choose the heading the vane will hold. The amber dot marks your heading when you opened the dial."
		"sight": return ("Touch each star to the horizon." if star_sight else "Slide the drum until the Sun’s lower edge touches the horizon.")
		"radio": return "Select a receiver memory. Moira takes the roll call on the race net."
		"reef": return "Lift each line clear of its cleat and ease it back up." if variant == "unreef" else "Haul each lit line down to its cleat."
		"repair": return "Tap the four marked points in order."
	return "Adjust the instrument and take a reading."

func confirm_word() -> String:
	return {"trim":"Make fast", "vane":"Engage vane", "radio":"Copy fleet schedule", "sight":"Take reading", "reef":"Tie off", "repair":"Finish work"}.get(kind, "Finish")

func quality() -> float:
	if kind in ["repair","reef"]:
		return float(step)/4.0 if kind == "repair" else float(step)/3.0
	if kind == "vane": return 1.0
	if kind == "radio": return 1.0 if roundi(value * 2) == 1 else 0.0
	return clampf(1.0 - absf(target-value)*2.65, 0, 1)

func result_quality() -> float:
	var total:=quality()
	for q in measurement_scores: total+=q
	return total/(measurement_scores.size()+1)

func can_finish() -> bool:
	return kind in ["vane", "trim"] or quality() >= (0.93 if kind in ["repair","reef"] else 0.55)

func more_readings() -> bool:
	if kind != "sight" or turns_needed <= 1:
		return false
	measurement_scores.append(quality())
	turns_needed -= 1
	observation=Sights.working(observing_state,variant,3-turns_needed)
	target = 0.4 + sin(day * 1.7 + turns_needed) * 0.10
	value = 0.12 if turns_needed == 2 else 0.84
	_changed()
	return true

func nudge(amount: float) -> void:
	if kind == "repair" or kind == "reef":
		reef_gripped = false
		_increment()
	elif kind == "radio":
		value = posmod(roundi(value * 2) + int(signf(amount)), RADIO_MEMORIES.size()) * 0.5
		_changed()
	elif kind == "vane":
		value = fposmod(value + amount, 1.0)
		_changed()
	else:
		value = clampf(value + amount,0,1)
		_changed()

func _increment() -> void:
	step = mini(step + 1, 4 if kind == "repair" else 3)
	value = quality()
	worked.emit()
	_changed()

func _changed() -> void:
	if kind == "radio":
		accessibility_description = RADIO_MEMORIES[roundi(value * 2)] + ". " + _transmission(roundi(value * 2))
	adjusted.emit(value)
	queue_redraw()

func _process(delta: float) -> void:
	t += delta
	if visible:
		queue_redraw()

func _center() -> Vector2:
	return Vector2(size.x*0.35,size.y*0.5)

func _work_point(index: int) -> Vector2:
	return Vector2(size.x * (0.17 + 0.215*index), size.y * (0.4 if index%2 == 0 else 0.62))

func _reef_start(index: int) -> Vector2:
	return Vector2(size.x * (0.23 + index * 0.27), 143 if variant == "unreef" else 47)

func _radio_key(index: int) -> Rect2:
	var width := (size.x - 48) / 3.0
	return Rect2(20 + index * (width + 4), size.y - 74, width, 49)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = e.pressed
		last_at = e.position
		if e.pressed:
			grab_focus()
			if kind == "repair" and step < 4 and last_at.distance_to(_work_point(step)) < 32:
				_increment()
			elif kind == "radio":
				for i in RADIO_MEMORIES.size():
					if _radio_key(i).has_point(last_at):
						value = i * 0.5
						_changed()
						break
			elif kind == "reef" and step < 3:
				reef_gripped = last_at.distance_to(_reef_start(step)) <= 28
			elif kind == "vane" and last_at.distance_to(_center()) > 20:
				_move(last_at)
		else:
			reef_gripped = false
			queue_redraw()
		accept_event()
	elif e is InputEventMouseMotion and dragging:
		_move(e.position)
		accept_event()
	elif e is InputEventKey and e.pressed:
		if e.keycode in [KEY_LEFT,KEY_DOWN,KEY_RIGHT,KEY_UP]:
			nudge(-0.035 if e.keycode in [KEY_LEFT,KEY_DOWN] else 0.035)
			accept_event()
		elif e.keycode == KEY_SPACE and kind in ["reef","repair"]:
			_increment()
			accept_event()

func _move(at: Vector2) -> void:
	var delta := at - last_at
	match kind:
		"trim":
			if at.distance_to(_center()) < 84 and last_at.distance_to(_center()) > 8:
				var turn := wrapf((at-_center()).angle()-(last_at-_center()).angle(),-PI,PI)
				value = clampf(value - turn*0.17, 0,1)
			else:
				value = clampf(value + delta.y/150.0,0,1)
		"vane":
			value = fposmod((at-_center()).angle() + PI/2.0,TAU)/TAU
		"sight": value = clampf(value - delta.y/130.0 + delta.x/320.0,0,1)
		"reef":
			if reef_gripped and absf(at.x - _reef_start(step).x) > 38:
				reef_gripped = false
			var reached := at.y <= 55 if variant == "unreef" else at.y >= 135
			if reef_gripped and reached:
				reef_gripped = false
				_increment()
	last_at = at
	_changed()

func _txt(at: Vector2, word: String, px := 15, color := WHITE, font: Font=S.HEAD) -> void:
	draw_string(font,at,word,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),BACK)
	draw_rect(Rect2(Vector2.ONE,size-Vector2.ONE*2),Color("#566972"),false,1)
	draw_line(Vector2(5,3),Vector2(size.x-5,3),Color("#849393"),1)
	draw_line(Vector2(4,size.y-4),Vector2(size.x-4,size.y-4),Color("#061822"),3)
	if kind in ["trim","vane","sight"]:
		var x:=size.x*0.555
		draw_line(Vector2(x,23),Vector2(x,size.y-23),Color("#4e6370"),1)
	for xx in [8.0,size.x-8]:
		for yy in [8.0,size.y-8]:
			draw_circle(Vector2(xx,yy),2.8,GRID,true,-1,true)
			draw_line(Vector2(xx-1,yy+1),Vector2(xx+1,yy-1),BACK,1)
	match kind:
		"sight": _draw_sight()
		"reef": _draw_rope()
		"radio": _draw_radio()
		"repair": _draw_seam()
		_: _draw_dial()

func _draw_dial() -> void:
	var mid := _center()
	var r := minf(size.y*0.39,74.0)
	draw_circle(mid,r+4,Color("#0d1b20"),true,-1,true)
	draw_circle(mid,r,PLATE,true,-1,true)
	draw_arc(mid,r,0,TAU,90,BRASS,2,true)
	for i in 60:
		var a := float(i)*TAU/60.0-PI/2
		var v := Vector2.from_angle(a)
		draw_line(mid+v*(r-2),mid+v*(r-(11 if i%5==0 else 5)),WHITE,1.4,true)
	var pointer := Vector2.from_angle(value*TAU-PI/2)
	var guide := Vector2.from_angle(target*TAU-PI/2)
	draw_circle(mid+guide*(r+7),4,BRASS,true,-1,true)
	if kind == "trim":
		for rr in [0.52,0.64,0.74]:
			draw_arc(mid,r*rr,0,TAU,64,Color("#819190"),3,true)
		draw_line(mid,mid+pointer*(r-6),BRASS,7,true)
		draw_circle(mid+pointer*(r-8),7,WHITE,true,-1,true)
	else:
		draw_line(mid,mid+pointer*(r-7),BRASS,4,true)
	draw_circle(mid,7,BRASS,true,-1,true)
	var x := size.x*0.60
	match kind:
		"trim":
			_txt(Vector2(x,48),"TELLTALES",16)
			var spread := (value-target)*1.8
			for i in 2:
				var start := Vector2(x+4,76+i*24)
				var end := start+Vector2.from_angle(spread * (-1 if i == 0 else 1))*68
				draw_line(start,end,BRASS if i == 0 else WHITE,3,true)
			_txt(Vector2(x,147),"%d%% eased" % roundi(value*100),25,WHITE,S.OSD)
		_:
			_txt(Vector2(x,53),"WIND VANE",17)
			_txt(Vector2(x,105),"%03d°" % posmod(roundi(value*360),360),35,WHITE,S.OSD)
			_txt(Vector2(x,146),"At helm  %03d°" % posmod(roundi(target*360),360),17,BRASS)

func _draw_sight() -> void:
	var mid := _center()
	var r := minf(79,size.y*0.39)
	draw_circle(mid,r+6,BRASS,true,-1,true)
	draw_circle(mid,r+3,Color("#141e23"),true,-1,true)
	draw_circle(mid,r,Color("#80979d"),true,-1,true)
	var lower := PackedVector2Array([mid+Vector2.RIGHT*r])
	for i in range(1,51):
		lower.append(mid + Vector2.from_angle(PI*i/50)*r)
	draw_colored_polygon(lower,Color("#4b6976"))
	draw_line(mid-Vector2.RIGHT*r,mid+Vector2.RIGHT*r,WHITE,1,true)
	var p := mid+Vector2(10,-(value-target)*102.0 - 7)
	draw_circle(p,7 if not star_sight else 3,Color("#f5d99c"),true,-1,true)
	draw_line(Vector2(mid.x,mid.y-r),Vector2(mid.x,mid.y+r),Color("#e6e5d055"),1,true)
	var x := size.x*0.59
	var elevation := float(observation.get("altitude",35.0))+(value-target)*0.25
	var minutes := roundi(elevation*60.0)
	_txt(Vector2(x,46),str(observation.get("body","Sun")).to_upper(),18)
	_txt(Vector2(x,88),"%02d° %02d′" % [minutes/60,posmod(minutes,60)],30,WHITE,S.OSD)
	_txt(Vector2(x,123),("Star %d of 3" % (4-turns_needed)) if star_sight else "Lower limb",17,BRASS)
	_txt(Vector2(x,152),str(observation.get("chronometer","")),18,WHITE,S.OSD)

func _transmission(station: int) -> String:
	match station:
		0: return radio_weather
		1: return "“All stations, Falmouth. Stand by for the list.”"
		_: return radio_time

func _draw_radio() -> void:
	var station := clampi(roundi(value * 2), 0, RADIO_MEMORIES.size() - 1)
	draw_rect(Rect2(20, 17, size.x - 40, 94), Color("#0b1b23"))
	_txt(Vector2(30, 41), "HF   %.3f MHz" % RADIO_MHZ[station], 19, S.CYAN, S.DIGITAL)
	_txt(Vector2(30, 70), _transmission(station), 17, WHITE, S.HEAD)
	var width := size.x - 60
	var trace := PackedVector2Array()
	for i in 96:
		var seconds := t + i * 0.012
		var envelope := maxf(0, sin(seconds * 5.3) * cos(seconds * 2.1))
		if station == 2: envelope = 1.0 if fposmod(seconds, 1.0) < 0.12 else 0.0
		trace.append(Vector2(30 + width * i / 95.0, 92 + sin(seconds * 153) * (1.0 + 8.0 * envelope)))
	draw_polyline(trace, S.CYAN, 1.5, true)
	for i in RADIO_MEMORIES.size():
		var key := _radio_key(i)
		draw_rect(key, BRASS if i == station else PLATE)
		var color := BACK if i == station else WHITE
		draw_string(S.HEAD, key.position + Vector2(0, 30), RADIO_MEMORIES[i], HORIZONTAL_ALIGNMENT_CENTER, key.size.x, 19, color)

func _draw_rope() -> void:
	for i in 3:
		var start := _reef_start(i)
		var head := Vector2(start.x, 47)
		var cleat := Vector2(start.x, 143)
		var tail := start
		if i < step: tail = head if variant == "unreef" else cleat
		elif i == step and reef_gripped: tail.y = clampf(last_at.y, head.y, cleat.y)
		var active := i == step
		draw_line(head, cleat, GRID, 2, true)
		draw_line(head, tail, WHITE, 5, true)
		draw_circle(tail, 12, BRASS if active else PLATE, true, -1, true)
		draw_arc(tail, 12, 0, TAU, 32, BRASS, 2, true)
		draw_line(cleat - Vector2(15, 0), cleat + Vector2(15, 0), BRASS, 6, true)
		_txt(Vector2(head.x - 8, 173), str(i + 1), 15)
	var operation := "SHAKE OUT REEF" if variant == "unreef" else "REEF"
	_txt(Vector2(20, 22), "%s   /   %d OF 3" % [operation, step], 17)

func _draw_seam() -> void:
	_txt(Vector2(22,33),"REPAIR   /   %d OF 4" % step,17,BRASS)
	for i in 4:
		var p := _work_point(i)
		if i>0:
			draw_dashed_line(_work_point(i-1),p,WHITE if i < step else GRID,2,6)
		draw_circle(p,19,BRASS if i==step else PLATE,true,-1,true)
		draw_arc(p,19,0,TAU,42,BRASS,1.5,true)
		_txt(p+Vector2(-5,6),str(i+1),17,BACK if i==step else WHITE)
