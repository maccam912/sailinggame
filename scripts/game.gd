extends Node3D

const Voyage = preload("res://scripts/voyage/voyage.gd")
const World = preload("res://scripts/sea/world.gd")
const Sound = preload("res://scripts/audio/soundscape.gd")
const Wheelhouse = preload("res://scripts/ui/wheelhouse.gd")

var voyage
var world
var soundscape
var interface
var suspended:=false
var state: Dictionary = {}
var instruments: Dictionary = {}
var playing := false
var last_day_before_act := 0
var manual := 0.0
var keyboard_turn := 0.0
var sheet_preview := -1.0
var poll := 0.0
var alerted := ""
var last_audio_event := ""
var last_skipper := ""
var last_ending := ""

func _ready() -> void:
	voyage = Voyage.new()
	add_child(voyage)
	world = World.new()
	add_child(world)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	soundscape = Sound.new()
	add_child(soundscape)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	interface = Wheelhouse.new()
	interface.game = self
	overlay.add_child(interface)

func start(who: String) -> bool:
	var ok: bool = voyage.resume_game() if who=="resume" else voyage.new_game(who)
	if not ok: return false
	playing = true
	suspended=false
	get_viewport().disable_3d=false
	alerted = ""
	last_audio_event = ""
	last_ending = ""
	last_skipper = ""
	sheet_preview = -1
	manual = 0
	keyboard_turn = 0
	world.process_mode = Node.PROCESS_MODE_INHERIT
	state = voyage.status()
	world.reset_passage()
	_sync()
	return true

func is_ending() -> bool:
	return not str(state.get("ending","")).is_empty()

func steer(input: float) -> void:
	if not playing or state.is_empty(): return
	if absf(input)>0.01:
		voyage.set_helm(float(state.trim),float(instruments.get("heading",state.course)),false)
		state.vane=false
	elif absf(manual)>0.01:
		state.course=float(instruments.get("heading",state.course))
		voyage.set_helm(float(state.trim),float(state.course),false)
	manual=input
	_set_controls()

func preview_sheet(value: float) -> void:
	sheet_preview=value
	_set_controls()

func debug_apply(category:String,id:String) -> void:
	if not playing or not voyage.debug_apply(category,id): return
	_sync()
	alerted=str(state.event)+str(state.day)
	if not str(state.event_text).is_empty(): interface.notify_watch(str(state.event_text))

func _set_controls() -> void:
	if state.is_empty(): return
	world.set_controls(sheet_preview if sheet_preview>=0.0 else float(state.trim),manual,bool(state.vane),float(state.course))

func take_action(id: String, quality: float, skill: String, reading := -1.0, deck_checks := {}) -> String:
	last_day_before_act=int(state.day)
	sheet_preview=-1
	if skill=="vane" and reading>=0:
		voyage.set_helm(state.trim,reading*360,state.vane)
	var words: String=voyage.act(id,quality,deck_checks)
	if skill=="trim" and reading>=0:
		voyage.set_helm(reading,voyage.s.course,voyage.s.vane)
		voyage.save_game()
	var cue: String={"trim":"winch","vane":"winch","reef":"winch","repair":"repair","sight":"pencil","timer":"timer","radio":"radio"}.get(skill,"")
	if id in ["help","mislead","silent","phone","press","divert","report_fix"]: cue="radio"
	if id.begins_with("log_") or id in ["plot","reckon","check","copy_home","recheck"]: cue="pencil"
	if cue!="": soundscape.play_cue(cue)
	if id=="start_ines": world.reset_passage()
	_sync()
	world.respond_to(id)
	return words

func _sync() -> void:
	state=voyage.status()
	if state.is_empty(): return
	var settings:=state.duplicate(false)
	settings.wind_kn=state.wind_knots
	settings.wind_from=state.wind_dir
	settings.harbor=state.ending=="home_port" or (state.ending=="credits" and state.choice=="ashore")
	settings.derelict=state.story=="ghost"
	settings.float_returned=state.float_back
	settings.held=state.event in ["held_level","sky_ring"] or settings.harbor and state.ending!=""
	world.set_conditions(settings)
	if str(state.skipper)!=last_skipper:
		world.restore_heading(float(state.get("heading",state.course)))
		last_skipper=str(state.skipper)
	_set_controls()
	instruments=world.read_instruments()
	var sheltered: bool=world.view_inside
	soundscape.set_conditions(float(instruments.get("wind_kn",state.wind_knots)),float(instruments.get("speed_kn",0)),sheltered,state.event in ["wrong_calm","held_level","sky_ring"] or state.ending=="last_calm",float(instruments.get("trim_quality",1))<0.68,bool(state.engine),str(state.weather) in ["Drizzle","Rain squalls","Trade showers","Sun showers","Passing front","Cold front"])
	if state.event=="radio_pulse" and last_audio_event!="radio_pulse": soundscape.play_cue("pulse")
	if state.ending=="home_port" and last_ending!="home_port": soundscape.play_cue("harbor")
	last_audio_event=state.event
	last_ending=state.ending

func _process(delta: float) -> void:
	if not playing:
		get_viewport().disable_3d=true
		if world.process_mode != Node.PROCESS_MODE_DISABLED:
			world.process_mode=Node.PROCESS_MODE_DISABLED
		return
	if suspended: return
	if interface.mode=="sail" and interface.physical_station=="helm":
		var key:=float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		if key!=keyboard_turn:
			keyboard_turn=key
			steer(key)
	elif keyboard_turn!=0:
		keyboard_turn=0
		steer(0)
	elif interface.mode!="instrument" and sheet_preview>=0:
		sheet_preview=-1
		_set_controls()
	poll+=delta
	if poll<0.20: return
	var elapsed:=poll
	poll=0.0
	instruments=world.read_instruments()
	var live_speed:=float(instruments.get("speed_kn",0.0))
	var live_course:=float(instruments.get("heading",state.course))
	if absf(manual)>0.01:
		voyage.set_helm(float(state.trim),live_course,false)
	voyage.s.heading=live_course
	voyage.watch(elapsed,{"speed_knots":live_speed,"heading":live_course,
		"track_speed_knots":instruments.track_speed_knots,"track_heading":instruments.track_heading})
	_sync()
	if not str(state.event).is_empty() and alerted!=str(state.event)+str(state.day) and interface.mode=="sail":
		alerted=str(state.event)+str(state.day)
		interface.notify_watch(str(state.event_text))
	interface.update_hud()

func _notification(what: int) -> void:
	if not playing or not is_instance_valid(voyage): return
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_CLOSE_REQUEST]:
		voyage.save_game()
		suspended=true
		if is_instance_valid(world): world.process_mode=Node.PROCESS_MODE_DISABLED
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]:
		suspended=false
		if is_instance_valid(world): world.process_mode=Node.PROCESS_MODE_INHERIT
