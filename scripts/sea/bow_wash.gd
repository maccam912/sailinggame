extends MultiMeshInstance3D

const Sailing := preload("res://scripts/sea/sailing.gd")
const SPRAY := preload("res://shaders/sea/spray.gdshader")
const PATCH_LIMIT := 8
const PATCH_LIFE := 4.2
const PEAK_WINDOW := .085

class FoamPatch:
	var center:Vector2
	var outward:Vector2
	var strength:float
	var age:=0.

class Drop:
	var position:Vector3
	var velocity:Vector3
	var waterline:float
	var width:float
	var length:float
	var seed:float
	var life:float
	var age:=0.

var patches:Array[FoamPatch]=[]
var drops:Array[Drop]=[]
var water:ShaderMaterial
var spray:=ShaderMaterial.new()
var rng:=RandomNumberGenerator.new()
var patch_data:=PackedVector4Array()
var patch_axes:=PackedVector2Array()
var peaks:=Vector2.ZERO
var gates:=Vector2.ZERO
var peak_spots:=[Vector3.ZERO,Vector3.ZERO]
var prior_origin:=Vector2.ZERO
var anchored:=false
var warmup:=.35
var last_patch_count:=-1
var capacity:=80

func setup(water_material:ShaderMaterial)->void:
	water=water_material
	name="Bow wash"
	rng.seed=19980718
	capacity=48 if OS.has_feature("mobile") else 80
	var beads:=QuadMesh.new()
	beads.size=Vector2.ONE
	spray.shader=SPRAY
	spray.set_shader_parameter("spray_atlas",preload("res://assets/textures/bow_spray.webp"))
	beads.material=spray
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	multimesh.mesh=beads
	multimesh.instance_count=capacity
	multimesh.visible_instance_count=0
	custom_aabb=AABB(Vector3(-32.,-12.,-32.),Vector3(64.,28.,64.))
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch_data.resize(PATCH_LIMIT)
	patch_axes.resize(PATCH_LIMIT)
	reset()

func reset()->void:
	drops.clear()
	patches.clear()
	peaks=Vector2.ZERO
	gates=Vector2.ZERO
	warmup=.35
	anchored=false
	if multimesh:multimesh.visible_instance_count=0
	if water:water.set_shader_parameter("impact_count",0)
	last_patch_count=0

func tick(dt:float,sim:Sailing,pose:Transform3D,night:float,muted:bool)->void:
	var origin:=sim.water_position
	if muted or sim.held or sim.flat_ring:
		if anchored:reset()
		return
	if anchored and origin.distance_squared_to(prior_origin)>25.*25.:reset()
	anchored=true
	prior_origin=origin
	warmup=maxf(0.,warmup-dt)
	for i in range(patches.size()-1,-1,-1):
		patches[i].age+=dt
		if patches[i].age>=PATCH_LIFE:patches.remove_at(i)
	var bearing:=deg_to_rad(sim.wind_from)
	var air:=Vector3(-sin(bearing),0,cos(bearing))*sim.wind_kn*.5144
	for i in range(drops.size()-1,-1,-1):
		var d:=drops[i]
		d.age+=dt
		d.velocity+=(air*.22-d.velocity*.30+Vector3.DOWN*9.81)*dt
		d.position+=d.velocity*dt
		if d.age>d.life or (d.age>.2 and d.velocity.y<0. and d.position.y<d.waterline-.24):
			drops.remove_at(i)
	if warmup==0.:
		# A drifting bow can take green water too. While nearly stationary only
		# energetic entries throw spray, so gentle bobbing stays quiet.
		var threshold:=lerpf(.23,.035,smoothstep(.12,1.2,absf(sim.speed)))
		for side in 2:
			var strength:=sim.bow_impact[side]
			if gates[side]<=0. or peaks[side]>0.:
				if strength>threshold and strength>peaks[side]:
					if peaks[side]==0.:gates[side]=PEAK_WINDOW
					peaks[side]=strength
					var point:=sim.bow_contact_port if side==0 else sim.bow_contact_starboard
					peak_spots[side]=pose*point+Vector3(origin.x,0,origin.y)
			gates[side]-=dt
			if gates[side]<=0. and peaks[side]>0.:
				_emit(peak_spots[side],pose.basis,side,peaks[side],sim.speed)
				peaks[side]=0.
				gates[side]=.48
	_upload(origin,night)

func _emit(point:Vector3,basis:Basis,side:int,strength:float,boat_speed:float)->void:
	var right:=Vector3(basis.x.x,0,basis.x.z).normalized()
	var outward:=right*(-1. if side==0 else 1.)
	var ahead:=Vector3(-basis.z.x,0,-basis.z.z).normalized()
	var hit:=FoamPatch.new()
	hit.center=Vector2(point.x,point.z)
	hit.outward=Vector2(outward.x,outward.z)
	hit.strength=sqrt(strength)
	if patches.size()>=PATCH_LIMIT:patches.pop_front()
	patches.append(hit)
	# Small entries break along the waterline. A harder entry throws a sheet, then beads.
	var count:=3+roundi(17.*hit.strength)
	for i in mini(count,capacity-drops.size()):
		var d:=Drop.new()
		var fan:=rng.randf()
		var force:=hit.strength*rng.randf_range(.75,1.18)
		d.position=point+outward*(.10+.33*fan)+ahead*rng.randf_range(-.38,.35)
		d.position.y+=.06
		d.waterline=point.y
		d.velocity=outward*((1.1+3.6*force)*lerpf(.65,1.2,fan))+ahead*(boat_speed*.48+rng.randf_range(-1.3,.95))
		d.velocity.y=(1.2+4.8*force)*lerpf(1.04,.74,fan)*rng.randf_range(.80,1.16)
		d.age=0.
		d.life=rng.randf_range(.86,1.16)*(.51+.98*hit.strength)
		d.width=rng.randf_range(.25,.64)*(.45+.83*hit.strength)
		d.length=rng.randf_range(.31,.76)*(.52+.83*hit.strength)
		d.seed=rng.randf()
		drops.append(d)

func _upload(origin:Vector2,night:float)->void:
	if patches.size()!=last_patch_count:
		last_patch_count=patches.size()
		water.set_shader_parameter("impact_count",last_patch_count)
	if not patches.is_empty():
		for i in patches.size():
			var p:=patches[i]
			var at:=p.center-origin
			patch_data[i]=Vector4(at.x,at.y,p.age,p.strength)
			patch_axes[i]=p.outward
		water.set_shader_parameter("impact_patches",patch_data)
		water.set_shader_parameter("impact_axes",patch_axes)
	multimesh.visible_instance_count=drops.size()
	if drops.is_empty():return
	spray.set_shader_parameter("night",night)
	for i in drops.size():
		var d:=drops[i]
		var offset:=d.position-Vector3(origin.x,0,origin.y)
		# The shader projects the velocity direction into the camera plane.
		var along:=d.velocity.normalized()
		var orientation:=Basis(Vector3.RIGHT*d.width,Vector3.UP*d.length,along)
		multimesh.set_instance_transform(i,Transform3D(orientation,offset))
		multimesh.set_instance_custom_data(i,Color(d.seed,d.age/d.life,minf(1.,d.velocity.length()/7.),1.))
