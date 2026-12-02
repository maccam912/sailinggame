extends SceneTree

const World := preload("res://scripts/sea/world.gd")
const Sailing := preload("res://scripts/sea/sailing.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		failures += 1

func horizontal(node: Node3D) -> Vector2:
	return Vector2(node.position.x, node.position.z)

func run() -> void:
	var world := World.new()
	root.add_child(world)
	world.set_physics_process(false)
	world.set_process(false)
	world.sim.water_position = Vector2(45, 70)
	world.sim.heading = 21.
	world.sim.speed = 5. * Sailing.KNOT
	world.set_conditions({"day":3,"hour":23.0,"encounter":"albatross"})
	var activity = world.activity
	var sim = world.sim
	var bird := activity.ordinary as Node3D
	var start := horizontal(bird)
	activity.advance(1., world.hull, sim, 1.)
	check(horizontal(bird).distance_to(start)>6., "The albatross must glide past a stopped observer on its own course.")
	var before := horizontal(bird)
	var slip := Vector2(13,-6)
	sim.water_position += slip
	sim.heading += 82.
	activity.advance(0., world.hull, sim, 1.)
	check(horizontal(bird).distance_to(before-slip)<.001, "Turning and moving sideways must not carry the albatross.")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(activity.capture_sighting(sim)))
	before = horizontal(bird)
	world.set_conditions({"encounter":""})
	sim.water_position = Vector2.ZERO
	sim.heading += 25.
	world.set_conditions({"encounter":"albatross"})
	activity.restore_sighting(saved, sim)
	check(horizontal(bird).distance_to(before)<.001, "A saved bird resumes at the same place on its flight arc.")

	world.set_conditions({"encounter":"dolphins"})
	var first := activity.ordinary.get_child(0) as Node3D
	var ahead := Vector2.UP.rotated(deg_to_rad(sim.heading))
	for i in 180:
		sim.water_position += ahead * sim.speed / 30.
		sim.elapsed += 1./30.
		activity.advance(1./30., world.hull, sim, 1.)
	check(horizontal(first).dot(ahead)>3., "At five knots a swimmer can ride the bow wave.")
	before = horizontal(first)
	world.hull.rotation.z = .52
	world.hull.position.y = 2.
	sim.heading += 84.
	activity.advance(0., world.hull, sim, 1.)
	check(horizontal(first).distance_to(before)<.001 and absf(first.position.y-sim.wave_at(sim.water_position+before))<.73,
		"A bow rider stays in the local water as the hull heels or turns.")
	activity.advance(.2, world.hull, sim, 1.)
	check(horizontal(first).distance_to(before)<=1.21, "A rider needs time to swim around a turn.")
	sim.speed = 0.
	before = horizontal(first)
	for i in 300:
		sim.elapsed += 1./30.
		activity.advance(1./30., world.hull, sim, 1.)
	check(horizontal(first).distance_to(before)>17. and horizontal(first).length()>17., "The pair swims on when the boat loses her bow wave.")
	saved = JSON.parse_string(JSON.stringify(activity.capture_sighting(sim)))
	before = horizontal(first)
	world.set_conditions({"encounter":""})
	sim.water_position = Vector2(-35, 19)
	world.set_conditions({"encounter":"dolphins"})
	activity.restore_sighting(saved, sim)
	first = activity.ordinary.get_child(0)
	check(horizontal(first).distance_to(before)<.001, "A passed dolphin should stay off the bow after resuming.")

	# Skipping over open water moves the boat and the animals by their own distances.
	var jump := Vector2(620, -180)
	world.advance_water(jump, 60.)
	activity.advance(0., world.hull, sim, 1.)
	var travel := Vector2(saved.pod[0][2], saved.pod[0][3])*60.
	check(horizontal(first).distance_to(before + travel - jump)<.01, "A skipped watch and origin shift preserve the swimmers' independent travel.")

	world.set_conditions({"encounter":"plankton"})
	check(world.sea_mat.get_shader_parameter("luminous_wake") and activity.ordinary.get_child_count()==0,
		"Plankton must light the simulated wake instead of making a strip attached to the hull.")
	world.set_conditions({"encounter":"flying_fish"})
	check(not world.sea_mat.get_shader_parameter("luminous_wake"), "The luminous wake ends when the encounter changes.")
	activity.advance(0., world.hull, sim, 0.)
	check(activity.ordinary.transform.basis.is_equal_approx(world.hull.transform.basis) and
		activity.ordinary.position.is_equal_approx(world.hull.transform * activity.base_position), "A scupper fish stays on the heeled deck.")

	world.free()
	if failures==0: print("PASS — seabird fly-bys, swimming bow riders, water-space wakes, deck attachment and wildlife persistence")
	quit(failures)
