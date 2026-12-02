extends Node3D

const Deck:=preload("res://scripts/sea/deck.gd")
const Sailing:=preload("res://scripts/sea/sailing.gd")
const CUTTER:=preload("res://assets/models/meridian.glb")
const Wildlife := preload("res://scripts/sea/wildlife.gd")
const Freighter:=preload("res://scripts/sea/freighter.gd")
const Driftwood:=preload("res://scripts/sea/driftwood.gd")
const WatchLights:=preload("res://scripts/sea/watch_lights.gd")
const WATER_SIGHTINGS:=["tree","float","float_returned","container","ice","sail","ship","golondrina"]
const SHIP_SPEED_MPS := {"ship":4.6, "sail":1.8, "golondrina":1.3}
var ordinary:=Node3D.new()
var lights:=WatchLights.new()
var kind:=""
var spawn_heading:=0.
var water_anchor:=Vector2.ZERO
var water_velocity:=Vector2.ZERO
var age:=0.
var freighter:Freighter
var other_boat:Node3D
var base_position:=Vector3.ZERO
var wildlife := Wildlife.new()

func build()->void:
	add_child(ordinary)
	add_child(lights)

func set_activity(next:String,event:String,illuminated:bool,sim:Sailing)->void:
	lights.set_event(event,illuminated,sim)
	if kind==next:return
	kind=next
	spawn_heading=deg_to_rad(sim.heading)
	water_velocity=Vector2.ZERO
	age=0.
	other_boat=null
	freighter=null
	for node in ordinary.get_children():
		ordinary.remove_child(node)
		node.queue_free()
	ordinary.rotation=Vector3.ZERO
	ordinary.scale=Vector3.ONE
	base_position=Vector3(-11,0,-35)
	match kind:
		"float","float_returned":
			Deck.fishing_float(ordinary)
			base_position=Vector3(-3.65,0,-25.)
		"flying_fish":
			_fish(ordinary,Deck.material(Color("#d2d2c3")),Deck.material(Color("#344750")))
			base_position=Vector3(-1.18,.86,-.15)
		"dolphins","albatross":
			wildlife.build(kind, ordinary, sim)
		"tree":
			ordinary.add_child(Driftwood.new().build())
			base_position=Vector3(6.8,-.035,-34.)
		"container":
			var rust:=Deck.material(Color("#785346"),.32,.8)
			Deck.box(ordinary,Vector3.ZERO,Vector3(2.4,2.3,6.0),rust)
			for n in range(16):
				Deck.box(ordinary,Vector3(0,1.16,n*.35-2.7),Vector3(2.4,.039,.072),rust)
			base_position=Vector3(-13,-1.06,-27.)
		"sail","golondrina":
			other_boat=Node3D.new()
			ordinary.add_child(other_boat)
			var model:=CUTTER.instantiate() as Node3D
			other_boat.add_child(model)
			_fit_traffic_transom(model)
			var main:=Deck.sail(other_boat,Vector3(.08,2.39,-.72),Vector3(.08,10.56,-.72),Vector3(1.23,2.53,2.05))
			var headsail:=Deck.sail(other_boat,Vector3(0,1.35,-4.67),Vector3(0,10.45,-.74),Vector3(.74,1.72,-.3))
			for cloth in [main,headsail]:cloth.material_override.set_shader_parameter("pressure",.8)
			base_position=Vector3(-17,-.21,-24) if kind=="golondrina" else Vector3(-55,-.21,-159)
			if kind=="golondrina":
				var dark:=Deck.material(Color("#413c31"))
				for x in [.39,.58]:
					Deck.oval(other_boat,Vector3(x,1.42,-.55),Vector3(.156,.16,.30),dark)
					Deck.rod(other_boat,Vector3(x,1.42,-.49),Vector3(x,1.64,-.49),.073,dark)
		"ice":
			var ice:=Deck.material(Color("#b2cecf"),.06,.32)
			for n in range(5):
				Deck.oval(ordinary,Vector3(n*.55-.7,sin(n*.93)*.43,n*.20),Vector3(2.9-n*.25,1.9+cos(n*1.1),2.6),ice)
			base_position=Vector3(15,-.54,-38)
		"ship":
			freighter=Freighter.new()
			ordinary.add_child(freighter)
			base_position=Vector3(-104,0,-276)

	var offset:=base_position.rotated(Vector3.UP,-spawn_heading)
	ordinary.position=offset
	water_anchor=sim.water_position+Vector2(offset.x,offset.z)
	if kind in Wildlife.ANIMALS:
		wildlife.advance(0., ordinary, sim)
	if kind in WATER_SIGHTINGS:
		_set_water_course()
		_place_on_water(sim)

func _fit_traffic_transom(model:Node3D)->void:
	# The shared hull has the player's name and home port baked into the stern.
	var topsides:=model.get_node("Ivory gelcoat") as MeshInstance3D
	var paint:=topsides.get_active_material(0)
	for cover:Vector3 in [Vector3(1.34,.17,.55),Vector3(.46,.08,.345)]:
		var plate:=QuadMesh.new()
		plate.size=Vector2(cover.x,cover.y)
		Deck.instance(model,plate,Vector3(0,cover.z,4.48),paint)
	if kind=="golondrina":
		var lettering:=TextMesh.new()
		lettering.text="GOLONDRINA"
		lettering.font_size=72
		lettering.pixel_size=.0024
		lettering.depth=.001
		Deck.instance(model,lettering,Vector3(0,.55,4.483),Deck.material(Color("#253f44")))
		Deck.fit_surfaces(model)

