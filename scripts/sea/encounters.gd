extends Node3D

const Deck:=preload("res://scripts/sea/deck.gd")
const Sailing:=preload("res://scripts/sea/sailing.gd")
const CUTTER:=preload("res://assets/models/meridian.glb")
const Driftwood:=preload("res://scripts/sea/driftwood.gd")
const BEACON:=preload("res://shaders/sea/beacon.gdshader")
const WATER_SIGHTINGS:=["tree","float","float_returned","container","ice","sail","ship"]
var ordinary:=Node3D.new()
var lights:=Node3D.new()
var kind:=""
var event_id:=""
var light_bearing:=0.
var spawn_heading:=0.
var water_anchor:=Vector2.ZERO
var water_velocity:=Vector2.ZERO
var age:=0.
var other_boat:Node3D
var base_position:=Vector3.ZERO
var ordinary_parts:Array[Node3D]=[]
var maneuver:=""
var observing:=0.
var start_bearing:=0.
var followed_degrees:=0.
var prior_course:=0.
var expected_lights:=false

func build()->void:
	add_child(ordinary)
	add_child(lights)
	for i in range(3):
		var glow:=ShaderMaterial.new()
		glow.shader=BEACON
		var quad:=QuadMesh.new()
		quad.size=Vector2.ONE*(2.0 if i==0 else 1.4)
		var beacon:=Deck.instance(lights,quad,Vector3(i*2.7,i*.27,0),glow)
		beacon.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_activity(next:String,event:String,illuminated:bool,sim:Sailing)->void:
	expected_lights=illuminated
	lights.visible=illuminated or maneuver!=""
	if next!=kind or event!=event_id:
		light_bearing=deg_to_rad(sim.heading)
	event_id=event
	for i in lights.get_child_count():
		lights.get_child(i).visible=i==0 or event in ["pacing_lights","sky_ring","held_level","waiting_lights","last_calm"]
	if kind==next:return
	kind=next
	spawn_heading=deg_to_rad(sim.heading)
	water_velocity=Vector2.ZERO
	age=0.
	other_boat=null
	for node in ordinary.get_children():
		ordinary.remove_child(node)
		node.queue_free()
	ordinary_parts.clear()
	ordinary.rotation=Vector3.ZERO
	ordinary.scale=Vector3.ONE
	var ink:=Deck.material(Color("#344750"))
	var bone:=Deck.material(Color("#d2d2c3"))
	var amber:=Deck.material(Color("#ad7155"))
	var dark:=Deck.material(Color("#413c31"))
	var sail_mat:=Deck.material(Color("#d9d3bb"))
	sail_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	base_position=Vector3(-11,0,-35)
	match kind:
		"float","float_returned":
			Deck.oval(ordinary,Vector3(0,.11,0),Vector3(.44,.53,.51),amber)
			Deck.rod(ordinary,Vector3(0,.35,0),Vector3(.02,.97,0),.033,dark)
			base_position=Vector3(-4.,0,-9.)
		"flying_fish":
			_fish(ordinary,bone,ink)
			base_position=Vector3(-1.18,.86,-.15)
		"dolphins":
			for n in range(2):
				var root:=Node3D.new()
				ordinary.add_child(root)
				var grey:=Deck.material(Color("#6d8990"),.13,.39)
				Deck.oval(root,Vector3.ZERO,Vector3(.45,.40,1.68),grey)
				Deck.oval(root,Vector3(0,-.02,-.83),Vector3(.24,.14,.43),grey)
				Deck.triangle(root,PackedVector3Array([Vector3(0,.12,-.08),Vector3(0,.50,.25),Vector3(0,.12,.36)]),sail_mat)
				for side in [-1,1]:
					var fluke:=Deck.oval(root,Vector3(side*.24,-.06,.83),Vector3(.55,.085,.23),grey)
					fluke.rotation.y=side*.32
				ordinary_parts.append(root)
			base_position=Vector3(-2.0,0,-4.8)
		"plankton":
			var shine:=Deck.material(Color("#629c98"))
			shine.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			for i in range(34):
				var speck:=Deck.oval(ordinary,Vector3(sin(i*7.31)*(.5+i*.085),0,i*.33),Vector3(.09,.021,.21),shine)
				ordinary_parts.append(speck)
			base_position=Vector3(0,0,4.46)
		"tree":
			ordinary.add_child(Driftwood.new().build())
			base_position=Vector3(6.8,-.035,-34.)
		"container":
			var rust:=Deck.material(Color("#785346"),.32,.8)
			Deck.box(ordinary,Vector3.ZERO,Vector3(2.4,2.3,6.0),rust)
			for n in range(16):
				Deck.box(ordinary,Vector3(0,1.16,n*.35-2.7),Vector3(2.4,.039,.072),rust)
			base_position=Vector3(-13,-1.06,-27.)
			ordinary.rotation.z=.32
		"sail","golondrina":
			other_boat=Node3D.new()
			ordinary.add_child(other_boat)
			var model:=CUTTER.instantiate() as Node3D
			other_boat.add_child(model)
			var main:=Deck.sail(other_boat,Vector3(.08,2.39,-.72),Vector3(.08,10.56,-.72),Vector3(1.23,2.53,2.05))
			var headsail:=Deck.sail(other_boat,Vector3(0,1.35,-4.67),Vector3(0,10.45,-.74),Vector3(.74,1.72,-.3))
			for cloth in [main,headsail]:cloth.material_override.set_shader_parameter("pressure",.8)
			other_boat.rotation.y=-.32
			base_position=Vector3(-17,0,-24) if kind=="golondrina" else Vector3(55,0,-159)
			if kind=="golondrina":
				for x in [.39,.58]:
					Deck.oval(other_boat,Vector3(x,1.05,2.3),Vector3(.156,.16,.30),dark)
					Deck.rod(other_boat,Vector3(x,1.05,2.35),Vector3(x,1.25,2.35),.073,dark)
		"albatross":
			Deck.oval(ordinary,Vector3.ZERO,Vector3(.25,.22,.72),bone)
			for side in [-1,1]:
				var wing:=Deck.oval(ordinary,Vector3(side*.62,.02,.03),Vector3(1.25,.085,.34),bone)
				wing.rotation.z=side*.095
				var tip:=Deck.oval(ordinary,Vector3(side*1.22,.045,.17),Vector3(.65,.044,.165),ink)
				tip.rotation.y=-side*.37
			base_position=Vector3(-8,4,-9)
		"ice":
			var ice:=Deck.material(Color("#b2cecf"),.06,.32)
			for n in range(5):
				Deck.oval(ordinary,Vector3(n*.55-.7,sin(n*.93)*.43,n*.20),Vector3(2.9-n*.25,1.9+cos(n*1.1),2.6),ice)
			base_position=Vector3(15,-.54,-38)
		"ship":
			Deck.box(ordinary,Vector3(0,1.4,0),Vector3(9.,3.5,79.),ink)
			Deck.box(ordinary,Vector3(0,5.6,23),Vector3(8,6,11),bone)
			Deck.rod(ordinary,Vector3(0,3.,-21),Vector3(0,15.,-21),.32,bone)
			for data in [[Vector3(0,14.9,-21),Color.WHITE],[Vector3(-4.43,6.2,20),Color("#d0523a")]]:
				var light:=Deck.material(data[1])
				light.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				Deck.oval(ordinary,data[0],Vector3.ONE*1.22,light)
			base_position=Vector3(-104,0,-276)

	var offset:=base_position.rotated(Vector3.UP,-spawn_heading)
	ordinary.position=offset
	water_anchor=sim.water_position+Vector2(offset.x,offset.z)
	if kind in WATER_SIGHTINGS:
		_set_water_course()
		_place_on_water(sim)

