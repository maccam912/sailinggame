extends SceneTree

var game
var ui
var failures := 0
var screenshot_dir := ""
var temporary := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, reason: String) -> void:
	if not ok:
		printerr("FAIL ",reason)
		failures+=1

func find_key(id:String, attribute: StringName=&"nav_id") -> Button:
	var origin:Control=ui.page if is_instance_valid(ui.page) else (ui.hud if game.playing else ui.top_screen)
	for button in origin.find_children("*","Button",true,false):
		if button.get_meta(attribute,"")==id and button.is_visible_in_tree() and not button.disabled:
			return button
	return null

func click(id:String, attribute: StringName=&"nav_id") -> bool:
	var button:=find_key(id,attribute)
	if button==null:
		check(false,"Could not reach "+str(attribute)+" "+id)
		return false
	button.pressed.emit()
	await process_frame
	return true

func act(id:String) -> bool:
	return await click(id,&"action_id")

func pointer_button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)

func pointer_drag(from: Vector2, to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.relative = to - from
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)

func choose_debug_weather() -> void:
	var option := find_key("debug_option_Following gale")
	var start_row := find_key("debug_option_Fresh trades")
	var list: ScrollContainer = ui.scroll
	if option == null or start_row == null or list == null:
		check(false, "Weather list and swipe targets are present")
		return
	var area := list.get_global_rect()
	var start := start_row.get_global_rect().get_center()
	check(area.has_point(start) and not area.has_point(option.get_global_rect().get_center()),
		"The swipe starts on a weather row and Following gale starts below the fold")
	var emulated_touch := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	var end := Vector2(start.x, area.position.y + 16)
	pointer_button(start, true)
	pointer_drag(start, end)
	pointer_button(end, false)
	await process_frame
	if ui.scroll == list:
		check(list.scroll_vertical > 0, "Swiping from a weather button scrolls its list")
		var target := option.get_global_rect().get_center()
		if area.has_point(target):
			pointer_button(target, true)
			pointer_drag(target, target + Vector2(0, 2))
			pointer_button(target + Vector2(0, 2), false)
		else:
			check(false, "Scrolling brings Following gale into view")
	else:
		check(false, "Swiping does not activate a weather button")
	Input.emulate_touch_from_mouse = emulated_touch
	await process_frame

func check_hud() -> void:
	for id in ["menu","sheet","vane_toggle","papers","stations","watch"]:
		var key:=find_key(id)
		check(key!=null,"Pictogram available for "+id)
		if key==null: continue
		check(key.text.is_empty() and not key.accessibility_name.is_empty() and not key.tooltip_text.is_empty(),"Named icon without persistent caption: "+id)
		check(key.focus_mode==Control.FOCUS_ALL and key.size.y>=44,"Keyboard focus and touch target: "+id)
	var watch= find_key("watch")
	if watch:
		watch.button_down.emit()
		watch._process(0.6)
		watch.button_up.emit()
		watch.pressed.emit()
		check(ui.hint_panel.visible and ui.hint_label.text==watch.description and not is_instance_valid(ui.page),"Holding a key explains it without opening its page")
		await process_frame
		var area:Rect2=watch.get_global_rect()
		ui._show_hint("Check the working jib and shorten the mainsail before the next squall reaches the bow.",area)
		var long_height:float=ui.hint_panel.size.y
		ui._show_hint("Boat stations · Tab",area)
		check(ui.hint_panel.size.y<55 and long_height>ui.hint_panel.size.y,"A short tooltip takes one line even after a wrapped notice")
		ui.hint_panel.hide()
	ui.tiller.value=0.6
	check(is_equal_approx(game.manual,0.6),"Moving the tiller steers")
	ui.tiller.drag_ended.emit(true)
	check(is_zero_approx(game.manual),"Releasing the tiller centers it")
	await click("sheet")
	check(ui.sheet_panel.is_visible_in_tree() and ui.mode=="sail" and not is_instance_valid(ui.page), "Quick trim leaves the tiller and sea in view")
	ui.live_sheet.value=0.78
	check(is_equal_approx(game.world.sim.sheet,0.78) and is_equal_approx(game.voyage.s.trim,0.78), "Live mainsheet travel goes directly to the sail and voyage")
	check(ui.sheet_feedback.text.contains("78%") and find_key("instruments")!=null, "The trim and instrument readouts stay in the cockpit")
	await snapshot("live_sheet")
	await click("sheet")
	var heading: float=game.world.sim.heading
	await click("vane_toggle")
	check(game.world.sim.vane and absf(angle_difference(deg_to_rad(heading),deg_to_rad(game.state.course))) < 0.004, "Cockpit vane holds the just-steered heading")
	var held: float=game.state.course
	await click("vane_plus")
	check(is_equal_approx(fposmod(held + 5.0,360.0), game.world.sim.course), "The plus key changes the live vane by five degrees")
	await click("vane_minus")
	check(is_equal_approx(held,game.world.sim.course), "The minus key returns the vane to its original bearing")
	ui.tiller.value=0.4
	check(not game.state.vane, "Taking the tiller disengages self-steering")
	ui.tiller.drag_ended.emit(true)
	await station("deck")
	await click("close")
	check(not ui.tiller.is_visible_in_tree() and game.world.station=="deck","Station selection takes the skipper out of the cockpit")
	await station("helm")
	await click("close")
	check(ui.tiller.is_visible_in_tree() and game.world.station=="helm","Return to the helm")
	await click("instruments")
	check(ui.page_name.text=="Instruments","Sailing instruments open from live readout")
	var reading_time: float = game.voyage.s.hour
	game._process(2.0)
	check(game.voyage.s.hour >= reading_time + 1.9 / 3600.0 and game.world.process_mode != Node.PROCESS_MODE_DISABLED, "Looking at instruments keeps the yacht and clock underway")
	await click("close")
	await click("menu")
	var pause_time: float = game.voyage.s.hour
	game._process(2.0)
	check(is_equal_approx(game.voyage.s.hour,pause_time) and game.world.process_mode == Node.PROCESS_MODE_DISABLED, "The pause menu stops both the sea and clock")
	await click("close")
	await click("papers")
	check(ui.lap_index==1 and is_instance_valid(ui.lap),"Chart appears on the skipper’s lap")
	await click("papers")
	await click("papers")
	check(ui.lap_index==0 and not is_instance_valid(ui.lap),"Quick papers can be stowed")