func _set_water_course()->void:
	if kind not in SHIP_SPEED_MPS:return
	var yaw:=-spawn_heading-(1.27 if kind=="ship" else .32)
	var bow:=Vector3.FORWARD.rotated(Vector3.UP,yaw)
	water_velocity=Vector2(bow.x,bow.z)*float(SHIP_SPEED_MPS[kind])
	ordinary.rotation.y=yaw

func capture_sighting(sim:Sailing)->Dictionary:
	if kind in Wildlife.ANIMALS: return wildlife.snapshot(sim)
	if kind not in WATER_SIGHTINGS:return {}
	var relative:=water_anchor+water_velocity*age-sim.water_position
	return {"kind":kind,"east":relative.x,"south":relative.y,"heading_rad":spawn_heading}

func restore_sighting(saved:Dictionary,sim:Sailing)->void:
	if kind in Wildlife.ANIMALS:
		wildlife.restore(saved, ordinary, sim)
		return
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

func advance_passage(elapsed_seconds:float, origin_shift:Vector2, sim:Sailing)->void:
	if kind in Wildlife.ANIMALS:
		wildlife.passage_jump(elapsed_seconds, origin_shift)
		wildlife.advance(0., ordinary, sim)
	water_anchor+=water_velocity*elapsed_seconds-origin_shift
	if kind in WATER_SIGHTINGS: _place_on_water(sim)
	lights.anchor-=origin_shift
	lights.advance(elapsed_seconds,sim)

func advance(dt:float,hull:Node3D,sim:Sailing,_night:float)->void:
	age+=dt
	if kind=="flying_fish":
		ordinary.global_transform=hull.global_transform
		ordinary.position=hull.global_transform*base_position
	elif kind in Wildlife.ANIMALS:
		wildlife.advance(dt, ordinary, sim)
	elif kind in WATER_SIGHTINGS:
		_place_on_water(sim)
	lights.advance(dt,sim)

func _place_on_water(sim:Sailing)->void:
	# The rendered hull stays at the origin. Driftwood and other sightings
	# occupy a patch of water, so subtract the boat's full track, leeway included.
	var water_point:=water_anchor+water_velocity*age
	var relative:=water_point-sim.water_position
	ordinary.position=Vector3(relative.x,base_position.y,relative.y)
	if kind in SHIP_SPEED_MPS:
		_float_ship(water_point,sim)
		return
	if kind=="tree":
		_float_tree(water_point,sim)
	else:
		_float_debris(water_point,sim)

func fishing_float_reach(sim:Sailing)->float:
	if kind!="float": return INF
	# Distance to the nearest rail on a capsule approximating this cutter's deck.
	var local:=(water_anchor-sim.water_position).rotated(-deg_to_rad(sim.heading))
	var centerline:=Vector2(0.,clampf(local.y,-3.1*sim.length_scale,3.1*sim.length_scale))
	return maxf(0.,local.distance_to(centerline)-1.25*sim.beam_scale)

func release_fishing_float(sim:Sailing)->void:
	if kind!="float": return
	water_anchor=sim.water_position+Vector2(-1.1,5.6*sim.length_scale).rotated(deg_to_rad(sim.heading))
	_place_on_water(sim)

func _float_debris(at:Vector2,sim:Sailing)->void:
	var span:=Vector2(.25,.22)
	var list_angle:=0.
	var trim_angle:=0.
	var heave_response:=1.
	if kind=="container":
		span=Vector2(2.9,1.15)
		list_angle=.32
		trim_angle=.085
	elif kind=="ice":
		span=Vector2(2.5,1.65)
		# The submerged body moves less than the chop washing over its top.
		heave_response=.65
	var yaw:=-spawn_heading+.42
	var forward:=Vector2(-sin(yaw),-cos(yaw))
	var right:=Vector2(cos(yaw),-sin(yaw))
	var bow:=sim.wave_at(at+forward*span.x)
	var stern:=sim.wave_at(at-forward*span.x)
	var port:=sim.wave_at(at-right*span.y)
	var starboard:=sim.wave_at(at+right*span.y)
	ordinary.position.y+=(bow+stern+port+starboard)*.25*heave_response
	ordinary.rotation=Vector3(trim_angle+atan2(bow-stern,span.x*2.),yaw,list_angle+atan2(starboard-port,span.y*2.))

func _float_ship(at:Vector2,sim:Sailing)->void:
	var forward:=water_velocity.normalized()
	var right:=Vector2(-forward.y,forward.x)
	var half_length:=29. if kind=="ship" else 3.45
	var half_beam:=4.2 if kind=="ship" else 1.1
	var bow:=sim.wave_at(at+forward*half_length)
	var stern:=sim.wave_at(at-forward*half_length)
	var port:=sim.wave_at(at-right*half_beam)
	var starboard:=sim.wave_at(at+right*half_beam)
	ordinary.position.y+=(bow+stern+port+starboard)*.25
	ordinary.rotation.x=atan2(bow-stern,2.*half_length)
	ordinary.rotation.z=atan2(starboard-port,2.*half_beam)
	if freighter:
		freighter.show_aspect(freighter.to_local(Vector3.ZERO))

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