func _set_water_course()->void:
	if kind not in ["sail","ship"]:return
	var yaw:=-spawn_heading-(1.27 if kind=="ship" else .32)
	if kind=="ship":ordinary.rotation.y=yaw
	else:other_boat.rotation.y=yaw
	var bow:=Vector3.FORWARD.rotated(Vector3.UP,yaw)
	water_velocity=Vector2(bow.x,bow.z)*(4.6 if kind=="ship" else 1.8)

func capture_sighting(sim:Sailing)->Dictionary:
	if kind not in WATER_SIGHTINGS:return {}
	var relative:=water_anchor+water_velocity*age-sim.water_position
	return {"kind":kind,"east":relative.x,"south":relative.y,"heading_rad":spawn_heading}

func restore_sighting(saved:Dictionary,sim:Sailing)->void:
	if kind not in WATER_SIGHTINGS or saved.get("kind","")!=kind:return
	for key in ["east","south","heading_rad"]:
		if typeof(saved.get(key)) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(saved[key])):return
	spawn_heading=float(saved.heading_rad)
	age=0.
	water_anchor=sim.water_position+Vector2(saved.east,saved.south)
	_set_water_course()
	_place_on_water(sim)

func _fish(parent:Node3D,bone:Material,ink:Material)->void:
	Deck.oval(parent,Vector3.ZERO,Vector3(.11,.08,.30),bone)
	for side in [-1,1]:
		var wing:=Deck.oval(parent,Vector3(side*.08,.004,.016),Vector3(.18,.009,.10),ink)
		wing.rotation.y=-side*.41

