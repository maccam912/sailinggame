extends SceneTree

const Marks:=preload("res://scripts/sea/departure_marks.gd")
const Main:=preload("res://scenes/main.tscn")
const Sailing:=preload("res://scripts/sea/sailing.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool, note:String) -> void:
	if ok: return
	failures+=1
	push_error(note)

func horizontal(node:Node3D) -> Vector2:
	return Vector2(node.position.x,node.position.z)

func check_marks(game) -> void:
	var world=game.world
	var sim=world.sim
	var marks=world.departure_marks
	var sailed:=Vector2.ZERO
	for leg:Vector2 in [Vector2(-420.,115.),Vector2(-510.,350.),Vector2(930.,-465.)]:
		world.advance_water(leg)
		sailed+=leg
		marks.follow_sea(sim,true)
		check(marks.visible,"Both anchored marks remain visible inside the harbor approaches.")
		for i in 2:
			var buoy:Node3D=marks.get_child(i)
			check(horizontal(buoy).distance_to(Marks.anchor(i)-sailed)<.001,"A local origin change must preserve race buoy %d."%i)
			var wave:float=sim.wave_at(marks.water_origin+Marks.anchor(i))
			check(is_equal_approx(buoy.position.y,wave),"A race buoy should sit on its own waterline.")
	var before:int=game.state.departure_stage
	game.voyage.observe_departure(Vector2(406.,7.))
	check(not game.voyage.s.departure_position.is_empty() and game.voyage.s.departure_stage==before,"Sailing past 350 metres preserves both anchors and the unfinished course.")
	var saved_pos:=Vector2(402.,-85.)
	game.voyage.s.departure_position=[saved_pos.x,saved_pos.y]
	game.voyage.save_game()
	game.start("resume")
	marks.follow_sea(world.sim,true)
	check(horizontal(marks.get_child(0)).distance_to(Marks.anchor(0)-saved_pos)<.001,"Resuming outside 350 metres restores the actual range of the inner mark.")

func check_float(game) -> void:
	var world=game.world
	var sim=world.sim
	var activity=world.activity
	game.debug_apply("encounter","clear")
	game.debug_apply("encounter","float")
	game._sync()
	var heading:float=deg_to_rad(sim.heading)
	var ahead:=Vector2(sin(heading),-cos(heading))
	var old_track:Vector2=sim.water_position
	var start_range:=horizontal(activity.ordinary).length()
	check(not game.voyage._available("float"),"A distant fishing float is beyond the boat hook.")
	game.take_action("float",1.,"")
	check(not game.state.float_dropped,"A stale deck action cannot retrieve a distant float.")
	# Run the 5-knot track right through the boat-hook window; the skipper
	# could pass it and turn back. The opening is measured from the hull rail.
	for seconds in 10:
		sim.water_position+=ahead*5.*Sailing.KNOT
		activity.advance(1.,world.hull,sim,0.)
	game._sync()
	check(horizontal(activity.ordinary).length()<start_range*.25 and game.voyage._available("float"),"The float should close and come within reach on a five-knot pass.")
	game.take_action("float",1.,"")
	var dropped:=horizontal(activity.ordinary)
	check(game.state.float_dropped and dropped.dot(ahead)<-5. and dropped.length()<7.,"A successful release puts the float over the stern.")
	var anchored:Vector2=dropped+sim.water_position
	sim.water_position+=ahead*30.
	activity.advance(1.,world.hull,sim,0.)
	check((horizontal(activity.ordinary)+sim.water_position).distance_to(anchored)<.001,"The released float remains in the water as the boat sails on.")
	var astern:=horizontal(activity.ordinary)
	game.voyage.save_game()
	game.start("resume")
	check(horizontal(world.activity.ordinary).distance_to(astern)<.001,"A released float stays astern on resume.")
	game.debug_apply("event","float_returned")
	var returned:=world.deck_prop.get_node_or_null("Thumbprint float") as Node3D
	check(returned!=null and world.hull.is_ancestor_of(returned) and world.activity.kind!="float","When the float returns there is one dry float on the cockpit sole.")
	if returned:
		var local:=returned.position
		world.sim.water_position=old_track+Vector2(500.,20.)
		world.sim.heading+=85.
		world._pose_hull()
		check(returned.position==local,"The dry float keeps its place aboard as the boat turns.")

func check_debris(game) -> void:
	var world=game.world
	var sim=world.sim
	var activity=world.activity
	sim.heading=90.
	for kind in ["container","ice"]:
		world.set_conditions({"encounter":kind,"event":"","weather":"Following gale","wind_knots":34.})
		sim.seed_weather()
		var start:=horizontal(activity.ordinary)
		var home:Vector2=start+sim.water_position
		var low:=INF
		var high:=-INF
		for second in 31:
			sim.elapsed+=1.
			sim.water_position+=Vector2.RIGHT*5.*Sailing.KNOT
			activity.advance(1.,world.hull,sim,0.)
			low=minf(low,activity.ordinary.position.y)
			high=maxf(high,activity.ordinary.position.y)
			check((horizontal(activity.ordinary)+sim.water_position).distance_to(home)<.001,"%s must stay on its patch of water."%kind)
		check(start.x>0. and horizontal(activity.ordinary).x<0. and high-low>.05,"%s should pass astern and respond to the swell."%kind)

func run() -> void:
	var game:=Main.instantiate()
	root.add_child(game)
	var path:=OS.get_temp_dir().path_join("slack_water_buoys_%s.json"%Time.get_ticks_usec())
	game.voyage.save_path=path
	game.interface._start("kit")
	check_marks(game)
	check_float(game)
	check_debris(game)
	game.playing=false
	game.voyage.s={}
	game.queue_free()
	await process_frame
	for ext in ["",".new",".bak"]:
		if FileAccess.file_exists(path+ext): DirAccess.remove_absolute(path+ext)
	if failures==0: print("PASS — both race buoys, boat-hook range, float release and return, container and low ice")
	quit(failures)
