extends SceneTree

const Voyage = preload("res://scripts/voyage/voyage.gd")
var v = Voyage.new()
var failures:PackedStringArray=[]
var here := ""
var actions_taken := 0
var verified:Dictionary={}
var motor_route:=true

func _initialize() -> void:
	call_deferred("_run")

func check(condition:bool,note:String) -> void:
	if not condition and not failures.has(note):
		failures.append(note)
		printerr(note)

func action(id:String) -> bool:
	var worked:bool=not v.act(id).is_empty()
	check(worked,"Could not complete "+id+" on day "+str(v.s.day)+", phase "+str(v.s.phase))
	actions_taken+=1
	return worked

func _run() -> void:
	seed(7261998)
	here=OS.get_temp_dir().path_join("slack_water_passage_%s.json"%OS.get_process_id())
	v.save_path=here
	root.add_child(v)
	check(not v.new_game("ines"),"Inès unlocked before first passage")
	check(v.new_game(),"Could not begin Kit's passage")
	check(v.status().date=="01 JUL 1998","Wrong departure date")
	check_navigation()
	check_departure_marks()
	check_overnight_sailing()
	var t: float = v.s.hour
	v.set_busy(true)
	v.watch(60.0)
	check(is_equal_approx(v.s.hour, t), "The pause menu must stop the watch")
	v.set_busy(false)
	v.watch(60.0, {"heading":v.s.course, "speed_knots":4})
	check(is_equal_approx(v.s.hour - t, 1.0 / 60) and is_equal_approx(v.s.nm, 4.0 / 60), "A real minute at four knots advances a minute and one fifteenth of a mile")
	var before_reading: float = v.s.hour
	action("check")
	check(is_equal_approx(v.s.hour, before_reading) and v.s.phase == 0, "Reading the glass cannot spend the morning")
	check(not v.s.vane and not v.s.balanced, "First watch starts under hand steering")
	action("fast_forward")
	check(v.s.phase == 1 and is_equal_approx(v.s.hour, 8.0), "The skipper can explicitly advance a hand-steered watch")
	action("trim")
	action("vane")
	check(is_equal_approx(v.s.hour, 8.0), "Sail handling does not jump the clock")
	var old_status:Dictionary=v.status()
	check(v.resume_game() and v.s.phase==old_status.phase and is_equal_approx(v.s.nm,old_status.nm) and v.status().region==old_status.region and v.s.notebook==old_status.notebook,"Resume altered the saved watch")
	check_deck_risk()
	# Complete the honest race passage through each station, skip one late night, then turn back.
	while int(v.s.day)<76:
		if not _day(): break
		if failures.size()>15: break
	check(v.s.day==76,"Kit failed to reach her optional turn")
	print("Kit day ",v.s.day," · ",v.status().region," · ",v.s.true_lat,", ",v.s.true_lon," · ",int(v.s.nm)," nm · ",v.s.bodges.size()," repairs")
	check(v.s.true_lat<=-40 and v.s.true_lon>=20,"The final calm arrived before the Indian Ocean")
	check(v.s.notebook.size()>=10,"Missing encounter record")
	check(v.s.tomas_log,"Could not board Golondrina")
	check(v.s.prop_lost,"Motoring did not select the propeller event")
	check(verified.has("moved_overnight"),"Forty-mile displacement missing")
	check(v.s.marks.size()>50 and v.s.track.size()>=int(v.s.day)-1,"Fleet marks or chart track missing")
	check(v.status().pressure_history.size()==int(v.s.day),"Incomplete barograph")
	check(v.s.spares>=0 and v.s.bodges.size()>=2,"Permanent repairs missing")
	action("toward")
	action("last_sleep")
	var choice_save:=here+".choice"
	DirAccess.copy_absolute(here,choice_save)
	action("cast_off")
	check(v.ines_unlocked() and v.s.ending=="credits","Cast-off ending did not unlock second voyage")
	var other=Voyage.new()
	other.save_path=choice_save
	root.add_child(other)
	check(other.resume_game() and not other.act("ashore").is_empty() and other.s.ending=="credits","Shore ending inaccessible after reload")
	other.free()
	action("start_ines")
	check(v.s.day==10 and v.s.skipper=="ines" and v.s.bodges.is_empty() and v.s.notebook.is_empty(),"Equipment or evidence carried into Inès")
	check_departure_marks()
	while v.s.day<=82 and v.s.ending=="":
		if not _day(): break
	check(v.s.ending=="last_calm","Inès's ending did not arrive")
	if v.s.ending=="last_calm": action("finish_ines")
	check(v.s.ending=="final_chart" and v.status().kit_track.size()>72 and v.s.track.size()>65,"Shared chart missing")
	check(v.resume_game() and v.status().ending=="final_chart","Final chart failed to persist")
	var f:=FileAccess.open(here,FileAccess.WRITE)
	f.store_string("partial")
	f.close()
	check(v.resume_game() and v.s.skipper=="ines","Could not recover previous checkpoint")
	# Sail the alternate story branch from departure. A retired race entry still reaches the same sea.
	motor_route=false
	v.new_game("kit")
	action("gps_cover")
	action("break_seal")
	check(v.s.retired and v.status().gps,"Opening sealed receiver did not retire the race entry")
	while v.s.day<59:
		if not _day(): break
	check(v.s.event_seen.has("paddle_taken") and not v.s.prop_lost,"Waiting in the calm did not lead to the vane-paddle branch")
	check(not v.s.diverted and not v.s.tomas_log,"Continuing to race forced boarding")
	for stem in [here,choice_save]:
		for suffix in ["",".new",".bak"]:
			if FileAccess.file_exists(stem+suffix): DirAccess.remove_absolute(stem+suffix)
	v.free()
	if failures.is_empty(): print("Two passages, both home-port choices, daily watch decisions and save recovery passed (",actions_taken," actions).")
	quit(0 if failures.is_empty() else 1)

