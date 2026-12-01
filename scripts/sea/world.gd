extends Node3D

const Sailing := preload("res://scripts/sea/sailing.gd")
const SeaBook:=preload("res://scripts/voyage/almanac.gd")
const Sights := preload("res://scripts/voyage/sights.gd")
const Deck := preload("res://scripts/sea/deck.gd")
const BowWash := preload("res://scripts/sea/bow_wash.gd")
const Activity := preload("res://scripts/sea/encounters.gd")
const MERIDIAN := preload("res://assets/models/meridian.glb")
const PETREL := preload("res://assets/models/petrel.glb")
const CABIN := preload("res://assets/models/cabin.glb")
const FALMOUTH := preload("res://assets/models/falmouth.glb")
const WATER := preload("res://shaders/sea/water.gdshader")
const SKY := preload("res://shaders/sea/sky.gdshader")

const INSIDE := ["chart","radio","cabin","berth","log","stores","barograph","timer","bunk","logbook","notebook"]
# Camera position and point of interest, in hull space.
const STATIONS := {
	"helm":[Vector3(.20,2.21,3.43),Vector3(-.31,1.69,-6.8)],
	"deck":[Vector3(-1.08,2.16,.88),Vector3(-.16,1.49,-6.5)],
	"mast":[Vector3(.85,2.26,-.03),Vector3(-.32,2.82,-2.0)],
	"exterior":[Vector3(12.7,6.1,14.65),Vector3(0,3.56,-.37)],
	"title":[Vector3(10.7,4.55,-11.3),Vector3(-.25,3.22,-.25)],
	"home":[Vector3(.53,2.30,3.61),Vector3(-1.16,1.70,-5.4)],
	"sight":[Vector3(-1.28,2.36,.47),Vector3(-1.28,2.33,-10)],
	"chart":[Vector3(.23,1.55,-.48),Vector3(.24,.94,-1.24)],
	"radio":[Vector3(.34,1.48,-.58),Vector3(.47,1.32,-1.83)],
	"cabin":[Vector3(.63,1.45,1.48),Vector3(-.22,1.17,-1.46)],
	"berth":[Vector3(.56,1.40,.83),Vector3(-1.02,.68,-.14)],
	"golondrina":[Vector3(.71,2.21,2.41),Vector3(-.31,1.09,-1.7)]
}

var sim := Sailing.new()
var camera:=Camera3D.new()
var hull:=Node3D.new()
var sea:=MeshInstance3D.new()
var sky_mat:=ShaderMaterial.new()
var sea_mat:=ShaderMaterial.new()
var sun:=DirectionalLight3D.new()
var cabin:Node3D
var coast:Node3D
var body:Node3D
var deck_finishes:Array[StandardMaterial3D]=[]
var deck_wet:=false
var main_rig:=Node3D.new()
var head_rig:=Node3D.new()
var staysail:MeshInstance3D
var main_cloth:MeshInstance3D
var jib:MeshInstance3D
var tiller:=Node3D.new()
var windvane:=Node3D.new()
var masthead:=Node3D.new()
var telltale:Node3D
var weather_env:=Environment.new()
var instruments:Dictionary
var station:="helm"
var boat_name:="Meridian"
var conditions:Dictionary={}
var weather_name:=""
var look_offset:=Vector2.ZERO
var camera_snap:=true
var climate_clock:=1.0
var sky_night:=0.0
var coastal:=true
var home:=false
var coast_origin:=Vector2.ZERO
var bow_wash:=BowWash.new()
var wake_timer:=0.0
var wake_history:=PackedVector2Array()
var momentary_lights:=false
var damage:=0.0
var activity:=Activity.new()
var rain:CPUParticles3D
var mounted:=false
var lines:Array[MeshInstance3D]=[]
var sail_cover:MeshInstance3D
var quay:=Node3D.new()
var marker:Node3D
var deck_prop:Node3D
var cabin_repairs:Node3D
var signal_needle:=Node3D.new()
var broken_mast:=false
var last_shape:=""
var inside_light:=OmniLight3D.new()
var table_light:=OmniLight3D.new()
var stamp_day:=-1
var walking:=false
var walk_position:=Vector3.ZERO
var walk_side:=1.
var reaction:=""
var reaction_time:=0.
var reaction_turn:=0.
var requested_tiller:=0.
var requested_vane:=true
var requested_course:=208.

func _ready()->void:
	add_child(hull)
	hull.name="Working boat"
	_build_sea()
	add_child(bow_wash)
	bow_wash.setup(sea_mat)
	add_child(camera)
	camera.current=true
	camera.near=.045
	camera.far=2900
	camera.fov=65
	cabin=CABIN.instantiate()
	add_child(cabin)
	cabin.position=Vector3(0,-26,0)
	Deck.fit_surfaces(cabin)
	_build_signal_meter()
	Deck.sign_on(cabin,Vector3(-.47,1.055,-2.026),Vector2(.34,.255))
	for light:OmniLight3D in [inside_light,table_light]:
		cabin.add_child(light)
		light.light_color=Color("#ffda9d")
		light.omni_attenuation=.85
		light.omni_range=5.
		light.shadow_enabled=false
	inside_light.position=Vector3(.72,1.64,-1.66)
	inside_light.light_energy=.80
	table_light.position=Vector3(-1.0,1.40,.77)
	table_light.light_color=Color("#b4cdd9")
	table_light.light_energy=.56
	coast=FALMOUTH.instantiate()
	add_child(coast)
	coast.scale=Vector3(1.4,1.4,1.4)
	add_child(activity)
	activity.build()
	_build_boat()
	rain=_build_rain()
	add_child(rain)
	rain.position.y=6.
	_build_quay()
	var screen:=CanvasLayer.new()
	screen.layer=0
	add_child(screen)
	var tape:=ColorRect.new()
	tape.mouse_filter=Control.MOUSE_FILTER_IGNORE
	screen.add_child(tape)
	tape.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var finish:=ShaderMaterial.new()
	if OS.has_feature("mobile"):
		finish.shader=preload("res://shaders/sea/tape_mobile.gdshader")
	else:
		finish.shader=preload("res://shaders/sea/tape.gdshader")
	tape.material=finish
	mounted=true
	set_conditions(conditions)
	_place_coast()
	set_station(station)
	_update_environment()
	_physics_process(1./60.)
	_process(0.)

