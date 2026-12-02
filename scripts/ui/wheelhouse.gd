extends Control

const S = preload("res://scripts/ui/print.gd")
const WatchKey = preload("res://scripts/ui/watch_key.gd")
const TillerScale = preload("res://scripts/ui/tiller_scale.gd")
const Compass = preload("res://scripts/ui/compass_strip.gd")
const DepartureMarks = preload("res://scripts/sea/departure_marks.gd")
const Instrument = preload("res://scripts/ui/work_instrument.gd")
const Chart = preload("res://scripts/ui/passage_chart.gd")
const DeckRound = preload("res://scripts/ui/deck_round.gd")
const SeaBook = preload("res://scripts/voyage/almanac.gd")
const STATIONS := {"helm":"Cockpit", "deck":"On deck", "chart":"Chart table", "radio":"HF radio", "log":"Logbook", "bunk":"Off watch", "story":"Outstanding leads", "notebook":"Notebook", "fleet":"Fleet list"}
const CAMERA := {"deck":"deck","helm":"helm","chart":"chart","radio":"radio","log":"chart","bunk":"berth","story":"deck","notebook":"cabin","fleet":"radio"}

var game
var hud: Control
var page: Control
var top_screen: Control
var mode := "title"
var station := ""
var physical_station := "helm"
var clock_readout: Control
var compass: Control
var cue_card: Button
var tiller: HSlider
var hint_panel: Panel
var hint_label: Label
var hint_time := 0.
var hud_notice := ""
var notice_unread := false
var report := ""
var tool_ui
var tool_button: Button
var tool_reading: Label
var sailing_reading: Label
var action_id := ""
var action_skill := ""
var look_drag := false
var page_name: Label
var content: VBoxContainer
var scroll: ScrollContainer
var guided := true
var muted := false
var radio_voice := true
var sheet_key: Button
var vane_key: Button
var vane_course: Label
var vane_controls: HBoxContainer
var sheet_panel: Panel
var live_sheet: HSlider
var sheet_feedback: Label
var pilot_card: Panel
var pilot_bearing: Label
var pilot_run: Label
var round_step := 0
var round_scores := {}
var deck_check
var float_hook:Button
var marks_done := {}
var chart_scale_button: Button
var chart
var lap: Control
var lap_index := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cfg := ConfigFile.new()
	if cfg.load("user://instruments.cfg")==OK:
		guided = cfg.get_value("watch","guidance",true)
		muted = cfg.get_value("watch","muted",false)
		radio_voice = cfg.get_value("watch","radio_voice",true)
	game.soundscape.set_muted(muted)
	game.soundscape.set_radio_voice_enabled(radio_voice)
	title()

func _settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("watch","guidance",guided)
	cfg.set_value("watch","muted",muted)
	cfg.set_value("watch","radio_voice",radio_voice)
	cfg.save("user://instruments.cfg")

func _erase(n: Node) -> void:
	if is_instance_valid(n):
		if n.get_parent(): n.get_parent().remove_child(n)
		n.queue_free()

func _poster_rect(parent:Control, tint:Color, x:float,y:float,w:float,h:float) -> ColorRect:
	var rect:=ColorRect.new()
	rect.color=tint
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	S.place(rect,x,y,w,h)
	return rect

func _key(parent:Control, words:String, cb:Callable, id:String, glyph:String="", primary:=false, paper:=false) -> Button:
	var b:=S.button(parent,words,cb,primary,paper)
	b.set_meta("nav_id",id)
	b.accessibility_name=words
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	if glyph!="": S.button_icon(b,glyph,22)
	return b

func _index_stripe(parent:Control,x:float,y:float,w:float,ink:Color,thickness:=3.0) -> void:
	_poster_rect(parent,ink,x,y,w,thickness)

func title() -> void:
	_clear_page()
	_erase(hud)
	_erase(top_screen)
	mode="title"
	station=""
	hud=null
	top_screen=Control.new()
	add_child(top_screen)
	top_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var image:=TextureRect.new()
	image.texture=load("res://assets/textures/title_at_sea.webp")
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	top_screen.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	S.wash(top_screen,true,[Color("#07121fef"),Color("#0d1c2bd9"),Color("#10252e4a"),Color.TRANSPARENT],[0.,0.25,0.53,0.82])
	S.wash(top_screen,false,[Color("#101a2725"),Color.TRANSPARENT,Color("#061321bc")],[0.,0.55,1.])
	var emblem:=S.glyph(top_screen,"sail",S.IVORY,35)
	S.place(emblem,65,47,35,35)
	var race:=S.label(top_screen,"ANNIVERSARY GLOBE",22,S.IVORY,S.HEAD)
	S.place(race,112,44,274,35)
	var year:=S.label(top_screen,"1998",23,S.AMBER,S.OSD)
	S.place(year,112,76,130,22)
	# Two tightly registered lines leave the mast and warm horizon in full view.
	var first:=S.label(top_screen,"SLACK",121,S.IVORY,S.TITLE)
	S.place(first,57,125,605,143)
	var second:=S.label(top_screen,"WATER",121,S.IVORY,S.TITLE)
	S.place(second,57,220,605,143)
	_index_stripe(top_screen,66,372,171,S.AMBER,5)
	_index_stripe(top_screen,240,372,24,S.CYAN,5)
	var port:=S.label(top_screen,"FALMOUTH  /  1 JULY",21,S.IVORY,S.OSD)
	S.place(port,66,384,380,31)
	var actions:=S.vbox(top_screen,5)
	S.place(actions,66,438,278,218)
	var saved:=bool(game.voyage.has_save())
	var begin:=_key(actions,"Resume" if saved else "Cast off",_start.bind("resume" if saved else "kit"),"resume" if saved else "start","play",true)
	begin.custom_minimum_size.y=52
	if game.voyage.ines_unlocked(): _key(actions,"Board Pétrel",_begin_choice.bind("ines"),"ines","sail")
	_key(actions,"Skipper’s handbook",handbook.bind(true),"handbook","book")
	if saved: _key(actions,"Restart Kit’s voyage",_begin_choice.bind("kit"),"restart","helm")
	game.world.set_station("title")
	game.soundscape.set_conditions(8.0,2.0)

func _begin_choice(who:String) -> void:
	if not game.voyage.has_save():
		_start(who)
		return
	_shell("New passage","PASSAGE LOG",true)
	S.label(content,"Replace this watch? Completed voyages stay in the archive.",24,S.INK,S.SERIF,true)
	_key(content,"Cast off",_start.bind(who),"confirm_start","play",true,true)
	_key(content,"Keep this watch",close_page,"cancel","back",false,true)

