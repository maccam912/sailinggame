extends SceneTree

const Encounters := preload("res://scripts/sea/encounters.gd")
const Sailing := preload("res://scripts/sea/sailing.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func horizontal(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)

func run() -> void:
	var encounter := Encounters.new()
	root.add_child(encounter)
	encounter.build()
	var hull := Node3D.new()
	root.add_child(hull)
	var sim := Sailing.new()
	sim.heading = 127.
	sim.seed_weather()
	var origin := Vector2(304.,-119.)
	var course := deg_to_rad(sim.heading)
	var ahead := Vector2(sin(course),-cos(course))
	var right := Vector2(cos(course),sin(course))
	sim.water_position = origin
	encounter.set_activity("tree","",false,sim)
	encounter.advance(0.,hull,sim,0.)
	var sight := horizontal(encounter.ordinary.position)
	var start_range := sight.length()
	check(sight.dot(ahead)>20. and sight.dot(right)>2., "Tree should spawn ahead, clear of the starboard bow.")
	var nearest := start_range
	var speed := 5.*Sailing.KNOT
	for second in 25:
		sim.elapsed += 1.
		sim.water_position += ahead*speed
		encounter.advance(1.,hull,sim,0.)
		var relative := horizontal(encounter.ordinary.position)
		check((relative+sim.water_position).distance_to(sight+origin)<.0001, "Driftwood must stay on its water when sailing at five knots.")
		nearest = minf(nearest,relative.length())
	var passed := horizontal(encounter.ordinary.position)
	check(nearest<start_range*.3 and passed.dot(ahead)<-10., "Tree must come alongside and pass astern at sailing speed.")

	sim.heading += 83.
	sim.water_position += right*4.
	encounter.set_activity("tree","pacing_lights",true,sim)
	encounter.advance(0.,hull,sim,0.)
	check((horizontal(encounter.ordinary.position)+sim.water_position).distance_to(sight+origin)<.0001,
		"Changing heading, slipping sideways, or starting a story light should not relocate driftwood.")
	check(absf(encounter.ordinary.position.y-sim.wave_at(origin+sight))<.15, "Trunk should ride near the local wave surface.")
	var previous_tilt := encounter.ordinary.basis.y
	sim.elapsed += 3.
	encounter.advance(3.,hull,sim,0.)
	check(previous_tilt.distance_to(encounter.ordinary.basis.y)>.001, "Trunk orientation should follow the swell.")

	# Reload after turning away from the tree, including saves written between
	# a boat displacement and the next physics tick that draws the encounter.
	var before_save := horizontal(encounter.ordinary.position)
	var original_yaw := encounter.ordinary.rotation.y
	var last_move := Vector2(8.,-3.)
	sim.water_position += last_move
	var saved: Dictionary = JSON.parse_string(JSON.stringify(encounter.capture_sighting(sim)))
	sim.water_position = Vector2.ZERO
	sim.heading -= 35.
	encounter.set_activity("","",false,sim)
	encounter.set_activity("tree","",false,sim)
	var new_sighting := encounter.ordinary.position
	encounter.restore_sighting({},sim)
	check(encounter.ordinary.position==new_sighting, "An old save uses the sighting initially generated on its heading.")
	encounter.restore_sighting(saved,sim)
	check(horizontal(encounter.ordinary.position).distance_to(before_save-last_move)<.0001
		and absf(encounter.ordinary.rotation.y-original_yaw)<.0001,
		"Resuming must keep a passed tree astern at its previous orientation.")

	for kind in ["float","container","ice","sail","ship"]:
		encounter.set_activity(kind,"",false,sim)
		encounter.advance(0.,hull,sim,0.)
		var before := horizontal(encounter.ordinary.position)
		sim.water_position += right*13.
		encounter.advance(0.,hull,sim,0.)
		check(horizontal(encounter.ordinary.position).distance_to(before-right*13.)<.0001,
			"%s should show the boat's lateral travel." % kind)
		if kind in ["sail","ship"]:
			var range_before := horizontal(encounter.ordinary.position)
			encounter.advance(10.,hull,sim,0.)
			check(horizontal(encounter.ordinary.position).distance_to(range_before)>10., "%s should make its own way." % kind)
			var saved_ship:=encounter.capture_sighting(sim)
			var ship_pos:=horizontal(encounter.ordinary.position)
			var ship_velocity:=encounter.water_velocity
			sim.heading+=55.
			encounter.set_activity("","",false,sim)
			encounter.set_activity(kind,"",false,sim)
			encounter.restore_sighting(saved_ship,sim)
			encounter.advance(1.,hull,sim,0.)
			check(horizontal(encounter.ordinary.position).distance_to(ship_pos+ship_velocity)<.0001,
				"A resumed %s should continue on its own original heading." % kind)


	encounter.set_activity("flying_fish","",false,sim)
	hull.rotation.y = -.97
	hull.position.y = .29
	encounter.advance(1.,hull,sim,0.)
	check(encounter.ordinary.position.is_equal_approx(hull.transform*encounter.base_position), "The fish in the scupper should travel on deck.")
	hull.free()
	encounter.free()
	if failures==0: print("PASS — driftwood approach, close pass, swell, heading change, independent tracks and save/resume")
	quit(failures)