func observe_maneuver(id:String,heading:float)->void:
	maneuver=id
	observing=0.
	start_bearing=deg_to_rad(heading)
	followed_degrees=0.
	prior_course=heading
	for beacon in lights.get_children():beacon.visible=true
	lights.visible=true

func advance(dt:float,hull:Node3D,sim:Sailing,_night:float)->void:
	age+=dt
	var pos:=base_position
	var a:=sim.elapsed
	if kind=="albatross":
		pos+=Vector3(9.*sin(age*.21),.64*sin(age*.37),3.2*cos(age*.25))
		ordinary.rotation.z=.16*sin(age*.23)
		ordinary.rotation.y=1.1*sin(age*.22)
	elif kind in ["dolphins","plankton"]:
		for n in range(ordinary_parts.size()):
			var node:=ordinary_parts[n]
			if kind=="dolphins":
				node.position=Vector3(n*2.9+sin(a*.91+n)*.25,-.31+sin(a*1.47+n*1.9)*.29,n*.45+sin(a*.53+n)*.50)
				node.rotation.x=.19*cos(a*1.47+n*1.9)
			else: node.visible=sin(a*1.4+n*.8)>.06
	if kind=="flying_fish":
		ordinary.global_transform=hull.global_transform
		ordinary.position=hull.global_transform*base_position
	elif kind in ["dolphins","plankton"]:
		ordinary.position=hull.global_transform*pos
		ordinary.rotation.y=hull.rotation.y
	elif kind in ["albatross","golondrina"]:
		ordinary.position=pos.rotated(Vector3.UP,-spawn_heading)
		if other_boat:
			ordinary.position.y+=sim.wave_at(sim.water_position+Vector2(ordinary.position.x,ordinary.position.z))
			other_boat.rotation.y=-spawn_heading-.32
	elif kind in WATER_SIGHTINGS:
		_place_on_water(sim)
	if lights.visible:
		var pace:=event_id in ["pacing_lights","held_level"]
		var offset:=Vector3(18. if pace else -16.,2.9,-55. if pace else -121.)
		if event_id=="sky_ring":offset=Vector3(0,35,-18.)
		lights.position=offset.rotated(Vector3.UP,-(deg_to_rad(sim.heading) if pace else light_bearing))
		if maneuver!="":
			observing+=dt
			var orbit:=start_bearing
			if maneuver=="circle":
				followed_degrees+=maxf(0.,wrapf(sim.heading-prior_course,-180.,180.))
				prior_course=sim.heading
				# Two beats behind the turn; finish the last arc after the helm steadies.
				orbit+=deg_to_rad(maxf(0.,followed_degrees-13.)+clampf((observing-70.)*2.,0.,13.))
			lights.position=Vector3(14.,2.2,-38.).rotated(Vector3.UP,-orbit)
			if observing>(83. if maneuver=="circle" else 18.):
				maneuver=""
				lights.visible=expected_lights

func _place_on_water(sim:Sailing)->void:
	# The rendered hull stays at the origin. Driftwood and other sightings
	# occupy a patch of water, so subtract the boat's full track, leeway included.
	var water_point:=water_anchor+water_velocity*age
	var relative:=water_point-sim.water_position
	ordinary.position=Vector3(relative.x,base_position.y,relative.y)
	if kind=="tree":
		_float_tree(water_point,sim)
	elif kind!="ice":
		ordinary.position.y+=sim.wave_at(water_point)
		ordinary.rotation.x=.025*sin(sim.elapsed*.81)

func _float_tree(at:Vector2,sim:Sailing)->void:
	# The root ball and the crown can sit on different slopes of the same swell.
	var yaw:=-spawn_heading+.26
	var trunk:=Vector2(cos(yaw),-sin(yaw))
	var across:=Vector2(sin(yaw),cos(yaw))
	var root_height:=sim.wave_at(at-trunk*2.)
	var crown_height:=sim.wave_at(at+trunk*2.)
	var near_height:=sim.wave_at(at+across*.60)
	var far_height:=sim.wave_at(at-across*.60)
	ordinary.position.y+=(root_height+crown_height)*.5
	ordinary.rotation=Vector3(-atan2(near_height-far_height,1.2),yaw,atan2(crown_height-root_height,4.))