func _start(who: String) -> void:
	if not game.start(who):
		_shell("The log won’t open","PASSAGE LOG",true)
		S.label(content,"The saved watch could not be opened.",22,S.INK,S.BODY,true)
		S.button(content,"Return to title",close_page,false,true)
		return
	report = ""
	lap_index=0
	physical_station = "helm"
	_clear_page()
	_erase(top_screen)
	top_screen = null
	_build_hud()
	game.world.set_station("helm")
	update_hud()
	if game.is_ending():
		show_ending()
	elif who != "resume":
		_cast_off_hint()

func _build_hud() -> void:
	mode="sail"
	hud=Control.new()
	add_child(hud)
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_notice=""
	notice_unread=false
	hint_time=0.
	clock_readout=Compass.new()
	clock_readout.is_clock=true
	hud.add_child(clock_readout)
	S.place(clock_readout,32,23,173,40)
	clock_readout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var clock_key:=Button.new()
	clock_key.flat=true
	clock_key.tooltip_text="Pass time · open watch notes"
	clock_key.accessibility_name="Pass time"
	clock_key.set_meta("nav_id","pass_time")
	clock_key.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	clock_key.pressed.connect(watch_card)
	hud.add_child(clock_key)
	S.place(clock_key,32,21,173,44)
	var pause_key:=_deck_key(hud,"menu","pause","Pause & log · Esc",pause_menu)
	S.place(pause_key,-83,20,53,46,1,0)

	compass=Compass.new()
	hud.add_child(compass)
	S.place(compass,28,-99,208,74,0,1)
	compass.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var readout:=Button.new()
	readout.set_meta("nav_id","instruments")
	readout.accessibility_name="Sailing instruments"
	readout.tooltip_text="Speed, heading and wind · open instruments"
	readout.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var empty:=StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		readout.add_theme_stylebox_override(state,empty)
	readout.add_theme_stylebox_override("focus",S.box(Color.TRANSPARENT,S.CYAN,2,0))
	readout.pressed.connect(show_instruments)
	hud.add_child(readout)
	S.place(readout,28,-99,208,74,0,1)

	var keys:=S.row(hud,3)
	keys.alignment=BoxContainer.ALIGNMENT_END
	S.place(keys,-326,-86,296,58,1,1)
	sheet_key=_deck_key(keys,"sheet","sail","Mainsheet · W to haul, S to ease",quick_trim)
	vane_key=_deck_key(keys,"vane_toggle","vane","Hold this heading · V",_toggle_vane)
	_deck_key(keys,"papers","papers","Chart and log · L",lap_papers)
	_deck_key(keys,"stations","stations","Boat stations · Tab",stations)
	cue_card=_deck_key(keys,"watch","watch","Watch notes and fast forward · Q",watch_card)
	for key in keys.get_children():
		key.custom_minimum_size=Vector2(55,56)
	var rudder_box:=Control.new()
	rudder_box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(rudder_box)
	S.place(rudder_box,-102,-74,204,48,.5,1)
	tiller=TillerScale.new()
	rudder_box.add_child(tiller)
	tiller.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tiller.value_changed.connect(func(v): game.steer(v))
	tiller.drag_ended.connect(func(_m): tiller.value=0.)
	_build_sailing_controls()
	hint_panel=Panel.new()
	hud.add_child(hint_panel)
	hint_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hint_panel.add_theme_stylebox_override("panel",S.box(S.NAVY,S.CYAN,1,0))
	hint_label=S.label(hint_panel,"",20,S.IVORY,S.HEAD,true)
	hint_panel.hide()

func _deck_key(parent:Control, key:String, symbol:String, caption:String, action:Callable)->Button:
	var btn:=WatchKey.new()
	parent.add_child(btn)
	btn.configure(key,symbol,caption,action)
	btn.help_requested.connect(_show_hint)
	return btn

func _show_hint(words:String, area:Rect2) -> void:
	if mode!="sail": return
	WatchKey.fit_tooltip(hint_panel,hint_label,words)
	hint_panel.show()
	var x:=clampf(area.get_center().x-hint_panel.size.x*.5,18,size.x-hint_panel.size.x-18)
	var y:=area.position.y-hint_panel.size.y-7 if area.position.y>size.y*.5 else area.end.y+7
	hint_panel.position=Vector2(x,y)
	hint_time=2.8

func show_instruments() -> void:
	_shell("Instruments","ON WATCH",false)
	var st:Dictionary=game.state
	var obs:Dictionary=game.instruments
	S.label(content,"%s   ·   %s" % [st.boat,st.region],23,S.IVORY,S.HEAD,true)
	for row in [
		["compass","Heading","%03d°" % posmod(roundi(obs.get("compass",0)),360)],
		["speed","Boat speed","%.1f kn" % obs.get("speed_kn",0.)],
		["wind","True wind","%.0f kn   /   %03d°" % [obs.get("wind_kn",st.wind_knots),posmod(roundi(obs.get("wind_from",st.wind_dir)),360)]],
		["sail","Apparent wind","%.0f kn" % obs.get("apparent_wind_kn",0.)],
		["vane","Steering","Wind vane" if st.vane else "Hand tiller"],
		["weather","Weather",str(st.weather)]
	]:
		var line:=S.row(content,13)
		S.glyph(line,row[0],S.CYAN,24)
		var key:=S.label(line,row[1],21,S.IVORY,S.HEAD)
		key.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		S.label(line,row[2],22,S.IVORY,S.BODY)

func _build_sailing_controls() -> void:
	pilot_card=S.panel(hud,Color("#0b161ed6"))
	pilot_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	S.place(pilot_card,32,70,320,60)
	pilot_bearing=S.label(pilot_card,"",21,S.IVORY,S.HEAD)
	S.place(pilot_bearing,12,3,302,29)
	pilot_run=S.label(pilot_card,"",17,S.CYAN,S.BODY)
	S.place(pilot_run,12,31,302,25)
	vane_controls=S.row(hud,3)
	vane_controls.alignment=BoxContainer.ALIGNMENT_CENTER
	S.place(vane_controls,-125,-122,250,44,.5,1)
	_key(vane_controls,"−5°",_adjust_vane.bind(-5.),"vane_minus")
	vane_course=S.label(vane_controls,"",19,S.IVORY,S.HEAD)
	vane_course.custom_minimum_size.x=94
	vane_course.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	vane_course.add_theme_constant_override("outline_size",4)
	vane_course.add_theme_color_override("font_outline_color",S.NAVY)
	_key(vane_controls,"+5°",_adjust_vane.bind(5.),"vane_plus")
	sheet_panel=S.panel(hud,Color("#101c29f2"),Color("#627b82"),1)
	S.place(sheet_panel,-326,-179,296,86,1,1)
	sheet_feedback=S.label(sheet_panel,"",21,S.CYAN,S.HEAD)
	S.place(sheet_feedback,15,4,266,32)
	live_sheet=HSlider.new()
	live_sheet.min_value=0.
	live_sheet.max_value=1.
	live_sheet.step=.01
	live_sheet.scrollable=false
	live_sheet.accessibility_name="Mainsheet, tight to eased"
	live_sheet.tooltip_text="Left to haul in, right to ease out"
	sheet_panel.add_child(live_sheet)
	S.place(live_sheet,16,33,264,46)
	live_sheet.value_changed.connect(_set_live_sheet)
	sheet_panel.hide()

