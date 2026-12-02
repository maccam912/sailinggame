extends Node3D

const Deck := preload("res://scripts/sea/deck.gd")
const Sailing := preload("res://scripts/sea/sailing.gd")
const BEACON := preload("res://shaders/sea/beacon.gdshader")
const MILE := 1852.0
const PACING_DIRECTION := Vector2(.8, -.6)

var event := ""
var anchor := Vector2.ZERO
var illuminated := false
var maneuver := ""
var observing := 0.0
var start_bearing := 0.0
var followed_degrees := 0.0
var prior_course := 0.0

func _ready() -> void:
	var glow := ShaderMaterial.new()
	glow.shader = BEACON
	for i in 3:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * (2.0 if i == 0 else 1.4)
		var beacon := Deck.instance(self, quad, Vector3.ZERO, glow)
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func reset() -> void:
	event = ""
	maneuver = ""
	illuminated = false
	_update_lamps()

func set_event(id:String, lit:bool, sim:Sailing) -> void:
	if id == event and lit == illuminated: return
	event = id
	illuminated = lit
	# The first sighting is beyond the wake. Later, the waiting lights lie ahead.
	var offset := Vector2(-160., 1240.) if id == "far_light" else Vector2(-160., -1240.)
	anchor = sim.water_position + offset.rotated(deg_to_rad(sim.heading))
	_update_lamps()
	advance(0., sim)

func observe_maneuver(id:String, heading:float) -> void:
	maneuver = id
	observing = 0.
	start_bearing = deg_to_rad(heading)
	followed_degrees = 0.
	prior_course = heading
	_update_lamps()

func _update_lamps() -> void:
	visible = illuminated or not maneuver.is_empty()
	var count := 1
	var spacing := 2.7
	if event in ["pacing_lights", "waiting_lights", "held_level"]:
		count = 2
		if event != "held_level": spacing = 34.
	if event == "sky_ring" or not maneuver.is_empty():
		count = 3
		spacing = 2.7
	for i in get_child_count():
		var lamp := get_child(i) as Node3D
		lamp.visible = i < count
		lamp.position = Vector3(i * spacing, i * .27, 0.)

func advance(dt:float, sim:Sailing) -> void:
	if not visible: return
	if not maneuver.is_empty():
		observing += dt
		var orbit := start_bearing
		if maneuver == "circle":
			followed_degrees += maxf(0., wrapf(sim.heading - prior_course, -180., 180.))
			prior_course = sim.heading
			orbit += deg_to_rad(maxf(0., followed_degrees - 13.) + clampf((observing - 70.) * 2., 0., 13.))
		if observing <= (83. if maneuver == "circle" else 18.):
			position = Vector3(14., 2.2, -38.).rotated(Vector3.UP, -orbit)
			rotation.y = -orbit
			return
		maneuver = ""
		_update_lamps()
	var relative := anchor - sim.water_position
	var height := 4.0
	match event:
		"pacing_lights":
			relative = (PACING_DIRECTION * MILE).rotated(deg_to_rad(sim.heading))
		"held_level", "following_home":
			relative = Vector2(18., -55.).rotated(deg_to_rad(sim.heading))
		"sky_ring":
			relative = Vector2(0., -18.).rotated(deg_to_rad(sim.heading))
			height = 35.
	position = Vector3(relative.x, height, relative.y)
	rotation.y = -atan2(relative.x, -relative.y)

func capture(sim:Sailing) -> Dictionary:
	if not illuminated: return {}
	var relative := anchor - sim.water_position
	return {"event":event, "east":relative.x, "south":relative.y}

func restore(saved:Dictionary, sim:Sailing) -> void:
	if not illuminated or saved.get("event") != event: return
	for axis in ["east", "south"]:
		if typeof(saved.get(axis)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(saved[axis])): return
	anchor = sim.water_position + Vector2(saved.east, saved.south)
	advance(0., sim)
