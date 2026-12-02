extends SceneTree

const Sailing:=preload("res://scripts/sea/sailing.gd")
var failures:=0

func check(condition:bool,description:String)->void:
	if not condition:
		push_error(description)
		failures+=1

func load_test(sim:Sailing,height:float,slope:Vector2)->Vector3:
	for i in sim.hull_points.size():
		var p:=sim.hull_points[i]
		sim.hull_depth[i]=height+slope.dot(Vector2(p.x,p.z))-p.y
	sim.integrate_pressure(Basis.IDENTITY)
	return Vector3(sim.hydrostatic_force,sim.hydrostatic_roll,sim.hydrostatic_pitch)

func _initialize()->void:
	for boat in ["Meridian","Pétrel"]:
		var loaded:=Sailing.new()
		loaded.fit_hull(boat)
		var length:=absf(loaded.hull_points[0].z-loaded.hull_points[(Sailing.HULL_STATIONS.size()-1)*Sailing.SECTION_POINTS].z)
		var design_feet:=32. if boat=="Meridian" else 34.
		check(absf(length/.3048-design_feet)<.01,boat+" should have its designed hull length.")
		check(loaded.boat_mass>=5600. and loaded.boat_mass<=7100.,boat+" should displace the weight of a loaded offshore cruiser of its size.")
		var weight:=loaded.boat_mass*Sailing.GRAVITY
		var datum:=loaded.load_waterline
		var support:=load_test(loaded,datum,Vector2.ZERO)
		check(absf(support.x-weight)<1. and absf(support.y)<.5 and absf(support.z)<.5,boat+" should balance its loaded weight and trim at its design waterline.")
		check(load_test(loaded,0.,Vector2.ZERO).x<weight*.72,boat+" must sink from the old unloaded datum.")
		check(load_test(loaded,datum+.05,Vector2.ZERO).x>weight*1.08 and load_test(loaded,datum-.05,Vector2.ZERO).x<weight*.92,boat+" should restore buoyancy above and below the loaded waterline.")
		var keel_only:=load_test(loaded,-1.20,Vector2.ZERO)
		check(keel_only.x>0. and keel_only.x<weight*.02,boat+" should retain only narrow-keel buoyancy when the shell is entirely clear.")
		print("%s design displacement %.0f kg, keel draft %.2f m, minimum sheer freeboard %.2f m" % [boat,loaded.boat_mass,datum-Sailing.KEEL_BOTTOM_Y,.71-datum])
	var hull:=Sailing.new()
	var static_weight:=hull.boat_mass*Sailing.GRAVITY
	var level:=load_test(hull,hull.load_waterline,Vector2.ZERO)
	var high:=load_test(hull,hull.load_waterline+.15,Vector2.ZERO)
	var low:=load_test(hull,hull.load_waterline-.15,Vector2.ZERO)
	var bow:=load_test(hull,hull.load_waterline,Vector2(0.,-.13))
	var port:=load_test(hull,hull.load_waterline,Vector2(-.13,0.))
	var starboard:=load_test(hull,hull.load_waterline,Vector2(.13,0.))
	check(absf(level.x-static_weight)<1.,"Displaced-volume support must balance boat weight at the painted waterline.")
	check(high.x>level.x and low.x<level.x,"Deeper immersion must increase upward hydrostatic support.")
	check(absf(level.y)<.5 and absf(level.z)<.5,"Still-water center of pressure and center of gravity must align.")
	check(bow.z>5000.,"A crest underneath the bow must pitch the bow up.")
	check(port.y< -500. and starboard.y>500.,"The higher port or starboard water surface must lift that side.")
	check(absf(port.y+starboard.y)<absf(port.y)*.015,"Port and starboard hydrostatic response should be symmetric.")
	hull.heading=137.
	hull.pitch=.19
	hull.roll=-.27
	hull.heave=.16
	hull.elapsed=47.5
	hull.water_position=Vector2(73.2,-45.8)
	var orientation:=hull.hull_basis()
	var offsets:=PackedFloat32Array()
	for point in hull.hull_points:
		var rotated:=orientation*point
		offsets.append(hull.wave_at(hull.water_position+Vector2(rotated.x,rotated.z))-(.16+rotated.y))
	hull._buoyancy(1./60.)
	var largest_error:=0.
	for i in offsets.size():largest_error=maxf(largest_error,absf(hull.hull_depth[i]-offsets[i]))
	check(largest_error<.00001,"Every hull sample must follow the fully rotated mesh.")
	hull.sheet=.34
	var reach:=hull._load_sails(deg_to_rad(76),9.)
	var normal_moment:=hull.sail_roll_moment
	var main_full:=hull.main_force
	var jib_full:=hull.jib_force
	check(reach.x>0. and reach.y<0.,"Wind from starboard should drive forward and toward port.")
	check(hull.main_force.length()>0. and hull.jib_force.length()>0. and hull.staysail_force.length()>0.,"All three cutter sails must draw on a reach.")
	var opposite:=hull._load_sails(deg_to_rad(-76),9.)
	check(absf(opposite.x-reach.x)<.01 and absf(opposite.y+reach.y)<.01,"Changing tack should reverse side force and preserve drive.")
	hull.reef=1
	var shortened:=hull._load_sails(deg_to_rad(76),9.)
	check(shortened.x<reach.x and hull.main_force.length()<main_full.length() and hull.jib_force.is_equal_approx(jib_full),"First reef reduces mainsail area while keeping the jib drawing.")
	check(absf(hull.sail_roll_moment)<absf(normal_moment),"A lowered center of effort and smaller mainsail should reduce heeling moment.")
	var jury:=Sailing.new()
	jury.sheet=.34
	jury._load_sails(deg_to_rad(76),9.)
	var full_areas:=jury.effective_sail_areas
	var full_heights:=jury.effort_heights
	jury.jury_rig=true
	var jury_drive:=jury._load_sails(deg_to_rad(76),9.)
	check(is_equal_approx(jury.effective_sail_areas.x/full_areas.x,.35) and is_equal_approx(jury.effective_sail_areas.y/full_areas.y,.34),"Jury area must follow the same hoists as the visible main and jib.")
	check(jury.effective_sail_areas.z==0. and jury.cloth_load.z==0. and jury.staysail_force.is_zero_approx(),"A struck staysail cannot put pressure on the rig.")
	check(jury.cloth_load.x>0. and jury.cloth_load.y>0. and not is_equal_approx(jury.cloth_load.x,jury.cloth_load.y),"Each visible sail should billow under its own pressure per square metre.")
	check(jury.effort_heights.x<full_heights.x and jury.effort_heights.y<full_heights.y and jury_drive.x<shortened.x,"Jury canvas must drive from lower centers of effort.")
	print("Jury area: main %.2f m², jib %.2f m², staysail %.2f m²; forward %.0f N, heel %.0f Nm." % [jury.effective_sail_areas.x,jury.effective_sail_areas.y,jury.effective_sail_areas.z,jury_drive.x,jury.sail_roll_moment])
	var sloop:=Sailing.new()
	sloop.fit_hull("Pétrel")
	sloop._load_sails(deg_to_rad(76),9.)
	check(sloop.staysail_force.is_zero_approx() and sloop.jib_force.length()>0.,"Pétrel must be loaded as a two-sail sloop.")
	print("Meridian, %d samples / %d triangles: weight %.0f N; support at -0.15, 0, +0.15 m %.0f / %.0f / %.0f N. Bow crest pitch %.0f Nm; port crest roll %.0f Nm." % [hull.hull_points.size(),hull.pressure_normals.size(),static_weight,low.x,level.x,high.x,bow.z,port.y])
	print("At 9 m/s apparent wind, 76° starboard, 34%% sheet: forward %.0f N, lateral %.0f N, heel %.0f Nm; reefed forward %.0f N, heel %.0f Nm." % [reach.x,reach.y,normal_moment,shortened.x,hull.sail_roll_moment])
	if failures==0:print("PASS — water pressure, hull orientation and per-sail forces.")
	quit(failures)