func _set_live_sheet(value:float) -> void:
	game.trim_under_sail(value)
	update_hud()

func quick_trim() -> void:
	sheet_panel.visible=not sheet_panel.visible
	update_hud()

func _toggle_vane() -> void:
	tiller.value=0.
	game.toggle_vane()
	update_hud()

func _adjust_vane(degrees:float) -> void:
	game.adjust_vane(degrees)
	update_hud()

func _sailing_feedback(st:Dictionary,obs:Dictionary) -> void:
	var helm:=physical_station=="helm"
	vane_key.visible=helm
	vane_controls.visible=helm and st.vane
	vane_key.due=bool(st.vane)
	var steering:="Sheet to tiller" if st.sheet_to_tiller else "Vane"
	var held_course:="%03d°"%posmod(roundi(st.course),360)
	vane_key.help_text("Release %s · V"%held_course if st.vane else "Hold current heading · V")
	vane_key.queue_redraw()
	vane_course.text="%s %s"%[steering,held_course]
	if not helm: sheet_panel.hide()
	live_sheet.set_value_no_signal(st.trim)
	var sheet_error:float=st.trim-float(obs.get("ideal_sheet",st.trim))
	var telltales:="Drawing"
	if absf(float(obs.get("apparent_wind",90.)))<18.: telltales="Head to wind"
	elif sheet_error>.09: telltales="Haul in"
	elif sheet_error<-.09: telltales="Ease out"
	sheet_feedback.text="Sheet %d%%   ·   %s"%[roundi(st.trim*100),telltales]
	sheet_key.due=sheet_panel.visible
	sheet_key.queue_redraw()
	pilot_card.visible=helm
	var bearing:float=st.recommended_course
	var stage:=int(st.departure_stage)
	var from_port:Vector2=game.world.sim.water_position-game.world.departure_marks.water_origin
	var pilotage:bool=not st.departure_position.is_empty() and stage<DepartureMarks.NAMES.size() and from_port.length()<=DepartureMarks.PILOTAGE_RANGE
	if pilotage:
		var offset:Vector2=DepartureMarks.anchor(stage)-from_port
		bearing=fposmod(rad_to_deg(atan2(offset.x,-offset.y)),360.)
		pilot_bearing.text="%s   %d m   %03d°"%[DepartureMarks.NAMES[stage],roundi(offset.length()),posmod(roundi(bearing),360)]
	else:
		pilot_bearing.text="%s   %03d°"%[st.region,posmod(roundi(bearing),360)]
	var made_good:=float(obs.track_speed_knots)*cos(deg_to_rad(float(obs.track_heading)-bearing))
	pilot_run.text="Yellow buoy   ·   %.1f kn closing"%made_good if pilotage else "%.1f kn made good   ·   %.1f nm run"%[made_good,st.run]

func _deck_legend(parent:Control) -> void:
	var keys:=S.row(parent,12)
	for pair in [["watch","Watch notes"],["stations","Stations"],["papers","Chart / log"]]:
		var item:=S.row(keys,5)
		item.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		S.glyph(item,pair[0],S.RUST,22)
		S.label(item,pair[1],17,S.INK,S.HEAD)

func _vitals(parent:Control,st:Dictionary) -> void:
	var row:=S.row(parent,12)
	for item in [["Rest","rest"],["Warmth","warmth"],["Stores","stores"]]:
		var column:=S.vbox(row,0)
		column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var value:=float(st.get(item[1],100))
		var title:=S.label(column,"%s  %d%%"%[item[0],roundi(value)],16,S.INK,S.HEAD)
		title.accessibility_name="%s %d percent"%[item[0],roundi(value)]
		S.meter(column,"level",value/100.0,S.RUST if value<30 else Color("#365a5c"))

func _cast_off_hint() -> void:
	if guided:
		_show_hint("Steer with the tiller or A / D. Pass close to the yellow buoys. Tap the clock to pass time.",tiller.get_global_rect())
		hint_time=7.

func _clear_page() -> void:
	if game and game.soundscape: game.soundscape.stop_radio()
	_erase(page)
	page = null
	content = null
	scroll = null
	tool_ui = null
	sailing_reading = null
	deck_check = null
	float_hook = null
	chart = null
	action_id = ""
	if game and game.playing:
		game.pause_watch(false)

func close_page() -> void:
	_clear_page()
	if game.playing:
		mode = "sail"
		station = ""
		game.world.set_station(physical_station)
		hud.visible=true
		update_hud()
		if not report.is_empty():
			notify_watch(report)
			report=""
	else:
		mode = "title"

func _fit_menu_sheet(card:Panel,shadow:Panel,body:VBoxContainer) -> void:
	if not is_instance_valid(card) or not is_instance_valid(shadow) or not is_instance_valid(body): return
	var height:=clampf(ceilf(body.get_combined_minimum_size().y)+136.0,203.0,597.0)
	card.offset_bottom=card.offset_top+height
	shadow.offset_bottom=shadow.offset_top+height

func _shell(title_words:String, index:String, paper:bool, wide:=false) -> void:
	_clear_page()
	look_drag=false
	game.steer(0)
	var ink:=S.INK if paper else S.IVORY
	var accent:=S.RUST if paper else S.AMBER
	page=Control.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter=Control.MOUSE_FILTER_STOP
	var shield:=ColorRect.new()
	shield.color=Color("#08142196") if wide else Color("#08142124")
	page.add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shield.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed and mode!="ending": close_page())
	var width:=918 if wide else 461
	var height:=642 if wide else 597
	var x:float=-width/2.0 if wide else -width-46.0
	var y:=36 if wide else 64
	var origin:=0.5 if wide else 1.0
	var shadow:=S.panel(page,Color("#06111c85"))
	S.place(shadow,x+5,y+6,width,height,origin,0)
	var card:=S.panel(page,Color("#ede7d3") if paper else Color("#101c29f5"))
	S.place(card,x,y,width,height,origin,0)
	card.clip_contents=true
	var strap:=_poster_rect(card,Color("#253844") if paper else Color("#263c4a"),0,0,width,31)
	_poster_rect(strap,S.AMBER,0,0,6,31)
	var head:=S.label(strap,index,18,S.IVORY,S.OSD)
	S.place(head,20,0,width-79,30)
	if paper:
		_index_stripe(card,11,32,1,Color("#b5776369"),height-32)
	var available:=width-98
	var measured:float=S.HEAD.get_string_size(title_words,HORIZONTAL_ALIGNMENT_LEFT,-1,40).x
	var title_size:=clampi(floori(40.0*available/maxf(1,measured)),26,40)
	page_name=S.label(card,title_words,title_size,ink,S.HEAD)
	S.place(page_name,23,40,available,56)
	var cross:=_key(card,"Close",close_page,"close","close",false,paper)
	cross.text=""
	cross.tooltip_text="Close"
	cross.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	S.place(cross,width-59,43,43,43)
	cross.visible=mode!="ending"
	_index_stripe(card,24,97,width-48,Color("#a4a392") if paper else Color("#526c76"),1.)
	_index_stripe(card,24,96,54,accent,3.)
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone=12
	card.add_child(scroll)
	S.inset(scroll,24,112,19,17)
	content=S.vbox(scroll,9)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not wide:
		var body:=content
		body.minimum_size_changed.connect(_fit_menu_sheet.bind(card,shadow,body),CONNECT_DEFERRED)
		_fit_menu_sheet.call_deferred(card,shadow,body)
	if game.playing:
		game.pause_watch(station in ["menu","debug"])
		hud.visible=false
		if mode!="ending": mode="page"