func snapshot(id: String) -> void:
	if screenshot_dir.is_empty(): return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(screenshot_dir.path_join(id+".png"))

func station(key: String) -> void:
	if is_instance_valid(ui.page): await click("close")
	check(await click("stations"),"Open boat selector")
	check(await click("station_"+key),"Reach station "+key)

func advance_watch(phase: int) -> void:
	if is_instance_valid(ui.page): await click("close")
	await click("pass_time")
	check(find_key("sail_to_dawn") != null, "Long passage advance is available from watch notes")
	await click("fast_forward")
	check(game.state.phase == phase and ui.mode == "sail" and game.world.station == "helm", "Explicit time advance returns to the helm in phase %d" % phase)

func check_departure(skipper: String) -> void:
	check(ui.mode == "sail" and ui.physical_station == "helm" and not is_instance_valid(ui.page), "%s goes straight from cast-off to sailing" % skipper)
	check(game.world.departure_marks.is_visible_in_tree() and game.world.departure_marks.get_child_count() == 2, "%s sees two nearby race marks" % skipper)
	var first: Node3D = game.world.departure_marks.get_child(0)
	var second: Node3D = game.world.departure_marks.get_child(1)
	check(first.position.length() >= 40.0 and first.position.length() <= 65.0 and second.position.length() < 145.0, "%s starts within sailing distance of both marks" % skipper)