func check_navigation() -> void:
	var original:Dictionary=v.s
	v.s=original.duplicate(true)
	var heading:float=v._bearing()
	v.s.wind_knots=11.
	v.s.wind_dir=fposmod(heading+90.,360.)
	v.s.trim=v._ideal_trim()
	var skipped_speed:float=v._polar()
	check(skipped_speed>4.6 and skipped_speed<5.6,"The skipped-watch estimate should match an 11-knot beam reach.")
	v._sail(1.,{"heading":heading,"speed_knots":5.,"track_heading":heading+8.,"track_speed_knots":5.05})
	check(is_equal_approx(v.s.nm,5.) and v.s.cross>.65,"Leeway should move the true track without changing the forward speed log.")
	v.s.along = Voyage.SeaBook.leg_length(Voyage.SeaBook.ROUTE[0], Voyage.SeaBook.ROUTE[1]) - 1.0
	var first_leg: float = v._bearing()
	var selected_course := fposmod(first_leg + 7.0, 360.0)
	v.set_helm(0.45, selected_course, true)
	v._sail(1.0, {"heading":selected_course, "speed_knots":5.0})
	check(not is_equal_approx(first_leg, v._bearing()) and is_equal_approx(v.s.course, selected_course), "Crossing a chart waypoint changes the suggested route but preserves the vane course")
	v.s=original

func check_departure_marks() -> void:
	check(v.s.departure_stage == 0 and v.s.departure_position == [0.0, 0.0], "Each skipper casts off in sight of both marks")
	var original: Dictionary = v.s.duplicate(true)
	var inner := Voyage.DepartureMarks.anchor(0)
	var outer := Voyage.DepartureMarks.anchor(1)
	var course := inner.normalized()
	var outer_leg := inner.direction_to(outer)
	v.observe_departure(inner - course * 12.0)
	check(v.s.departure_stage == 0, "Approaching the inner mark does not count as passing it")
	v.observe_departure(inner + course * 2.0)
	check(v.s.departure_stage == 1, "Passing abeam of the inner mark is recorded")
	check(v.resume_game() and v.s.departure_stage == 1, "Resuming between the marks keeps the first pass")
	v.observe_departure(outer - outer_leg * 7.0)
	v.observe_departure(outer + outer_leg * 2.0)
	check(v.s.departure_stage == 2 and v.s.journal.size() == original.journal.size() + 1, "The second mark records the completed departure")
	v.observe_departure(outer + outer_leg * 3.0)
	check(v.s.journal.size() == original.journal.size() + 1, "Lingering at a buoy cannot log it twice")
	v.s = original
	v.save_game()