func _work_button(a:Dictionary,paper:bool,primary:bool) -> void:
	var glyphs={"trim":"sail","vane":"helm","reef":"sail","repair":"deck","sight":"sun","radio":"radio"}
	var id:String=a.id
	var symbol:String=glyphs.get(str(a.get("skill","")),"play" if primary else "")
	var btn:=_key(content,str(a.label),select_action.bind(a),id,symbol,primary,paper)
	btn.set_meta("action_id",id)
	btn.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	btn.custom_minimum_size.y=44
	btn.disabled=a.get("disabled",false)
	btn.tooltip_text=str(a.get("hint",""))
	btn.accessibility_description=btn.tooltip_text
	if id=="float":
		float_hook=btn
		_update_float_hook()

func _update_float_hook() -> void:
	float_hook.visible=game.state.encounter=="float" and not game.state.float_dropped and not game.state.float_back
	if not float_hook.visible: return
	var reach:float=game.voyage.float_rail_distance
	float_hook.disabled=reach>game.voyage.BOAT_HOOK_REACH
	float_hook.text="Mark and release the float"
	if float_hook.disabled:
		float_hook.text="Float out of reach" if is_inf(reach) else "Float   ·   %d m from the rail"%ceili(reach)
	float_hook.accessibility_name=float_hook.text

func update_hud() -> void:
	if not game.playing or not is_instance_valid(hud): return
	var st:Dictionary=game.state
	var obs:Dictionary=game.instruments
	if is_instance_valid(float_hook): _update_float_hook()
	clock_readout.clock_text=st.clock
	clock_readout.day=int(st.day)
	clock_readout.queue_redraw()
	compass.heading=float(obs.get("compass",st.course))
	compass.wind_from=float(obs.get("wind_from",st.wind_dir))
	compass.speed=float(obs.get("speed_kn",0.))
	compass.wind=float(obs.get("wind_kn",st.wind_knots))
	compass.vane=bool(st.vane)
	compass.queue_redraw()
	tiller.get_parent().visible=physical_station=="helm"
	sheet_key.visible=physical_station=="helm"
	_sailing_feedback(st,obs)
	if is_instance_valid(sailing_reading):
		sailing_reading.text="%.1f kn    /    %03d°"%[obs.get("speed_kn",0.),posmod(roundi(obs.get("compass",st.course)),360)]
		tool_ui.target=clampf(float(obs.get("ideal_sheet",tool_ui.target)),.08,.94)
		_update_work_reading()
	cue_card.due=guided and (st.active_story or not st.problems.is_empty())
	cue_card.unread=notice_unread
	cue_card.pictogram.self_modulate=S.AMBER if cue_card.due or notice_unread else S.IVORY
	cue_card.help_text("Watch notes and fast forward · Q")
	if notice_unread: cue_card.help_text(hud_notice)
	cue_card.queue_redraw()
	if mode=="sail" and game.is_ending(): show_ending()

func notify_watch(words:String) -> void:
	if not game.playing or words.is_empty(): return
	hud_notice=words
	notice_unread=true
	if is_instance_valid(cue_card):
		cue_card.unread=true
		cue_card.help_text(words)
		cue_card.queue_redraw()
		if mode=="sail":
			_show_hint(words,sheet_panel.get_global_rect() if sheet_panel.is_visible_in_tree() else cue_card.get_global_rect())
			hint_time=4.5

func _process(delta:float) -> void:
	if hint_time>0:
		hint_time-=delta
		if hint_time<=0 and is_instance_valid(hint_panel): hint_panel.hide()

func watch_card() -> void:
	station="watch"
	notice_unread=false
	var st:Dictionary=game.state
	_shell("Watch notes","%s   /   DAY %02d"%[st.watch.to_upper(),int(st.day)],true)
	_key(content,"Sail until "+str(st.next_watch_time),finish_action.bind("fast_forward",1.0,""),"fast_forward","clock",true,true)
	if st.hour>=6.:
		_key(content,"Sail to dawn",finish_action.bind("sail_to_dawn",1.0,""),"sail_to_dawn","sail",false,true)
	S.label(content,"Under way, the clock runs in real time. Standing a watch sails this course ahead to the time shown or an earlier event.",19,S.INK,S.BODY,true)
	if not str(st.story).is_empty(): _key(content,str(st.story_title),open_station.bind("story"),"station_story","story",false,true)
	if not hud_notice.is_empty():
		var latest:=S.label(content,hud_notice,21,S.RUST,S.PENCIL,true)
		latest.accessibility_name="Last notice. "+hud_notice
	S.rule(content,Color("#b2ac94"))
	var next:=str(st.next_station)
	_key(content,str(st.objective),open_station.bind(next),"station_"+next,next,false,true)
	S.label(content,str(st.hint),19,S.INK,S.BODY,true)
	_vitals(content,st)
	_key(content,"Boat stations",stations,"stations","stations",false,true)

func stations() -> void:
	station="stations"
	_shell("Boat stations","%s   /   DAY %02d"%[str(game.state.boat).to_upper(),int(game.state.day)],false)
	var next:String=game.state.next_station
	for pair in [["helm","deck"],["chart","radio"],["log","bunk"]]:
		var row:=S.row(content,9)
		for id:String in pair:
			var key:=_key(row,STATIONS[id],open_station.bind(id),"station_"+id,id,guided and id==next)
			key.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			key.custom_minimum_size.y=61
	var fittings:=S.row(content,9)
	for id:String in ["mast","bow"]:
		var key:=_key(fittings,id.capitalize(),look_station.bind(id),"station_"+id,"deck")
		key.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	S.rule(content,Color("#465f69"))
	for id:String in ["story","notebook","fleet"]:
		_key(content,STATIONS[id],open_station.bind(id),"station_"+id,id)

func look_station(id:String) -> void:
	physical_station=id
	close_page()