func _build_sea()->void:
	var world_env:=WorldEnvironment.new()
	world_env.environment=weather_env
	add_child(world_env)
	var sky:=Sky.new()
	sky_mat.shader=SKY
	sky.sky_material=sky_mat
	sky.radiance_size=Sky.RADIANCE_SIZE_64
	weather_env.background_mode=Environment.BG_SKY
	weather_env.sky=sky
	weather_env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	weather_env.ambient_light_color=Color("#c6d0cf")
	weather_env.ambient_light_energy=.78
	weather_env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	weather_env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	weather_env.tonemap_exposure=1.0
	weather_env.fog_enabled=true
	weather_env.fog_sky_affect=0.0
	weather_env.fog_light_color=Color("#a5b6b6")
	weather_env.fog_density=.0013
	add_child(sun)
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=40.
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias=.045
	sun.light_angular_distance=.36
	sea.mesh=Deck.water_mesh()
	sea_mat.shader=WATER
	sea_mat.set_shader_parameter("wave_x",Sailing.WAVE_X)
	sea_mat.set_shader_parameter("wave_z",Sailing.WAVE_Z)
	sea_mat.set_shader_parameter("wave_k",Sailing.WAVE_K)
	sea_mat.set_shader_parameter("wave_omega",Sailing.WAVE_OMEGA)
	sea_mat.set_shader_parameter("wave_amplitude",Sailing.BASE_AMPLITUDE)
	sea_mat.set_shader_parameter("wave_sharpness",Sailing.WAVE_SHARPNESS)
	sea_mat.set_shader_parameter("wave_phase",Sailing.WAVE_PHASE)
	sea_mat.set_shader_parameter("ripple_map",preload("res://assets/textures/ripple_facets.webp"))
	sea.material_override=sea_mat
	sea.extra_cull_margin=15
	sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

func _build_boat()->void:
	if is_instance_valid(body):
		hull.remove_child(body)
		body.queue_free()
	body=(PETREL if boat_name=="Pétrel" else MERIDIAN).instantiate()
	var petrel:=boat_name=="Pétrel"
	sea_mat.set_shader_parameter("hull_scale",Vector2(1.025,1.045) if petrel else Vector2.ONE)
	sea_mat.set_shader_parameter("topside_reflectance",Color("#243d4d") if petrel else Color("#d6d2b9"))
	sea_mat.set_shader_parameter("boot_reflectance",Color("#c3a365") if petrel else Color("#253f44"))
	sea_mat.set_shader_parameter("boot_waterline",sim.load_waterline)
	hull.add_child(body)
	deck_finishes=Deck.fit_surfaces(body)
	deck_wet=false
	instruments=Deck.deck_instruments(body)
	var plate:=Deck.sign_on(body,Vector3(-.025,1.05,1.608),Vector2(.44,.33))
	plate.name="Anniversary Globe plaque"
	if main_rig.get_parent():
		main_rig.get_parent().remove_child(main_rig)
	hull.add_child(main_rig)
	for child in main_rig.get_children():
		main_rig.remove_child(child)
		child.queue_free()
	main_rig.position=Vector3(0,2.31,-.73)
	var spars:=Deck.material(Color("#afbab7"),.90,.36)
	Deck.rod(main_rig,Vector3(0,0,0),Vector3(0,.04,3.28),.057,spars,.049)
	sail_cover=Deck.rod(main_rig,Vector3(0,.12,.05),Vector3(0,.14,3.12),.14,Deck.material(Color("#979d97")), .09)
	sail_cover.visible=false
	if lines.is_empty():
		var line_mat:=Deck.material(Color("#b9aa89"))
		for i in range(5):
			var strand:=Deck.rod(hull,Vector3.ZERO,Vector3.UP,.013 if i>1 else .012,line_mat)
			lines.append(strand)
	var top:=7.54 if boat_name=="Pétrel" else 8.16
	main_cloth=Deck.sail(main_rig,Vector3(0,.07,.045),Vector3(0,top,.045),Vector3(0,.14,3.24))
	var ropes:=Deck.material(Color("#d4c9aa"))
	Deck.rod(main_rig,Vector3(0,-.8,.01),Vector3(0,0,1.28),.019,ropes)
	if head_rig.get_parent(): head_rig.get_parent().remove_child(head_rig)
	hull.add_child(head_rig)
	for child in head_rig.get_children():
		head_rig.remove_child(child)
		child.queue_free()
	head_rig.position=Vector3(0,1.35,-4.68)
	jib=Deck.sail(head_rig,Vector3.ZERO,Vector3(0,top+.99,3.91),Vector3(0,.25,4.11))
	if is_instance_valid(staysail):
		hull.remove_child(staysail)
		staysail.queue_free()
	staysail=Deck.sail(hull,Vector3(.0,1.13,-3.19),Vector3(.0,8.48,-.76),Vector3(.34,1.68,-.54))
	staysail.visible=boat_name!="Pétrel"
	telltale=Node3D.new()
	main_rig.add_child(telltale)
	telltale.position=Vector3(.01,.90,.50)
	var tell_mat:=Deck.material(Color("#aa6254"))
	tell_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	Deck.triangle(telltale,PackedVector3Array([Vector3.ZERO,Vector3(.055,-.055,.42),Vector3(0,-.041,.01)]),tell_mat)
	if tiller.get_parent()==null:
		hull.add_child(tiller)
		tiller.position=Vector3(0,.99,4.13)
		var wood:=Deck.material(Color("#955f3d"),0,.39)
		Deck.rod(tiller,Vector3.ZERO,Vector3(0,.17,-.4),.056,wood,.049)
		Deck.rod(tiller,Vector3(0,.17,-.4),Vector3(0,.24,-1.48),.050,wood,.032)
		hull.add_child(windvane)
		windvane.position=Vector3(.27,1.94,4.68)
		var blade:=Deck.material(Color("#d6ca9c"))
		Deck.box(windvane,Vector3(0,.21,.14),Vector3(.025,.44,.29),blade)
		hull.add_child(masthead)
		var vane_mat:=Deck.material(Color("#433f37"))
		Deck.rod(masthead,Vector3(0,.04,-.36),Vector3(0,.04,.43),.012,vane_mat)
		Deck.box(masthead,Vector3(0,.09,.31),Vector3(.016,.13,.20),vane_mat)
	masthead.position=Vector3(0,10.15 if boat_name=="Pétrel" else 10.84,-.73)
	last_shape=""

