extends Node3D

const Deck := preload("res://scripts/sea/deck.gd")

var port: MeshInstance3D
var starboard: MeshInstance3D
var masthead: MeshInstance3D
var stern: MeshInstance3D

func _ready() -> void:
	var steel := Deck.material(Color("#344750"), .24)
	var bridge := Deck.material(Color("#c4c4b2"))
	var coaming := Deck.material(Color("#765c4d"))
	var glass := Deck.material(Color("#34454b"), .35)
	var hull := SurfaceTool.new()
	hull.begin(Mesh.PRIMITIVE_TRIANGLES)
	hull.set_smooth_group(-1)
	# Bow to transom, each section records lengthwise position, half-beam and sheer.
	var last := PackedVector3Array()
	for section: Vector3 in [Vector3(-39.5, .12, 4.45), Vector3(-29., 3.8, 3.85),
			Vector3(-18., 5., 3.25), Vector3(20., 5., 3.25), Vector3(34., 4.3, 3.4),
			Vector3(39.5, 2.7, 3.5)]:
		var z := section.x
		var width := section.y
		var ring := PackedVector3Array([Vector3(-width, section.z, z), Vector3(width, section.z, z),
				Vector3(width * .66, -2.4, z), Vector3(-width * .66, -2.4, z)])
		if last.is_empty():
			_quad(hull, ring[3], ring[2], ring[1], ring[0])
		else:
			for i in 4:
				var j := (i + 1) % 4
				_quad(hull, last[i], last[j], ring[j], ring[i])
		last = ring
	_quad(hull, last[0], last[1], last[2], last[3])
	hull.generate_normals()
	Deck.instance(self, hull.commit(), Vector3.ZERO, steel)
	for z in [-17., -4., 9.]:
		Deck.box(self, Vector3(0, 3.62, z), Vector3(7.4, .7, 11.4), coaming)
	Deck.box(self, Vector3(0, 5.3, 24.), Vector3(8., 4.4, 11.), bridge)
	Deck.box(self, Vector3(0, 7.7, 22.), Vector3(8.4, 1.2, 4.8), glass)
	Deck.box(self, Vector3(0, 8.47, 22.), Vector3(8.9, .35, 5.2), bridge)
	Deck.box(self, Vector3(0, 8.7, 28.), Vector3(3.2, 4.2, 3.8), coaming)
	Deck.rod(self, Vector3(0, 3., -24.), Vector3(0, 14., -24.), .26, bridge, .16)
	masthead = _light(Vector3(0, 14., -24.), Color("#fff0cb"))
	port = _light(Vector3(-4.45, 8.1, 21.), Color("#ff4f3a"))
	starboard = _light(Vector3(4.45, 8.1, 21.), Color("#48e49c"))
	stern = _light(Vector3(0, 3.9, 39.4), Color("#fff0cb"))

func _quad(hull: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex: Vector3 in [a, b, c, a, c, d]:
		hull.add_vertex(vertex)

func _light(at: Vector3, color: Color) -> MeshInstance3D:
	var lens := Deck.material(color)
	lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return Deck.oval(self, at, Vector3.ONE * .90, lens)

func show_aspect(local_observer: Vector3) -> void:
	var bearing := rad_to_deg(atan2(local_observer.x, -local_observer.z))
	masthead.visible = absf(bearing) <= 112.5
	stern.visible = not masthead.visible
	port.visible = masthead.visible and bearing <= 0.
	starboard.visible = masthead.visible and bearing >= 0.
