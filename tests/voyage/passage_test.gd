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
	var t:float=v.s.hour
	v.set_busy(true)
	v.watch(1.0)
	check(is_equal_approx(v.s.hour,t),"Watch changed while handling rope")
	v.set_busy(false)
	v.watch(1.0,{"heading":v.s.course,"speed_knots":4})
	check(v.s.hour>t and v.s.nm>0,"Live sailing did not move the ship")
	action("check")
	action("trim")
	action("vane")
	check(v.status().can_fast_forward,"Balanced watch cannot advance")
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
	v.s=original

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
				action("check")
			1:
				if day==18 and v.s.skipper=="kit":
					check(v.s.event=="wrong_calm","First calm missed the morning helm")
					action("motor_calm" if motor_route else "wait_calm")
				action("balance")
			2: action("reckon" if v.s.weather=="Sea fog" else "sight")
			3:
				if not v.s.problems.is_empty(): action("spare" if v.s.spares>0 and day%2==0 else "bodge")
				else: action("rounds")
			4:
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
			5: action("log_personal")
			6: action("nap")
	check(guard<24,"Daily loop stalled on day "+str(day))
	return guard<24