func _line(strand:Node3D,a:Vector3,b:Vector3)->void:
	var axis:=b-a
	strand.position=(a+b)*.5
	strand.quaternion=Quaternion(Vector3.UP,axis.normalized())
	strand.scale=Vector3(1,axis.length(),1)

func _build_signal_meter()->void:
	var ink:=Deck.material(Color("#34352e"))
	var paper:=Deck.material(Color("#cfbc91"))
	Deck.box(cabin,Vector3(.142,1.348,-1.716),Vector3(.165,.098,.019),ink)
	Deck.box(cabin,Vector3(.142,1.348,-1.702),Vector3(.149,.078,.012),paper)
	for i in 7:
		var xx:=(i-3)*.018
		Deck.box(cabin,Vector3(.142+xx,1.362,-1.691),Vector3(.003,.012,.002),ink)
	cabin.add_child(signal_needle)
	signal_needle.position=Vector3(.142,1.317,-1.689)
	Deck.rod(signal_needle,Vector3.ZERO,Vector3(0,.050,0),.0025,ink,.0015)

func _show_repairs(marks:Dictionary)->void:
	var wood:=Deck.material(Color("#906f4a"))
	var cord:=Deck.material(Color("#c5af82"))
	var rubber:=Deck.material(Color("#323b38"))
	var brass:=Deck.material(Color("#a18a62"),.4)
	if marks.has("tiller"):
		if str(marks.tiller).begins_with("Splinted"):
			Deck.rod(marker,Vector3(.065,1.17,3.77),Vector3(.065,1.23,2.98),.029,wood)
			for i in 3:
				Deck.box(marker,Vector3(.024,1.185+i*.024,3.63-i*.21),Vector3(.15,.088,.046),cord)
		else:
			Deck.rod(marker,Vector3(0,1.0,4.13),Vector3(-.04,1.28,3.33),.037,brass)
	if str(marks.get("rudder","")).contains("oar"):
		Deck.rod(marker,Vector3(.66,1.54,3.21),Vector3(.98,-.51,5.50),.053,wood)
		var blade:=Deck.box(marker,Vector3(1.0,-.32,5.34),Vector3(.13,.17,.73),wood)
		blade.rotation.x=.81
	if str(marks.get("paddle","")).contains("Locker"):
		Deck.box(marker,Vector3(.27,2.19,4.81),Vector3(.056,.48,.33),wood)
		for y in [2.05,2.30]:
			Deck.box(marker,Vector3(.27,y,4.81),Vector3(.065,.033,.35),cord)
	if marks.has("gland"):
		Deck.box(marker,Vector3(-.23,.85,4.0),Vector3(.30,.033,.23),rubber)
	if marks.has("halyard"):
		var wrap:=Deck.material(Color("#728d94"))
		Deck.rod(marker,Vector3(-.065,1.55,-.65),Vector3(-.063,1.77,-.65),.019,wrap)
	if marks.has("sextant"):
		var note:=Deck.material(Color("#dbd1b3"))
		Deck.box(cabin_repairs,Vector3(-.91,1.081,-1.62),Vector3(.21,.008,.11),note)
		var index_mark:=Label3D.new()
		index_mark.text="I.C." if not str(marks.sextant).contains("backup") else "SPARE"
		index_mark.font_size=28
		index_mark.pixel_size=.00075
		index_mark.modulate=Color("#343b36")
		index_mark.outline_size=0
		cabin_repairs.add_child(index_mark)
		index_mark.position=Vector3(-.91,1.087,-1.62)
		index_mark.rotation.x=-PI/2.
	if marks.has("clock"):
		Deck.box(cabin_repairs,Vector3(.76,.927,-1.41),Vector3(.057,.018,.26),rubber)
		Deck.rod(cabin_repairs,Vector3(.76,.933,-1.41),Vector3(.76,.958,-1.41),.046,brass)
	if marks.has("charge"):
		Deck.box(cabin_repairs,Vector3(1.32,.46,-.68),Vector3(.15,.16,.26),rubber)
		Deck.rod(cabin_repairs,Vector3(1.29,.52,-.70),Vector3(1.11,.59,-.57),.014,cord)

