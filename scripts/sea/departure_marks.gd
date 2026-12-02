extends Node3D

const Deck := preload("res://scripts/sea/deck.gd")
const SeaBook := preload("res://scripts/voyage/almanac.gd")
# Local coordinates in metres, starboard and ahead of the outbound passage bearing.
const OFFSETS := [Vector2(14, 50), Vector2(-23, 120)]
const NAMES := ["Inner race mark", "Outer race mark"]
const PASS_RADIUS := 16.0

static func anchor(index: int) -> Vector2:
	var bearing := deg_to_rad(float(SeaBook.position_at(0.).bearing))
	var offset: Vector2 = OFFSETS[index]
	return Vector2(offset.x, -offset.y).rotated(bearing)

func _ready() -> void:
	var canvas := Deck.material(Color("#edb338"), 0., .62)
	var band := Deck.material(Color("#343b38"))
	var cap := Deck.material(Color("#e9dfb9"))
	for i in OFFSETS.size():
		var buoy := Node3D.new()
		add_child(buoy)
		Deck.rod(buoy, Vector3.DOWN * .42, Vector3.UP * .36, .85, canvas, 1.00)
		Deck.rod(buoy, Vector3.UP * .36, Vector3.UP * .52, 1.00, band, .98)
		Deck.rod(buoy, Vector3.UP * .52, Vector3.UP * 1.62, .98, canvas, .37 if i == 0 else .80)
		Deck.rod(buoy, Vector3.UP * 1.62, Vector3.UP * 1.73, .37 if i == 0 else .80, cap, .31 if i == 0 else .73)

func follow_sea(sim, outside: bool) -> void:
	visible = outside
	if not visible: return
	for i in get_child_count():
		var at := anchor(i)
		var relative: Vector2 = at - sim.water_position
		var buoy := get_child(i) as Node3D
		buoy.position = Vector3(relative.x, sim.wave_at(at), relative.y)
		buoy.rotation.x = -atan((sim.wave_at(at + Vector2.DOWN) - sim.wave_at(at + Vector2.UP)) * .5)
		buoy.rotation.z = atan((sim.wave_at(at + Vector2.RIGHT) - sim.wave_at(at + Vector2.LEFT)) * .5)