func _station_reading(id:String, data:Dictionary, paper:bool) -> void:
	var st:Dictionary=game.state
	var ink:=S.INK if paper else S.IVORY
	var body:=str(data.get("body",""))
	match id:
		"helm":
			var readout:=S.row(content,13)
			for entry in [["wind","%02d kn  /  %03d°"%[st.wind_knots,st.wind_dir]],["weather","%d hPa"%st.pressure]]:
				S.glyph(readout,entry[0],S.CYAN,21)
				S.label(readout,entry[1],24,S.IVORY,S.OSD)
			body=str(st.forecast)
			if not str(st.fatigue).is_empty(): body+="\n"+str(st.fatigue)
			if not str(st.event_text).is_empty(): body+="\n"+str(st.event_text)
		"bunk":
			_vitals(content,st)
			var lines:=body.split("\n")
			body="\n".join(lines.slice(1)) if lines.size()>1 else ""
		"notebook":
			var notes:Array=st.notebook
			body=str(notes.back().text) if not notes.is_empty() else "No observations yet."
		"radio":
			if not st.worked.has("tune"): body="Fleet schedule   18:00    •    Battery %d%%"%roundi(st.battery)
		"deck":
			if st.problems.is_empty():
				body="Spares aboard   %d"%int(st.spares)
				if not str(st.encounter_text).is_empty(): body+="\n"+str(st.encounter_text)
				if not str(st.event_text).is_empty(): body+="\n"+str(st.event_text)
				if not st.bodges.is_empty(): body+="\n"+str(st.bodges.back().title)
	var already_printed:=not report.is_empty() and not str(data.body).contains(report) and report.contains(body)
	if not body.is_empty() and not already_printed:
		S.label(content,body,23 if id in ["log","notebook","story"] else 18,ink,S.SERIF if id in ["log","story"] else (S.PENCIL if id=="notebook" else S.BODY),true)

func open_station(id:String,keep_scroll:=0) -> void:
	if STATIONS.has(station) and id!=station: report=""
	station=id
	var data:Dictionary=game.voyage.panel(id)
	var paper:=id in ["chart","log","bunk","fleet","story","notebook"]
	physical_station=CAMERA.get(id,"helm")
	game.world.set_station(physical_station)
	_shell(str(data.get("title",STATIONS.get(id,"Watch"))),"%s   /   DAY %02d"%[str(game.state.boat).to_upper(),game.state.day],paper)
	if not report.is_empty() and not str(data.body).contains(report):
		S.label(content,report,21 if paper else 18,S.RUST if paper else S.AMBER,S.PENCIL if paper else S.BODY,true)
		S.rule(content,Color("#aaa68f") if paper else Color("#425965"))
	_station_reading(id,data,paper)
	var actions:Array=data.get("actions",[])
	for i in actions.size(): _work_button(actions[i],paper,i==0)
	match id:
		"chart":
			_key(content,"Passage chart",show_chart,"chart","chart",false,true)
			if not game.state.get("sight_working",{}).is_empty(): _key(content,"Sight working",show_sight_form,"sight_form","sun",false,true)
		"log": _key(content,"Earlier entries",records.bind("journal"),"journal","log",false,true)
		"notebook":
			if not game.state.notebook.is_empty(): _key(content,"All observations",records.bind("notebook"),"observations","notebook",false,true)
		"radio":
			if game.state.worked.get("tune",false) and not game.state.worked.get("plot",false):
				var plot:=_key(content,"Plot a fix",plot_fleet,"plot_fleet","chart")
				content.move_child(plot,1 if report.is_empty() else mini(3,content.get_child_count()-1))
		"bunk": _key(content,"Barograph",pressure_trace,"pressure","weather",false,true)
	_key(content,"Stations",stations,"stations","stations",false,paper)
	if keep_scroll>0: scroll.set_deferred("scroll_vertical",keep_scroll)

func select_action(a: Dictionary) -> void:
	var id: String=a.id
	var skill := str(a.get("skill",""))
	report=""
	if id=="rounds":
		round_step=DeckRound.fitting_for(game.state)
		round_scores.clear()
		deck_round()
	elif skill in ["trim","sight","radio","reef","repair","vane"]:
		_work(a)
	elif id in ["break_seal","gps","open_gps","unseal","break_gps"]:
		confirm_action(a,"Breaking the seal records your retirement from the race. You can keep sailing.")
	else:
		finish_action(id,1.0,skill)

func confirm_action(a:Dictionary,explanation:String) -> void:
	_shell("Emergency GPS","RACE RULES",true)
	S.label(content,explanation,24,S.INK,S.SERIF,true)
	_key(content,str(a.label),finish_action.bind(str(a.id),1.0,""),str(a.id),"compass",true,true)
	_key(content,"Leave sealed",open_station.bind(station),"cancel","back",false,true)

func _work(a:Dictionary) -> void:
	_shell(str(a.get("label","Instrument")),str(STATIONS.get(station,"On watch")).to_upper()+"   /   "+str(game.state.boat).to_upper(),false)
	mode="instrument"
	action_id=str(a.id)
	action_skill=str(a.skill)
	if action_skill=="reef": game.world.set_station("mast")
	if action_skill=="sight": game.world.set_station("sight")
	tool_ui=Instrument.new()
	content.add_child(tool_ui)
	tool_ui.setup(action_skill,action_id,game.state,game.instruments)
	S.label(content,tool_ui.instruction(),18,S.IVORY,S.BODY,true)
	if action_skill=="trim":
		sailing_reading=S.label(content,"",22,S.CYAN,S.OSD)
	var knobs:=S.row(content,6)
	if action_skill in ["reef","repair"]:
		_key(knobs,"Haul line" if action_skill=="reef" else "Next point",tool_ui.nudge.bind(1.0),"nudge_up","deck")
	else:
		for row in [["−",-0.025,"nudge_down"],["+",0.025,"nudge_up"]]:
			var b:=_key(knobs,row[0],tool_ui.nudge.bind(row[1]),row[2])
			b.custom_minimum_size.x=66
			b.alignment=HORIZONTAL_ALIGNMENT_CENTER
			b.accessibility_name="Decrease" if row[1]<0 else "Increase"
	tool_reading=S.label(knobs,"",21,S.CYAN,S.OSD)
	tool_reading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tool_reading.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	tool_button=_key(content,tool_ui.confirm_word(),_confirm_work,"apply","play",true)
	tool_ui.adjusted.connect(_instrument_changed)
	tool_ui.worked.connect(func(): game.soundscape.play_cue("winch" if action_skill=="reef" else "repair"))
	_instrument_changed(tool_ui.value)
	if action_skill=="trim": update_hud()

func _instrument_changed(_v:float) -> void:
	if not is_instance_valid(tool_ui): return
	_update_work_reading()
	if action_skill=="trim": game.preview_sheet(tool_ui.value)

