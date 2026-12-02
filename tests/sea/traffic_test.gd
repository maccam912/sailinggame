extends SceneTree

const Game := preload("res://scripts/game.gd")
const World := preload("res://scripts/sea/world.gd")
const Sailing := preload("res://scripts/sea/sailing.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(valid: bool, message: String) -> void:
	if not valid:
		push_error(message)
		failures += 1

func horizontal(position: Vector3) -> Vector2:
	return Vector2(position.x, position.z)

func check_track(world: World, kind: String) -> void:
	world.reset_passage()
	world.restore_heading(0.)
	world.set_conditions({"encounter":kind, "day":2, "weather":"Passing front"})
	var sim := world.sim
	var sight := world.activity
	var velocity := sight.water_velocity
	var position := horizontal(sight.ordinary.position)
	var nearest := position.length()
	var now := position
	var crossed_bow := false
	for second in 255:
		sim.water_position += Vector2.UP * 5. * Sailing.KNOT
		# A turn of the helm or camera must not change the other vessel's track.
		if second == 12:
			sim.heading = 74.
			world.set_conditions({"encounter":kind})
		sim.elapsed += 1.
		sight.advance(1., world.hull, sim, 0.)
		now = horizontal(sight.ordinary.position)
		check(now.distance_to(position + velocity * (second + 1) - sim.water_position) < .003, "%s left its independent track" % kind)
		crossed_bow = crossed_bow or (now.x * position.x < 0. and now.y < 0.)
		nearest = minf(nearest, now.length())
	check(nearest < position.length() * .9 and now.y > 0. and now.length() > nearest + 10., "%s did not approach, pass abeam and open astern" % kind)
	if kind != "golondrina":
		check(crossed_bow, "%s should cross the bow before passing" % kind)
	print("%s at five knots: first %.1f m, closest %.1f m, final %.1f m" % [kind, position.length(), nearest, now.length()])

	var jump := Vector2(-1730., 456.)
	world.advance_water(jump, 600.)
	sight.advance(0., world.hull, sim, 0.)
	var after_skip := horizontal(sight.ordinary.position)
	check(after_skip.distance_to(now + velocity * 600. - jump) < .005, "%s did not keep sailing across a watch jump and rebase" % kind)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(sight.capture_sighting(sim)))
	world.reset_passage()
	world.restore_heading(187.)
	world.set_conditions({"encounter":kind, "day":2})
	sight.restore_sighting(saved, world.sim)
	check(horizontal(sight.ordinary.position).distance_to(after_skip) < .005 and sight.water_velocity.is_equal_approx(velocity), "%s lost position or track on reload" % kind)
	if kind == "ship":
		var ship := sight.freighter
		ship.show_aspect(Vector3(-3., 0., -1.))
		check(ship.port.visible and not ship.starboard.visible and ship.masthead.visible and not ship.stern.visible, "Cargo port aspect should show red and masthead white")
		ship.show_aspect(Vector3(3., 0., -1.))
		check(ship.starboard.visible and not ship.port.visible, "Cargo starboard aspect should show green")
		ship.show_aspect(Vector3.BACK)
		check(ship.stern.visible and not ship.masthead.visible and not ship.port.visible and not ship.starboard.visible, "Cargo stern aspect should show the sternlight")

func check_boarding(game: Game, action: String) -> void:
	check(game.start("kit"), "Could not launch a watch")
	game.voyage.s.lead_queue=["ghost"]
	game._sync()
	var world: World = game.world
	var sight := world.activity
	var original := sight.other_boat
	world.sim.water_position += Vector2(8., 13.)
	sight.advance(8., world.hull, world.sim, 0.)
	var actual := horizontal(original.global_position)
	game.take_action(action, 1., "")
	check(sight.other_boat==original and horizontal(original.global_position).distance_to(actual)<.001, "%s respawned the empty cutter" % action)
	if action == "board":
		world._process(.05)
		var eye: Vector3 = world.STATIONS.golondrina[0]
		check(world.camera.position.distance_to(original.global_transform*eye)<.001, "Boarding viewpoint did not land on the original deck")
		world.set_station("helm")
	game._sync()
	check(sight.other_boat == original, "Looking back from the helm lost Golondrina")
	check(game.start("resume"), "Could not resume after the cutter decision")
	check(sight.kind=="golondrina" and horizontal(sight.other_boat.global_position).distance_to(actual) < .001, "Resuming after %s moved or removed Golondrina" % action)
	game.voyage.s.day+=1
	game._sync()
	check(sight.kind!="golondrina", "The resolved encounter followed the skipper into another day")

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	game.voyage.save_path=OS.get_temp_dir().path_join("slack_traffic_%s.json"%Time.get_ticks_usec())
	for kind: String in ["ship", "sail", "golondrina"]:
		check_track(game.world, kind)
	check_boarding(game, "board")
	check_boarding(game, "pass")
	var path: String=game.voyage.save_path
	game.free()
	for suffix in ["", ".bak", ".new"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	if failures == 0: print("PASS — three traffic passages, lights, rebase, save/resume and the boarding camera")
	quit(failures)
