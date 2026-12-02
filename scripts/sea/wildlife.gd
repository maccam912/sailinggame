extends RefCounted

const Deck := preload("res://scripts/sea/deck.gd")
const Sailing := preload("res://scripts/sea/sailing.gd")
const ANIMALS := ["albatross", "dolphins"]

var kind := ""
var clock := 0.0
var heading := 0.0
var bird_center := Vector2.ZERO
var swimmers: Array[Node3D] = []
var positions := PackedVector2Array()
var velocities := PackedVector2Array()

func build(species: String, parent: Node3D, sim: Sailing) -> void:
	kind = species
	clock = 0.0
	heading = deg_to_rad(sim.heading)
	swimmers.clear()
	positions.clear()
	velocities.clear()
	if species == "albatross":
		bird_center = sim.water_position + Vector2(-8, -9).rotated(heading)
		var bone := Deck.material(Color("#d2d2c3"))
		var dark := Deck.material(Color("#4b5359"))
		Deck.oval(parent, Vector3.ZERO, Vector3(.25,.22,.72), bone)
		Deck.oval(parent, Vector3(0,.04,-.32), Vector3(.17,.16,.24), bone)
		Deck.rod(parent, Vector3(0,.04,-.42), Vector3(0,.035,-.56), .035, bone, .012)
		for side in [-1, 1]:
			var wing := Deck.oval(parent, Vector3(side*.62,.02,.03), Vector3(1.25,.085,.34), bone)
			wing.rotation.z = side*.095
			var tip := Deck.oval(parent, Vector3(side*1.22,.045,.17), Vector3(.65,.044,.165), dark)
			tip.rotation.y = -side*.37
	else:
		var skin := Deck.material(Color.WHITE, .02, .34)
		skin.vertex_color_use_as_albedo = true
		var body_mesh := _dolphin_body()
		var fins := Deck.material(Color("#445c63"), .03, .4)
		fins.cull_mode = BaseMaterial3D.CULL_DISABLED
		for i in 2:
			var body := Node3D.new()
			parent.add_child(body)
			Deck.instance(body, body_mesh, Vector3.ZERO, skin)
			Deck.triangle(body, PackedVector3Array([Vector3(0,.17,-.18), Vector3(0,.50,.18), Vector3(0,.18,.10)]), fins)
			Deck.triangle(body, PackedVector3Array([Vector3(0,.17,-.18), Vector3(0,.18,.10), Vector3(0,.11,.42)]), fins)
			for side in [-1,1]:
				Deck.triangle(body, PackedVector3Array([Vector3(0,-.05,.71), Vector3(.44*side,-.06,.92), Vector3(.29*side,-.05,.98)]), fins)
				Deck.triangle(body, PackedVector3Array([Vector3(0,-.05,.71), Vector3(.29*side,-.05,.98), Vector3(0,-.05,.93)]), fins)
				Deck.triangle(body, PackedVector3Array([Vector3(.17*side,-.075,-.50), Vector3(.41*side,-.13,-.26), Vector3(.16*side,-.10,-.27)]), fins)
			swimmers.append(body)
			positions.append(sim.water_position + _bow_offset(i, sim))
			velocities.append(Vector2.UP.rotated(heading) * maxf(2.2, sim.speed))

# Longitudinal body sections join the beak, melon, back and tail stock in one skin.
static func _dolphin_body() -> ArrayMesh:
	var rings := [Vector4(-1.13, -.025, .017, .018), Vector4(-1.05, -.02, .065, .045),
		Vector4(-.89, -.026, .078, .055), Vector4(-.82, .018, .15, .12),
		Vector4(-.67, .025, .205, .176), Vector4(-.39, .025, .23, .205),
		Vector4(-.07, .016, .235, .225), Vector4(.22, .004, .192, .199),
		Vector4(.49, -.018, .123, .144), Vector4(.69, -.042, .075, .098),
		Vector4(.82, -.05, .057, .055), Vector4(.93, -.05, .018, .025)]
	var sides := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings.size():
		var ring: Vector4 = rings[i]
		var tangent: Vector4 = rings[mini(i+1,rings.size()-1)] - rings[maxi(i-1,0)]
		for j in sides:
			var angle := TAU*j/sides
			var c := cos(angle)
			var h := sin(angle)
			var along := Vector3(tangent.z*c, tangent.y + tangent.w*h, tangent.x)
			var around := Vector3(-ring.z*h, ring.w*c, 0)
			st.set_normal(around.cross(along).normalized())
			var tone := Color("#b5bfba").lerp(Color("#4c646a"), smoothstep(-.8,.15,h))
			st.set_color(tone.lerp(Color("#344c54"), smoothstep(.15,.92,h)))
			st.add_vertex(Vector3(c*ring.z, ring.y + h*ring.w, ring.x))
			if i > 0:
				var next := (j+1)%sides
				var back := i*sides
				var front := back-sides
				for k: int in [front+j,back+j,front+next, front+next,back+j,back+next]: st.add_index(k)
	return st.commit()

