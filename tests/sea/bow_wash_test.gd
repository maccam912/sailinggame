extends SceneTree

const Wash:=preload("res://scripts/sea/bow_wash.gd")
const Sailing:=preload("res://scripts/sea/sailing.gd")
const WATER:=preload("res://shaders/sea/water.gdshader")
const DT:=1./60.
var failures:=0
var checks:=0

func check(result:bool,message:String)->void:
	checks+=1
	if not result:
		push_error(message)
		failures+=1

func steps(fx:Wash,sim:Sailing,count:int,muted:bool=false)->void:
	for i in count:fx.tick(DT,sim,Transform3D.IDENTITY,0.,muted)

func _initialize()->void:
	var fx:=Wash.new()
	root.add_child(fx)
	var mat:=ShaderMaterial.new()
	mat.shader=WATER
	fx.setup(mat)
	var sim:=Sailing.new()
	sim.speed=0.
	sim.bow_contact_port=Vector3(-.58,.03,-3.4)
	sim.bow_contact_starboard=Vector3(.61,-.02,-3.35)
	sim.water_position=Vector2(505.,-263.)
	sim.bow_impact=Vector2(.12,.11)
	steps(fx,sim,120)
	check(fx.patches.is_empty() and fx.drops.is_empty(),"A stationary hull bobbing in gentle ripples produced spray.")
	sim.bow_impact=Vector2(.84,0.)
	steps(fx,sim,1)
	sim.bow_impact=Vector2.ZERO
	steps(fx,sim,6)
	check(fx.patches.size()==1 and not fx.drops.is_empty(),"A wave striking the port bow while adrift did not break.")
	if fx.patches.size()==1:
		var port:=fx.patches.front() as Wash.FoamPatch
		check(port.outward.x<-.99,"Port spray pointed back across the hull.")
		check(port.center.distance_to(sim.water_position+Vector2(-.58,-3.4))<.0001,"Port foam missed the measured waterline.")
		var first:=fx.drops.front() as Wash.Drop
		check(first.velocity.x<0. and first.velocity.y>0.,"Initial port spray must travel out and up.")
		var previous:=first.velocity
		steps(fx,sim,10)
		check(first.velocity.y<previous.y-1.4,"Gravity did not turn the rising spray back toward the surface.")
		sim.water_position+=Vector2(2.3,-4.5)
		steps(fx,sim,1)
		var packed:=fx.patch_data[0]
		check(Vector2(packed.x,packed.y).distance_to(port.center-sim.water_position)<.0001,"Foam must stay on its original water as the boat moves on.")
	sim.bow_impact=Vector2(.78,.81)
	steps(fx,sim,1)
	sim.bow_impact=Vector2.ZERO
	steps(fx,sim,7)
	check(fx.patches.size()==2,"One physical entry should coalesce nearby samples, but starboard must fire during the port cooldown.")
	if fx.patches.size()>=2:
		check(fx.patches.back().outward.x>.99,"Starboard spray must travel out of the hull to starboard.")
	# Separate later crests must re-arm both channels. Count newly generated
	# patches directly so existing foam cannot mask a gate that never reopens.
	var hits:=Vector2i.ZERO
	for i in 245:
		sim.bow_impact=Vector2(.75,.8) if (i%60 in [30,31,32,33]) else Vector2.ZERO
		steps(fx,sim,1)
		for p in fx.patches:
			if p.age==0.:
				if p.outward.x>0.:hits.y+=1
				else:hits.x+=1
	check(hits==Vector2i(4,4),"Each side must emit once for each of four widely separated strikes; got %s."%hits)
	check(fx.patches.size()<=Wash.PATCH_LIMIT and fx.drops.size()<=fx.capacity,"Live impact pools exceeded the draw budget.")
	sim.bow_impact=Vector2.ZERO
	steps(fx,sim,300)
	check(fx.patches.is_empty() and fx.drops.is_empty() and fx.multimesh.visible_instance_count==0,"Still water retained foam or airborne water after five seconds.")
	sim.bow_impact=Vector2.ONE
	steps(fx,sim,11)
	check(fx.patches.size()==2,"Two genuine simultaneous entries must reach both sides.")
	sim.held=true
	steps(fx,sim,60)
	check(fx.patches.is_empty() and fx.drops.is_empty() and fx.last_patch_count==0,"The moored or held boat kept emitting under load.")
	sim.held=false
	steps(fx,sim,6)
	check(fx.patches.is_empty(),"Resuming a passage produced a first-frame splash.")
	steps(fx,sim,30)
	sim.water_position+=Vector2(880.,-1400.)
	steps(fx,sim,1)
	check(fx.patches.is_empty() and fx.drops.is_empty(),"An origin discontinuity dragged spray or foam across the sea.")
	steps(fx,sim,40)
	sim.flat_ring=true
	steps(fx,sim,1)
	check(fx.patches.is_empty() and fx.drops.is_empty(),"The story's glassy water retained old spray.")
	sim.flat_ring=false
	steps(fx,sim,45)
	steps(fx,sim,1,true)
	check(fx.patches.is_empty() and fx.drops.is_empty(),"An overnight relocation retained the previous water's effects.")
	fx.reset()
	var legs:=Sailing.new()
	legs.swell_height=2.35
	legs.swell_from=280.
	legs.target_wind=24.
	legs.wind_from=289.
	legs.heading=237.
	legs.course=237.
	legs.sheet=.11
	legs.seed_weather()
	var counts:=Vector2i.ZERO
	var max_drops:=0
	for i in 5400:
		legs.tick(DT)
		var pose:=Transform3D(legs.hull_basis(),Vector3.UP*legs.heave)
		fx.tick(DT,legs,pose,0.,false)
		max_drops=maxi(max_drops,fx.drops.size())
		for p in fx.patches:
			if p.age==0.:
				var right:=Vector2(pose.basis.x.x,pose.basis.x.z)
				if p.outward.dot(right)>0.:counts.y+=1
				else:counts.x+=1
	check(counts.x>=3 and counts.y>=3 and max_drops>=8,"Sailing into rough seas should produce repeated visible contacts on both bows.")
	check(max_drops<=fx.capacity,"Offshore spray exceeded the instance cap.")
	print("Bow impact checks ",checks,", failures ",failures,"; 90 offshore seconds produced ",counts," port/starboard foam patches, peak ",max_drops," airborne clusters.")
	fx.free()
	quit(failures)