func _build_quay()->void:
	add_child(quay)
	var timber:=Deck.material(Color("#6a6556"))
	var iron:=Deck.material(Color("#535b59"),.38,.68)
	var warp:=Deck.material(Color("#c2af87"))
	Deck.box(quay,Vector3(-4.57,1.04,-.80),Vector3(3.8,.36,22.3),timber)
	for n in range(36):
		Deck.box(quay,Vector3(-4.57,1.24,-11.39+n*.605),Vector3(3.83,.066,.575),timber)
	for n in range(5):
		var z:=-10.+n*4.5
		Deck.rod(quay,Vector3(-2.79,-1.,z),Vector3(-2.79,1.6,z),.13,timber)
		Deck.rod(quay,Vector3(-3.01,1.24,z+.14),Vector3(-3.01,1.51,z+.14),.094,iron)
	Deck.rod(quay,Vector3(-3.,1.47,-.86),Vector3(-1.32,1.09,2.15),.018,warp)
	Deck.rod(quay,Vector3(-3.,1.47,-5.37),Vector3(-.62,1.14,-3.64),.018,warp)
	quay.visible=false

func _build_rain()->CPUParticles3D:
	var drops:=CPUParticles3D.new()
	drops.amount=165
	drops.lifetime=.80
	drops.preprocess=.8
	drops.local_coords=false
	drops.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents=Vector3(6,2.,6)
	drops.direction=Vector3(-.28,-1,.12)
	drops.spread=3
	drops.initial_velocity_min=7.5
	drops.initial_velocity_max=12.
	drops.gravity=Vector3(0,-2,0)
	var streak:=QuadMesh.new()
	streak.size=Vector2(.008,.27)
	var mat:=Deck.material(Color(.76,.86,.91,.28))
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	streak.material=mat
	drops.mesh=streak
	drops.emitting=false
	return drops

func set_conditions(data:Dictionary)->void:
	# Accept a voyage snapshot directly, or a partial environmental update.
	for key in data: conditions[key]=data[key]
	var c:=conditions
	var prior_home:=home
	var new_boat:=str(c.get("boat",c.get("skipper","Meridian")))
	new_boat="Pétrel" if new_boat in ["Pétrel","Inès","ines","petrel"] else "Meridian"
	if new_boat!=boat_name:
		boat_name=new_boat
		bow_wash.reset()
		sim.fit_hull(boat_name)
		if mounted:
			_build_boat()
			_pose_hull()
	home=bool(c.get("harbor",false)) or str(c.get("ending",""))=="home_port" or str(c.get("phase",""))=="home_port"
	var departure_day:=10 if boat_name=="Pétrel" else 1
	var departure:=int(c.get("day",1))==departure_day and float(c.get("along",0.))<12.
	coastal=home or departure or (str(c.get("ending",""))=="credits" and boat_name=="Meridian")
	sim.target_wind=float(c.get("wind_knots",c.get("wind_kn",14.)))
	sim.wind_from=float(c.get("wind_dir",c.get("wind_from",288.)))
	sim.reef=int(c.get("reef",0))
	sim.sail_factor=float(c.get("sail_factor",1.))
	sim.steering_factor=float(c.get("steering_factor",1.))
	sim.vane_factor=float(c.get("vane_factor",1.))
	sim.engine=bool(c.get("engine",false)) and not bool(c.get("prop_lost",false))
	var event:=str(c.get("event",""))
	sim.held=bool(c.get("held",false)) or event=="held_level" or home
	sim.heaving_to=bool(c.get("heave_to",false))
	var flat:=event=="flat_ring"
	var final_calm:=str(c.get("ending",""))=="last_calm" or event=="sky_ring"
	if event in ["wrong_calm","vane_holds","held_level","prop_taken"] or final_calm:
		sim.target_wind=0.
	weather_name=str(c.get("weather","Fair passage")).to_lower()
	var wet:=_wet_weather()
	if wet!=deck_wet:
		Deck.wet_surfaces(deck_finishes,wet)
		deck_wet=wet
	sim.swell=clampf(.48+float(c.get("wind_knots",c.get("wind_kn",14.)))/30.,.38,2.7)
	if weather_name.contains("following") or weather_name.contains("swell"):sim.swell+=.46
	if home or final_calm: sim.swell=.07
	sim.flat_ring=flat
	if home and not prior_home:
		sim.moor()
		if mounted:_pose_hull()
	momentary_lights=bool(c.get("lights",false)) or event in ["far_light","compass_swing","pacing_lights","held_level","sky_ring","radio_pulse"] or final_calm
	var repairs:Dictionary=c.get("repair_marks",{})
	var faults:Array=c.get("problems",[])
	damage=1. if repairs.has("seam") else (.60 if faults.has("seam") else 0.)
	broken_mast=bool(c.get("dismasted",false)) or faults.has("mast")
	sim.jury_rig=broken_mast
	sim.furled=home
	sim.short_reef=str(repairs.get("seam","")).begins_with("Permanent")
	sim.spliced_halyard=str(repairs.get("halyard","")).begins_with("Short")
	if broken_mast:
		# The voyage polar already encodes the mast loss as a speed penalty.
		# Live physics removes that single proxy and uses the actual jury cloth.
		var mast_record:Array=SeaBook.REPAIRS["mast"]
		var polar_loss:=1.
		if faults.has("mast"):polar_loss=.58
		elif repairs.get("mast","")==mast_record[4]:polar_loss=float(mast_record[7])
		elif repairs.get("mast","")==mast_record[5]:polar_loss=float(mast_record[8])
		sim.sail_factor/=polar_loss
	if not mounted: return
	if home!=prior_home or (stamp_day!=int(c.get("day",1)) and departure):
		_place_coast()
	stamp_day=int(c.get("day",1))
	coast.visible=coastal and station not in INSIDE
	quay.visible=home and station not in INSIDE
	main_cloth.visible=not home
	jib.visible=not home
	sail_cover.visible=home
	sea_mat.set_shader_parameter("flat_ring",1. if flat else 0.)
	sky_mat.set_shader_parameter("sky_ring",1. if final_calm else 0.)
	var encounter_id:=str(c.get("encounter",""))
	if bool(c.get("derelict",false)) or event=="golondrina" or station=="golondrina":encounter_id="golondrina"
	activity.set_activity(encounter_id,event,momentary_lights,sim.heading)
	var shape:="%s|%s|%s|%s|%s" % [broken_mast,c.get("prop_lost",false),c.get("vane_lost",false),c.get("float_returned",false) or event=="float_returned",str(repairs)]
	if shape!=last_shape:
		last_shape=shape
		_update_evidence(c,event)
	if stamp_day<2 and station=="title":camera_snap=true

