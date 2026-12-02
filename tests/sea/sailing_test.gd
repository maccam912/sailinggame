extends SceneTree

const Sailing:=preload("res://scripts/sea/sailing.gd")
const World:=preload("res://scripts/sea/world.gd")
const Sights:=preload("res://scripts/voyage/sights.gd")
var failures:=0

func check(ok:bool,why:String)->void:
	if not ok:
		push_error(why)
		failures+=1

func trial(wind_angle:float,sheet:float,reef:=0,wind:=14.,motor:=false,flat:=false)->Sailing:
	var sim:=Sailing.new()
	sim.heading=0.
	sim.course=0.
	sim.wind_from=wind_angle
	sim.sheet=sheet
	sim.reef=reef
	sim.target_wind=wind
	sim.engine=motor
	if flat:
		sim.swell_height=0.
		sim.wind_sea_exposure=0.
	sim.seed_weather()
	for i in range(60*50):
		sim.tick(1./60.)
	return sim

func _initialize()->void:
	call_deferred("run")

func check_coast(world:World)->void:
	var port:=World.SeaBook.position_at(0.)
	world.reset_passage()
	world.set_conditions({"day":1,"true_lat":port.lat,"true_lon":port.lon,"departure_position":[0.,0.]})
	var harbor:=world.coast_origin
	var coast_rotation:=world.coast.rotation.y
	var sailed:=Vector2(-162.,86.)
	world.reset_passage()
	world.sim.water_position=sailed
	world.restore_heading(36.)
	world.set_conditions({"day":1,"departure_position":[sailed.x,sailed.y]})
	check(world.coast_origin.distance_to(harbor)<.01 and is_equal_approx(world.coast.rotation.y,coast_rotation),"Resuming while turning among the buoys moved Falmouth with the boat.")
	var jump:=Vector2(-3100.,2500.)
	world.advance_water(jump)
	sailed+=jump
	var offshore_view:=world.coast_origin-world.sim.water_position
	check(offshore_view.distance_to(harbor-sailed)<.01,"Changing the local origin after a watch skip dragged the coast forward.")
	world.reset_passage()
	world.restore_heading(102.)
	world.set_conditions({"day":1,"along":2.1,"departure_position":[],
		"true_lat":port.lat-sailed.y/1852./60.,"true_lon":port.lon+sailed.x/1852./60./cos(deg_to_rad(port.lat))})
	check((world.coast_origin-world.sim.water_position).distance_to(offshore_view)<.01,"Reloading offshore brought the departure harbor alongside again.")
	world.set_conditions({"day":2})
	check(not world.coast.visible,"The open-sea passage kept the departure coast in view.")
	world.set_conditions({"day":80,"ending":"home_port"})
	var berth:=world.coast_origin
	check(world.coast.visible and berth.distance_to(world.sim.water_position)<60. and world.quay.visible,"The final mooring should put the harbor beside the boat.")
	world.set_conditions({"ending":"credits","choice":"cast_off","harbor":false})
	check(world.coast_origin.is_equal_approx(berth) and world.coast.visible and not world.quay.visible,"Casting off in the credits moved the harbor.")

func check_wake(world:World)->void:
	var sim:=world.sim
	world.wake_history.clear()
	sim.heading=0.
	sim.speed=5.*Sailing.KNOT
	for step in 24:
		sim.elapsed+=1.
		sim.water_position.y-=sim.speed
		sim.distance_nm+=sim.speed/1852.
		world._update_wake()
	var count:=int(world.sea_mat.get_shader_parameter("wake_count"))
	check(count>=23 and world.wake_points[count-1].z>55.,"Five knots should leave more than fifty metres of visible track.")
	if count<6:return
	var original:=world.wake_history[4]
	var stored_strength:=original.strength
	sim.heading=90.
	sim.speed=.65
	sim.elapsed+=1.
	sim.water_position.x+=sim.speed
	sim.distance_nm+=sim.speed/1852.
	world._update_wake()
	var prior_leg:=world.wake_points[5]
	check(Vector2(prior_leg.x,prior_leg.y).distance_to(original.stern-sim.water_position)<.005,"A change of course should leave the previous leg in its original water.")
	check(world.wake_points[0].w<stored_strength*.2 and prior_leg.w>stored_strength*.8,"Slowing down should narrow the new wash while the earlier fast wake fades in place.")
	sim.speed=0.
	sim.elapsed+=World.WAKE_LIFE+1.
	world._update_wake()
	check(world.wake_history.is_empty() and int(world.sea_mat.get_shader_parameter("wake_count"))==0,"A dead-still boat should lose the last of its wake.")

