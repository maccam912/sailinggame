extends SceneTree

const DeckRound = preload("res://scripts/ui/deck_round.gd")
const Instrument = preload("res://scripts/ui/work_instrument.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		failures += 1

func click_event(at: Vector2, pressed := true) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	return event

func create_check(part: int):
	var fitting := DeckRound.new()
	root.add_child(fitting)
	fitting.size = Vector2(400, 250)
	fitting.setup(part, {"day": 2, "seed": 24})
	return fitting

func run() -> void:
	check(DeckRound.fitting_for({"day": 1}) == 0 and DeckRound.fitting_for({"day": 2}) == 1, "Calm watches rotate the inspected fitting")
	check(DeckRound.fitting_for({"day": 2, "wind_knots": 25}) == 2, "Heavy wind calls attention to the bow shackle")
	check(DeckRound.fitting_for({"day": 1, "leak_rate": 0.4, "deck_risk": {"halyard": 30}}) == 1, "Known wear takes priority")
	var line = create_check(1)
	var shackle = create_check(2)
	await process_frame
	line.drawing.gui_input.emit(click_event(line._rope_center((line.worn_section + 1) % 3)))
	check(line.quality() == 0.0, "A sleeve on sound braid leaves the worn section exposed")
	line.drawing.gui_input.emit(click_event(line._rope_center(line.worn_section)))
	check(line.quality() == 1.0, "Finding the loose fibres protects the halyard")
	shackle.drawing.gui_input.emit(click_event(shackle._hinge()))
	check(shackle.quality() == 0.0, "The keeper cannot latch an unseated pin")
	shackle.drawing.gui_input.emit(click_event(shackle._pin_end()))
	check(shackle.quality() == 0.5, "The seated pin still needs its keeper")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	shackle.drawing.gui_input.emit(key)
	check(shackle.quality() == 1.0, "Keyboard operation secures the keeper")

	var tool := Instrument.new()
	root.add_child(tool)
	tool.size = Vector2(400, 202)
	tool.setup("vane", "engage_vane", {"course": 90}, {"heading": 333})
	check(is_equal_approx(tool.value * 360.0, 333.0), "Engaging from hand steering starts on the live heading")
	tool.nudge(0.25)
	check(is_equal_approx(tool.value * 360.0, 63.0) and tool.can_finish(), "The vane accepts a new course across north")
	tool.setup("vane", "vane", {"course": 70, "vane": true}, {"heading": 333})
	check(is_equal_approx(tool.value * 360.0, 70.0), "An engaged vane opens on its held course")
	tool.setup("trim", "retune", {"trim": 1.0}, {"ideal_sheet": 0.1})
	check(tool.can_finish(), "The skipper can leave the sheet eased")
	tool.setup("radio", "tune", {"weather": "Trade breeze", "wind_knots": 18}, {})
	check(tool.can_finish(), "The receiver opens on the race net")
	tool._gui_input(click_event(tool._radio_key(0).get_center()))
	check(not tool.can_finish() and tool.accessibility_description.contains("18 kn"), "Weather memory gives the current wind report")
	tool.nudge(0.025)
	check(tool.can_finish(), "Channel keys return directly to the race schedule")

	for action in ["reef", "unreef"]:
		var lines := Instrument.new()
		root.add_child(lines)
		lines.size = Vector2(400, 202)
		lines.setup("reef", action, {}, {})
		var first := lines._reef_start(0)
		var finish := Vector2(first.x, 47 if action == "unreef" else 143)
		var motion := InputEventMouseMotion.new()
		motion.position = finish
		lines._gui_input(click_event(lines._reef_start(2)))
		lines._gui_input(motion)
		check(lines.step == 0, "Moving the wrong line does not advance " + action)
		lines._gui_input(click_event(finish, false))
		lines._gui_input(click_event(first))
		lines._gui_input(motion)
		check(lines.step == 1, "Moving the working line advances " + action)
		lines.free()
	tool.free()
	line.free()
	shackle.free()
	print("Deck fittings, receiver and free helm settings: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
