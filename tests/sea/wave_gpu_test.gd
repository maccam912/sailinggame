extends SceneTree

const World:=preload("res://scripts/sea/world.gd")
const PROBE:=preload("res://tests/sea/surface_probe.gdshader")
const WAVE_PARAMETERS:=["wave_x","wave_z","wave_k","wave_omega","wave_phase","wave_amplitude","wave_sharpness","boat_offset","clock","flat_ring"]

func _initialize()->void:
	call_deferred("run")

func run()->void:
	if DisplayServer.get_name()=="headless":
		print("Wavefield readback requires a graphics context. Run this script in the Compatibility renderer.")
		quit()
		return
	var world:=World.new()
	root.add_child(world)
	world.set_physics_process(false)
	world.set_process(false)
	world.sim.heading=137.
	world.sim.pitch=.19
	world.sim.roll=-.27
	world.sim.heave=.16
	world.sim.water_position=Vector2(73.2,-45.8)
	world.sim.elapsed=47.5
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(32,2)
	viewport.disable_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var rectangle:=ColorRect.new()
	viewport.add_child(rectangle)
	rectangle.size=Vector2(32,2)
	var mat:=ShaderMaterial.new()
	mat.shader=PROBE
	rectangle.material=mat
	var points:=PackedVector2Array()
	var orientation:=world.sim.hull_basis()
	for i in 24:
		var p:Vector3=orientation*world.sim.hull_points[(i*3)%world.sim.hull_points.size()]
		points.append(Vector2(p.x,p.z))
	for distance:float in [0.,12.,41.,43.,51.,60.,68.,100.]:points.append(Vector2(distance,0))
	mat.set_shader_parameter("points",points)
	var greatest:=0.
	var samples:=0
	for flat in [false,true]:
		for state:Array in [[4.,.1,152.,17.],[18.,1.25,272.,258.],[35.,3.1,68.,310.]]:
			world.set_conditions({"day":2,"wind_knots":state[0],"wind_dir":state[2],"event":"flat_ring" if flat else ""})
			world.sim.swell_height=state[1]
			world.sim.swell_from=state[3]
			world.sim.seed_weather()
			world._physics_process(1./60.)
			for key in WAVE_PARAMETERS:mat.set_shader_parameter(key,world.sea_mat.get_shader_parameter(key))
			await process_frame
			await RenderingServer.frame_post_draw
			var pixels:=viewport.get_texture().get_image()
			for i in points.size():
				var c:=pixels.get_pixel(i,0)
				var actual:=((c.r8*256+c.g8)/65535.)*16.-8.
				var expected:=world.sim.wave_at(points[i]+world.sim.water_position)
				greatest=maxf(greatest,absf(actual-expected))
				samples+=1
	print("CPU hull field vs rendered shader field: %d samples, maximum %.6f m" % [samples,greatest])
	points[0]=Vector2.ZERO
	points[1]=Vector2(3.5,0.)
	mat.set_shader_parameter("points",points)
	mat.set_shader_parameter("deck_sections",world.sea_mat.get_shader_parameter("deck_sections"))
	mat.set_shader_parameter("water_to_hull",Transform3D(Basis.IDENTITY,Vector3.UP*1.1))
	await process_frame
	await RenderingServer.frame_post_draw
	var deck_probe:=viewport.get_texture().get_image()
	var under:=deck_probe.get_pixel(0,1)
	var sea:=deck_probe.get_pixel(1,1)
	var deck_clear:=((under.r8*256+under.g8)/65535.)*16.-8.<-.40
	var swell_untouched:=absf(((sea.r8*256+sea.g8)/65535.)*16.-9.7)<.001
	if greatest>.001:
		push_error("GPU water and CPU buoyancy diverged by more than a millimetre.")
	if not deck_clear or not swell_untouched:
		push_error("A deep crest should clear the deck while leaving the surrounding sea at full height.")
	quit(1 if greatest>.001 or not deck_clear or not swell_untouched else 0)