func _wet_weather()->bool:
	return "squall" in weather_name or "drizzle" in weather_name or "showers" in weather_name or "gale" in weather_name or "rain" in weather_name

func _update_evidence(c:Dictionary,event:String)->void:
	for piece in [deck_prop,marker,cabin_repairs]:
		if is_instance_valid(piece):
			piece.get_parent().remove_child(piece)
			piece.queue_free()
	deck_prop=Node3D.new()
	hull.add_child(deck_prop)
	deck_prop.position=Vector3(.36,.822,2.92)
	var bronze:=Deck.material(Color("#ac8860"),.58,.35)
	if bool(c.get("prop_lost",false)):
		for n in range(3):
			var blade:=Deck.oval(deck_prop,Vector3.ZERO,Vector3(.14,.031,.32),bronze)
			blade.rotation.y=n*TAU/3.+.34
			blade.position=Vector3(sin(blade.rotation.y)*.115,.021,cos(blade.rotation.y)*.115)
		Deck.rod(deck_prop,Vector3(0,.018,0),Vector3(0,.093,0),.052,bronze)
		Deck.rod(deck_prop,Vector3(.27,0,.10),Vector3(.27,.037,.10),.033,bronze)
	windvane.visible=not bool(c.get("vane_lost",false))
	if not windvane.visible:
		Deck.box(deck_prop,Vector3(-.18,.017,.035),Vector3(.30,.022,.52),Deck.material(Color("#c0ac82")))
	if bool(c.get("float_returned",false)) or event=="float_returned":
		Deck.oval(deck_prop,Vector3(-.21,.115,-.38),Vector3(.23,.24,.30),Deck.material(Color("#ae785d")))
	var jury:=broken_mast
	marker=Node3D.new()
	hull.add_child(marker)
	cabin_repairs=Node3D.new()
	cabin.add_child(cabin_repairs)
	_show_repairs(c.get("repair_marks",{}))
	if jury:
		Deck.rod(marker,Vector3(0,1.31,-.73),Vector3(0,4.8,-.81),.09,Deck.material(Color("#8f8069")))
	for node in body.find_children("StandingRig*","MeshInstance3D",true,false):
		node.visible=not jury
	main_rig.scale.y=sim.main_hoist()
	main_cloth.scale.z=sim.main_chord()
	head_rig.scale.y=sim.jib_hoist()
	masthead.visible=not jury
	staysail.visible=not jury and boat_name!="Pétrel" and not home

func set_controls(sheet:float,tiller_input:float,vane:bool,course:float)->void:
	sim.sheet=clampf(sheet,0.,1.)
	requested_tiller=clampf(tiller_input,-1.,1.)
	requested_vane=vane
	requested_course=fposmod(course,360.)
	if reaction=="circle" and absf(requested_tiller)>.12:reaction=""
	if reaction!="circle":
		sim.tiller=requested_tiller
		sim.vane=requested_vane
		sim.course=requested_course

func reset_passage()->void:
	bow_wash.reset()
	sim=Sailing.new()
	sim.fit_hull(boat_name)
	wake_history.clear()
	wake_timer=0.
	reaction=""
	reaction_time=0.
	reaction_turn=0.
	requested_tiller=0.
	requested_course=sim.heading
	requested_vane=true
	conditions={}
	home=false
	coastal=true
	stamp_day=-1
	last_shape=""
	camera_snap=true
	if not mounted:return
	_pose_hull()
	activity.maneuver=""
	activity.set_activity("","",false,sim.heading)
	_update_wake()
	set_station("helm")
	_place_coast()

func restore_heading(deg:float)->void:
	sim.heading=fposmod(deg,360.)
	sim.course=sim.heading
	sim.yaw_rate=0.
	camera_snap=true
	if mounted and coastal: _place_coast()

