extends Node3D

const Deck := preload("res://scripts/sea/deck.gd")
const SeaBook := preload("res://scripts/voyage/almanac.gd")
# Local coordinates in metres, starboard and ahead of the outbound passage bearing.
const OFFSETS := [Vector2(14, 50), Vector2(-23, 120)]
const NAMES := ["Inner race mark", "Outer race mark"]
const PASS_RADIUS := 16.0
const PILOTAGE_RANGE := 350.0
var water_origin := Vector2.ZERO
var reflection_active:=false

static func anchor(index: int) -> Vector2:
	var bearing := deg_to_rad(float(SeaBook.position_at(0.).bearing))
	var offset: Vector2 = OFFSETS[index]
	return Vector2(offset.x, -offset.y).rotated(bearing)

static func from_falmouth(lat:float,lon:float) -> Vector2:
	var port:=SeaBook.position_at(0.)
	var east:=wrapf(lon-float(port.lon),-180.,180.)*cos(deg_to_rad(port.lat))
	return Vector2(east,port.lat-lat)*60.*1852.

func _ready() -> void:
	var fabric:=ShaderMaterial.new()
	fabric.shader=preload("res://shaders/sea/race_mark.gdshader")
	fabric.set_shader_parameter("canvas",Deck.CANVAS)
	for i in OFFSETS.size():
		var buoy:=Node3D.new()
		add_child(buoy)
		Deck.instance(buoy,_inflatable(i==0),Vector3.ZERO,fabric)

func _inflatable(tapered:bool) -> ArrayMesh:
	# Rounded skirt, lightly pinched welded gores, and a small folded crown.
	var crown:=.31 if tapered else .66
	var profile: Array[Vector2]=[Vector2(.30,-.68),Vector2(.64,-.39),Vector2(.81,-.20),
		Vector2(.90,.05),Vector2(.965,.30),Vector2(.99,.39),Vector2(.985,.47),
		Vector2(.955,.54),Vector2(lerpf(.955,crown,.42)+.035,1.01),Vector2(crown+.10,1.48),
		Vector2(crown+.055,1.55),Vector2(crown,1.585),Vector2(crown*.60,1.605),Vector2(0.,1.596)]
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES:=64
	for i in profile.size():
		var section:=profile[i]
		var tangent:=profile[mini(i+1,profile.size()-1)]-profile[maxi(i-1,0)]
		for j in SIDES+1:
			var u:=float(j)/SIDES
			var direction:=Vector2.from_angle(u*TAU)
			var panel:=cos(u*TAU*8.)
			var radius:=section.x*(1.-.010*panel+.006*sin(u*TAU*3.+section.y*1.6))
			# Slight angular normal change along the raised panel centers catches light across the fabric.
			var side:=-.080*sin(u*TAU*8.)
			var outward:=direction+Vector2(-direction.y,direction.x)*side
			surface.set_normal(Vector3(outward.x*tangent.y,-tangent.x,outward.y*tangent.y).normalized())
			surface.set_uv(Vector2(u,section.y))
			surface.add_vertex(Vector3(direction.x*radius,section.y,direction.y*radius))
			if i>0 and j>0:
				var high:=i*(SIDES+1)+j
				var low:=high-SIDES-1
				for index:int in [low-1,low,high-1,low,high,high-1]: surface.add_index(index)
	return surface.commit()

func follow_sea(sim, outside: bool,water:ShaderMaterial=null) -> void:
	visible = outside and sim.water_position.distance_squared_to(water_origin) < 3200.0 * 3200.0
	if not visible:
		if water and reflection_active:
			water.set_shader_parameter("race_mark_centers",Vector4(1e5,1e5,1e5,1e5))
			reflection_active=false
		return
	for i in get_child_count():
		var at := water_origin + anchor(i)
		var relative: Vector2 = at - sim.water_position
		var buoy := get_child(i) as Node3D
		buoy.position = Vector3(relative.x, sim.wave_at(at), relative.y)
		buoy.rotation.x = -atan((sim.wave_at(at + Vector2.DOWN) - sim.wave_at(at + Vector2.UP)) * .5)
		buoy.rotation.z = atan((sim.wave_at(at + Vector2.RIGHT) - sim.wave_at(at + Vector2.LEFT)) * .5)
	if water:
		var inner:=get_child(0) as Node3D
		var outer:=get_child(1) as Node3D
		var nearby:=minf(inner.position.length_squared(),outer.position.length_squared())<100.*100.
		if nearby:
			var centers:=Vector4(inner.position.x,inner.position.z,outer.position.x,outer.position.z)
			water.set_shader_parameter("race_mark_centers",centers)
			water.set_shader_parameter("race_mark_heights",Vector2(inner.position.y,outer.position.y))
		elif reflection_active:
			water.set_shader_parameter("race_mark_centers",Vector4(1e5,1e5,1e5,1e5))
		reflection_active=nearby