func check_overnight_sailing() -> void:
	var original: Dictionary = v.s.duplicate(true)
	v.s.hour = 23.0 + 59.0 / 60
	v.s.phase = 6
	v.s.event_due = ""
	var heading: float = v.s.course
	v.set_helm(0.4, heading, true)
	v.watch(120, {"heading":heading, "speed_knots":5})
	check(v.s.day == int(original.day) + 1 and is_equal_approx(v.s.hour, 1.0 / 60), "Sailing on deck through midnight advances the calendar without sleeping")
	check(is_equal_approx(v.s.nm, 5.0 / 30) and v.s.vane and is_equal_approx(v.s.trim, 0.4), "Midnight keeps the yacht moving under its own settings")
	action("fast_forward")
	check(is_equal_approx(v.s.hour, 6.0), "After midnight, the next watch is dawn")
	v.s = original.duplicate(true)
	v.s.event_due = "far_light"
	v.s.event_hour = 10.75
	action("sail_to_dawn")
	check(is_equal_approx(v.s.hour, 10.75) and v.s.event == "far_light", "Long advances stop at a sighting between watches")
	v.s = original.duplicate(true)
	v.s.event_due = ""
	action("sail_to_dawn")
	check(v.s.day == int(original.day) + 1 and is_equal_approx(v.s.hour, 6.0), "A quiet long watch reaches tomorrow's dawn without chores or sleep")
	v.s = original
	v._reset_timers()
	v.save_game()

func check_deck_risk() -> void:
	v.s.erase("deck_risk")
	check(v.save_game() and v.resume_game() and v.s.deck_risk.is_empty(),"A save from before deck rounds still opens with sound fittings")
	var original:Dictionary=v.s.duplicate(true)
	v.s.day=3
	v.s.wind_knots=13.0
	v.s.wear=0.0
	for candidate in range(120):
		v.s.seed=candidate
		if v._random(81,100)>=10 and v._random(90,100)<35:break
	v._deal_maintenance()
	check(v.s.problems.is_empty(),"An ordinary watch with sound gear stays clear")
	v.s.deck_risk.halyard=35.
	v._deal_maintenance()
	check(v.s.problems==["halyard"] and v.s.breakdown=="halyard","Neglected halyard can fail on the same watch before a routine breakdown")
	v.s=original

func _day() -> bool:
	var day:int=v.s.day
	var guard := 0
	while v.s.day==day and v.s.ending=="" and guard<24:
		guard+=1
		var lead:String=v.status().story
		match lead:
			"search": action("divert" if motor_route else "racing")
			"ghost": action("board")
			"yves": action("press")
			"discrepancy":
				verified["moved_overnight"]=v.s.dr_error
				action("rework")
			"mirror": action("circle")
			"turn":
				if day==74: action("sail_on")
			"ines_beacon": action("copy_beacon")
			"ines_list": action("copy_home")
		if v.s.ending!="": return true
		match int(v.s.phase):
			0:
				if v.s.day==19 and v.s.engine: action("engine_off")
				if not v.s.worked.has("check"): action("check")
			1:
				if day==18 and v.s.skipper=="kit" and not v.s.worked.has("calm"):
					check(v.s.event=="wrong_calm","First calm missed the morning helm")
					action("motor_calm" if motor_route else "wait_calm")
				action("balance")
			2:
				if not v.s.today_fix: action("reckon" if v.s.weather=="Sea fog" else ("afternoon" if v.s.hour > 12.35 else "sight"))
			3:
				if not v.s.problems.is_empty(): action("spare" if v.s.spares>0 and day%2==0 else "bodge")
				elif not v.s.worked.has("rounds"): action("rounds")
			4:
				if v.s.worked.has("reply"):
					action("fast_forward")
					continue
				action("tune")
				if day==1:
					var n:int=v.s.marks.size()
					check(v.plot_boat("Corrie",49.4,-8.3),"No manual fleet plotting")
					check(v.plot_boat("Corrie",49.25,-8.4) and v.s.marks.size()==n+1,"Correction duplicated hand mark")
					check(not v.plot_boat("Pétrel",50.0,-5.5) and not v.plot_boat("Corrie",100,0),"Invalid chart mark accepted")
				action("plot")
				if day==1:
					var cross:Dictionary=v.s.marks[int(v.s.plots_today.Corrie)]
					check(cross.lat==49.25 and cross.lon==-8.4 and not v.plot_boat("Corrie",49,-9),"Assisted plotting overwrote the hand mark")
				action("silent" if v.s.radio_key=="" else "help")
			5:
				if not v.s.worked.has("log"): action("log_personal")
			6: action("nap")
		if v.s.day == day and v.s.ending == "": action("fast_forward")
	check(guard<24,"Daily loop stalled on day "+str(day))
	return guard<24