func _place_coast()->void:
	var bearing:=deg_to_rad(sim.heading)
	var forward:=Vector2(sin(bearing),-cos(bearing))
	var right:=Vector2(cos(bearing),sin(bearing))
	coast_origin=sim.water_position + forward*(34. if home else 125.) - right*(46. if home else 111.)
	coast.rotation.y=-bearing+(.45 if home else 1.18)
	quay.rotation.y=-bearing

func set_station(id:String)->void:
	var previous:=station
	walking=false
	station=id.to_lower()
	if station not in STATIONS and station not in INSIDE:station="helm"
	look_offset=Vector2.ZERO
	if not mounted:return
	var inside:=station in INSIDE
	if inside!=(previous in INSIDE) or station in ["golondrina","title","exterior"] or previous in ["golondrina","title","exterior"]:
		camera_snap=true
	camera.fov=62 if inside else (56 if station in ["title","exterior"] else 68)
	cabin.visible=inside
	hull.visible=not inside
	coast.visible=coastal and not inside
	sea.visible=not inside
	bow_wash.visible=not inside
	activity.visible=not inside
	quay.visible=home and not inside
	sun.visible=not inside
	_update_environment()

func look_by(delta:Vector2)->void:
	look_offset.x=wrapf(look_offset.x-delta.x*.0035,-PI,PI)
	look_offset.y=clampf(look_offset.y-delta.y*.0034,-1.0,1.05)

func walk_by(metres:Vector2)->void:
	# Positive Y moves in the direction the player is looking. Guide a novice around the coaming.
	if not mounted or metres.length_squared()<.000001 or station in INSIDE:return
	if station in ["title","exterior","golondrina","home"]:return
	if not walking:
		walk_position=STATIONS[station][0]
		walk_side=-1. if walk_position.x<0 else 1.
		walking=true
	var displacement:=Vector3(metres.x,0,-metres.y).rotated(Vector3.UP,look_offset.x)
	var at:=walk_position+displacement
	at.z=clampf(at.z,-4.25,3.97)
	var half_beam:=1.48
	if at.z<-.60:half_beam=lerpf(1.5,.13,pow(clampf((-at.z-.60)/4.10,0,1),1.5))
	if at.z>2.70:half_beam=lerpf(1.40,.83,(at.z-2.70)/1.35)
	at.x=clampf(at.x,-half_beam,half_beam)
	var roof_edge:=lerpf(.75,1.16,clampf((at.z+1.92)/3.48,0,1))
	var side_clearance:=roof_edge*smoothstep(-2.38,-1.92,at.z)*(1.-smoothstep(1.55,2.58,at.z))
	if absf(at.x)<side_clearance:
		at.x=walk_side*side_clearance
	elif absf(at.x)>.07:
		walk_side=signf(at.x)
	at.y=2.21+.45*pow(clampf((-at.z-.5)/4.,0,1),1.55)
	walk_position=at

func respond_to(id:String)->void:
	match id:
		"circle","heave_lights","hold_lights":
			reaction=id
			reaction_turn=0.
			reaction_time=0.
			activity.observe_maneuver(id,sim.heading)
		"board":
			activity.set_activity("golondrina","",false,sim.heading)
			set_station("golondrina")
		"turn_lights":
			look_offset=Vector2.ZERO

func _continue_reaction(delta:float)->void:
	reaction_time+=delta
	if reaction=="circle":
		sim.tiller=.94
		sim.vane=false
	elif reaction=="heave_lights":
		sim.heaving_to=true
	if reaction_turn>=357. or reaction_time>(80. if reaction=="circle" else 17.):
		reaction=""
		sim.tiller=requested_tiller
		sim.vane=requested_vane
		sim.course=requested_course
		sim.heaving_to=false

func read_instruments()->Dictionary:
	var apparent_heading:=sim.heading
	if str(conditions.get("event",""))=="compass_swing":
		apparent_heading=fposmod(apparent_heading+17.,360.)
	return {"heading":sim.heading,"compass":apparent_heading,"speed_kn":maxf(0.,sim.speed/Sailing.KNOT),
		"speed_knots":maxf(0.,sim.speed/Sailing.KNOT),"ideal_sheet":sim.ideal_sheet,
		"trim_quality":sim.trim_quality,"apparent_wind":sim.apparent_angle,"apparent_wind_kn":sim.apparent_speed,
		"heel":rad_to_deg(sim.roll),"distance_nm":sim.distance_nm,"wind_kn":sim.wind_kn,
		"vane":sim.vane,"tiller":sim.actual_tiller}

func _pose_hull()->void:
	hull.transform=Transform3D(sim.hull_basis(),Vector3.UP*sim.heave)