func _update_work_reading() -> void:
	tool_button.disabled=not tool_ui.can_finish()
	if action_skill=="trim":
		tool_reading.text="%d%% eased"%roundi(tool_ui.value*100.)
	elif action_skill=="vane":
		tool_reading.text="%03d°"%posmod(roundi(tool_ui.value*360.),360)
	elif action_skill=="radio":
		tool_reading.text="RACE NET" if tool_ui.can_finish() else ""
	elif action_skill=="sight":
		tool_reading.text="ON MARK" if tool_ui.quality()>0.92 else ("WORKABLE" if tool_ui.can_finish() else "ADJUST")
	else:
		tool_reading.text="READY" if tool_ui.can_finish() else ""

func _confirm_work() -> void:
	if not tool_ui.can_finish(): return
	if tool_ui.more_readings():
		game.soundscape.play_cue("pencil")
		return
	finish_action(action_id,tool_ui.result_quality(),action_skill)

func finish_action(id: String, quality: float, skill: String) -> void:
	var last_station:=station
	var previous_event: String=game.state.event
	game.pause_watch(false)
	var reading: float=tool_ui.value if is_instance_valid(tool_ui) else -1.0
	var result: String=game.take_action(id,quality,skill,reading,round_scores if id=="rounds" else {})
	report=result
	if game.is_ending():
		show_ending()
		return
	if game.state.event!=previous_event and not str(game.state.event).is_empty() and not game.state.event_text.is_empty():
		physical_station="deck"
		report=str(game.state.event_text)
		close_page()
		return
	if id in ["circle","heave_lights","hold_lights","board"]:
		physical_station="golondrina" if id=="board" else "deck"
		close_page()
		return
	if id=="start_ines":
		physical_station="helm"
		close_page()
		_cast_off_hint()
		return
	if id in ["fast_forward","sail_to_dawn"] or game.state.day!=game.last_day_before_act:
		physical_station="helm"
		close_page()
	else:
		open_station(last_station if STATIONS.has(last_station) else str(game.state.next_station))
		if id=="tune": game.soundscape.say_radio(str(game.state.radio_msg))
		if id=="phone": game.soundscape.say_radio(str(game.state.family))

func deck_round() -> void:
	var check:Array=DeckRound.CHECKS[round_step]
	game.world.set_station(check[2])
	_shell(check[1],"DECK INSPECTION",false)
	deck_check=DeckRound.new()
	content.add_child(deck_check)
	deck_check.setup(round_step,game.state)
	deck_check.adjusted.connect(_pose_deck_check)
	_pose_deck_check()
	_key(content,"Record inspection",_finish_deck_check,"round_next","deck",true)

func _pose_deck_check() -> void:
	game.world.pose_deck_work(round_step,deck_check.travel,deck_check.keeper)

func _finish_deck_check() -> void:
	round_scores[DeckRound.CHECKS[round_step][0]]=deck_check.quality()
	finish_action("rounds",1.0,"")

func plot_fleet() -> void:
	_shell("Fleet fixes","HF   /   MOIRA PENROSE",true)
	var st:Dictionary=game.state
	marks_done.clear()
	for mark in st.marks:
		if mark.get("day",0)==st.day: marks_done[str(mark.get("boat",mark.get("title","")))]=true
	for boat in st.fleet:
		if str(boat.get("status","")).begins_with("Refitting"): continue
		var suffix:="   ✓" if boat.get("plotted",false) or marks_done.has(boat.boat) else ""
		_key(content,str(boat.boat)+suffix,plot_one.bind(boat),"boat_"+str(boat.boat),"sail",false,true)
	_key(content,"HF radio",open_station.bind("radio"),"station_radio","back",false,true)

func pos_text(point: Vector2) -> String:
	return "%.2f° %s   %.2f° %s" % [absf(point.y),"S" if point.y<0 else "N",absf(point.x),"W" if point.x<0 else "E"]

func plot_one(boat:Dictionary) -> void:
	_shell(str(boat.boat),"PLOTTING SHEET   /   FLEET BEACON",true,true)
	S.label(content,"HQ   "+pos_text(Vector2(boat.lon,boat.lat)),23,S.INK,S.OSD)
	chart=Chart.new()
	chart.clip_contents=true
	content.add_child(chart)
	chart.custom_minimum_size.y=314
	chart.configure(game.state)
	chart.set_working_area(boat.lon,boat.lat)
	var readout:=S.label(content,"Tap where latitude and longitude cross.",20,S.INK,S.PENCIL,true)
	var row:=S.row(content)
	var save_mark:=_key(row,"Mark position",func():
		if game.voyage.plot_boat(boat.boat,chart.pencil_at.y,chart.pencil_at.x):
			game.soundscape.play_cue("pencil")
			game._sync()
			plot_fleet(),"record_position","chart",true,true)
	save_mark.disabled=true
	chart.pencil_moved.connect(func(point):
		readout.text="Pencil   "+pos_text(point)
		save_mark.disabled=false)
	_key(row,"Fleet list",plot_fleet,"plot_fleet","back",false,true)

func records(which:String) -> void:
	_shell("Ship’s log" if which=="journal" else "Field notebook",str(game.state.boat).to_upper()+"   /   PASSAGE RECORD",true,true)
	var entries:Array=game.state.get(which,[])
	if entries.is_empty(): S.label(content,"The first page is still clean.",27,S.INK,S.PENCIL)
	for i in range(entries.size()-1,-1,-1):
		var item=entries[i]
		var row:=S.row(content,18)
		var date_text:="DAY %02d"%int(item.get("day",0)) if item is Dictionary else ""
		S.label(row,date_text,20,S.RUST,S.OSD).custom_minimum_size.x=79
		var entry:=S.vbox(row,1)
		entry.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if which=="notebook" and item is Dictionary: S.label(entry,str(item.get("title","")),25,S.INK,S.HEAD,true)
		var words:=str(item.get("text",item.get("note",""))) if item is Dictionary else str(item)
		S.label(entry,words,24,S.INK,S.PENCIL,true)
		S.rule(content,Color("#b1b5a3"))

func show_sight_form() -> void:
	var form:Dictionary=game.state.get("sight_working",{})
	if form.is_empty(): return
	_shell("Sight reduction","NAVIGATION   /   WORKING SHEET",true,true)
	S.label(content,"%s    •    %s" % [form.get("utc_date",""),game.state.boat],19,S.RUST,S.MONO)
	var observations:Array=form.get("bodies",[])
	if observations.is_empty(): observations=[form]
	for observation in observations:
		if not observation is Dictionary: continue
		S.label(content,str(observation.get("body","Sun")),29,S.INK,S.SERIF)
		var rows:=[
			["Chronometer",str(observation.get("chronometer",""))],
			["Sextant altitude","%.3f°" % float(observation.get("altitude",0))],
			["Almanac declination","%+.3f°" % float(observation.get("declination",0))],
			["Corrected / computed altitude","%.3f°  /  %.3f°" % [float(observation.get("observed_altitude",0)),float(observation.get("computed_altitude",0))]],
			["Bearing and intercept","%03d°   %.1f nm %s" % [roundi(observation.get("azimuth",0)),absf(observation.get("intercept_nm",0)),"toward" if float(observation.get("intercept_nm",0))>=0 else "away"]]
		]
		for line in rows:
			var line_row:=S.row(content)
			var key:=S.label(line_row,line[0],17,S.INK,S.PRINT)
			key.custom_minimum_size.x=260
			S.label(line_row,line[1],17,S.INK,S.MONO)
		S.label(content,str(observation.get("explanation","")),20,S.INK,S.PENCIL,true)
		S.rule(content,Color("#acb09c"))
	_key(content,"Chart table",open_station.bind("chart"),"station_chart","back",false,true)