func advance(dt: float, parent: Node3D, sim: Sailing) -> void:
	clock += dt
	if kind == "albatross":
		bird_center += _glide_track() * dt
		# A broad climbing turn and a low pass carried down the bird's own track.
		var phase := fposmod(clock * .36, TAU)
		var arc := Vector2(23. * sin(phase), 19. * (cos(phase) - 1.)).rotated(heading)
		var at := bird_center + arc
		var relative := at - sim.water_position
		var tangent := Vector2(23. * cos(phase), -19. * sin(phase)).rotated(heading) * .36 + _glide_track()
		parent.position = Vector3(relative.x, maxf(sim.wave_at(at) + 1.5, 5.1 - 2.4*cos(phase)), relative.y)
		parent.rotation = Vector3(.10*sin(phase), -atan2(tangent.x, -tangent.y), .32 + .25*sin(phase))
	else:
		parent.position = Vector3.ZERO
		for i in swimmers.size():
			var forward := Vector2.UP.rotated(deg_to_rad(sim.heading))
			var right := Vector2(-forward.y, forward.x)
			var bow := sim.water_position + _bow_offset(i, sim)
			var to_bow := bow - positions[i]
			var desired := forward * sim.speed + right * sim.leeway + to_bow * 1.25
			if sim.speed < .75 or to_bow.length_squared() > 32.*32.:
				# Without a bow wave to ride the pair continue on their own courses.
				var spread := -.43 if i == 0 else .33
				desired = Vector2.UP.rotated(heading + spread) * (2.5 + .18*i)
			velocities[i] = velocities[i].move_toward(desired.limit_length(6.), 2.8*dt)
			positions[i] += velocities[i]*dt
			var offset := positions[i] - sim.water_position
			var stroke := clock*1.68 + 2.25*i
			var surface := sim.wave_at(positions[i])
			var swimmer := swimmers[i]
			swimmer.position = Vector3(offset.x, surface - .35 + .37*sin(stroke), offset.y)
			swimmer.rotation = Vector3(.17*cos(stroke), -atan2(velocities[i].x, -velocities[i].y), .07*sin(stroke*.5))

func _glide_track() -> Vector2:
	return Vector2.UP.rotated(heading - .12) * 1.65

func _bow_offset(i: int, sim: Sailing) -> Vector2:
	var lateral := (-1.65 if i == 0 else 1.45) + sin(clock*.72 + i)*.35
	var along := -4.65*sim.length_scale - .7*sin(clock*.41 + i*2.)
	return Vector2(lateral, along).rotated(deg_to_rad(sim.heading))

func passage_jump(seconds: float, origin_shift: Vector2) -> void:
	clock += seconds
	if kind == "albatross":
		bird_center += _glide_track()*seconds - origin_shift
	else:
		for i in positions.size():
			positions[i] += velocities[i]*seconds - origin_shift

func snapshot(sim: Sailing) -> Dictionary:
	var saved := {"kind":kind, "age":clock, "heading_rad":heading}
	if kind == "albatross":
		var center := bird_center - sim.water_position
		saved.east = center.x
		saved.south = center.y
	else:
		var pod := []
		for i in positions.size():
			var offset := positions[i] - sim.water_position
			pod.append([offset.x, offset.y, velocities[i].x, velocities[i].y])
		saved.pod = pod
	return saved

func restore(saved: Dictionary, parent: Node3D, sim: Sailing) -> void:
	if saved.get("kind", "") != kind or not _number(saved.get("age")) or not _number(saved.get("heading_rad")): return
	if kind == "albatross":
		if not _number(saved.get("east")) or not _number(saved.get("south")): return
		bird_center = sim.water_position + Vector2(saved.east, saved.south)
	else:
		var pod = saved.get("pod")
		if not pod is Array or pod.size() != swimmers.size(): return
		for entry in pod:
			if not entry is Array or entry.size() != 4 or not entry.all(_number): return
		for i in swimmers.size():
			positions[i] = sim.water_position + Vector2(pod[i][0], pod[i][1])
			velocities[i] = Vector2(pod[i][2], pod[i][3])
	heading = saved.heading_rad
	clock = saved.age
	advance(0., parent, sim)

static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value))