func _physics_process(delta:float)->void:
	if not mounted:return
	if reaction!="":
		_continue_reaction(delta)
	var previous_heading:=sim.heading
	sim.tick(minf(delta,1./30.))
	if reaction=="circle":
		reaction_turn+=maxf(0.,wrapf(sim.heading-previous_heading,-180.,180.))
	_pose_hull()
	var t:=sim.elapsed
	var boom:=sim.side_of_boom*(.045+sim.sheet*1.22)
	main_rig.rotation.y=lerp_angle(main_rig.rotation.y,boom,minf(1,delta*2.4))
	main_rig.scale.y=sim.main_hoist()
	main_cloth.scale.z=sim.main_chord()
	head_rig.scale.y=sim.jib_hoist()
	staysail.scale.x=sim.side_of_boom
	var luff_axis:=Vector3(0,8.53 if boat_name=="Pétrel" else 9.15,3.91).normalized()
	head_rig.quaternion=head_rig.quaternion.slerp(Quaternion(luff_axis,boom*.37),minf(1.,delta*2.))
	var main_block:=main_rig.transform*Vector3(0,-.052,2.63)
	var main_base:=Vector3(.16,.86,2.64)
	_line(lines[0],main_block,main_base)
	_line(lines[1],main_block+Vector3(.04,0,0),main_base+Vector3(.08,0,-.05))
	var jib_clew:=head_rig.transform*Vector3(0,.25,4.11)
	var fairlead:=Vector3(sim.side_of_boom*1.18,.89,.52)
	_line(lines[2],jib_clew,fairlead)
	_line(lines[3],fairlead,Vector3(sim.side_of_boom*1.04,1.35,1.59))
	var stay_end:=Vector3(sim.side_of_boom*.34,1.68,-.54)
	_line(lines[4],stay_end,Vector3(sim.side_of_boom*.88,1.30,1.09))
	lines[4].visible=staysail.visible
	staysail.visible=boat_name!="Pétrel" and not broken_mast and not home
	main_cloth.visible=not home
	jib.visible=not home
	sail_cover.visible=home
	var sails:=[main_cloth,jib,staysail]
	for i in sails.size():
		var mat:ShaderMaterial=sails[i].material_override
		mat.set_shader_parameter("clock",t)
		mat.set_shader_parameter("side",1. if i==2 else sim.side_of_boom)
		mat.set_shader_parameter("pressure",sim.cloth_load[i])
		mat.set_shader_parameter("luff",clampf(1.-sim.trim_quality+.2*float(sim.wind_kn<2.),0,1))
		mat.set_shader_parameter("damage",damage*2.7)
	telltale.rotation.y=sim.side_of_boom*(.37+.17*sin(t*4.))
	telltale.rotation.x=.12+(.08+.4*(1.-sim.trim_quality))*sin(t*6.7)
	var radio_pulse:=str(conditions.get("event",""))=="radio_pulse"
	var meter_strength:=(sin(t*2.36)*.5+.5 if radio_pulse else .20+.10*sin(t*3.3)+.10*sin(t*5.8))
	signal_needle.rotation.z=lerpf(.75,-.75,meter_strength)
	tiller.rotation.y=deg_to_rad(-32.*sim.actual_tiller)
	windvane.rotation.y=-deg_to_rad(sim.apparent_angle)
	masthead.rotation.y=-deg_to_rad(sim.apparent_angle)
	instruments.compass.rotation.z=deg_to_rad(float(read_instruments().compass))
	instruments.speed.rotation.z=1.85-deg_to_rad(maxf(0,sim.speed/Sailing.KNOT)*28.)
	sea_mat.set_shader_parameter("water_to_hull",hull.transform.affine_inverse())
	sea_mat.set_shader_parameter("boat_offset",sim.water_position)
	sea_mat.set_shader_parameter("clock",t)
	sea_mat.set_shader_parameter("sea_state",sim.wave_scale)
	sea_mat.set_shader_parameter("wind_strength",sim.wind_kn/15.)
	var bearing:=deg_to_rad(sim.heading)
	sea_mat.set_shader_parameter("bow",Vector2(sin(bearing),-cos(bearing)))
	sea_mat.set_shader_parameter("speed",sim.speed)
	sky_mat.set_shader_parameter("clock",t)
	var coast_delta:=coast_origin-sim.water_position
	coast.position=Vector3(coast_delta.x,-.12,coast_delta.y)
	activity.advance(delta,hull,sim,sky_night)
	bow_wash.tick(minf(delta,1./30.),sim,hull.transform,sky_night,str(conditions.get("event",""))=="moved_overnight")
	wake_timer-=delta
	if wake_timer<=0.0:
		wake_timer=.48
		_update_wake()

func _update_wake()->void:
	if sim.held or str(conditions.get("event",""))=="moved_overnight":
		wake_history.clear()
	elif sim.speed>.38:
		var stern:=hull.global_transform*Vector3(0,sim.load_waterline,4.45*sim.length_scale)
		wake_history.insert(0,sim.water_position+Vector2(stern.x,stern.z))
		if wake_history.size()>24:wake_history.resize(24)
	elif not wake_history.is_empty():wake_history.remove_at(wake_history.size()-1)
	var positions:=PackedVector2Array()
	var widths:=PackedFloat32Array()
	positions.resize(24)
	widths.resize(24)
	for i in range(wake_history.size()):
		positions[i]=wake_history[i]-sim.water_position
		widths[i]=.63+i*.12
	sea_mat.set_shader_parameter("wake_points",positions)
	sea_mat.set_shader_parameter("wake_widths",widths)
	sea_mat.set_shader_parameter("wake_count",wake_history.size())

func _body_direction(alt_az:Vector2)->Vector3:
	var altitude:=deg_to_rad(alt_az.x)
	var azimuth:=deg_to_rad(alt_az.y)
	return Vector3(sin(azimuth)*cos(altitude),sin(altitude),-cos(azimuth)*cos(altitude))

