extends SceneTree

const World := preload("res://scripts/sea/world.gd")
var errors := 0

func check(ok:bool, message:String) -> void:
	if not ok:
		push_error(message)
		errors += 1

func _initialize() -> void:
	call_deferred("run")

func horizontal(point:Vector3) -> Vector2:
	return Vector2(point.x,point.z)

func run() -> void:
	var world:=World.new()
	root.add_child(world)
	world.set_physics_process(false)
	world.set_process(false)
	world.sim.heading=85.
	world.sim.water_position=Vector2(17.,-38.)
	world.set_conditions({"day":15,"event":"far_light","encounter":"float"})
	var lights:=world.activity.lights
	var original:=horizontal(lights.position)
	# Travel mostly toward the single light, then change tack and sight another boat.
	var sailed:=original.normalized()*440.+original.normalized().orthogonal()*90.
	world.sim.water_position+=sailed
	world.sim.heading=240.
	world.set_conditions({"encounter":"ship"})
	world.activity.advance(0.,world.hull,world.sim,0.)
	var remaining:=horizontal(lights.position)
	check(remaining.distance_to(original-sailed)<.002,"The distant light must stay put when a ship appears on the new tack.")
	var jump:=Vector2(-692.,303.)
	world.advance_water(jump,300.)
	check(horizontal(lights.position).distance_to(remaining-jump)<.002,"Passing a watch moved the light along with the new water origin.")
	var saved:Dictionary=JSON.parse_string(JSON.stringify(lights.capture(world.sim)))
	var expected:=horizontal(lights.position)
	world.reset_passage()
	world.restore_heading(303.)
	world.set_conditions({"day":15,"event":"far_light","encounter":"ship"})
	lights.restore(saved,world.sim)
	check(horizontal(lights.position).distance_to(expected)<.002,"Resuming changed the light's bearing or range.")

	world.set_conditions({"event":"pacing_lights","lights_waiting":false})
	world.sim.heading=0.
	world.activity.advance(0.,world.hull,world.sim,0.)
	var starboard:=horizontal(lights.position)
	world.sim.water_position+=Vector2(70.,500.)
	world.sim.heading=90.
	world.activity.advance(1.,world.hull,world.sim,0.)
	check(absf(starboard.length()-1852.)<.1 and horizontal(lights.position).distance_to(starboard.rotated(PI*.5))<.01,
		"The story's pacing pair should hold station one nautical mile off through the tack.")
	world.set_conditions({"lights_waiting":true})
	var waiting:=horizontal(lights.position)
	var approach:=waiting.normalized()*240.
	world.advance_water(approach,95.)
	check(horizontal(lights.position).distance_to(waiting-approach)<.002,"The late waiting lights must be approachable.")
	world.free()
	check_saved_watch()
	if errors==0: print("PASS — fixed and waiting horizon lights, a simultaneous passing ship, rebasing, reload and intentional pacing")
	quit(errors)

func check_saved_watch() -> void:
	# An ordinary encounter and a story light can be active at once. Run them
	# through the actual watch jump and voyage save, including the origin reset.
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var log_path:=OS.get_temp_dir().path_join("slack_water_sightings_%s.json"%Time.get_ticks_usec())
	game.voyage.save_path=log_path
	game.start("kit")
	game.voyage.s.hour=7.75
	game.debug_apply("encounter","ship")
	game.debug_apply("event","far_light")
	var ship:Vector2=horizontal(game.world.activity.ordinary.position)
	var light:Vector2=horizontal(game.world.activity.lights.position)
	var velocity:Vector2=game.world.activity.water_velocity
	var lat:float=game.state.true_lat
	var lon:float=game.state.true_lon
	game.take_action("fast_forward",1.,"")
	var north:float=(game.state.true_lat-lat)*60.*1852.
	var east:float=wrapf(game.state.true_lon-lon,-180.,180.)*cos(deg_to_rad(lat))*60.*1852.
	var sailed:=Vector2(east,-north)
	check(sailed.length()>350. and is_equal_approx(game.state.hour,8.),"The 15-minute watch must move the boat beyond the local origin.")
	var after_ship:Vector2=horizontal(game.world.activity.ordinary.position)
	var after_light:Vector2=horizontal(game.world.activity.lights.position)
	check(after_ship.distance_to(ship+velocity*900.-sailed)<.05,"A ship must sail its own 15 minutes when the skipper skips ahead.")
	check(after_light.distance_to(light-sailed)<.05,"A distant light must stay behind on the same watch jump.")
	check(game.start("resume"),"Couldn't resume a watch with two simultaneous sightings.")
	check(horizontal(game.world.activity.ordinary.position).distance_to(after_ship)<.05,"The saved ship must resume in its own patch of sea.")
	check(horizontal(game.world.activity.lights.position).distance_to(after_light)<.05,"The saved horizon light must keep its own position alongside a ship encounter.")
	game.playing=false
	game.voyage.s={}
	game.free()
	for suffix in ["", ".bak", ".new"]:
		if FileAccess.file_exists(log_path+suffix):
			DirAccess.remove_absolute(log_path+suffix)
