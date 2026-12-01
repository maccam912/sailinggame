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

func check_hud() -> void:
	for id in ["menu","walk","papers","stations","watch"]:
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
		ui._show_hint("Walk the deck · W",area)
		check(ui.hint_panel.size.y<55 and long_height>ui.hint_panel.size.y,"A short tooltip takes one line even after a wrapped notice")
	ui.tiller.value=0.6
	check(is_equal_approx(game.manual,0.6),"Moving the tiller steers")
	ui.tiller.drag_ended.emit(true)
	check(is_zero_approx(game.manual),"Releasing the tiller centers it")
	await click("walk")
	check(ui.walking and ui.walking_pad.visible and not ui.tiller.is_visible_in_tree() and game.world.station=="deck","Walk mode puts the skipper on deck")
	for move in ["left","aft","forward","right"]:
		check(find_key("move_"+move)!=null,"Deck direction key "+move)
	await click("walk")
	check(not ui.walking and ui.tiller.is_visible_in_tree() and game.world.station=="helm","Return to the helm")
	await click("instruments")
	check(ui.page_name.text=="Instruments","Sailing instruments open from live readout")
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
	await snapshot("welcome")
	await click("welcome")
	await snapshot("cockpit")
	await check_hud()
	ui.notify_watch("The log is open.")
	await click("watch")
	check(not ui.notice_unread and ui.page.find_children("*","Label",true,false).any(func(label): return label.text=="The log is open."),"Watch bill preserves and acknowledges the last notice")
	await click("station_helm")
	await act("check")
	check(game.state.phase==1,"Sail balance follows morning check")
	await work("trim")
	await work("vane")
	check(game.state.phase==2 and game.state.vane,"Boat holds its noon course")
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
	await station("deck")
	await act("rounds")
	await click("round_0")
	await click("round_1")
	await click("round_2")
	check(game.state.phase==4,"Deck rounds open the radio schedule")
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
	check(game.state.phase==5 and game.state.marks.size()>0,"Radio log and fleet plot")
	await station("log")
	await act("log_personal")
	await station("bunk")
	await work("nap")
	check(game.state.day==2,"Wake to a new day")
	await click("menu")
	await click("save_quit")
	await click("resume")
	check(game.state.day==2 and not game.state.journal.is_empty(),"Resume returns to day two with log")
	await snapshot("day_two")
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
	await click("welcome")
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
