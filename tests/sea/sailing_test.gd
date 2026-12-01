extends SceneTree

const Sailing:=preload("res://scripts/sea/sailing.gd")
const World:=preload("res://scripts/sea/world.gd")
const Sights:=preload("res://scripts/voyage/sights.gd")
var failures:=0

func check(ok:bool,why:String)->void:
	if not ok:
		push_error(why)
		failures+=1

func trial(wind_angle:float,sheet:float,reef:=0,wind:=14.,motor:=false)->Sailing:
	var sim:=Sailing.new()
	sim.heading=0.
	sim.course=0.
	sim.wind_from=wind_angle
	sim.sheet=sheet
	sim.reef=reef
	sim.wind_kn=wind
	sim.target_wind=wind
	sim.engine=motor
	for i in range(60*50):
		sim.tick(1./60.)
	return sim

func _initialize()->void:
	call_deferred("run")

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
	var rudder_start:=beam.heading
	beam.vane=false
	beam.tiller=.85
	for i in 360:beam.tick(1./60.)
	check(wrapf(beam.heading-rudder_start,-180.,180.)>10.,"A loaded rudder turns the moving boat.")
	var rest:=Sailing.new()
	rest.wind_kn=0.
	rest.target_wind=0.
	rest.swell=0.
	rest.wave_scale=0.
	for i in 600:rest.tick(1./60.)
	check(absf(rest.pitch)<.006 and absf(rest.heave+rest.load_waterline)<.01 and absf(rest.roll)<.01,"Hull should float on its loaded waterline in level water.")
	check(is_equal_approx(rest._wet_mean(0.,-1.,1.),1./6.),"Partly wet triangle must retain hydrostatic load at a zero-depth vertex.")

	var world:=World.new()
	root.add_child(world)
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
	check(ducked and world.view_pose.origin.is_equal_approx(World.STATIONS.bow[0]),"The station walk crouches under the rig on its way to the bow.")
	world.set_station("chart")
	check(world.hull.visible and not world.cabin.visible,"The exterior remains visible when the skipper starts toward the companionway.")
	for i in 330:world._process(1./60.)
	check(world.cabin.visible and world.camera_fade.modulate.a==0. and world.view_pose.origin.is_equal_approx(World.STATIONS.chart[0]),"The companionway transition reaches the clear cabin view.")
	world.set_station("helm")
	for i in 180:world._process(1./60.)
	check(world.hull.visible and not world.cabin.visible and world.view_pose.origin.is_equal_approx(World.STATIONS.helm[0]),"The transit also works coming back up on deck.")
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
	world.free()
	if failures==0:print("PASS — sail trim, reefing, buoyancy, steering, astronomical sky, deck travel, rig damage and home port")
	quit(failures)
