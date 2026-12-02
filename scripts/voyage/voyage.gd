extends Node

signal changed
signal saving

const SeaBook = preload("res://scripts/voyage/almanac.gd")
const Sights = preload("res://scripts/voyage/sights.gd")
const PHASE_HOURS := [6.0, 8.0, 12.0, 15.0, 18.0, 20.5, 22.0]
const STATIONS := ["helm","helm","chart","deck","radio","log","bunk"]
const OBJECTIVES := ["Morning glass","Sails and self-steering","Noon sight","Working gear","Fleet radio schedule","Evening log","Night watches"]
const TIPS := [
	"At the helm, read the horizon and the barometer. The glass tells you whether weather is building.",
	"The sheet is the rope that sets the sail's angle. Trim until the cloth fills, then let the wind vane steer.",
	"A sextant measures the sun's height. Bring its lower edge down to the horizon, then pencil the fix.",
	"Look for loose stitches and fuzzy ropes before they part. A quiet deck is a good time to make water or warm up.",
	"Tune to the evening schedule. Moira reads the fleet list. You decide what travels back over the air.",
	"Choose one thing worth keeping. Your route and the day's figures go in with it.",
	"The vane can hold the course through twenty-minute naps. Heaving-to slows the boat and buys a longer rest."
]
const WATCH_NAMES := ["Dawn watch","Morning watch","Noon sight","Afternoon watch","Fleet schedule","Evening log","Night watch"]
const DepartureMarks := preload("res://scripts/sea/departure_marks.gd")
const BOAT_HOOK_REACH := 3.0
const ROUND_PARTS := {"gland":"shaft seal","halyard":"halyard","headstay":"bow shackle"}
var save_path := "user://slack_water_v1.json"
var s:Dictionary = {}
var archive:Dictionary = {}
var float_rail_distance:=INF
var busy := false
var handling_load := false
var pending_hours := 0.0
var checkpoint_seconds := 0.0
var notify_seconds := 0.0
var _fleet_cache:Array = []
var _fleet_key := ""

func _ready() -> void:
	_read_archive()

func has_save() -> bool:
	var payload := _read_payload()
	return not payload.get("voyage",{}).is_empty()

func ines_unlocked() -> bool:
	_read_archive()
	return bool(archive.get("unlocked",false))

func new_game(skipper:String="kit") -> bool:
	if skipper not in ["kit","ines"]:
		return false
	_read_archive()
	if skipper=="ines" and not archive.get("unlocked",false):
		return false
	var day := 10 if skipper=="ines" else 1
	s = {
		"version":1,"skipper":skipper,"boat":"Pétrel" if skipper=="ines" else "Meridian",
		"day":day,"hour":6.0,"phase":0,"weather":"","region_i":0,"wind_knots":13.0,"wind_dir":280.0,
		"course":223.0,"trim":0.52,"reef":false,"vane":false,"sheet_to_tiller":false,"engine":false,"motored":false,
		"fuel":160.0,"rest":88.0,"warmth":83.0,"stores":92.0,"wear":6.0,"spares":12,"battery":93.0,
		"departure_stage":0,"departure_position":[0.0,0.0],
		"pace":"steady","nm":0.0,"run":0.0,"along":0.0,"cross":0.0,"leeway":0.0,"dr_error":1.1,"sight_error":1.0,
		"true_lat":50.15,"true_lon":-5.05,"dr_lat":50.15,"dr_lon":-5.05,"fix_lat":50.15,"fix_lon":-5.05,
		"track":[{"day":day,"lat":50.15,"lon":-5.05,"kind":"departure"}],"marks":[],"journal":[],"notebook":[],
		"worked":{},"cooldown":{},"problems":[],"breakdown":"","bodges":[],"sail_factor":1.0,"steering_factor":1.0,
		"leak_rate":0.0,"battery_factor":1.0,"dismasted":false,"repair_marks":{},"deck_risk":{},"seed":randi_range(100,99999999),
		"encounter":"","event":"","lights":false,"event_end":0.0,"event_seen":[],"lead_queue":[],"lights_waiting":false,
		"diverted":false,"prop_lost":false,"vane_lost":false,"retired":false,"ending":"","choice":"",
		"float_dropped":false,"float_day":0,"float_back":false,"tomas_log":false,"trust":{},"fleet_delay":{},
		"last_speed":0.0,"balanced":false,"radio_key":"","family":"","radio_msg":"","radio_reply":"",
		"broadcast_fleet":[],"plots_today":{},"log_note":"","last_message":"","last_fix_day":day,"today_fix":false,"fatigue":"",
		"pressure_history":[],"report_history":[],"event_hour":12.0,"event_due":"","last_workday":-2,
		"night_mode":"nap","target_fix":{},"day_run":0.0,"fix_quality":1.0,"sight_working":{},"morning_working":{}
	}
	_reset_timers()
	_deal_day()
	s.course = _bearing()
	save_game()
	changed.emit()
	return true

func resume_game() -> bool:
	var data := _read_payload()
	if data.get("voyage",{}).is_empty():
		return false
	s = data.voyage
	for key in ["broadcast_fleet","report_history"]: if not s.has(key): s[key]=[]
	for key in ["plots_today","target_fix","sight_working","morning_working","deck_risk"]: if not s.has(key): s[key]={}
	# JSON has a single numeric type. Restore discrete fields before using calendar modulo or indices.
	for field in ["day","phase","region_i","spares","seed","last_fix_day","float_day","last_workday"]:
		s[field]=int(s[field])
	# Recover the charted origin for logs that retired the marks at 350 m.
	if not s.has("departure_stage"): s.departure_stage=0
	if not s.has("departure_position"): s.departure_position=[]
	if s.departure_position.is_empty() and s.day==(10 if s.skipper=="ines" else 1):
		var from_port:=DepartureMarks.from_falmouth(s.true_lat,s.true_lon)
		s.departure_position=[from_port.x,from_port.y]
	archive = data.get("archive",{})
	_reset_timers()
	changed.emit()
	return true

func _reset_timers() -> void:
	float_rail_distance=INF
	busy=false
	pending_hours=0.0
	checkpoint_seconds=0.0
	notify_seconds=0.0
	_fleet_key=""

func save_game() -> bool:
	if s.is_empty():
		return false
	saving.emit()
	var temporary := save_path+".new"
	var f := FileAccess.open(temporary,FileAccess.WRITE)
	if f==null:
		return false
	f.store_string(JSON.stringify({"schema":1,"voyage":s,"archive":archive}))
	f.flush()
	var ok := f.get_error()==OK
	f.close()
	if not ok:
		return false
	var target := ProjectSettings.globalize_path(save_path)
	var bak := target+".bak"
	if FileAccess.file_exists(save_path) and not _load_file(save_path).is_empty():
		if DirAccess.copy_absolute(target,bak)!=OK:
			return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),target)==OK