func _update_environment()->void:
	var hour:=float(conditions.get("hour",8.6))
	var day:=int(conditions.get("day",1))
	# Use the sight-reduction almanac at the hull's true position. It is also the
	# source of the celestial sphere used for dawn and dusk star sights.
	var latitude:=float(conditions.get("true_lat",conditions.get("lat",50.15)))
	var longitude:=float(conditions.get("true_lon",conditions.get("lon",-5.05)))
	var utc:=Sights._utc(day,hour,longitude)
	var sidereal:=Sights._sidereal(utc)
	var solar:=Sights._sun(utc)
	var coordinates:=Sights._horizon(latitude,longitude,float(solar.ra),float(solar.dec),sidereal)
	var sun_direction:=_body_direction(coordinates)
	var sun_height:=sun_direction.y
	var day_mix:=smoothstep(-.16,.28,sun_height)
	var gold:=(1.-smoothstep(.05,.48,absf(sun_height)))*day_mix
	sky_night=1.-day_mix
	var cloud:=.34
	if "clear" in weather_name: cloud=.16
	elif "fog" in weather_name:cloud=.83
	elif "front" in weather_name or "gale" in weather_name or "squall" in weather_name:cloud=.86
	elif "drizzle" in weather_name or "showers" in weather_name:cloud=.70
	elif "following" in weather_name:cloud=.54
	if sky_night>.01 or str(conditions.get("event",""))=="sky_ring" or str(conditions.get("ending",""))=="last_calm":
		var stars:=PackedVector3Array()
		for star in Sights.STARS:
			stars.append(_body_direction(Sights._horizon(latitude,longitude,star[1],star[2],sidereal)))
		sky_mat.set_shader_parameter("nav_stars",stars)
	var zenith:=Color("#798995").lerp(Color("#8a9295"),cloud*.76).lerp(Color("#72889e"),gold).lerp(Color("#101f33"),sky_night)
	var horizon:=Color("#bdc4c6").lerp(Color("#a7afb0"),cloud*.80).lerp(Color("#d5b293"),gold*.74).lerp(Color("#314358"),sky_night)
	var cloud_light:=Color("#e4e1d4").lerp(Color("#a1acb0"),cloud*.53).lerp(Color("#cba88b"),gold*.74).lerp(Color("#35475b"),sky_night)
	var cloud_shadow:=Color("#788b94").lerp(Color("#657579"),cloud*.52).lerp(Color("#29394e"),sky_night)
	var direct:=Color("#fff0d5").lerp(Color("#fab97f"),gold*.73).lerp(Color("#9cb5d6"),sky_night)
	var ocean:=Color("#0a0e12").lerp(Color("#101417"),cloud*.76).lerp(Color("#17191c"),gold*.43).lerp(Color("#060b14"),sky_night)
	for item in [["zenith",zenith],["horizon",horizon],["cloud_light",cloud_light],["cloud_shadow",cloud_shadow],["sun_color",direct],["sun_dir",sun_direction],["night",sky_night],["cloudiness",cloud]]:
		sky_mat.set_shader_parameter(item[0],item[1])
	for item in [["sky_horizon",horizon],["deep_color",ocean],["sunlight",direct],["sun_dir",sun_direction],["night",sky_night],["cloudiness",cloud],["fog_distance",120. if "fog" in weather_name else (500. if cloud>.75 else 1400.)]]:
		sea_mat.set_shader_parameter(item[0],item[1])
	var light_direction:=sun_direction
	light_direction.y=maxf(.28,absf(light_direction.y))
	sun.position=light_direction*30.
	sun.look_at(Vector3.ZERO,Vector3.UP)
	sun.light_color=direct
	sun.light_energy=lerpf(.92,.29,cloud)*lerpf(1.,.20,sky_night)
	weather_env.ambient_light_color=Color("#c8d0d0").lerp(Color("#7590b2"),sky_night)
	weather_env.ambient_light_energy=(.48+cloud*.21)*(1.-sky_night*.47)
	weather_env.fog_light_color=horizon
	weather_env.fog_density=.009 if "fog" in weather_name else (.0028 if cloud>.75 else .0011)
	var inside:=station in INSIDE
	if inside:
		weather_env.ambient_light_color=Color("#b9b4a8")
		weather_env.ambient_light_energy=.52
		weather_env.fog_density=0.
	inside_light.light_energy=.59 if momentary_lights else .86
	if rain:
		rain.emitting=not inside and _wet_weather()

func _process(delta:float)->void:
	if not mounted:return
	climate_clock+=delta
	if climate_clock>.5:
		climate_clock=0.
		_update_environment()
	var key:=station
	if key not in STATIONS:key="chart" if station in ["log","logbook","notebook","barograph"] else "cabin"
	var points:Array=STATIONS[key]
	var eye:Vector3=points[0]
	var aim:Vector3=points[1]
	var frame:=cabin.global_transform if station in INSIDE else hull.global_transform
	if station=="golondrina" and activity.other_boat:
		frame=activity.other_boat.global_transform
	if station=="title":
		eye=eye.rotated(Vector3.UP,sin(sim.elapsed*.038)*.20)
	if home and str(conditions.get("choice",""))=="ashore":
		frame=quay.global_transform
		eye=Vector3(-4.05,2.82,7.10)
		aim=Vector3(.10,1.49,-.80)
	if station in ["title","exterior"]:
		frame.basis=Basis(Vector3.UP,-deg_to_rad(sim.heading))
	var camera_pos:=frame*eye
	if walking:
		aim+=walk_position-eye
		camera_pos=frame*walk_position
	var eye_up:=frame.basis.y.normalized()
	if station not in INSIDE:
		eye_up=eye_up.lerp(Vector3.UP,.52).normalized()
	var base:=Transform3D(Basis(),camera_pos).looking_at(frame*aim,eye_up)
	base.basis=base.basis*Basis(Vector3.UP,look_offset.x)*Basis(Vector3.RIGHT,look_offset.y)
	if camera_snap:
		camera.global_transform=base
		camera_snap=false
	else:
		camera.global_transform=camera.global_transform.interpolate_with(base,1.-exp(-delta*9.0))
