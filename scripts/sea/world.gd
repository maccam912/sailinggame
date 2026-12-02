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
# Significant swell height (m) and incoming bearing by ocean region.
const REGIONAL_SWELL := [Vector2(.95,285.),Vector2(1.2,57.),Vector2(.85,351.),
	Vector2(1.15,215.),Vector2(2.35,258.),Vector2(1.85,264.)]

const INSIDE := ["chart","radio","cabin","berth","log","stores","barograph","timer","bunk","logbook","notebook"]
# Camera position and point of interest, in hull space.
const STATIONS := {
	"helm":[Vector3(.20,2.21,3.43),Vector3(-.31,1.69,-6.8)],
	"deck":[Vector3(-1.08,2.16,.88),Vector3(-.16,1.49,-6.5)],
	"mast":[Vector3(-1.17,2.08,-.57),Vector3(-.21,1.57,-.80)],
	"drains":[Vector3(-.18,1.75,3.24),Vector3(-.54,.83,2.45)],
	"bow":[Vector3(-.55,2.43,-3.65),Vector3(-.02,1.36,-4.68)],
	"aft_step":[Vector3(-.66,2.05,3.36),Vector3(-1.09,1.72,.60)],
	"duck":[Vector3(-1.24,1.86,2.35),Vector3(-1.14,1.53,-.66)],
	"under_boom":[Vector3(-1.29,1.75,1.70),Vector3(-1.14,1.53,-.66)],
	"fore_step":[Vector3(-1.08,2.13,-1.82),Vector3(-.57,1.66,-4.20)],
	"companionway":[Vector3(.01,1.49,1.92),Vector3(.01,1.08,1.07)],
	"ladder":[Vector3(.12,1.66,1.77),Vector3(.06,.72,.43)],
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
const DECK_ROUTE:=["aft_step","duck","under_boom","deck","mast","fore_step","bow"]
const STATION_ROUTE:={"helm":0,"home":0,"drains":0,"deck":3,"mast":4,"sight":3,"bow":6}
const REMOTE_VIEWS:=["title","exterior","golondrina"]

var departure_marks := preload("res://scripts/sea/departure_marks.gd").new()
var sim := Sailing.new()
var camera:=Camera3D.new()
var hull:=Node3D.new()
var deck_frame:=Node3D.new()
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
var view_inside:=false
var view_pose:=Transform3D.IDENTITY
var camera_path:Array[Dictionary]=[]
var camera_from:Dictionary
var camera_time:=0.
var camera_fade:ColorRect
var climate_clock:=1.0
var sky_night:=0.0
var coastal:=true
var home:=false
var coast_origin:=Vector2.ZERO
var bow_wash:=BowWash.new()
# Keep the same bounded shader upload on mobile. Roughly half a minute of water
# remains astern, and only the newest segment follows the moving transom.
const WAKE_POINTS := 30
const WAKE_INTERVAL := 1.
const WAKE_LIFE := 28.
class WakeSample:
	var stern:Vector2
	var time:float
	var distance:float
	var strength:float

var wake_timer:=0.
var wake_fades_at:=0.
var wake_history:Array[WakeSample]=[]
var wake_points:=PackedVector4Array()
var momentary_lights:=false
var damage:=0.0
var activity:=Activity.new()
var rain:CPUParticles3D
var mounted:=false
var lines:Array[MeshInstance3D]=[]
var boom_block:Node3D
var pump_handle:Node3D
var halyard_check:MeshInstance3D
var shackle_pin:Node3D
var shackle_keeper:Node3D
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
	add_child(departure_marks)
	departure_marks.hide()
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
	camera_fade=ColorRect.new()
	camera_fade.color=Color("#080d13")
	camera_fade.modulate.a=0.
	camera_fade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	screen.add_child(camera_fade)
	camera_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	sea_mat.set_shader_parameter("wave_k",Sailing.WAVE_K)
	sea_mat.set_shader_parameter("wave_omega",Sailing.WAVE_OMEGA)
	sea_mat.set_shader_parameter("wave_sharpness",Sailing.WAVE_SHARPNESS)
	sea_mat.set_shader_parameter("ripple_map",preload("res://assets/textures/ripple_facets.webp"))
	var sections:=PackedVector3Array()
	for section:Vector4 in Sailing.HULL_STATIONS:
		sections.append(Vector3(section.x,section.y,section.z))
	sea_mat.set_shader_parameter("deck_sections",sections)
	wake_points.resize(WAKE_POINTS)
	sea.material_override=sea_mat
	sea.extra_cull_margin=15
	sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

func _build_boat()->void:
	if is_instance_valid(body):
		deck_frame.remove_child(body)
		body.queue_free()
	if deck_frame.get_parent()==null:
		hull.add_child(deck_frame)
	deck_frame.scale.z=sim.length_scale
	body=(PETREL if boat_name=="Pétrel" else MERIDIAN).instantiate()
	var petrel:=boat_name=="Pétrel"
	sea_mat.set_shader_parameter("hull_scale",Vector2(sim.beam_scale,sim.length_scale))
	sea_mat.set_shader_parameter("topside_reflectance",Color("#243d4d") if petrel else Color("#d6d2b9"))
	sea_mat.set_shader_parameter("boot_reflectance",Color("#c3a365") if petrel else Color("#253f44"))
	sea_mat.set_shader_parameter("boot_waterline",sim.load_waterline)
	deck_frame.add_child(body)
	deck_finishes=Deck.fit_surfaces(body)
	_build_deck_fittings()
	deck_wet=false
	instruments=Deck.deck_instruments(body)
	var plate:=Deck.sign_on(body,Vector3(-.025,1.05,1.608),Vector2(.44,.33))
	plate.name="Anniversary Globe plaque"
	if main_rig.get_parent():
		main_rig.get_parent().remove_child(main_rig)
	deck_frame.add_child(main_rig)
	for child in main_rig.get_children():
		main_rig.remove_child(child)
		child.queue_free()
	main_rig.position=Vector3(0,2.31,-.73)
	var spars:=Deck.material(Color("#afbab7"),.90,.36)
	Deck.rod(main_rig,Vector3(0,0,0),Vector3(0,.04,3.28),.057,spars,.049)
	var block_material:=Deck.material(Color("#373c3a"),.23,.60)
	boom_block=Deck.oval(main_rig,Vector3(0,-.105,2.63),Vector3(.16,.21,.25),block_material)
	sail_cover=Deck.rod(main_rig,Vector3(0,.12,.05),Vector3(0,.14,3.12),.14,Deck.material(Color("#979d97")), .09)
	sail_cover.visible=false
	if lines.is_empty():
		for i in range(9):
			var tracer:=Color("#784a37") if i<3 else (Color("#394d5b") if i<6 else Color("#655641"))
			lines.append(Deck.rope(deck_frame,.012 if i<3 else .010,Color("#c6b592"),tracer))
		Deck.oval(deck_frame,Vector3(.16,.86,2.64),Vector3(.19,.18,.20),block_material)
		Deck.oval(deck_frame,Vector3(0,1.48,-.72),Vector3(.105,.13,.15),block_material)
		for side:float in [-1.,1.]:
			Deck.oval(deck_frame,Vector3(side*1.18,.89,.52),Vector3(.13,.13,.20),block_material)
	var top:=7.54 if boat_name=="Pétrel" else 8.16
	main_cloth=Deck.sail(main_rig,Vector3(0,.07,.045),Vector3(0,top,.045),Vector3(0,.14,3.24))
	if head_rig.get_parent(): head_rig.get_parent().remove_child(head_rig)
	deck_frame.add_child(head_rig)
	for child in head_rig.get_children():
		head_rig.remove_child(child)
		child.queue_free()
	head_rig.position=Vector3(0,1.35,-4.68)
	jib=Deck.sail(head_rig,Vector3.ZERO,Vector3(0,top+.99,3.91),Vector3(0,.25,4.11))
	if is_instance_valid(staysail):
		deck_frame.remove_child(staysail)
		staysail.queue_free()
	staysail=Deck.sail(deck_frame,Vector3(.0,1.13,-3.19),Vector3(.0,8.48,-.76),Vector3(.34,1.68,-.54))
	staysail.visible=boat_name!="Pétrel"
	telltale=Node3D.new()
	main_rig.add_child(telltale)
	telltale.position=Vector3(.01,.90,.50)
	var tell_mat:=Deck.material(Color("#aa6254"))
	tell_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	Deck.triangle(telltale,PackedVector3Array([Vector3.ZERO,Vector3(.055,-.055,.42),Vector3(0,-.041,.01)]),tell_mat)
	if tiller.get_parent()==null:
		deck_frame.add_child(tiller)
		tiller.position=Vector3(0,.99,4.13)
		var wood:=Deck.material(Color("#955f3d"),0,.39)
		Deck.rod(tiller,Vector3.ZERO,Vector3(0,.17,-.4),.056,wood,.049)
		Deck.rod(tiller,Vector3(0,.17,-.4),Vector3(0,.24,-1.48),.050,wood,.032)
		deck_frame.add_child(windvane)
		windvane.position=Vector3(.27,1.94,4.68)
		var blade:=Deck.material(Color("#d6ca9c"))
		Deck.box(windvane,Vector3(0,.21,.14),Vector3(.025,.44,.29),blade)
		deck_frame.add_child(masthead)
		var vane_mat:=Deck.material(Color("#433f37"))
		Deck.rod(masthead,Vector3(0,.04,-.36),Vector3(0,.04,.43),.012,vane_mat)
		Deck.box(masthead,Vector3(0,.09,.31),Vector3(.016,.13,.20),vane_mat)
	masthead.position=Vector3(0,10.15 if boat_name=="Pétrel" else 10.84,-.73)
	last_shape=""

func _build_deck_fittings()->void:
	var bronze:=Deck.material(Color("#8e7656"),.64,.44)
	var enamel:=Deck.material(Color("#333d3d"),.21,.58)
	var metal:=Deck.material(Color("#9badaf"),.76,.33)
	Deck.box(body,Vector3(-.46,.843,2.56),Vector3(.14,.09,.24),enamel)
	pump_handle=Node3D.new()
	body.add_child(pump_handle)
	pump_handle.position=Vector3(-.46,.90,2.53)
	Deck.rod(pump_handle,Vector3.ZERO,Vector3(.23,.26,.08),.012,bronze)
	Deck.rod(pump_handle,Vector3(.18,.26,.08),Vector3(.29,.26,.08),.023,enamel)
	# Short exposed tail where the working halyard runs through the mast guide.
	halyard_check=Deck.rope(body,.011,Color("#d0ba91"),Color("#8b4f3d"))
	Deck.lead_rope(halyard_check,Vector3(-.080,1.44,-.82),Vector3(-.080,2.62,-.81),.0)
	Deck.box(body,Vector3(-.08,1.73,-.792),Vector3(.07,.10,.047),metal)
	var stem:=-4.66
	Deck.box(body,Vector3(0,1.29,stem),Vector3(.16,.06,.18),metal)
	for side:float in [-1.,1.]:
		Deck.rod(body,Vector3(side*.046,1.31,stem),Vector3(side*.037,1.45,stem+.04),.020,metal)
	shackle_pin=Node3D.new()
	body.add_child(shackle_pin)
	shackle_pin.position=Vector3(0,1.39,stem+.025)
	Deck.rod(shackle_pin,Vector3(-.064,0,0),Vector3(.061,0,0),.012,bronze)
	Deck.oval(shackle_pin,Vector3(.064,0,0),Vector3(.035,.041,.035),bronze)
	shackle_keeper=Deck.rod(body,Vector3(.071,1.47,stem+.046),Vector3(.071,1.41,stem+.041),.008,metal)

func pose_deck_work(part:int,travel:float,keeper:float)->void:
	match part:
		0: pump_handle.rotation.z=-travel*.88
		1: halyard_check.material_override.set_shader_parameter("chafe",.24+(.24-travel)*.58)
		2:
			shackle_pin.position.x=.064*(1.-travel)
			shackle_keeper.rotation.x=lerpf(-1.25,.17,keeper)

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
	var new_passage:=conditions.is_empty()
	for key in data: conditions[key]=data[key]
	var c:=conditions
	var prior_home:=home
	var new_boat:=str(c.get("boat",c.get("skipper","Meridian")))
	new_boat="Pétrel" if new_boat in ["Pétrel","Inès","ines","petrel"] else "Meridian"
	if new_boat!=boat_name:
		boat_name=new_boat
		bow_wash.reset()
		sim.fit_hull(boat_name)
		wake_history.clear()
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
	var sea_region:Vector2=REGIONAL_SWELL[clampi(int(c.get("region_i",0)),0,REGIONAL_SWELL.size()-1)]
	sim.swell_height=sea_region.x
	sim.swell_from=sea_region.y
	sim.wind_sea_exposure=1.
	sim.wind_sample=float(int(c.get("day",1))*137+(int(c.get("seed",0))%97)*79)
	sim.gustiness=.18
	match weather_name:
		"rain squalls": sim.gustiness=.68
		"passing front","cold front","following gale": sim.gustiness=.43
		"shifting breeze","trade showers","sun showers": sim.gustiness=.33
		"trade breeze","fair passage","clear reach": sim.gustiness=.13
	if weather_name.begins_with("following"):
		sim.swell_from=fposmod(float(c.get("recommended_course",sim.course))+165.,360.)
		sim.swell_height=maxf(sea_region.x,3.1 if weather_name=="following gale" else 2.05)
	elif weather_name=="long swell":
		sim.swell_height=maxf(sea_region.x,2.4)
	if home:
		sim.target_wind*=.45
		sim.wind_sea_exposure=.2
		sim.swell_height=.06
	elif final_calm:
		sim.swell_height=0.
	if new_passage:
		sim.seed_weather()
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
	var cast_off_credits:=str(c.get("ending",""))=="credits" and boat_name=="Meridian"
	if new_passage or (home and not prior_home) or (stamp_day!=int(c.get("day",1)) and (departure or cast_off_credits)):
		_place_coast()
	stamp_day=int(c.get("day",1))
	coast.visible=coastal and not view_inside
	_update_departure_marks()
	quay.visible=home and not view_inside
	main_cloth.visible=not home
	jib.visible=not home
	sail_cover.visible=home
	sea_mat.set_shader_parameter("flat_ring",1. if flat else 0.)
	sky_mat.set_shader_parameter("sky_ring",1. if final_calm else 0.)
	var encounter_id:=str(c.get("encounter",""))
	var searched_cutter:=int(c.get("golondrina_day",-1))==int(c.get("day",1))
	if bool(c.get("derelict",false)) or "ghost" in c.get("lead_queue",[]) or searched_cutter or event=="golondrina" or station=="golondrina":
		encounter_id="golondrina"
	var light_event:=event
	if event=="pacing_lights" and c.get("lights_waiting",false): light_event="waiting_lights"
	if str(c.get("ending",""))=="credits" and c.get("choice","")=="cast_off": light_event="following_home"
	activity.set_activity(encounter_id,light_event,momentary_lights,sim)
	sea_mat.set_shader_parameter("luminous_wake", activity.kind in ["plankton", "dolphins"])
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
	deck_frame.add_child(deck_prop)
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
		var returned:=Deck.fishing_float(deck_prop)
		returned.position=Vector3(-.21,.21,-.38)
		returned.rotation=Vector3(.30,-.62,-1.38)
	var jury:=broken_mast
	marker=Node3D.new()
	deck_frame.add_child(marker)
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
	activity.lights.reset()
	activity.set_activity("","",false,sim)
	_update_wake()
	set_station("helm")
	_place_coast()

# Rebase the local sea after a passage jump. Old sightings stay in the water
# we sailed through, and the next watch starts with metre-scale mesh coordinates.
func advance_water(distance:Vector2,elapsed_seconds:float=0.)->void:
	var next:=sim.water_position+distance
	var origin_shift:=Vector2.ZERO
	if next.length()>=350.:
		origin_shift=next
		coast_origin-=origin_shift
		departure_marks.water_origin-=origin_shift
	sim.water_position=next-origin_shift
	activity.advance_passage(elapsed_seconds,origin_shift,sim)
	sim.depth_history_valid=false
	bow_wash.reset()
	wake_history.clear()
	sea_mat.set_shader_parameter("wake_count",0)

func restore_heading(deg:float)->void:
	sim.heading=fposmod(deg,360.)
	sim.course=sim.heading
	sim.yaw_rate=0.
	camera_snap=true

func _place_coast()->void:
	var berth:=home or str(conditions.get("ending",""))=="credits"
	var cast_off:=SeaBook.position_at(0.)
	var bearing:=deg_to_rad(sim.heading if berth else float(cast_off.bearing))
	var forward:=Vector2(sin(bearing),-cos(bearing))
	var right:=Vector2(cos(bearing),sin(bearing))
	if berth:
		coast_origin=sim.water_position+forward*34.-right*46.
	else:
		# The harbor has a chart position. Resuming offshore or facing back
		# towards town must show it at the same range and on the same shore.
		var from_port:=Vector2.ZERO
		var pilotage:Array=conditions.get("departure_position",[])
		if pilotage.size()==2:
			from_port=Vector2(pilotage[0],pilotage[1])
		elif conditions.has("true_lat") and conditions.has("true_lon"):
			from_port=departure_marks.from_falmouth(conditions.true_lat,conditions.true_lon)
		departure_marks.water_origin=sim.water_position-from_port
		coast_origin=departure_marks.water_origin+forward*125.-right*111.
	var local:=coast_origin-sim.water_position
	coast.position=Vector3(local.x,-.12,local.y)
	coast.rotation.y=-bearing+(.45 if berth else 1.18)
	quay.rotation.y=-bearing

func set_station(id:String)->void:
	var previous:=station
	station=id.to_lower()
	if station not in STATIONS and station not in INSIDE:station="helm"
	if not mounted:return
	if previous==station and not camera_snap:return
	var inside:=station in INSIDE
	if camera_snap or station in REMOTE_VIEWS or previous in REMOTE_VIEWS:
		look_offset=Vector2.ZERO
		camera_path.clear()
		camera_fade.modulate.a=0.
		_show_camera_location(inside)
		camera_snap=true
		return
	_plan_camera_walk(previous,inside)

func _show_camera_location(inside:bool)->void:
	view_inside=inside
	camera.fov=62 if inside else (56 if station in ["title","exterior"] else 68)
	cabin.visible=inside
	hull.visible=not inside
	coast.visible=coastal and not inside
	_update_departure_marks()
	sea.visible=not inside
	bow_wash.visible=not inside
	activity.visible=not inside
	quay.visible=home and not inside
	sun.visible=not inside
	_update_environment()

func _view_at(id:String)->Transform3D:
	var key:=id
	if key not in STATIONS:key="chart" if id in ["log","logbook","notebook","barograph"] else "cabin"
	var points:Array=STATIONS[key]
	var scale:=Vector3(1.,1.,sim.length_scale) if key not in INSIDE and key not in REMOTE_VIEWS and key!="ladder" else Vector3.ONE
	return Transform3D(Basis.IDENTITY,points[0]*scale).looking_at(points[1]*scale)

func _camera_stop(id:String,inside:bool,fade:=0.)->void:
	var pose:=_view_at(id)
	var before:=camera_from if camera_path.is_empty() else camera_path[-1]
	var distance:=pose.origin.distance_to(before.pose.origin)
	var seconds:=clampf(.18+distance*.28,.22,.76)
	if inside!=before.inside:seconds=.035
	camera_path.append({"pose":pose,"inside":inside,"fade":fade,"seconds":seconds})

func _walk_deck_between(first:int,last:int)->void:
	var direction:=1 if first<=last else -1
	for i in range(first,last+direction,direction):
		_camera_stop(DECK_ROUTE[i],false)

func _plan_camera_walk(previous:String,inside:bool)->void:
	var interrupted:=not camera_path.is_empty()
	camera_path.clear()
	var initial:=view_pose
	initial.basis=initial.basis*Basis(Vector3.UP,look_offset.x)*Basis(Vector3.RIGHT,look_offset.y)
	camera_from={"pose":initial,"inside":view_inside,"fade":camera_fade.modulate.a}
	camera_time=0.
	look_offset=Vector2.ZERO
	var from_deck:=int(STATION_ROUTE.get(previous,0))
	if interrupted and not view_inside:
		# Re-route from the closest section of the passageway when switching mid-walk.
		for i in DECK_ROUTE.size():
			if initial.origin.distance_squared_to(_view_at(DECK_ROUTE[i]).origin)<initial.origin.distance_squared_to(_view_at(DECK_ROUTE[from_deck]).origin):
				from_deck=i
	if view_inside!=inside:
		if view_inside:
			_camera_stop("ladder",true,1.)
			_camera_stop("companionway",false,1.)
			from_deck=0
		else:
			if from_deck>0:_walk_deck_between(from_deck,0)
			_camera_stop("companionway",false,1.)
			_camera_stop("ladder",true,1.)
	if not inside:
		var to_deck:=int(STATION_ROUTE.get(station,0))
		if from_deck!=to_deck or view_inside:
			_walk_deck_between(from_deck,to_deck)
	_camera_stop(station,inside)

func look_by(delta:Vector2)->void:
	look_offset.x=wrapf(look_offset.x-delta.x*.0035,-PI,PI)
	look_offset.y=clampf(look_offset.y-delta.y*.0034,-1.0,1.05)

func respond_to(id:String)->void:
	match id:
		"float": activity.release_fishing_float(sim)
		"circle","heave_lights","hold_lights":
			reaction=id
			reaction_turn=0.
			reaction_time=0.
			activity.lights.observe_maneuver(id,sim.heading)
		"board":
			activity.set_activity("golondrina","",false,sim)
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
	var track_heading:=fposmod(sim.heading+rad_to_deg(atan2(sim.leeway,sim.speed)),360.)
	return {"heading":sim.heading,"compass":apparent_heading,"speed_kn":maxf(0.,sim.speed/Sailing.KNOT),
		"speed_knots":maxf(0.,sim.speed/Sailing.KNOT),"ideal_sheet":sim.ideal_sheet,
		"trim_quality":sim.trim_quality,"apparent_wind":sim.apparent_angle,"apparent_wind_kn":sim.apparent_speed,
		"track_heading":track_heading,"track_speed_knots":Vector2(sim.speed,sim.leeway).length()/Sailing.KNOT,
		"heel":rad_to_deg(sim.roll),"distance_nm":sim.distance_nm,"wind_kn":sim.true_wind_kn,
		"wind_from":sim.true_wind_from,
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
	var main_block:=main_rig.transform*boom_block.position
	var main_base:=Vector3(.16,.86,2.64)
	var block_axis:=main_rig.basis.x.normalized()*.038
	var slack:=.012+.07*(1.-clampf(sim.cloth_load.x,0.,1.))
	Deck.lead_rope(lines[0],main_block-block_axis,main_base-Vector3(.038,0,0),slack)
	Deck.lead_rope(lines[1],main_block+block_axis,main_base+Vector3(.038,0,0),slack)
	Deck.lead_rope(lines[2],main_base+Vector3(.056,.028,0),Vector3(.94,1.27,2.70),.105)
	Deck.lead_rope(lines[8],Vector3(0,1.51,-.72),main_rig.transform*Vector3(0,-.032,1.05),.028)
	var jib_clew:=head_rig.transform*Vector3(0,.25,4.11)
	for i in range(2):
		var side:=-1. if i==0 else 1.
		var fairlead:=Vector3(side*1.18,.94,.52)
		Deck.lead_rope(lines[3+i],jib_clew,fairlead,.030 if side==sim.side_of_boom else .18)
		Deck.lead_rope(lines[5+i],fairlead,Vector3(side*1.035,1.345,1.58),.04)
	var stay_end:=Vector3(sim.side_of_boom*.34,1.68,-.54)
	staysail.visible=boat_name!="Pétrel" and not broken_mast and not home
	Deck.lead_rope(lines[7],stay_end,Vector3(sim.side_of_boom*.88,1.30,1.09),.047)
	lines[7].visible=staysail.visible
	for i in range(3,7): lines[i].visible=not home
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
	sea_mat.set_shader_parameter("wave_x",sim.wave_x)
	sea_mat.set_shader_parameter("wave_z",sim.wave_z)
	sea_mat.set_shader_parameter("wave_phase",sim.wave_phase)
	sea_mat.set_shader_parameter("wave_amplitude",sim.wave_amplitude)
	sea_mat.set_shader_parameter("wind_strength",sim.true_wind_kn/15.)
	var bearing:=deg_to_rad(sim.heading)
	sea_mat.set_shader_parameter("bow",Vector2(sin(bearing),-cos(bearing)))
	sky_mat.set_shader_parameter("clock",t)
	var coast_delta:=coast_origin-sim.water_position
	coast.position=Vector3(coast_delta.x,-.12,coast_delta.y)
	_update_departure_marks()
	activity.advance(delta,hull,sim,sky_night)
	bow_wash.tick(minf(delta,1./30.),sim,hull.transform,sky_night,str(conditions.get("event",""))=="moved_overnight")
	_update_wake()

func _update_departure_marks()->void:
	departure_marks.follow_sea(sim, not view_inside and not home and str(conditions.get("ending","")).is_empty(),sea_mat)

func _update_wake()->void:
	if sim.held or sim.flat_ring or str(conditions.get("event",""))=="moved_overnight":
		wake_history.clear()
		sea_mat.set_shader_parameter("speed",0.)
		sea_mat.set_shader_parameter("wake_count",0)
		return
	var heading:=deg_to_rad(sim.heading)
	var stern_offset:=Vector2(-sin(heading),cos(heading))*4.22*sim.length_scale
	var stern:=sim.water_position+stern_offset
	var distance:=sim.distance_nm*1852.
	var strength:=smoothstep(.23,3.05,sim.speed)
	sea_mat.set_shader_parameter("speed",sim.speed)
	if not wake_history.is_empty() and stern.distance_squared_to(wake_history[0].stern)>625.:
		wake_history.clear()
	while not wake_history.is_empty() and sim.elapsed-wake_history[-1].time>=WAKE_LIFE:
		wake_history.pop_back()
	if strength>.002:
		wake_fades_at=sim.elapsed+WAKE_LIFE
	elif sim.elapsed>=wake_fades_at:
		wake_history.clear()
	if strength>.002 or not wake_history.is_empty():
		if wake_history.is_empty() or sim.elapsed>=wake_timer:
			# Record slack water too, so fresh foam cannot fill in a gap after a lull.
			var sample:=WakeSample.new()
			sample.stern=stern
			sample.time=sim.elapsed
			sample.distance=distance
			sample.strength=strength
			wake_history.push_front(sample)
			if wake_history.size()>=WAKE_POINTS:wake_history.pop_back()
			wake_timer=sim.elapsed+WAKE_INTERVAL

	var count:=0
	var bounds:=Rect2(stern_offset-Vector2.ONE*4.,Vector2.ONE*8.)
	if strength>.002:
		wake_points[count]=Vector4(stern_offset.x,stern_offset.y,0.,strength)
		count+=1
	for sample in wake_history:
		var age:=sim.elapsed-sample.time
		if count==1 and sample.stern.distance_squared_to(stern)<.024:continue
		var length_behind:=maxf(0.,distance-sample.distance)
		var local:=sample.stern-sim.water_position
		var margin:=Vector2.ONE*(4.2+length_behind*.39)
		bounds=bounds.expand(local-margin).expand(local+margin)
		var fade:=1.-smoothstep(3.,WAKE_LIFE,age)
		wake_points[count]=Vector4(local.x,local.y,length_behind,sample.strength*fade)
		count+=1
	if count>1:
		sea_mat.set_shader_parameter("wake_points",wake_points)
		sea_mat.set_shader_parameter("wake_bounds",Vector4(bounds.position.x,bounds.position.y,bounds.end.x,bounds.end.y))
	sea_mat.set_shader_parameter("wake_count",count)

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
	sky_mat.set_shader_parameter("sun_radius",2.*sin(deg_to_rad(float(solar.sd))*.5))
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
	if view_inside:
		weather_env.ambient_light_color=Color("#b9b4a8")
		weather_env.ambient_light_energy=.52
		weather_env.fog_density=0.
	inside_light.light_energy=.59 if momentary_lights else .86
	if rain:
		rain.emitting=not view_inside and _wet_weather()

func _advance_camera_path(delta:float)->void:
	camera_time+=delta
	var target:Dictionary=camera_path[0]
	while not camera_path.is_empty() and camera_time>=float(target.seconds):
		camera_time-=float(target.seconds)
		camera_from=camera_path.pop_front()
		if camera_path.is_empty():
			view_pose=camera_from.pose
			camera_fade.modulate.a=float(camera_from.fade)
			if view_inside!=bool(camera_from.inside):_show_camera_location(bool(camera_from.inside))
			return
		target=camera_path[0]
	var t:=clampf(camera_time/float(target.seconds),0.,1.)
	var weight:=smoothstep(0.,1.,t)
	var from:Transform3D=camera_from.pose
	var to:Transform3D=target.pose
	if bool(camera_from.inside)!=bool(target.inside):
		view_pose=from if t<.5 else to
		var inside:=bool(camera_from.inside) if t<.5 else bool(target.inside)
		if view_inside!=inside:_show_camera_location(inside)
	else:
		view_pose=from.interpolate_with(to,weight)
		view_pose.origin.y+=.025*sin(t*TAU)*sin(t*PI)*smoothstep(.15,.70,from.origin.distance_to(to.origin))
	camera_fade.modulate.a=lerpf(camera_from.fade,target.fade,weight)

func _process(delta:float)->void:
	if not mounted:return
	climate_clock+=delta
	if climate_clock>.5:
		climate_clock=0.
		_update_environment()
	var snap:=camera_snap
	if camera_snap:
		camera_path.clear()
		camera_fade.modulate.a=0.
		if view_inside!=(station in INSIDE):_show_camera_location(station in INSIDE)
		camera_snap=false
	if camera_path.is_empty():
		view_pose=_view_at(station)
	else:
		_advance_camera_path(delta)
	var frame:=cabin.global_transform if view_inside else hull.global_transform
	var pose:=view_pose
	if station=="golondrina" and activity.other_boat:
		frame=activity.other_boat.global_transform
	if station=="title":
		var eye:=pose.origin.rotated(Vector3.UP,sin(sim.elapsed*.038)*.20)
		pose=Transform3D(Basis.IDENTITY,eye).looking_at(STATIONS.title[1])
	if home and str(conditions.get("choice",""))=="ashore":
		frame=quay.global_transform
		pose=Transform3D(Basis.IDENTITY,Vector3(-4.05,2.82,7.10)).looking_at(Vector3(.10,1.49,-.80))
	if station in ["title","exterior"]:
		frame.basis=Basis(Vector3.UP,-deg_to_rad(sim.heading))
	var base:=frame*pose
	if not view_inside:
		base=base.looking_at(base.origin-base.basis.z,frame.basis.y.lerp(Vector3.UP,.30).normalized())
	base.basis=base.basis*Basis(Vector3.UP,look_offset.x)*Basis(Vector3.RIGHT,look_offset.y)
	if snap or camera_fade.modulate.a>0. or not camera_path.is_empty():
		camera.global_transform=base
	else:
		camera.global_transform=camera.global_transform.interpolate_with(base,1.-exp(-delta*9.0))
