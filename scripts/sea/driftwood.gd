extends SurfaceTool
## An uprooted tree carried out to sea. Each station gives the centre and radius in metres.

const WOOD := preload("res://assets/textures/driftwood.webp")
const BARK := preload("res://shaders/sea/driftwood.gdshader")

var vertex_count := 0

func build() -> MeshInstance3D:
	begin(Mesh.PRIMITIVE_TRIANGLES)
	_limb([
		Vector4(-2.12,.02,.07,.51), Vector4(-1.86,.06,.04,.40),
		Vector4(-1.43,.03,-.04,.33), Vector4(-.78,.0,-.10,.28),
		Vector4(-.12,.01,-.10,.246), Vector4(.53,.06,-.02,.20),
		Vector4(1.16,.08,.12,.178), Vector4(1.82,.06,.23,.14),
		Vector4(2.38,.10,.21,.11), Vector4(2.84,.14,.28,.076)
	], 18)
	# The flared butt and its torn roots form a ragged plate at one end.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4582
	for i in 10:
		var angle := TAU*(i+rng.randf_range(-.22,.22))/10.
		var radial := Vector3(0, sin(angle), cos(angle))
		var tangent := Vector3(0, cos(angle), -sin(angle))
		var collar := Vector3(-1.69,.04,.06) + radial*.15
		var elbow := Vector3(-2.13,.04,.06) + radial*rng.randf_range(.34,.54)
		var knuckle := elbow + radial*rng.randf_range(.18,.37) + Vector3.LEFT*.12 + tangent*rng.randf_range(-.13,.13)
		var tip := knuckle + radial*rng.randf_range(.15,.4) + Vector3.LEFT*rng.randf_range(.12,.46)
		_limb([Vector4(collar.x,collar.y,collar.z,.22),
			Vector4(elbow.x,elbow.y,elbow.z,.144), Vector4(knuckle.x,knuckle.y,knuckle.z,.068),
			Vector4(tip.x,tip.y,tip.z,rng.randf_range(.012,.034))], 9)
		if i % 3 != 0:
			var fork := knuckle.lerp(tip,.34) + tangent*.17
			var end := fork + radial*.15 + Vector3.LEFT*rng.randf_range(.15,.34)
			_limb([Vector4(knuckle.x,knuckle.y,knuckle.z,.055),
				Vector4(fork.x,fork.y,fork.z,.033), Vector4(end.x,end.y,end.z,.009)], 7)
	# Limbs snapped at different heights, including a surviving fork above the water.
	_limb([Vector4(-1.02,.08,-.10,.185), Vector4(-.73,.28,-.24,.14),
		Vector4(-.37,.48,-.43,.097), Vector4(.04,.69,-.44,.066), Vector4(.22,.83,-.41,.048), Vector4(.30,.96,-.47,.032)], 12)
	_limb([Vector4(-.39,.46,-.43,.085), Vector4(-.31,.67,-.61,.057),
		Vector4(-.35,.83,-.72,.027)], 9)
	_limb([Vector4(.55,.05,-.03,.15), Vector4(.87,.11,.26,.117),
		Vector4(1.14,.28,.54,.084), Vector4(1.41,.39,.59,.061), Vector4(1.59,.45,.72,.048)], 11)
	_limb([Vector4(1.61,.09,.18,.103), Vector4(1.90,.26,.04,.073),
		Vector4(2.13,.53,-.08,.04)], 10)
	_limb([Vector4(.97,.17,.37,.075), Vector4(1.04,.24,.61,.061),
		Vector4(1.01,.28,.83,.027), Vector4(1.12,.33,1.02,.009)], 8)
	_limb([Vector4(-1.43,.02,-.15,.11), Vector4(-1.27,.13,-.43,.086),
		Vector4(-1.02,.10,-.74,.059), Vector4(-.85,.12,-.80,.031)], 10)
	var bark := ShaderMaterial.new()
	bark.shader = BARK
	bark.set_shader_parameter("wood",WOOD)
	var tree := MeshInstance3D.new()
	tree.mesh = commit()
	tree.material_override = bark
	return tree

static func _center(station: Vector4) -> Vector3:
	return Vector3(station.x, station.y, station.z)

func _limb(stations: Array[Vector4], sides: int) -> void:
	# Round the bends where a load-bearing limb grows out of the trunk.
	var rings: Array[Vector4] = []
	for i in stations.size()-1:
		var p := stations[i]
		var q := stations[i+1]
		var count := maxi(1,ceili(_center(p).distance_to(_center(q))/.16))
		for step in count:
			rings.append(p.cubic_interpolate(q,stations[maxi(0,i-1)],stations[mini(i+2,stations.size()-1)],float(step)/count))
	rings.append(stations.back())
	var grain_offset := stations[0].x*.37
	var first := vertex_count
	var across := Vector3.FORWARD
	var length_along := 0.
	var ring := PackedVector3Array()
	var base_ring := PackedVector3Array()
	var base_normal := Vector3.ZERO
	for i in rings.size():
		var at := _center(rings[i])
		var prev := _center(rings[maxi(i-1,0)])
		var next := _center(rings[mini(i+1,rings.size()-1)])
		var axis := (next-prev).normalized()
		across = across.slide(axis).normalized()
		var up := axis.cross(across)
		var radius := rings[i].w
		length_along += at.distance_to(prev)
		ring.clear()
		for j in sides+1:
			var angle := TAU*j/sides
			var twist := angle+.13*sin(at.x*1.7)
			var normal := (across*cos(angle)+up*sin(angle)).normalized()
			var radius_scale := 1.+.12*sin(3.*twist)+.057*cos(5.*twist+.8)
			var point := at+normal*radius*radius_scale
			if i==0 or i==rings.size()-1:
				point += axis*radius*(.32*sin(angle*3.+1.4)+.21*cos(angle*5.))
			ring.append(point)
			set_normal(normal)
			set_uv(Vector2(float(j)/sides,length_along))
			set_uv2(Vector2(0.,grain_offset))
			add_vertex(point)
			vertex_count += 1
			if i>0 and j>0:
				var d := first+i*(sides+1)+j
				var b := d-sides-1
				for index: int in [b-1,d-1,b, b,d-1,d]: add_index(index)
		if i==0:
			base_ring = ring.duplicate()
			base_normal = -axis
		elif i==rings.size()-1:
			# Separate cap vertices give the break a sharp lip and exposed end grain.
			_cap(base_ring, base_normal, true)
			_cap(ring, axis, false)

func _cap(ring: PackedVector3Array, axis: Vector3, start: bool) -> void:
	var first := vertex_count
	var sides := ring.size()-1
	for j in sides:
		set_normal(axis)
		var angle := TAU*j/sides
		set_uv(Vector2(cos(angle),sin(angle))*.5+.5*Vector2.ONE)
		set_uv2(Vector2.RIGHT)
		add_vertex(ring[j])
		vertex_count += 1
	for j in range(1,sides-1):
		add_index(first)
		add_index(first+(j if start else j+1))
		add_index(first+(j+1 if start else j))