func work(id:String) -> void:
	if not await act(id): return
	if not is_instance_valid(ui.tool_ui):
		check(false,"No instrument for "+id)
		return
	var item: Control=ui.tool_ui
	await snapshot(str(item.kind))
	for i in 80:
		if absf(item.value-item.target)<0.016: break
		item.nudge(signf(item.target-item.value)*0.025)
	check(await click("apply"),"Can finish "+id)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screens="):
			screenshot_dir=arg.trim_prefix("--screens=")
			DirAccess.make_dir_recursive_absolute(screenshot_dir)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	ui=game.interface
	temporary=OS.get_temp_dir().path_join("slack_water_watch_%s.json"%Time.get_ticks_usec())
	game.voyage.save_path=temporary
	game.voyage.archive={}
	ui.title()
	await process_frame
	await snapshot("title")
	await click("start")
	check(game.playing,"New game starts")
	await physics_frame
	check_departure("Kit")
	await snapshot("cockpit")
	await check_hud()
	ui.notify_watch("The log is open.")
	await click("watch")
	check(not ui.notice_unread and ui.page.find_children("*","Label",true,false).any(func(label): return label.text=="The log is open."),"Watch bill preserves and acknowledges the last notice")
	await click("station_helm")
	await act("check")
	check(game.state.phase==0,"A pressure reading leaves the morning available for sailing")
	await advance_watch(1)
	await station("helm")
	await work("trim")
	await work("vane")
	check(game.state.phase==1 and game.state.vane,"Sail handling leaves the morning available")
	await advance_watch(2)
	await station("chart")
	await click("chart")
	await snapshot("chart")
	await click("station_chart")
	await work("sight")
	check(game.state.today_fix,"Noon fix recorded")
	await click("sight_form")
	check(ui.page_name.text=="Sight reduction","Almanac form available")
	await snapshot("sight_form")
	await click("station_chart")
	await advance_watch(3)
	await station("deck")
	game.voyage.s.deck_risk = {"gland": 6.0, "halyard": 2.0}
	game._sync()
	await act("rounds")
	check(ui.deck_check.part == 0, "The fitting with the highest recorded risk gets the inspection")
	var pump: Control = ui.deck_check
	var grip := InputEventMouseButton.new()
	grip.button_index = MOUSE_BUTTON_LEFT
	for i in pump.strokes_needed:
		grip.position = pump._handle_tip()
		grip.pressed = true
		pump.drawing.gui_input.emit(grip)
		grip.pressed = false
		pump.drawing.gui_input.emit(grip)
	check(pump.quality() == 1.0, "Operating the pump handle clears the sight tube")
	await snapshot("bilge")
	await click("round_next")
	check(game.state.phase == 3 and game.state.worked.has("rounds"), "One fitting finishes the inspection in the same watch")
	check(game.state.deck_risk.gland == 0.0 and game.state.deck_risk.halyard == 2.0, "Working the bilge changes only its own recorded risk")
	await advance_watch(4)
	await station("radio")
	await work("tune")
	await click("plot_fleet")
	await click("boat_Meridian")
	var fleet_chart=ui.chart
	fleet_chart._set_pencil(fleet_chart.size*0.52)
	await click("record_position")
	check(game.state.marks.size()>0,"Manual pencil mark recorded")
	await click("station_radio")
	await act("plot")
	await act("silent")
	check(game.state.phase==4 and game.state.marks.size()>0,"Radio log and fleet plot")
	await advance_watch(5)
	await station("log")
	await act("log_personal")
	await advance_watch(6)
	await station("bunk")
	await act("nap")
	check(game.state.day==2,"Wake to a new day")
	await click("menu")
	await click("save_quit")
	await click("resume")
	check(game.state.day==2 and not game.state.journal.is_empty(),"Resume returns to day two with log")
	check(game.state.deck_risk.halyard>0.,"The fitting's future risk is saved across watches")
	await snapshot("day_two")
	await click("menu")
	await click("debug")
	await click("debug_weather")
	await choose_debug_weather()
	check(game.state.weather=="Following gale" and is_equal_approx(game.world.sim.target_wind,35.),"Debug weather reached the live sea")
	await click("menu")
	await click("debug")
	await click("debug_event")
	await click("debug_option_flat_ring")
	check(game.state.event=="flat_ring" and game.world.sim.flat_ring,"Debug story events use the live event behavior")
	# The passage test sails to these states. Exercise their actual navigation controls here.
	game.voyage.s.ending="last_calm"
	game._sync()
	ui.show_ending()
	await act("last_sleep")
	check(game.state.ending=="home_port","Home port scene available")
	await snapshot("return_to_falmouth")
	await act("ashore")
	await act("start_ines")
	check(game.state.skipper=="ines" and game.state.day==10,"Credits can launch Inès")
	await physics_frame
	check_departure("Inès")
	game.voyage.s.ending="last_calm"
	game._sync()
	ui.show_ending()
	await act("finish_ines")
	check(ui.chart!=null and not game.state.kit_track.is_empty(),"Final screen displays both tracks")
	await snapshot("shared_chart")
	await click("save_quit")
	game.playing=false
	game.voyage.s={}
	for ext in ["",".new",".bak"]:
		if FileAccess.file_exists(temporary+ext): DirAccess.remove_absolute(temporary+ext)
	game.queue_free()
	await process_frame
	await process_frame
	print("First watch, fleet plot, log and resume: ", "PASS" if failures==0 else "%d failures"%failures)
	quit(1 if failures else 0)