func show_chart() -> void:
	_shell("Passage chart","ANNIVERSARY GLOBE   /   GENERAL TRACK",true,true)
	chart=Chart.new()
	content.add_child(chart)
	chart.clip_contents=true
	chart.custom_minimum_size=Vector2(0,392)
	chart.configure(game.state)
	var caption:="Drag to pan."
	if not game.state.get("kit_track",[]).is_empty() and game.state.boat=="Pétrel":
		caption="Solid pencil • Pétrel     Dashed pencil • Meridian     Crosses • fleet and notebook"
	var detail:=S.label(content,caption+" Tap a pencil mark.",19,S.INK,S.PENCIL,true)
	chart.inspected.connect(func(words): detail.text=words)
	var r:=S.row(content)
	chart_scale_button=S.button(r,"Enlarge latest fix",func():
		chart.magnify()
		chart_scale_button.text="Show whole route" if chart.zoom>1.5 else "Enlarge latest fix",false,true)
	_key(r,"Chart table",open_station.bind("chart"),"station_chart","back",false,true)

func handbook(from_title:=false,chapter:=0) -> void:
	var leaves:=[
		["Boat controls","helm","Drag the view to look around. Choose a station to move there. On deck, the rounds take you from the cockpit to the mast and bow. Hold an icon to see its name.","Tiller    A / D     •     Stations    Tab"],
		["Sails and wind","sail","The sheet is the rope that turns the sail. Haul or ease the mainsheet while watching the speed log and telltales. If the boat leans hard and keeps turning into the wind, shorten sail.","Reef    Make the sail smaller to keep the boat upright and easier to steer."],
		["Self-steering","compass","Steer the course you want and engage the vane to hold it. The two bearing keys move the set course five degrees at a time. Open Watch notes to sail ahead to the next watch.","Balance helper    Sets a steady sail and course."],
		["Sights and charts","chart","The compass gives direction. The speed log counts miles. Touch the reflected Sun to the horizon with the sextant. Cross a morning line with a noon sight for a better fix.","Dead reckoning    Position estimated from course and distance."],
		["Fleet radio","radio","Select the race net on the HF receiver at 18:00. Copy the fleet positions and choose a reply. Other skippers remember what you tell them.","18:00    Race HQ schedule"],
		["Repairs and sleep","bunk","Check the deck for chafe, leaks and torn seams. A spare costs one kit. A makeshift repair stays with the boat. At night, choose short naps under sail or heave-to for a longer sleep.","Heave-to    Slow down for a longer sleep."],
		["Keyboard","menu","1–6   Cockpit, deck, chart, radio, log, bunk.\nW/S   Haul/ease sheet     V   Hold/release heading\nTab   Stations     Q   Watch notes / pass time     C   Chart     L   Papers\nEsc   Close or pause     ← / →   Adjust an instrument.","All instruments also have touch controls."]]
	chapter=clampi(chapter,0,leaves.size()-1)
	_shell("Skipper’s handbook","ABOARD   /   1998 EDITION",true,true)
	_deck_legend(content)
	var spread:=S.row(content,22)
	var tabs:=S.vbox(spread,4)
	tabs.custom_minimum_size.x=244
	for i in leaves.size():
		_key(tabs,leaves[i][0],handbook.bind(from_title,i),"chapter_%d"%i,leaves[i][1],i==chapter,true)
	var leaf:=S.vbox(spread,11)
	leaf.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	S.label(leaf,leaves[chapter][0],36,S.INK,S.SERIF,true)
	S.label(leaf,leaves[chapter][2],23,S.INK,S.BODY,true)
	S.rule(leaf,Color("#b0aa93"))
	S.label(leaf,leaves[chapter][3],22,S.RUST,S.PENCIL,true)
	_key(content,"Back",close_page,"back","back",false,true)

func pressure_trace() -> void:
	_shell("Barograph","CABIN   /   PRESSURE RECORD",true)
	var samples:Array=game.state.get("pressure_history",[])
	var graphic:=Control.new()
	graphic.custom_minimum_size.y=172
	content.add_child(graphic)
	graphic.draw.connect(func():
		var w:=graphic.size.x
		graphic.draw_rect(Rect2(0,0,w,172),Color("#e4ddc7"))
		for pressure in [1030,1020,1010,1000,990]:
			var y:float=11.0+(1030-pressure)*3.3
			graphic.draw_string(S.OSD,Vector2(5,y+5),str(pressure),HORIZONTAL_ALIGNMENT_LEFT,-1,14,S.INK)
			graphic.draw_line(Vector2(42,y),Vector2(w-6,y),Color("#b0b3a0"),1)
		var previous:=Vector2.ZERO
		for i in samples.size():
			var hpa:=float(samples[i].get("pressure",1015) if samples[i] is Dictionary else samples[i])
			var point:=Vector2(45+i*(w-55)/maxf(1,samples.size()-1),clampf(11.0+(1030.0-hpa)*3.3,3,168))
			if i>0: graphic.draw_line(previous,point,S.RUST,2,true)
			graphic.draw_circle(point,2.6,S.INK)
			previous=point)
	S.label(content,"%d hPa   /   %s"%[roundi(game.state.pressure),game.state.weather],25,S.INK,S.OSD,true)
	S.label(content,"A falling glass warns of a front. Reef before it reaches you.",22,S.INK,S.PENCIL,true)

func pause_menu() -> void:
	station="menu"
	_shell("Off watch","%s   /   DAY %02d"%[str(game.state.boat).to_upper(),int(game.state.day)],true)
	_key(content,"Return to watch",close_page,"sail","play",true,true)
	var sheets:=S.row(content)
	for data in [["Chart",show_chart,"chart"],["Log",records.bind("journal"),"log"],["Handbook",handbook,"book"]]:
		var key:=_key(sheets,data[0],data[1],data[2],data[2],false,true)
		key.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_key(content,"Debug voyage",debug_menu,"debug","weather",false,true)
	S.rule(content,Color("#b1ac98"))
	for item in [["Guidance",guided,toggle_guidance,"guidance","watch"],["Sound",not muted,toggle_sound,"sound","sound"],["Fleet voices",radio_voice,toggle_voice,"voice","radio"]]:
		var text:="%s   /   %s"%[item[0],"On" if item[1] else "Off"]
		_key(content,text,item[2],item[3],item[4],false,true)
	_key(content,"Save & quit",exit_to_title,"save_quit","back",false,true)
	_deck_legend(content)