func _load_file(path:String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var decoder := JSON.new()
	if decoder.parse(FileAccess.get_file_as_string(path))!=OK: return {}
	var parsed = decoder.data
	if parsed is Dictionary and parsed.get("schema")==1 and parsed.get("voyage") is Dictionary:
		var state:Dictionary=parsed.voyage
		if state.has("skipper") and state.has("worked") and state.has("lead_queue"):
			return parsed
	return {}

func _read_payload() -> Dictionary:
	var main := _load_file(save_path)
	if main.is_empty():
		main=_load_file(save_path+".bak")
	if main.is_empty():
		main=_load_file(save_path+".new")
	return main

func _read_archive() -> void:
	if archive.is_empty():
		archive=_read_payload().get("archive",{})

func _notification(what:int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_WINDOW_FOCUS_OUT] and not s.is_empty():
		save_game()

func _roll(salt:int) -> int:
	return posmod(int(s.seed)+int(s.day)*1103515245+salt*2654435761+int(s.day)*salt*7919,2147483647)

func _random(salt:int, count:int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed=_roll(salt)
	return rng.randi_range(0,count-1)

func _bearing() -> float:
	return SeaBook.position_at(s.along).bearing

func _region_i() -> int:
	# The water under this boat determines the weather, even when its skipper falls behind.
	var p := {"lat":s.true_lat,"lon":s.true_lon}
	if p.lat>33: return 0
	if p.lat>15: return 1
	if p.lat> -7: return 2
	if p.lat> -37: return 3
	if p.lon<39: return 4
	return 5

func _deal_day() -> void:
	s.phase=0
	if s.get("sheet_to_tiller",false):
		# A sheet-to-tiller setup is balanced for yesterday's wind angle.
		s.vane=false
		s.sheet_to_tiller=false
	s.worked={}
	s.radio_reply=""
	s.broadcast_fleet=[]
	s.plots_today={}
	s.radio_msg=""
	s.today_fix=false
	s.morning_working={}
	s.balanced=bool(s.vane)
	s.run=0.0
	s.encounter=""
	s.sighting={}
	s.light_sighting={}
	s.event=""
	s.event_due=""
	s.lights=false
	s.fatigue=""
	s.event_hour=9.0+_random(43,8)
	s.region_i=_region_i()
	var patterns:Array=SeaBook.PATTERNS[int(s.region_i)]
	var weather:String=patterns[_random(12,patterns.size())]
	if weather==s.weather and patterns.size()>1:
		weather=patterns[(patterns.find(weather)+1+_random(77,patterns.size()-1))%patterns.size()]
	if int(s.day)==(10 if s.skipper=="ines" else 1): weather="Fair passage"
	s.weather=weather
	s.pressure_history.append({"day":s.day,"pressure":float(SeaBook.WEATHER[weather][1]),"hpa":float(SeaBook.WEATHER[weather][1])})
	s.wind_knots=float(SeaBook.WEATHER[weather][0])+_random(13,3)-1
	# Most of the race is a reach. The high occasionally makes the skipper choose a new tack.
	var side := -1.0 if _random(14,3)==0 else 1.0
	var wind_angle:=125+_random(33,36) if weather.begins_with("Following") else 65+_random(33,86)
	s.wind_dir=fposmod(_bearing()+side*wind_angle,360.0)
	if int(s.day) in [1,10] and s.along==0.0:
		s.wind_dir=310.0
	s.balanced=s.vane and absf(s.trim-_ideal_trim())<=0.24 and (s.wind_knots<23 or s.reef)
	_deal_encounter()
	_deal_maintenance()
	_deal_story()
	_deal_radio()
	if s.rest<30.0:
		s.fatigue=["Someone seems to be steering, just for a blink.","You hear your name in the water under the counter.","A light resolves into a star when you look straight at it."][_random(84,3)]

func _deal_encounter() -> void:
	if _random(23,100)>=58: return
	var pool:Array=SeaBook.ENCOUNTER_POOLS[int(s.region_i)].duplicate()
	var start := _random(26,pool.size())
	for i in range(pool.size()):
		var id:String=pool[(start+i)%pool.size()]
		if int(s.day)-int(s.cooldown.get(id,-20))>=7:
			s.encounter=id
			s.cooldown[id]=s.day
			break

func _deal_maintenance() -> void:
	if (s.skipper=="kit" and int(s.day)==58) or not s.problems.is_empty() or int(s.day)-int(s.last_workday)<3: return
	if int(s.day)<3: return
	var part_index:=0
	for part:String in ROUND_PARTS:
		var risk:=float(s.deck_risk.get(part,0.))
		var stress:=1.35 if s.wind_knots>24. and not s.reef else 1.
		if risk>0. and _random(89+part_index,100)<risk*stress and int(s.day)-int(s.cooldown.get(part,-40))>=16:
			_add_breakdown(part)
			return
		part_index+=1
	var odds := 10+int(s.wear*0.40)+(9 if s.wind_knots>24 else 0)+(12 if s.get("pace","steady")=="press" else 0)
	if _random(81,100)>=odds: return
	var pool := ["seam","halyard","gland","sextant","clock","charge","paddle"]
	if s.wind_knots>22: pool.append_array(["rudder","tiller"])
	if s.wind_knots>27 and s.wear>66 and not s.dismasted: pool.append("mast")
	for i in range(pool.size()):
		var id:String=pool[(_random(74,pool.size())+i)%pool.size()]
		if int(s.day)-int(s.cooldown.get(id,-40))<16: continue
		_add_breakdown(id)
		break

func _add_breakdown(id:String) -> void:
	if s.problems.has(id): return
	s.problems.append(id)
	s.breakdown=s.problems.front()
	s.last_workday=s.day
	s.cooldown[id]=s.day
	s.deck_risk.erase(id)

func _lead(id:String) -> void:
	if not s.lead_queue.has(id): s.lead_queue.append(id)

func _deal_story() -> void:
	var day := int(s.day)
	if s.skipper=="kit":
		var set_events := {15:"far_light",18:"wrong_calm",24:"far_light",30:"pacing_lights",31:"moved_overnight",36:"compass_swing",40:"radio_pulse",44:"compass_swing",50:"held_level",55:"vane_holds",58:"fitting",61:"flat_ring",66:"pacing_lights",70:"held_level"}
		s.event_due=set_events.get(day,"")
		if day==31: s.event_hour=6.0
		if day==18: s.event_hour=8.0
		if day==47: _lead("search")
		if s.diverted and day>=52 and not s.event_seen.has("golondrina"): _lead("ghost")
		if day==38: _lead("yves")
		if day>=74 and s.true_lat<=-40.0 and s.true_lon>=20.0: s.lights_waiting=true
		if s.get("lights_waiting",false):
			s.event_due="pacing_lights"
			s.event_hour=18.0
			_lead("turn")
		if s.float_dropped and not s.float_back and day>=int(s.float_day)+9 and day>=50 and s.event_due=="":
			s.event_due="float_returned"
	else:
		if day in [32,54,67]: s.event_due="flat_ring"
		if day==56: _lead("ines_beacon")
		if day==63: s.event_due="float_returned"
		if day==80: _lead("ines_list")
		if day>=81:
			s.event_due="sky_ring"
			s.event_hour=18.0
	if s.event_due!="": s.encounter=""

func _trigger_event(override_id: String="") -> void:
	var id:String=s.event_due if override_id.is_empty() else override_id
	if id=="": return
	if s.event_due==id: s.event_due=""
	if id=="fitting":
		id="prop_taken" if s.motored else "paddle_taken"
	if id=="prop_taken":
		s.engine=false
		s.prop_lost=true
	elif id=="paddle_taken":
		s.vane=false
		s.vane_lost=true
		if not s.problems.has("paddle"): s.problems.push_front("paddle")
		s.breakdown=s.problems[0]
	if id=="moved_overnight":
		s.along+=40.0
		var p:=_travel(s.true_lat,s.true_lon,s.course,40.0)
		s.true_lat=p[0]
		s.true_lon=p[1]
		s.target_fix={"day":s.day,"hour":6.0,"true_lat":s.true_lat,"true_lon":s.true_lon,"lat":s.true_lat,"lon":s.true_lon,"dr_lat":s.dr_lat,"dr_lon":s.dr_lon}
		s.dr_error+=40.0
		_lead("discrepancy")
	if id=="float_returned":
		s.float_back=true
		if s.encounter=="float":
			s.encounter=""
			s.sighting={}
	if id=="pacing_lights" and s.day==66: _lead("mirror")
	s.event=id
	s.lights=id not in ["moved_overnight","float_returned","prop_taken","paddle_taken"]
	s.event_end=minf(24.0,s.hour+(4.5 if s.day>=66 else 2.0))
	if not s.event_seen.has(id):
		s.event_seen.append(id)
		var info:Array=SeaBook.EVENTS[id]
		var record:String=info[1]+" "+info[2]
		if id=="moved_overnight": record="The clock ran for twenty minutes. The morning sight is forty miles ahead of the running plot."
		s.notebook.append({"day":s.day,"title":info[0],"text":record,"lat":s.dr_lat,"lon":s.dr_lon,"kind":id})
	if s.skipper=="ines" and id=="sky_ring":
		s.ending="last_calm"
		_lead("ines_end")

func debug_apply(category:String,id:String) -> bool:
	if s.is_empty() or s.ending!="": return false
	match category:
		"weather":
			if not SeaBook.WEATHER.has(id):return false
			s.weather=id
			s.wind_knots=float(SeaBook.WEATHER[id][0])
			s.pressure_history.append({"day":s.day,"pressure":float(SeaBook.WEATHER[id][1]),"hpa":float(SeaBook.WEATHER[id][1])})
		"event":
			if id=="clear":
				s.event=""
				s.lights=false
			elif SeaBook.EVENTS.has(id):
				_trigger_event(id)
			else:return false
		"encounter":
			if id!="clear" and not SeaBook.ENCOUNTERS.has(id):return false
			s.encounter="" if id=="clear" else id
			s.sighting={}
		"breakdown":
			if not SeaBook.REPAIRS.has(id):return false
			_add_breakdown(id)
		"wind":
			if not id.is_valid_int():return false
			s.wind_dir=fposmod(float(s.get("heading",s.course))+float(id),360.)
		_:return false
	set_helm(s.trim,s.course,s.vane)
	save_game()
	changed.emit()
	return true

func _deal_radio() -> void:
	s.family=""
	if s.skipper=="kit" and int(s.day)%7==0:
		s.family=SeaBook.HOME[(int(s.day/7)-1)%SeaBook.HOME.size()]
	var keys:Array=SeaBook.RADIO.keys()
	if s.day>=47: keys.erase("Golondrina")
	if s.day<12: keys.erase("Skarv")
	s.radio_key=keys[_random(21,keys.size())]
	if int(s.day)%6==0 and s.day>=12: s.radio_key="Skarv"
	var beats:Dictionary=SeaBook.RADIO_BEATS
	if s.skipper=="ines" and s.day in [10,80]:
		s.radio_msg="Moira · Race HQ: Pétrel, Falmouth. Nine days astern of the fleet. Safe passage, Inès." if s.day==10 else "Moira · Race HQ: Meridian, Falmouth. I am reading what the beacon says."
	elif beats.has(int(s.day)):
		var line:Array=beats[int(s.day)]
		var callers:Dictionary={6:"Hayate",12:"Skarv",18:"Narragansett",24:"Second Mortgage",38:"Maestral",44:"Golondrina",58:"Narragansett",66:"Corrie"}
		s.radio_key=callers.get(int(s.day),"")
		s.radio_msg="%s: %s" % [line[0],line[1]]
	elif (s.region_i>=5 or s.battery<18) and _random(36,3)==1:
		s.radio_key=""
		s.radio_msg="Moira · Race HQ: Fleet list to follow … [the signal needle falls to zero]."
	else:
		var name_key:String=s.radio_key
		var bank:Array=SeaBook.RADIO[name_key]
		var line:Array=bank[_random(51,bank.size())]
		var speaker := name_key
		for row in SeaBook.FLEET:
			if row[1]==name_key: speaker="%s · %s" % [str(row[0]).split(" ")[0],name_key]
		var trust:=int(s.trust.get(name_key,0))
		if trust<=-2: s.radio_msg="%s: Position copied. I'll work my own weather tonight."%speaker
		elif trust>=2: s.radio_msg="%s: Saved this for you. The pressure to windward is %d. %s"%[speaker,int(SeaBook.WEATHER[s.weather][1])-3,line[0]]
		else: s.radio_msg="%s: %s %s"%[speaker,line[0],line[1]]

func set_helm(sheet:float, course:float, vane:bool) -> void:
	if s.is_empty() or s.ending!="": return
	s.trim=clampf(sheet,0.0,1.0)
	s.course=fposmod(course,360.0)
	s.vane=vane and (not s.vane_lost or s.get("sheet_to_tiller",false))
	if not s.vane: s.sheet_to_tiller=false
	s.balanced=s.vane and absf(s.trim-_ideal_trim())<=0.24 and (s.wind_knots<23 or s.reef)

func set_busy(value:bool) -> void:
	busy=value

func _ideal_trim() -> float:
	var angle := absf(rad_to_deg(angle_difference(deg_to_rad(s.wind_dir),deg_to_rad(s.course))))
	return clampf((angle-30.0)/160.0,0.12,0.94)

func _polar() -> float:
	if s.engine and not s.prop_lost and s.fuel>0.0: return 5.2
	var angle := absf(rad_to_deg(angle_difference(deg_to_rad(s.wind_dir),deg_to_rad(s.course))))
	# Match the live speed envelope when a watch is skipped. The penalty for
	# running dead downwind shrinks once the sails have more wind than they need.
	var breeze:=maxf(0.,s.wind_knots)
	var running_loss:=lerpf(.24,.03,smoothstep(12.,30.,breeze))
	var reach:=smoothstep(18.,60.,angle)*(1.-running_loss*smoothstep(110.,180.,angle))
	var top_speed:=7.4 if s.get("boat","Meridian")=="Pétrel" else 7.3
	var power:=top_speed*(1.-exp(-pow(breeze/9.4,1.7)))
	var tune := maxf(0.37,1.0-0.86*absf(s.trim-_ideal_trim()))
	var reef_factor:=lerpf(.85,1.,smoothstep(14.,25.,breeze)) if s.reef else 1.
	return power*reach*tune*reef_factor*_sail_area()*(0.87+0.13*_steer_gain())

func _sail_area() -> float:
	var damage:float=0.58 if s.problems.has("mast") else 0.82 if s.problems.has("seam") or s.problems.has("halyard") or s.problems.has("headstay") else 1.0
	var pace_factor:=1.07 if s.get("pace","steady")=="press" else 0.88 if s.get("pace","steady")=="easy" else 1.0
	return float(s.sail_factor)*damage*pace_factor

func _steer_gain() -> float:
	var damage:float=0.65 if s.problems.has("rudder") or s.problems.has("tiller") else 0.8 if s.problems.has("paddle") else 1.0
	return float(s.steering_factor)*damage

func watch(seconds:float, telemetry:Dictionary={}) -> void:
	if s.is_empty() or seconds<=0.0 or s.ending!="": return
	checkpoint_seconds+=seconds
	notify_seconds+=seconds
	if not busy:
		# The log and the water under the hull share a real-time clock.
		pending_hours+=seconds/3600.0
		if pending_hours>=1.0/3600.0:
			_advance(pending_hours,telemetry,false)
			pending_hours=0.0
	if notify_seconds>=2.0:
		notify_seconds=0.0
		changed.emit()
	if checkpoint_seconds>=16.0:
		checkpoint_seconds=0.0
		save_game()

func _travel(lat:float,lon:float,heading:float,nm:float) -> PackedFloat64Array:
	var angular:=deg_to_rad(nm/60.0)
	var course:=deg_to_rad(heading)
	var phi:=deg_to_rad(lat)
	var next_phi:=asin(clampf(sin(phi)*cos(angular)+cos(phi)*sin(angular)*cos(course),-1,1))
	var dlon:=atan2(sin(course)*sin(angular)*cos(phi),cos(angular)-sin(phi)*sin(next_phi))
	return PackedFloat64Array([rad_to_deg(next_phi),wrapf(lon+rad_to_deg(dlon),-180,180)])

func _sail(hours:float,telemetry:Dictionary) -> void:
	if hours<=0.0: return
	# Switch propulsion at the moment the tank empties, even across a long watch skip.
	if s.engine and s.fuel>0.00001 and s.fuel<2.3*hours-0.00001:
		var powered_hours:float=s.fuel/2.3
		_sail(powered_hours,telemetry)
		s.engine=false
		s.fuel=0.0
		_sail(hours-powered_hours,{})
		return
	var speed := _polar()
	var heading := float(s.course)
	var track_speed:=speed
	var track_heading:=heading
	if not telemetry.is_empty():
		speed=clampf(float(telemetry.get("speed_knots",speed)),0.0,15.0)
		heading=float(telemetry.get("heading",heading))
		track_speed=clampf(float(telemetry.get("track_speed_knots",speed)),0.0,15.0)
		track_heading=float(telemetry.get("track_heading",heading))
	if s.event in ["wrong_calm","held_level","sky_ring"] and not s.engine:
		speed*=0.18
		track_speed*=0.18
	if s.engine:
		s.fuel=maxf(0.0,s.fuel-2.3*hours)
		if s.fuel<=0: s.engine=false
	var miles := speed*hours
	var track_miles:=track_speed*hours
	s.last_speed=speed
	s.nm+=miles
	s.run+=miles
	var old_bearing := _bearing()
	var turn := deg_to_rad(track_heading-old_bearing)
	s.along=maxf(0.0,s.along+track_miles*cos(turn))
	s.cross+=track_miles*sin(turn)
	# Tidal set and steering scatter accumulate outside the dead-reckoning calculation.
	s.leeway+=hours*(0.19 if _roll(7)%2==0 else -0.17)
	s.dr_error+=hours*(0.11+(1.0-s.steering_factor)*0.2)
	var sailed:=_travel(s.true_lat,s.true_lon,track_heading,track_miles)
	var drift:=_travel(sailed[0],sailed[1],old_bearing+90.0 if _roll(7)%2==0 else old_bearing-90.0,hours*0.18)
	s.true_lat=drift[0]
	s.true_lon=drift[1]
	var estimated:=_travel(s.dr_lat,s.dr_lon,heading,miles)
	s.dr_lat=estimated[0]
	s.dr_lon=estimated[1]
	var exertion := 0.45 if s.vane else 0.78
	if s.stores<20.0: exertion+=0.27
	if s.warmth<24.0: exertion+=0.18
	s.rest=clampf(s.rest-hours*exertion,0.0,100.0)
	s.warmth=clampf(s.warmth-hours*(0.64 if s.region_i>=4 else 0.21),0.0,100.0)
	s.stores=clampf(s.stores-0.062*hours,0.0,100.0)
	var usage := 0.52 if s.wind_knots>22 and not s.reef else 0.13
	if s.get("pace","steady")=="press": usage+=0.30
	if s.get("pace","steady")=="easy": usage*=0.54
	s.wear=clampf(s.wear+hours*usage+s.leak_rate*hours*0.1,0.0,100.0)
	s.battery=clampf(s.battery+hours*0.16*s.battery_factor,0.0,100.0)

func _advance(hours:float,telemetry:Dictionary={},keep_watch:bool=false) -> void:
	while hours>0.0 and s.ending=="":
		var to_midnight := 24.0-float(s.hour)
		var step := minf(hours,to_midnight)
		if s.event_due!="" and s.event_hour>s.hour+0.00001:
			step=minf(step,s.event_hour-s.hour)
		if s.event!="" and s.event_end>s.hour+0.00001:
			step=minf(step,s.event_end-s.hour)
		_sail(step,telemetry)
		s.hour+=step
		hours-=step
		if s.event!="" and s.hour>=s.event_end:
			s.event=""
			s.lights=false
		if not handling_load and s.event_due!="" and s.hour>=s.event_hour:
			_trigger_event()
		if s.hour>=24.0:
			if s.ending!="": break
			_finish_day()
		elif not keep_watch:
			while int(s.phase)<6 and s.hour>=float(PHASE_HOURS[int(s.phase)+1]):
				s.phase+=1
	if s.rest<1.0:
		s.rest=14.0
		s.fatigue="The timer pulls you out of a doze. The boat stayed on the course you left her."

func _finish_day() -> void:
	if not s.today_fix:
		s.track.append({"day":s.day,"lat":s.dr_lat,"lon":s.dr_lon,"kind":"dr"})
	if not s.worked.has("log"):
		s.journal.append({"day":s.day,"text":"Day’s run, %.1f nautical miles by the speed log."%s.run})
	if SeaBook.RADIO_BEATS.has(int(s.day)) or (s.skipper=="ines" and int(s.day)==80):
		s.report_history.append({"day":s.day,"text":s.radio_msg,"copied":s.worked.has("tune")})
	s.departure_position=[]
	s.day_run=s.run
	s.day+=1
	s.hour=0.0
	_deal_day()
	_fleet_key=""

func observe_departure(position:Vector2) -> String:
	if s.departure_position.is_empty(): return ""
	var previous:=Vector2(s.departure_position[0],s.departure_position[1])
	s.departure_position=[position.x,position.y]
	if position.length()>DepartureMarks.PILOTAGE_RANGE:
		return ""
	var stage:=int(s.departure_stage)
	if stage>=DepartureMarks.OFFSETS.size(): return ""
	var mark:=DepartureMarks.anchor(stage)
	var leg_start:=DepartureMarks.anchor(stage-1) if stage>0 else Vector2.ZERO
	var inbound:=leg_start.direction_to(mark)
	var before:=(previous-mark).dot(inbound)
	var after:=(position-mark).dot(inbound)
	if before>=0. or after<0.: return ""
	var crossing:=previous.lerp(position,-before/(after-before))
	if crossing.distance_to(mark)>DepartureMarks.PASS_RADIUS: return ""
	s.departure_stage=stage+1
	var note:="Inner mark abeam. Alter course for the outer mark."
	if stage==DepartureMarks.OFFSETS.size()-1:
		note="Outer mark abeam. Falmouth falls astern."
		s.journal.append({"day":s.day,"text":note})
	save_game()
	return note

func next_watch_hour() -> float:
	if s.hour<6.: return 6.
	for boundary:float in PHASE_HOURS:
		if boundary>s.hour: return boundary
	return 24.

func _stand_watch(until_dawn:bool) -> String:
	var target:=30.0 if until_dawn else next_watch_hour()
	var miles_before:float=s.nm
	var problems_before:int=s.problems.size()
	var leads_before:int=s.lead_queue.size()
	var remaining:float=target-s.hour
	while remaining>0.0 and s.ending=="":
		var step:=minf(remaining,24.0-s.hour)
		var due:bool=s.event_due!="" and s.event_hour>=s.hour and s.event_hour<=s.hour+step
		if due: step=s.event_hour-s.hour
		_advance(step)
		remaining-=step
		if due or s.problems.size()>problems_before or s.lead_queue.size()>leads_before: break
	var report:="Day %d, %02d:%02d. Sailed %.1f nm."%[s.day,int(s.hour),int(fposmod(s.hour,1.0)*60),s.nm-miles_before]
	if s.problems.size()>problems_before:
		report+=" "+str(SeaBook.REPAIRS[s.problems.back()][0])+"."
	if s.lead_queue.size()>leads_before:
		report+=" "+_lead_title(s.lead_queue.back())+"."
	return report

func _night(long_sleep:bool) -> void:
	var old_day:int=s.day
	var start_hour:float=s.hour
	var hours := (6.0 if start_hour<6.0 else 30.0)-start_hour
	if long_sleep:
		var held_vane:bool=s.vane
		var held_engine:bool=s.engine
		s.vane=false
		s.engine=false
		_advance(hours,{"speed_knots":0.8,"heading":s.course},true)
		s.vane=held_vane
		s.engine=held_engine and not s.prop_lost and s.fuel>0.0
		s.rest=minf(100.0,s.rest+38.0*minf(1.,hours/8.))
		s.warmth=minf(100.0,s.warmth+15.0*minf(1.,hours/8.))
		s.fatigue=""
	else:
		_advance(hours,{},true)
		s.rest=minf(100.0,s.rest+(21.0 if s.vane else 13.0)*(0.70 if s.stores<20 else 1.0)*minf(1.,hours/8.))
		s.warmth=minf(100.0,s.warmth+6.0*minf(1.,hours/8.))
	if old_day!=int(s.day):
		s.phase=0
	s.night_mode="heave" if long_sleep else "nap"

func _fleet() -> Array:
	var key := "%d:%s:%s:%s"%[int(s.day),s.skipper,str(s.fleet_delay),str(s.worked.get("plot",false))]
	if key==_fleet_key: return _fleet_cache
	if not s.get("broadcast_fleet",[]).is_empty():
		_fleet_key=key
		_fleet_cache=s.broadcast_fleet.duplicate(true)
		for boat in _fleet_cache: boat.plotted=s.plots_today.has(boat.boat)
		return _fleet_cache
	var result := []
	var day := int(s.day)
	for row in SeaBook.FLEET:
		var boat:String=row[1]
		var own:bool=boat==s.boat
		var days_underway := maxf(0.0,day-(10 if boat=="Pétrel" else 1)+0.4)
		if boat=="Hayate" and day>=6: days_underway=5.1
		var daily_run := 132.0*float(row[2])
		var travelled := maxf(0.0,days_underway*daily_run-float(s.fleet_delay.get(boat,0.0)))
		if boat=="Maestral" and day>=38: travelled-=96
		if boat=="Golondrina" and day>=47: travelled=46.6*daily_run+(day-47)*69.0
		var p := SeaBook.position_at(travelled,0 if days_underway<=0 else 7.0*sin(days_underway*0.27+float(row[2])*17.0))
		var note := "Racing"
		if boat=="Pétrel" and day<10: note="Refitting in Falmouth"
		if boat=="Hayate" and day>=6: note="Retired · mast step"
		if boat=="Golondrina" and day>=47: note="Beacon only · no reply"
		if boat=="Meridian" and (s.skipper=="ines" and day>=80 or s.skipper=="kit" and s.ending in ["home_port","credits"]):
			p={"lat":50.15,"lon":-5.05}
			note="Falmouth"
		elif own:
			p={"lat":s.true_lat,"lon":s.true_lon}
			note="Retired · seal open" if s.retired else "Racing"
		var hears:bool=(not own and boat!="Pétrel" and not (s.skipper=="ines" and boat=="Meridian") and not note.begins_with("Beacon") and not note.begins_with("Retired"))
		result.append({"boat":boat,"name":row[0],"lat":p.lat,"lon":p.lon,"status":note,"heard":hears,"plotted":s.worked.has("plot"),"nm":s.along if own else travelled})
	result.sort_custom(func(a,b):return float(a.nm)>float(b.nm))
	_fleet_key=key
	_fleet_cache=result
	return result

func _mark_fleet(boat_name:String,lat:float,lon:float) -> void:
	var entry := {"day":s.day,"lat":lat,"lon":lon,"boat":boat_name,"kind":"beacon","title":boat_name}
	var idx:=int(s.plots_today.get(boat_name,-1))
	if idx>=0: s.marks[idx]=entry
	else:
		s.plots_today[boat_name]=s.marks.size()
		s.marks.append(entry)

func plot_boat(boat_name:String,lat:float,lon:float) -> bool:
	if s.is_empty() or s.ending!="" or not s.worked.has("tune") or s.worked.has("plot"): return false
	if not is_finite(lat) or not is_finite(lon) or absf(lat)>90 or absf(lon)>180: return false
	for boat in _fleet():
		if boat.boat==boat_name and not str(boat.status).begins_with("Refitting"):
			_mark_fleet(boat_name,lat,lon)
			_fleet_key=""
			save_game()
			changed.emit()
			return true
	return false

func status() -> Dictionary:
	if s.is_empty(): return {}
	var d := s.duplicate(false)
	var phase := int(s.phase)
	var index := int(s.region_i)
	d.region=SeaBook.REGIONS[index]
	d.date=SeaBook.date_for(int(s.day))
	d.watch=WATCH_NAMES[phase]
	d.clock="%02d:%02d" % [int(s.hour)%24,int(fposmod(s.hour,1.0)*60)]
	d.next_station=STATIONS[phase]
	d.objective=OBJECTIVES[phase]
	d.hint=TIPS[phase]
	if s.hour<6.:
		d.watch=WATCH_NAMES[6]
		d.next_station=STATIONS[6]
		d.objective=OBJECTIVES[6]
		d.hint=TIPS[6]
	if phase==1 and s.worked.has("trim"):
		d.objective="Self-steering"
		d.hint="Turn the vane dial to the course you want. The little paddle keeps the boat pointed there while you work."
	if phase==3 and not s.problems.is_empty():
		d.objective=SeaBook.REPAIRS[s.problems[0]][0]
		d.hint=SeaBook.REPAIRS[s.problems[0]][1]
	if phase==4 and s.worked.has("tune"):
		d.objective="Evening roll call"
		d.hint="Share what you heard, hold it back, or sign off. The other boats remember."
	d.story=_story_id()
	d.story_title=_lead_title(d.story)
	d.active_story=d.story!=""
	d.ideal_trim=_ideal_trim()
	d.recommended_course=_bearing()
	d.pressure=int(SeaBook.WEATHER[s.weather][1])
	d.forecast=SeaBook.WEATHER[s.weather][2]
	d.next_watch_time="%02d:%02d" % [int(next_watch_hour())%24,roundi(fposmod(next_watch_hour(),1.)*60.)]
	d.noon_altitude=Sights.working(s,"sight").observed_altitude
	d.sun_altitude=Sights.working(s,"current").observed_altitude
	d.cold_hands=s.warmth<24.0
	d.ideal_sheet=d.ideal_trim
	d.suggested_reef=s.wind_knots>=23
	d.sail_factor=_sail_area()
	d.steering_factor=_steer_gain()
	d.lat=s.true_lat if s.retired else s.dr_lat
	d.lon=s.true_lon if s.retired else s.dr_lon
	d.gps=s.retired
	d.fleet=_fleet()
	d.kit_track=archive.get("kit_track",[]) if s.ending=="final_chart" else []
	d.marks=s.marks+s.notebook
	if s.ending=="final_chart": d.marks+=archive.get("kit_marks",[])
	d.encounter_title=SeaBook.ENCOUNTERS.get(s.encounter,["",""])[0]
	d.encounter_text=SeaBook.ENCOUNTERS.get(s.encounter,["",""])[1]
	d.event_title=SeaBook.EVENTS.get(s.event,["","",""])[0]
	d.event_text=SeaBook.EVENTS.get(s.event,["","",""])[1]
	d.skipper_name="Kit Aronsen" if s.skipper=="kit" else "Inès Lacombe"
	if s.ending!="":
		d.next_station="story"
		d.objective=d.story_title
		d.hint=panel("story").body
	return d

func _a(id:String,label:String,hint:String,skill:String="") -> Dictionary:
	return {"id":id,"label":label,"hint":hint,"skill":skill}

func _p(title:String,body:String,actions:Array) -> Dictionary:
	return {"title":title,"body":body,"actions":actions}

func _story_id() -> String:
	if s.ending in ["last_calm","home_port","credits","final_chart"]: return s.ending
	if s.lead_queue.has("turn"): return "turn"
	return str(s.lead_queue.front()) if not s.lead_queue.is_empty() else ""

func _lead_title(id:String) -> String:
	return {
		"search":"Golondrina missed the schedule","ghost":"The empty cutter","yves":"Maestral's position",
		"discrepancy":"Forty unaccounted miles","mirror":"Lights to leeward","turn":"A light on the bow",
		"ines_beacon":"A beacon without a voice","ines_list":"Meridian, Falmouth","last_calm":"The last calm",
		"home_port":"Home port","credits":"The fleet list","final_chart":"Two passage tracks"
	}.get(id,"")

func _story_panel() -> Dictionary:
	var id := _story_id()
	var title := _lead_title(id)
	var lines := []
	var body := ""
	match id:
		"search":
			body="Moira has a beacon fix for Golondrina and two empty lines on her schedule. You can change course for his last position."
			lines=[_a("divert","Divert to Golondrina","Give up part of a day's run to search the beacon track."),_a("racing","Hold your course","Moira will keep calling.")]
		"ghost":
			body="Golondrina sails inside a patch of flat water. Her tiller holds still. You can see Tomás's boots on the cabin top."
			lines=[_a("board","Go aboard","Read his log and inspect the jackline."),_a("pass","Stand off","Mark the sighting and leave her sailing.")]
		"yves":
			body="Yesterday's Maestral fix sits ahead of today's. Yves insists he never turned back."
			lines=[_a("press","Ask Yves for his log","He may remember the question longer than the answer."),_a("let_go","Leave his report alone","Keep both positions in pencil.")]
		"discrepancy":
			body="The running estimate and today's sight disagree by forty nautical miles. Moira will read her independent beacon position at the evening schedule."
			lines=[_a("rework","Work the sight again","Check the arithmetic on a clean sheet.","sight"),_a("report_fix","Tell Moira","Put the discrepancy on the record."),_a("file_fix","File the two positions","Preserve the contradictory marks.")]
		"mirror":
			body="The pale points have matched every tack since dawn. There is open water all around you."
			lines=[_a("circle","Sail a circle","Turn the boat back across her own wake."),_a("heave_lights","Heave-to","Leave the sail backed and watch what the lights do."),_a("hold_lights","Hold the heading","Keep the race course.")]
		"turn":
			body="The lights are ahead again. The compass turns toward them. Nights have come and gone with the same choice."
			lines=[_a("toward","Turn toward the lights","Leave the race course and sail into the last calm."),_a("sail_on","Keep sailing","Another ordinary watch. You can turn on any later night.")]
		"ines_beacon":
			body="Moira calls Golondrina. An automatic beacon moves on down the fleet list, but nobody takes the microphone."
			lines=[_a("copy_beacon","Copy the beacon track","Pencil the empty boat onto your chart.")]
		"ines_list":
			body="Moira · Race HQ: Meridian, Falmouth. I have repeated the name and the position exactly as received."
			lines=[_a("copy_home","Underline the entry","Last week's list had Meridian in the Indian Ocean.")]
		"last_calm":
			if s.skipper=="kit":
				body="The wind leaves first. Then the whole sea lies flat to the horizon. A circle opens in the cloud. Daylight stars directly overhead. HQ cannot hear you."
				lines=[_a("last_sleep","Lie down in the cabin","Leave the kitchen timer unwound.")]
			else:
				body="One night after that fleet list, the cold points reach Pétrel. They hang directly over the replacement mast. For the first time, the last boat has company."
				lines=[_a("finish_ines","Lay out the two charts","Read the pencil tracks and fleet marks of both passages.")]
		"home_port":
			body="Gulls and a church bell. Meridian lies moored in Falmouth, sails furled your way. One cheek is sunburned. The last line in the log is in your hand. Moira reads the beacon: outside assistance, race void. Tonight a single light waits over the bay."
			lines=[_a("cast_off","Cast off again","Ease the bow line and take the south channel."),_a("ashore","Step ashore","Leave Meridian at her mooring and watch from the quay.")]
		"credits":
			body=("The bow lifts to the swell outside the harbor. The light follows." if s.choice=="cast_off" else "At dawn the light slides south from the bay toward the fleet.")+"\n\nMoira · Race HQ: Meridian, Falmouth.\n\nA second passage is available aboard Pétrel."
			lines=[_a("start_ines","Board Pétrel","Inès Lacombe · Falmouth · 10 July 1998")]
		"final_chart":
			body="The two tracks and the beacon fixes lie on the same paper. Read down the dates: the first light was at the front of the fleet. The last was over Pétrel."
		_:
			title="The open channel"
			body="No outstanding calls. The sailing log and notebook stay within reach."
	if s.lead_queue.size()>1 and s.ending=="" and id!="turn": lines.append(_a("next_lead","Read another lead","Leave this page open for later."))
	return _p(title,body,lines)

func panel(station:String) -> Dictionary:
	if s.is_empty(): return _p("Passage log","The boats are still in Falmouth.",[])
	var actions := []
	var body := ""
	var title := ""
	var phase := int(s.phase)
	match station:
		"story":
			return _story_panel()
		"helm":
			title="The helm"
			body="Wind %02d kn from %03d° · Glass %d hPa\n%s" % [s.wind_knots,s.wind_dir,SeaBook.WEATHER[s.weather][1],SeaBook.WEATHER[s.weather][2]]
			if s.event=="wrong_calm" and not s.worked.has("calm"):
				if not s.engine and not s.prop_lost and s.fuel>0.0: actions.append(_a("motor_calm","Motor out of the calm","Start the diesel and see whether the boat will make way."))
				actions.append(_a("wait_calm","Wait under sail","Leave the diesel silent. Watch the moving swell beyond the still air."))
			if phase==0 and s.hour>=6. and not s.worked.has("check"): actions.append(_a("check","Read the morning watch","Look along the horizon and tap the glass."))
			if s.wind_knots>=23 and not s.reef:
				actions.append(_a("reef","Shorten sail","Pull the first reef down to keep the boat on her feet.","reef"))
			if phase==1 and not s.worked.has("trim"):
				actions.append(_a("trim","Trim the mainsheet","Turn the winch until both telltales stream aft.","trim"))
			if phase==1 and s.worked.has("trim"):
				actions.append(_a("vane","Set the wind vane","Dial in a course the vane can hold.","vane"))
			if phase==1: actions.append(_a("balance","Use the balance helper","Have the skipper match the sheet and vane to today's wind."))
			if s.reef and s.wind_knots<23: actions.append(_a("unreef","Shake out the reef","Raise the full sail again.","reef"))
			if phase!=1 or s.worked.has("trim"): actions.append(_a("retune","Trim for this heading","Set the sheet to get the best drive.","trim"))
			if phase!=1 and not s.vane: actions.append(_a("engage_vane","Balance the helm","Engage the vane or tie a sheet to the tiller.","vane"))
			if s.engine: actions.append(_a("engine_off","Stop the engine","Save diesel and let the sails take the load."))
			elif not s.prop_lost and s.fuel>=1: actions.append(_a("engine_on","Start the engine","Make way in light wind. Uses 2.3 litres an hour."))
			if s.day>=3 and not s.worked.has("pace"):
				if s.get("pace","steady")!="press": actions.append(_a("press_sail","Press for extra miles","Carry a fuller sail and earn a little speed. Cloth and fittings wear faster."))
				if s.get("pace","steady")!="easy": actions.append(_a("easy_sail","Nurse the gear","Keep less load on the rig. Trade a little speed for fewer repairs."))
				if s.get("pace","steady")!="steady": actions.append(_a("steady_sail","Resume passage trim","Return to a steady cruising pace."))
			if s.region_i==3 and not s.worked.has("route"):
				actions.append(_a("outside_high","Skirt the high","Give up the direct bearing to find steadier wind.")); actions.append(_a("inside_high","Cut across the high","Keep the shorter route and gamble on the light air."))
		"chart":
			title="Chart table"
			body="Dead reckoning %s\nEstimated uncertainty %.1f nm · Last fix day %d."%[SeaBook.coordinate(s.dr_lat,s.dr_lon),s.dr_error,s.last_fix_day]
			if not s.today_fix and (phase==2 or (s.hour>=11 and s.hour<14)):
				if s.weather!="Sea fog" and absf(s.hour-12.0)<=0.35:
					actions.append(_a("sight","Take the noon sight","Touch the sun to the horizon and plot the latitude.","sight"))
				if s.weather!="Sea fog" and s.hour>12.35:
					actions.append(_a("afternoon","Take an afternoon sun line","The Sun has passed its highest point. Take its bearing and height now.","sight"))
				actions.append(_a("reckon","Plot by dead reckoning","Carry the compass course and speed log forward without a sun sight."))
			if s.weather not in ["Sea fog","Rain squalls","Following gale"] and not s.worked.has("stars"):
				var twilight:=Sights.twilight_hour(s,s.hour>=12)
				if twilight>=0 and absf(s.hour-twilight)<0.35:
					actions.append(_a("stars","Take three star sights","Cross three stars on different bearings while the horizon is visible.","sight"))
				elif twilight>s.hour and twilight-s.hour<=3.25:
					actions.append(_a("wait_stars","Stand by for twilight","Wait until %02d:%02d local for both stars and horizon."%[int(twilight),int(fposmod(twilight,1.0)*60)]))
			if s.hour>=6 and s.hour<11 and s.weather!="Sea fog" and not s.worked.has("sun_line") and Sights.working(s,"current").observed_altitude>2.0:
				actions.append(_a("sun_line","Take a morning sun line","Cross this line with the noon sight for a tighter fix.","sight"))
			if s.today_fix and s.sight_working.has("fix_lat") and int(s.sight_working.day)==int(s.day) and not s.worked.has("recheck"): actions.append(_a("recheck","Rework today's fix","Reduce the uncertainty in the arithmetic."))
			if s.retired: body+="\nGPS seal broken. Receiver %s."%SeaBook.coordinate(s.true_lat,s.true_lon)
			elif s.worked.has("gps_cover"): actions.append(_a("break_seal","Break seal and retire from race","Read the GPS. You can continue the voyage."))
			else: actions.append(_a("gps_cover","Inspect the sealed GPS","Read the race instructions on the box."))
		"deck":
			title="Deck rounds"
			body="Check the length of each working line. The spares locker holds %d kits."%s.spares
			if not s.problems.is_empty():
				var repair:Array=SeaBook.REPAIRS[s.problems[0]]
				body="%s. %s  %d spare kits aboard." % [repair[0],repair[1],s.spares]
				if s.spares>0: actions.append(_a("spare",repair[2],"Use one kit from the spares locker.","repair"))
				actions.append(_a("bodge",repair[3],"Use what is already aboard. The change stays with the boat.","repair"))
			if phase==3 and not s.worked.has("rounds"):
				actions.append(_a("rounds","Inspect the working gear","Check the fitting most exposed on this watch."))
			if (_rain() or s.stores<45) and not s.worked.has("provision"): actions.append(_a("provision", "Catch rainwater" if _rain() else "Set a fishing line","Top up provisions for the coming days."))
			if s.encounter=="float" and not s.float_dropped and not s.float_back:
				var fishing_float:=_a("float","Mark and release the float","Bring the float within three metres of the rail to catch it with the boat hook.")
				fishing_float.disabled=float_rail_distance>BOAT_HOOK_REACH
				actions.append(fishing_float)
			if s.encounter!="": body+="\n"+SeaBook.ENCOUNTERS[s.encounter][1]
			if not s.bodges.is_empty(): body+="\nLast repair: "+str(s.bodges.back().title)+"."
		"radio":
			title="HF radio"
			body="Evening fleet schedule at 18:00. Moira reads from the shore beacon list. Transmit battery %d%%."%roundi(s.battery)
			if s.hour>=17.5 and not s.worked.has("tune"):
				actions.append(_a("tune","Tune the evening schedule","Find Moira’s roll call on the receiver.","radio"))
			if s.worked.has("tune"):
				body=s.radio_msg
				if not s.family.is_empty(): body+="\n"+s.family
				if s.worked.has("reply"): body+="\n"+s.radio_reply
				else:
					if s.radio_key!="":
						actions.append(_a("help","Say goodbye to Kenji" if s.radio_key=="Hayate" else "Relay Skarv's position" if s.radio_key=="Skarv" else "Tell Graham what you saw" if int(s.day)==24 else "Answer Tomás" if int(s.day)==44 else "Share an honest report","Give the fleet your best weather or position."))
						actions.append(_a("mislead","Understate the wind","Buy some sea room at the cost of another skipper's trust."))
					actions.append(_a("silent","Sign off","Leave the channel to the other boats."))
				if not s.worked.has("plot"): actions.append(_a("plot","Copy the fleet list","Mark the beacon fixes on your paper chart."))
				if not s.family.is_empty() and not s.worked.has("home"): actions.append(_a("phone","Speak to Jo","Stay on Ray's ham patch a little longer."))
			if s.event=="radio_pulse": body+="\nThe amber signal needle rises and falls, even between voices."
		"log":
			title="Passage log"
			body="%s · Day %d · %.1f nm on the day’s run. %s"%[SeaBook.date_for(s.day),s.day,s.run,s.log_note]
			if phase==5 and not s.worked.has("log"):
				actions.append(_a("log_figures","Enter the day's figures","Copy the miles, glass and sail plan into the log."))
				actions.append(_a("log_personal","Write a personal line",SeaBook.DAY_LOG[(int(s.day)-1)%SeaBook.DAY_LOG.size()]))
				if not s.notebook.is_empty(): actions.append(_a("log_evidence","Copy a notebook observation","Put what happened in the ship's permanent record."))
			elif not s.journal.is_empty(): body+="\nLast entry · "+str(s.journal.back().text)
		"bunk":
			title="The lee bunk"
			body="Sleep %d%% · Warmth %d%% · Stores %d%%. Lash the lee cloth before you turn in."%[s.rest,s.warmth,s.stores]
			if phase==6 or s.hour<6.:
				actions.append(_a("nap","Set twenty-minute watches","Make a series of short naps to dawn. The boat keeps sailing."))
				actions.append(_a("heave","Heave-to for a long sleep","Slow the boat, dry out, and pay back sleep debt."))
			if not s.worked.has("meal"):
				actions.append(_a("meal","Make a hot meal","Spend one portion to warm up and recover strength."))
			if not s.worked.has("dry"): actions.append(_a("dry","Change into dry clothes","Hang the wet things over the cabin rail."))
			if not s.worked.has("ration"): actions.append(_a("ration","Ration stores","Put aside part of today's ration in exchange for a little energy."))
			if s.skipper=="kit" and not s.event_seen.has("clipping"): actions.append(_a("clipping","Read the wrapping paper","Unfold the old newspaper around the biscuit tin."))
		"fleet":
			title="Fleet list"
			body="The latest copied beacon reports remain on the chart."
			if s.worked.has("tune"):
				var lines:PackedStringArray=[]
				for b in _fleet(): lines.append("%s · %s · %s"%[b.boat,SeaBook.coordinate(b.lat,b.lon),b.status])
				body="\n".join(lines)
				if not s.worked.has("plot"): actions.append(_a("plot","Pencil in the positions","Transfer the fleet list to the passage chart."))
			else:
				body="The next live list is at 18:00. " + ("No positions copied yet." if s.marks.is_empty() else "Earlier fixes are pencilled on the chart.")
		"notebook":
			title="The notebook"
			if s.notebook.is_empty(): body="Blank paper, a pencil and room for things that need a second look."
			else:
				var lines:PackedStringArray=[]
				for i in range(s.notebook.size()-1,-1,-1):
					var e:Dictionary=s.notebook[i]
					lines.append("Day %d · %s\n%s"%[e.day,e.title,e.text])
				body="\n\n".join(lines)
		_:
			title="Ship's papers"
			body="Return to the cockpit."
	if s.fatigue!="" and station in ["helm","bunk"]: body+="\n"+s.fatigue
	if s.event!="" and station in ["helm","deck"]: body+="\n"+SeaBook.EVENTS[s.event][1]
	if station in ["deck","bunk"] and s.warmth<24.0: body+="\nYour fingers are stiff. Dry wool below will shorten the next deck job."
	if station=="bunk" and s.stores<20.0: body+="\nShort rations make for thin sleep. A rain catcher or fishing line will help."
	if station=="radio" and s.worked.has("tune") and not s.report_history.is_empty() and not s.worked.has("bulletin"):
		actions.append(_a("bulletin","Copy the last shore bulletin","Read the last race report, including a schedule you missed."))
	if station=="helm":
		actions.append(_a("fast_forward","Stand to the next watch","Sail ahead on this course. An event at sea can bring you back to the cockpit early."))
		if s.hour>=6.:
			actions.append(_a("sail_to_dawn","Keep sailing until dawn","Carry this course through the night. A sighting or new trouble interrupts the watch."))
	return _p(title,body,actions)

func _rain() -> bool:
	return s.weather in ["Trade showers","Drizzle","Rain squalls","Sun showers","Passing front","Cold front"]

func _available(id:String) -> bool:
	if s.ending!="":
		for a in _story_panel().actions:
			if a.id==id: return true
		return false
	for station in ["helm","chart","deck","radio","log","bunk","story"]:
		for a in panel(station).actions:
			if a.id==id: return not a.get("disabled",false)
	return false

func act(id:String, quality:float=1.0, deck_checks:Dictionary={}, persist:bool=true) -> String:
	if s.is_empty() or not _available(id): return ""
	var q := clampf(quality,0.0,1.0)
	if id in ["spare","bodge","reef","unreef"] and s.warmth<24.0:
		# Count extra work against daylight and restedness. The player finishes tying off before anything new starts.
		var delay := (24.0-float(s.warmth))/48.0
		s.rest=maxf(0.0,s.rest-delay*3.0)
		handling_load=true
		_advance(minf(delay,maxf(0.0,23.95-s.hour)),{},true)
		handling_load=false
	var msg := ""
	match id:
		"fast_forward","sail_to_dawn":
			msg=_stand_watch(id=="sail_to_dawn")
		"check":
			s.worked.check=true
			msg="The glass reads %d hPa. %s"%[SeaBook.WEATHER[s.weather][1],SeaBook.WEATHER[s.weather][2]]
		"trim","retune":
			s.trim=clampf(_ideal_trim()+(1.0-q)*0.22,0,1)
			s.worked.trim=true
			msg="Mainsheet made fast."
		"vane","engage_vane","balance":
			if id=="balance":
				s.course=_bearing()
				s.trim=_ideal_trim()
				s.reef=s.wind_knots>=23
				s.worked.trim=true
			s.vane=true
			s.sheet_to_tiller=s.vane_lost
			s.balanced=absf(s.trim-_ideal_trim())<=0.24 and (s.wind_knots<23 or s.reef)
			msg="Sheet-to-tiller lines hold the heading." if s.vane_lost else "The vane holds %03d°. The boat will sail herself through the next watch."%roundi(s.course)
		"reef","unreef":
			s.reef=id=="reef"
			msg="The first reef is tied. A little less cloth, much less strain." if s.reef else "The sail is drawing at its full height again."
		"wait_calm":
			s.worked.calm=true
			s.engine=false
			msg="The diesel stays silent. The swell lifts the boat although the wind is gone."
		"motor_calm","engine_on","engine_off":
			s.engine=id!="engine_off"
			if id=="motor_calm": s.worked.calm=true
			if s.engine: s.motored=true
			msg="The diesel catches. %.0f litres aboard."%s.fuel if s.engine else "The diesel falls quiet. Water runs along the hull."
		"press_sail","easy_sail","steady_sail":
			s.worked.pace=true
			s.pace={"press_sail":"press","easy_sail":"easy","steady_sail":"steady"}[id]
			msg={"press":"The mainsail draws fuller. More pull on the running rigging.","easy":"The load comes off the sheet. The boat gives back a little speed.","steady":"The sail is set for an even day's run."}[s.pace]
		"outside_high","inside_high":
			s.worked.route=true
			var sign_of_turn := 1.0 if angle_difference(deg_to_rad(s.wind_dir),deg_to_rad(s.course))>=0 else -1.0
			if id=="outside_high":
				s.course=fposmod(_bearing()+14.0*sign_of_turn,360.0)
				s.wind_knots+=3.5
				msg="Fourteen degrees off the direct course, a darker patch of water fills the sail."
			else:
				s.course=_bearing()
				var found_wind := _random(78,100)>54
				s.wind_knots=maxf(2.0,s.wind_knots+(3.0 if found_wind else -3.0))
				msg="A seam of breeze carries you straight on." if found_wind else "The direct track stays pale and glassy."
		"sight","afternoon","stars","recheck","rework":
			msg=_take_fix(id,q)
			if id=="rework": _remove_lead("discrepancy")
		"wait_stars":
			var twilight:=Sights.twilight_hour(s,s.hour>=12)
			_advance(maxf(0.0,twilight-s.hour))
			msg="The first bright stars have come through. The horizon can still be seen."
		"sun_line":
			s.morning_working=_read_sight("sun_line",q)
			s.sight_working=s.morning_working.duplicate(true)
			s.worked.sun_line=true
			msg="A morning line lies across the chart. Advance it to noon and cross it with the latitude."
		"reckon":
			s.track.append({"day":s.day,"lat":s.dr_lat,"lon":s.dr_lon,"kind":"dr"})
			s.today_fix=true
			msg="A dotted cross for dead reckoning. Allow %.1f nautical miles either way."%s.dr_error
		"gps_cover":
			s.worked.gps_cover=true
			msg="The paper seal is intact. Opening it declares retirement from the race. The voyage may continue."
		"break_seal":
			s.retired=true
			s.dr_lat=s.true_lat
			s.dr_lon=s.true_lon
			s.dr_error=0.0
			s.track.append({"day":s.day,"lat":s.true_lat,"lon":s.true_lon,"kind":"gps"})
			s.journal.append({"day":s.day,"text":"Emergency GPS seal broken. Retired from the race. Continuing under sail."})
			msg="Seal broken. The receiver reads %s. Moira logs your retirement."%SeaBook.coordinate(s.true_lat,s.true_lon)
		"spare","bodge":
			msg=_repair(id=="spare",q)
		"rounds":
			s.worked.rounds=true
			var missed:=PackedStringArray()
			var total:=0.
			for part:String in ROUND_PARTS:
				if not deck_checks.is_empty() and not deck_checks.has(part): continue
				var score:=clampf(float(deck_checks.get(part,q)),0.,1.)
				total+=score
				var risk:=clampf(float(s.deck_risk.get(part,0.))+(0.72-score)*30.,0.,58.)
				s.deck_risk[part]=risk
				if score<.72:missed.append(ROUND_PARTS[part])
			s.wear=maxf(0.0,s.wear-2.3*total/ROUND_PARTS.size())
			if missed.is_empty():
				msg="Deck inspection entered in the log."
			elif missed.size()==1:
				msg="Give the %s another look on the next watch."%missed[0]
			else:
				msg="Give these fittings another look on the next watch.\n"+", ".join(missed).capitalize()+"."
			if s.problems.size()>0: msg+=" The %s still needs attention."%str(SeaBook.REPAIRS[s.problems[0]][0]).to_lower()
			if s.encounter!="": msg+=" "+SeaBook.ENCOUNTERS[s.encounter][1]
		"provision":
			s.worked.provision=true
			s.stores=minf(100.0,s.stores+(6.0 if _rain() else 3.0))
			msg="Clean rain runs from the sail cover into the tank." if _rain() else "A mackerel on the line. Enough for two suppers."
		"float":
			s.float_dropped=true
			s.float_day=s.day
			msg="Your pencilled sail number turns once in the wake and slips astern."
		"bulletin":
			s.worked.bulletin=true
			var past:Dictionary=s.report_history.back()
			msg="HQ repeat, day %d. %s"%[past.day,past.text]
			s.journal.append({"day":s.day,"text":msg})
		"tune":
			s.broadcast_fleet=_fleet().duplicate(true)
			s.worked.tune=true
			s.battery=maxf(0.0,s.battery-2.4)
			if s.day==31 and s.skipper=="kit" and not s.target_fix.is_empty():
				s.radio_msg+=" Dawn beacon fix: %s."%SeaBook.coordinate(s.target_fix.lat,s.target_fix.lon)
			msg=s.radio_msg
		"help","mislead","silent":
			s.worked.reply=true
			var boat:String=s.radio_key
			var heart := "Copied. Next time I hear weather for your patch I'll give you a shout."
			if boat=="Hayate": heart="Thank you. I will follow your dot all the way round."
			if boat=="Golondrina" and s.day==44: heart="Good. I had begun to think it was the compass alone. Good night."
			if boat=="Skarv": heart="Two taps. Moira · Race HQ: Skarv, position received by relay. Noted."
			if id=="help":
				s.trust[boat]=int(s.trust.get(boat,0))+1
				s.fleet_delay[boat]=maxf(-160,float(s.fleet_delay.get(boat,0))-5.5)
				msg="%s: %s"%[boat,heart]
			elif id=="mislead":
				s.trust[boat]=int(s.trust.get(boat,0))-1
				s.fleet_delay[boat]=float(s.fleet_delay.get(boat,0))+13.0
				msg="Moira · Race HQ: I have your account, and the beacon positions. I will put both down."
			else: msg="The transmit light goes dark. Moira turns to the next boat."
			s.radio_reply=msg
			s.battery=maxf(0.0,s.battery-(0.3 if id=="silent" else 1.3))
		"plot":
			s.worked.plot=true
			var list := _fleet()
			for b in list:
				if b.status.begins_with("Refitting") or s.plots_today.has(b.boat): continue
				_mark_fleet(b.boat,b.lat,b.lon)
			msg="Beacon positions pencilled on the chart. Each cross carries its date and boat name."
		"phone":
			s.worked.home=true
			s.rest=minf(100.0,s.rest+3.0)
			msg=s.family+" Ray holds the patch until you have said goodnight."
			s.journal.append({"day":s.day,"text":msg})
		"log_figures","log_personal","log_evidence":
			s.worked.log=true
			var figures := "%.1f nm on %03d°. Glass %d hPa."%[s.run,roundi(s.course),SeaBook.WEATHER[s.weather][1]]
			var entry := figures
			if id=="log_personal": entry=SeaBook.DAY_LOG[(int(s.day)-1)%SeaBook.DAY_LOG.size()]+" "+figures
			if id=="log_evidence": entry=s.notebook.back().text+" "+figures
			s.log_note=entry
			s.journal.append({"day":s.day,"text":entry})
			msg="Entered in the log. "+entry
		"nap","heave":
			_night(id=="heave")
			msg="Morning, day %d. %s"%[s.day,SeaBook.WEATHER[s.weather][2]]
		"meal":
			s.worked.meal=true
			s.stores=maxf(0.0,s.stores-1.0)
			s.warmth=minf(100.0,s.warmth+14.0)
			s.rest=minf(100.0,s.rest+5.0)
			msg="Steam off the bowl and a warm place for your hands."
		"dry":
			s.worked.dry=true
			s.warmth=minf(100,s.warmth+11.0)
			msg="Dry wool next to the skin. The wet things hang above the stove."
		"ration":
			s.worked.ration=true
			s.stores=minf(100,s.stores+1.0)
			s.rest=maxf(0.0,s.rest-3.0)
			msg="Half a portion goes back in the locker for later."
		"clipping":
			s.event_seen.append("clipping")
			msg="TAMARACK COUNTY HOLDS STILL. The old Wisconsin clipping mentions a tow ban. Most of the story is missing under a grease stain."
		_:
			msg=_act_story(id)
	if s.event_due!="" and s.hour>=s.event_hour and s.ending=="": _trigger_event()
	s.last_message=msg
	_fleet_key=""
	if persist: save_game()
	changed.emit()
	return msg

func _read_sight(id:String,quality:float,index:int=0) -> Dictionary:
	var form:=Sights.working(s,id,index)
	var error:float=(0.35+3.2*(1.0-quality))*s.sight_error
	if s.problems.has("sextant") or s.problems.has("clock"): error*=2.25
	var sign_noise:=sin(float(_random(29+index,360))*PI/180.0)
	var minutes:=error*sign_noise
	form.altitude+=minutes/60.0
	form.observed_altitude+=minutes/60.0
	form.intercept_nm+=minutes
	form.error_nm=error
	return form

func _take_fix(id:String,quality:float) -> String:
	if id=="rework" and not s.target_fix.is_empty():
		var repeated:=Sights.working(s.target_fix,"sun_line")
		repeated.explanation="The dawn chronometer agrees with the log. On fresh paper the same Sun line still falls beyond the running estimate."
		s.sight_working=repeated
		for page in s.notebook:
			if page.kind=="moved_overnight": page.text+=" Second working: the discrepancy remains."
		s.track.append({"day":s.target_fix.day,"lat":s.target_fix.lat,"lon":s.target_fix.lon,"kind":"reworked","working":repeated.duplicate(true)})
		return "The extra forty miles survive the arithmetic. The original positions stay on the chart."
	var repeated:=id=="recheck"
	var fixes:Array=[]
	var form:Dictionary
	var previous:=Vector2.ZERO
	if repeated:
		form=s.sight_working.duplicate(true)
		fixes=form.get("bodies",[form]).duplicate(true)
		previous=Vector2(s.fix_lon,s.fix_lat)
		s.worked.recheck=true
	else:
		form=_read_sight(id,quality)
		fixes.append(form.duplicate(true))
		if id=="stars":
			s.worked.stars=true
			for index in [1,2]: fixes.append(_read_sight("stars",quality,index))
		elif not s.morning_working.is_empty():
			# The morning line's intercept is relative to morning DR. Advancing
			# that line by the logged run carries its offset onto the noon DR.
			fixes.append(s.morning_working.duplicate(true))
	var correction:=Sights.reduce(fixes)
	var arithmetic:float=0.0 if repeated or s.rest>=38.0 else (38.0-float(s.rest))*0.095
	var uncertainty:float=float(form.get("error_nm",1.0))+(1.0 if fixes.size()==1 else 0.25)+arithmetic
	var lat:float=clampf(float(form.assumed_lat)+(correction.y+arithmetic)/60.0,-89.9,89.9)
	var lon:float=wrapf(float(form.assumed_lon)+(correction.x+arithmetic)/(60.0*maxf(0.1,cos(deg_to_rad(lat)))),-180,180)
	var kind:String="stars" if form.action=="stars" else "noon"
	if fixes.size()==1:
		if form.action=="afternoon": kind="time_line"
		else:
			lon=form.assumed_lon
			kind="latitude"
		uncertainty=maxf(uncertainty,s.dr_error*0.72)
	if repeated:
		s.dr_lat+=lat-previous.y
		s.dr_lon+=wrapf(lon-previous.x,-180,180)
	else:
		s.dr_lat=lat
		s.dr_lon=lon
	s.fix_lat=lat
	s.fix_lon=lon
	s.dr_error=uncertainty
	s.today_fix=true
	s.last_fix_day=s.day
	s.fix_quality=quality
	form.bodies=fixes
	form.fix_lat=lat
	form.fix_lon=lon
	form.uncertainty_nm=uncertainty
	s.sight_working=form
	s.track.append({"day":s.day,"lat":lat,"lon":lon,"kind":"reworked" if repeated else kind,"working":form.duplicate(true)})
	var msg:="Pencilled fix %s. Estimated error %.1f nm."%[SeaBook.coordinate(lat,lon),uncertainty]
	if kind=="latitude": msg+=" Noon latitude crossed with your estimated longitude."
	elif kind=="time_line": msg+=" The afternoon line narrows the estimate along one bearing."
	return msg

func _repair(use_spare:bool,quality:float) -> String:
	var id:String=s.problems.pop_front()
	var row:Array=SeaBook.REPAIRS[id]
	var name_of_fix:String=row[4] if use_spare else row[5]
	var effect:float=row[7] if use_spare else row[8]
	if use_spare: s.spares-=1
	s.bodges.append({"day":s.day,"id":id,"title":name_of_fix,"spare":use_spare})
	s.repair_marks[id]=name_of_fix
	match row[6]:
		"drive": s.sail_factor=maxf(0.48,effect*s.sail_factor)
		"steer": s.steering_factor=maxf(0.45,effect*s.steering_factor)
		"bilge": s.leak_rate=maxf(s.leak_rate,effect)
		"sight": s.sight_error=maxf(s.sight_error,effect)
		"battery": s.battery_factor=maxf(0.5,s.battery_factor*effect)
	if id=="mast": s.dismasted=true
	if id=="paddle": s.vane_lost=false
	s.wear=maxf(1.0,s.wear-6.0-5.0*quality)
	s.breakdown="" if s.problems.is_empty() else s.problems.front()
	return "%s fitted. The repair stays in the ship's record. %d spare kits left."%[name_of_fix,s.spares]

func _remove_lead(id:String) -> void:
	s.lead_queue.erase(id)

func _evidence(title:String,line:String) -> void:
	s.notebook.append({"day":s.day,"title":title,"text":line,"lat":s.dr_lat,"lon":s.dr_lon,"kind":"lead"})

func _act_story(id:String) -> String:
	var lead := _story_id()
	if id=="next_lead":
		s.lead_queue.erase(lead)
		s.lead_queue.append(lead)
		return _story_panel().body
	if id!="start_ines": _remove_lead(lead)
	match id:
		"divert":
			s.diverted=true
			var old_course:float=s.course
			s.course=fposmod(old_course+72.0,360)
			_advance(4.0)
			s.course=old_course
			if s.day>=52: _lead("ghost")
			return "Course altered for Golondrina's beacon track. Keep a lookout at the rail."
		"racing": return "Course held. Moira repeats the lookout to every boat within range."
		"board","pass":
			s.event_seen.append("golondrina")
			s.golondrina_day=s.day
			s.tomas_log=id=="board"
			var evidence := "His boots are dry, his tether clips to the jackline, and the harness clip is closed on nothing. The log ends with the compass bearing." if s.tomas_log else "Golondrina sails on through a private calm. Nobody comes on deck."
			_evidence("Golondrina",evidence)
			return evidence
		"press","let_go":
			if id=="press": s.trust.Maestral=int(s.trust.get("Maestral",0))-1
			_evidence("Two Maestral positions","The later fix lies astern of the earlier one. Yves says he sailed through the night.")
			return "Yves · Maestral: I gave my position. I have another job to do." if id=="press" else "Both positions remain on the page."
		"report_fix","file_fix":
			return "Moira · Race HQ: Your sight agrees with our receiver. Noted." if id=="report_fix" else "Two positions. One boat. Neither pencil mark erased."
		"heave_lights","hold_lights","circle":
			var result := "You hold the heading. Two pale lights hold the same bearing."
			if id=="heave_lights": result="The backed jib holds the boat across the wind. The lights stay."
			if id=="circle": result="You turn a complete circle and steady the tiller. A moment later the lights finish theirs."
			_evidence("The matching turn",result)
			return result
		"sail_on": return "You leave the tiller set. The lights will be ahead another night."
		"toward":
			s.ending="last_calm"
			s.event="sky_ring"
			s.engine=false
			s.lights=true
			_evidence("The last calm","Stars visible in a circle overhead before sunset. No reply from HQ.")
			return _story_panel().body
		"last_sleep":
			s.ending="home_port"
			s.event=""
			s.hour=7.0
			s.lights=false
			s.true_lat=50.15
			s.true_lon=-5.05
			s.dr_lat=50.15
			s.dr_lon=-5.05
			s.journal.append({"day":s.day,"text":"All fast, Falmouth. Handwriting mine."})
			s.marks.append({"day":s.day,"title":"Falmouth · outside assistance","kind":"return","lat":50.15,"lon":-5.05})
			return _story_panel().body
		"ashore","cast_off":
			s.choice=id
			s.ending="credits"
			s.hour=6.0 if id=="ashore" else 19.5
			s.lights=true
			archive.unlocked=true
			archive.kit_track=s.track.duplicate(true)
			archive.kit_marks=(s.marks+s.notebook).duplicate(true)
			archive.choice=id
			return _story_panel().body
		"start_ines":
			new_game("ines")
			return "Pétrel · 10 July 1998. The replacement mast is stepped. Falmouth lies astern."
		"copy_beacon","copy_home":
			var note := "Golondrina's beacon keeps transmitting after the voice is gone." if id=="copy_beacon" else "Meridian, Falmouth. The list puts her there in a single night."
			_evidence("The fleet list",note)
			return note
		"finish_ines":
			s.ending="final_chart"
			archive.ines_complete=true
			archive.ines_track=s.track.duplicate(true)
			return _story_panel().body
	return ""
