extends SceneTree

const Sailing := preload("res://scripts/sea/sailing.gd")
const CUTTER := preload("res://assets/models/meridian.glb")
const SLOOP := preload("res://assets/models/petrel.glb")

func _initialize() -> void:
	call_deferred("run")

func check_paint(boat: String, scene: PackedScene, stripe: String) -> bool:
	var sim := Sailing.new()
	sim.fit_hull(boat)
	var shell := scene.instantiate() as Node3D
	root.add_child(shell)
	var coverage := {}
	var bottom_paint_top := -INF
	for child in shell.find_children("*", "MeshInstance3D", true, false):
		var hull_mesh := child as MeshInstance3D
		var into_hull := shell.global_transform.affine_inverse() * hull_mesh.global_transform
		for surface in hull_mesh.mesh.get_surface_count():
			var paint := hull_mesh.get_active_material(surface)
			if paint.resource_name not in [stripe, "Antifoul"]:
				continue
			var vertices: PackedVector3Array = hull_mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				var point := into_hull * vertex
				var above_water := point.y - sim.load_waterline
				if paint.resource_name == "Antifoul":
					if absf(point.z) < 2.5 and absf(point.x) > .5:
						bottom_paint_top = maxf(bottom_paint_top, above_water)
					continue
				var edge := 0 if absf(above_water-.006) < .002 else 1
				if edge == 1 and absf(above_water-.052) >= .002:
					continue
				var station := -1 if point.z < -3.8 else (1 if point.z > 3.8 else 0)
				coverage[Vector3i(int(signf(point.x)), station, edge)] = true
	shell.free()
	for side in [-1, 1]:
		for station in [-1, 0, 1]:
			for edge in [0, 1]:
				if not coverage.has(Vector3i(side, station, edge)):
					push_error("%s boot stripe misses its loaded waterline on the imported hull." % boat)
					return false
	if absf(bottom_paint_top-.006) > .002:
		push_error("%s bottom paint should finish at the lower edge of the boot stripe." % boat)
		return false
	print("%s hull paint meets the %.3f m load plane at bow, waist and stern." % [boat,sim.load_waterline])
	return true

func run() -> void:
	var cutter_ok := check_paint("Meridian", CUTTER, "Racing stripe")
	var sloop_ok := check_paint("Pétrel", SLOOP, "Cove gold")
	quit(0 if cutter_ok and sloop_ok else 1)