func debug_menu(category:String="") -> void:
	station="debug"
	var categories:={"weather":"Weather","wind":"Wind direction","event":"Story events","encounter":"Sightings","breakdown":"Gear failures"}
	_shell(str(categories.get(category,"Debug voyage")),"VOYAGE TOOLS",false)
	if category.is_empty():
		S.label(content,"Changes apply to the current voyage.",18,S.IVORY,S.BODY,true)
		for id:String in categories:
			_key(content,categories[id],debug_menu.bind(id),"debug_"+id,"",false)
		return
	_key(content,"All debug tools",debug_menu,"debug_back","back")
	var choices:Dictionary
	match category:
		"weather":
			choices={}
			for name:String in SeaBook.WEATHER: choices[name]=name
		"wind":
			choices={"-65":"Port bow","65":"Starboard bow","-90":"Port beam","90":"Starboard beam","180":"Astern","0":"Dead ahead"}
		"event":
			choices={"clear":"Clear current event"}
			for id:String in SeaBook.EVENTS: choices[id]=SeaBook.EVENTS[id][0]
		"encounter":
			choices={"clear":"Clear current sighting"}
			for id:String in SeaBook.ENCOUNTERS: choices[id]=SeaBook.ENCOUNTERS[id][0]
		"breakdown":
			choices={}
			for id:String in SeaBook.REPAIRS: choices[id]=SeaBook.REPAIRS[id][0]
	for id:String in choices:
		var key:=_key(content,choices[id],_debug_apply.bind(category,id),"debug_option_"+id)
		key.custom_minimum_size.y=44

func _debug_apply(category:String,id:String) -> void:
	game.debug_apply(category,id)
	if game.is_ending():show_ending()
	else:close_page()

func toggle_guidance() -> void:
	guided=not guided
	_settings()
	pause_menu()

func toggle_voice() -> void:
	radio_voice=not radio_voice
	game.soundscape.set_radio_voice_enabled(radio_voice)
	_settings()
	pause_menu()

func toggle_sound() -> void:
	muted=not muted
	game.soundscape.set_muted(muted)
	_settings()
	pause_menu()

func exit_to_title() -> void:
	if not game.voyage.save_game():
		notify_watch("The log could not be saved.")
		close_page()
		return
	game.playing=false
	title()

func show_ending() -> void:
	mode="ending"
	var endkey := str(game.state.get("ending",""))
	station="story"
	var ending: Dictionary=game.voyage.panel("story")
	match endkey:
		"last_calm": game.world.set_station("deck")
		"home_port": game.world.set_station("home")
		"credits": game.world.set_station("exterior")
		"final_chart": game.world.set_station("chart")
	_shell(str(ending.get("title","The last watch")),"ANNIVERSARY GLOBE   /   %s" % game.state.boat.to_upper(),true,endkey=="final_chart")
	mode="ending"
	if endkey=="final_chart":
		chart=Chart.new()
		chart.clip_contents=true
		content.add_child(chart)
		chart.custom_minimum_size.y=335
		chart.configure(game.state)
		var detail:=S.label(content,"Solid pencil  ·  Pétrel      Blue dashes  ·  Meridian      Tap a mark to read its date.",19,S.INK,S.PENCIL,true)
		chart.inspected.connect(func(words): detail.text=words)
		var timeline:=S.row(content,12)
		var date_label:=S.label(timeline,"Through day %02d" % game.state.day,16,S.INK,S.MONO)
		date_label.custom_minimum_size.x=161
		var dates:=HSlider.new()
		dates.min_value=1.0
		dates.max_value=float(game.state.day)
		dates.value=dates.max_value
		dates.custom_minimum_size.y=40
		dates.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		timeline.add_child(dates)
		dates.value_changed.connect(func(value):
			date_label.text="Through day %02d" % roundi(value)
			chart.set_date(roundi(value)))
	S.label(content,str(ending.get("body","")),24,S.INK,S.SERIF,true)
	if endkey=="credits":
		S.rule(content,Color("#b2b4a2"))
		S.label(content,"SLACK WATER",38,S.INK,S.TITLE)
		S.label(content,"Game design   /   Matthew Koski",18,S.INK,S.HEAD)
	for a in ending.get("actions",[]): _work_button(a,true,true)
	if endkey in ["final_chart","credits"]:
		_key(content,"Save & quit",exit_to_title,"save_quit","back",false,true)

func lap_papers() -> void:
	if is_instance_valid(lap): _erase(lap)
	lap=null
	lap_index=(lap_index+1)%3
	if lap_index==0: return
	lap=S.panel(hud,S.PAPER,Color("#99a192"),1)
	S.place(lap,28,-363,338,204,0,1)
	if lap_index==1:
		var small:=Chart.new()
		lap.add_child(small)
		S.inset(small,8,8,8,33)
		small.clip_contents=true
		small.configure(game.state)
		var caption:=S.label(lap,"Passage chart    /    Papers for log",15,S.INK,S.PENCIL)
		S.place(caption,10,172,326,25)
	else:
		var log_title:=S.label(lap,"Day %02d   /   Passage log" % game.state.day,23,S.INK,S.SERIF)
		S.place(log_title,13,10,312,30)
		var entry: String=game.state.get("objective","")
		var journal: Array=game.state.get("journal",[])
		if not journal.is_empty(): entry=str(journal.back().get("text",entry))
		var note:=S.label(lap,entry,21,S.INK,S.PENCIL,true)
		S.place(note,13,49,308,132)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and game.playing and mode=="sail" and physical_station=="helm":
		match e.physical_keycode:
			KEY_W, KEY_S:
				_set_live_sheet(clampf(float(game.state.trim)+(-.04 if e.physical_keycode==KEY_W else .04),0.,1.))
				get_viewport().set_input_as_handled()
				return
			KEY_V:
				if not e.echo: _toggle_vane()
				get_viewport().set_input_as_handled()
				return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE:
			if mode=="ending": return
			if is_instance_valid(page): close_page()
			elif game.playing: pause_menu()
			get_viewport().set_input_as_handled()
			return
		if e.keycode==KEY_F10 and game.playing and mode!="ending":
			debug_menu()
			get_viewport().set_input_as_handled()
			return
		if mode!="sail" or not game.playing: return
		match e.keycode:
			KEY_TAB: stations()
			KEY_Q,KEY_T: watch_card()
			KEY_C: show_chart()
			KEY_L: lap_papers()
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:
				open_station(["helm","deck","chart","radio","log","bunk"][e.keycode-KEY_1])
			_: return
		get_viewport().set_input_as_handled()
	if mode!="sail" or not game.playing: return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		look_drag=e.pressed
	elif e is InputEventMouseMotion and look_drag and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		game.world.look_by(e.relative)