func run()->void:
	var beam:=trial(95.,.45)
	var reef:=trial(95.,.45,1)
	var headwind:=trial(0.,.05)
	var luff:=trial(55.,.99)
	var trimmed:=trial(55.,.12)
	var calm:=trial(95.,.45,0,0.)
	var motoring:=trial(95.,.45,0,0.,true)
	check(beam.speed>4.*Sailing.KNOT and beam.speed<8.*Sailing.KNOT,"Cutter should settle at a plausible speed across 14 knots of wind.")
	check(absf(wrapf(beam.heading,-180.,180.))<3.,"Wind vane should hold a heading in the swell.")
	check(reef.speed<beam.speed and headwind.speed<beam.speed*.5,"Reef and wind angle must change drive.")
	check(trimmed.speed>luff.speed*1.8,"An eased sail luffs close to the wind.")
	check(motoring.speed>calm.speed*2.,"Available engine must provide thrust in a calm.")
	var moderate:=trial(90.,.35,0,11.,false,true)
	var gale:=trial(145.,.67,1,35.,false,true)
	check(moderate.speed/Sailing.KNOT > 4.6 and moderate.speed/Sailing.KNOT < 5.6,"Meridian should make about five knots on a beam reach in an 11-knot breeze.")
	check(gale.speed > moderate.speed and gale.speed/Sailing.KNOT < 8.4,"Meridian should approach waterline speed in a gale without sustaining surfing speeds in flat water.")
	var close_reach:=trial(65.,.20,0,24.,false,true)
	var reefed_reach:=trial(65.,.20,1,24.,false,true)
	check(close_reach.roll>deg_to_rad(12.) and close_reach.leeway<-.15 and close_reach.actual_tiller<-.06,"Loaded sails should heel the boat, push it to leeward and require counter-helm.")
	check(reefed_reach.roll<close_reach.roll*.87 and absf(reefed_reach.actual_tiller)<absf(close_reach.actual_tiller),"Reefing should stand the boat up and ease its helm.")
	var rudder_start:=beam.heading
	beam.vane=false
	beam.tiller=.85
	for i in 360:beam.tick(1./60.)
	check(wrapf(beam.heading-rudder_start,-180.,180.)>10.,"A loaded rudder turns the moving boat.")
	var rest:=Sailing.new()
	rest.target_wind=0.
	rest.swell_height=0.
	rest.seed_weather()
	for i in 600:rest.tick(1./60.)
	check(absf(rest.pitch)<.006 and absf(rest.heave+rest.load_waterline)<.01 and absf(rest.roll)<.01,"Hull should float on its loaded waterline in level water.")
	check(is_equal_approx(rest._wet_mean(0.,-1.,1.),1./6.),"Partly wet triangle must retain hydrostatic load at a zero-depth vertex.")

	var world:=World.new()
	root.add_child(world)
	world.set_conditions({"day":8,"weather":"Still heat","wind_knots":3.,"region_i":2})
	var calm_water:=world.sim._weather_amplitudes()
	world.set_conditions({"day":21,"weather":"Long swell","wind_knots":12.,"region_i":5})
	var swell_water:=world.sim._weather_amplitudes()
	world.set_conditions({"day":22,"weather":"Following gale","wind_knots":35.,"region_i":4})
	var gale_water:=world.sim._weather_amplitudes()
	check(calm_water.x>calm_water.z*12. and swell_water.x>calm_water.x*2.,"Long swell should build independently of the local wind sea.")
	check(gale_water.z>swell_water.z*5. and TAU/Sailing.WAVE_OMEGA.x>12.,"The open sea should have distinct long swell and short gale-driven waves.")
	var wave_before_shift:=world.sim.wave_amplitude
	world.sim._advance_weather(1./60.)
	check(world.sim.wave_amplitude.distance_to(wave_before_shift)<.005,"A new forecast should leave the existing swell in place while the new seas build.")
	var state:={"day":33,"hour":9.,"true_lat":-12.,"true_lon":-25.,"boat":"Pétrel","dismasted":true,"prop_lost":true}
	world.set_conditions(state)
	world._update_environment()
	var sight:=Sights.working(state,"current")
	var actual:Vector3=world.sky_mat.get_shader_parameter("sun_dir")
	check(actual.angle_to(world._body_direction(Vector2(sight.observed_altitude,sight.azimuth)))<.001,"Sun on the water must agree with the sight form.")
	var solar_radius:=float(world.sky_mat.get_shader_parameter("sun_radius"))
	var utc:=Sights._utc(state.day,state.hour,state.true_lon)
	check(absf(rad_to_deg(2.*asin(solar_radius*.5))-float(Sights._sun(utc).sd))<.0001,"The rendered Sun uses the almanac's angular radius.")
	check(world.boat_name=="Pétrel" and world.main_rig.scale.y<.5 and world.deck_prop.get_child_count()>0,"Second hull, jury sail and dry propeller must be visible.")
	check(world.body.find_children("StandingRig*","MeshInstance3D",true,false).all(func(n):return not n.visible),"Lost mast and standing rigging should disappear.")
	world.set_conditions({"repair_marks":{"mast":"Pole jury rig"},"sail_factor":.82,"problems":[]})
	world._physics_process(1./60.)
	check(is_equal_approx(world.sim.sail_factor,1.) and is_zero_approx(world.sim.cloth_load.z),"The polar's mast penalty must be removed once when the actual jury geometry takes over.")
	check(is_equal_approx(float(world.main_cloth.material_override.get_shader_parameter("pressure")),world.sim.cloth_load.x) and is_equal_approx(float(world.jib.material_override.get_shader_parameter("pressure")),world.sim.cloth_load.y),"The drawing main and jib should receive their individual computed pressures.")
	world.set_station("helm")
	world.set_station("bow")
	var ducked:=false
	for i in 240:
		world._process(1./60.)
		var eye:=world.view_pose.origin
		ducked=ducked or (eye.x<-1.16 and eye.y<1.87 and eye.z>1.6 and eye.z<2.42)
	check(ducked and world.view_pose.origin.is_equal_approx(world._view_at("bow").origin),"The station walk crouches under the rig on its way to the bow.")
	world.set_station("chart")
	check(world.hull.visible and not world.cabin.visible,"The exterior remains visible when the skipper starts toward the companionway.")
	for i in 330:world._process(1./60.)
	check(world.cabin.visible and world.camera_fade.modulate.a==0. and world.view_pose.origin.is_equal_approx(World.STATIONS.chart[0]),"The companionway transition reaches the clear cabin view.")
	world.set_station("helm")
	for i in 180:world._process(1./60.)
	check(world.hull.visible and not world.cabin.visible and world.view_pose.origin.is_equal_approx(world._view_at("helm").origin),"The transit also works coming back up on deck.")
	world.respond_to("circle")
	world.reset_passage()
	check(world.reaction.is_empty() and world.camera_path.is_empty() and world.sim.distance_nm==0. and world.wake_history.size()<2,"A new passage should start with clean helm, wake and deck position.")
	world.set_conditions({"day":80,"ending":"home_port"})
	check(world.sail_cover.visible and not world.main_cloth.visible and world.quay.visible,"Return to Falmouth should furl sail and show the mooring.")
	check(is_equal_approx(world.sim.heave+world.sim.load_waterline,world.sim.wave_at(world.sim.water_position)) and world.hull.position.is_equal_approx(Vector3.UP*world.sim.heave),"Arrival at the berth starts both model and simulated hull at the loaded waterline.")
	for frame in 60:world._physics_process(1./60.)
	check(world.hull.transform.is_equal_approx(Transform3D(world.sim.hull_basis(),Vector3.UP*world.sim.heave)),"The moored visual hull must keep using the solver's pose as it bobs.")
	world.reset_passage()
	check(is_equal_approx(world.sim.heave,-world.sim.load_waterline) and is_equal_approx(world.hull.position.y,world.sim.heave),"Passage reset must put the rendered hull directly at its designed draft.")
	check_wake(world)
	check_coast(world)
	world.free()
	if failures==0:print("PASS — sail trim, reefing, buoyancy, steering, astronomical sky, deck travel, rig damage and home port")
	quit(failures)
