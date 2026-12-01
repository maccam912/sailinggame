extends Control

signal pencil_moved(point: Vector2)
signal inspected(words: String)

const S = preload("res://scripts/ui/print.gd")
const INK := Color("#3f5659")
const LAND := Color("#c2bfa5")
const SEA := Color("#e7e2c9")
const GRID := Color("#b0b6a4")
const TRACK := Color("#78553e")
const Coastline = preload("res://scripts/ui/coastlines.gd")
var data: Dictionary = {}
var zoom := 1.0
var center_geo := Vector2(13.0,3.0)
var dragging := false
var pencil_mode := false
var point_set := false
var pencil_at := Vector2.ZERO
var press_at := Vector2.ZERO
var through_day := 0
var selected: Dictionary={}

func configure(state: Dictionary) -> void:
	data = state
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	queue_redraw()

func magnify() -> void:
	if zoom > 1.5:
		zoom = 1.0
		center_geo = Vector2(13,3)
	else:
		zoom = 5.0
		var path: Array = data.get("track",[])
		if not path.is_empty():
			var p: Dictionary = path.back()
			center_geo = Vector2(p.get("lon",-5.05),p.get("lat",50.15))
	queue_redraw()

func set_date(day: int) -> void:
	through_day=day
	selected.clear()
	queue_redraw()

func _available(day: int) -> bool:
	return through_day==0 or day<=through_day

func _inspect(at: Vector2) -> void:
	var nearest:=23.0
	selected={}
	var source:=""
	for group in ["track","kit_track","marks"]:
		for entry in data.get(group,[]):
			if not entry.has("lon") or not _available(int(entry.get("day",0))): continue
			var distance:=_pos(entry.lon,entry.lat).distance_to(at)
			if distance<=nearest:
				nearest=distance
				selected=entry.duplicate(false)
				source="Meridian" if group=="kit_track" else str(data.get("boat","Meridian"))
	if selected.is_empty(): return
	var name_text: String=str(selected.get("title",source+" · "+str(selected.get("kind","fix")).capitalize()))
	var extra: String=str(selected.get("text",""))
	inspected.emit("Day %02d   ·   %s%s" % [int(selected.get("day",1)),name_text,"   /   "+extra if extra!="" else ""])
	queue_redraw()

func set_working_area(longitude: float, latitude: float) -> void:
	pencil_mode=true
	zoom=14.0
	center_geo=Vector2(roundf(longitude/2.0)*2.0, roundf(latitude/2.0)*2.0)
	point_set=false
	queue_redraw()

func _set_pencil(at: Vector2) -> void:
	pencil_at=center_geo+(at-size*0.5)*Vector2(1,-1)/_scale()
	point_set=true
	pencil_moved.emit(pencil_at)
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = e.pressed
		if dragging: press_at=e.position
		if dragging and pencil_mode: _set_pencil(e.position)
		elif not dragging and not pencil_mode and press_at.distance_to(e.position)<7: _inspect(e.position)
		accept_event()
	elif e is InputEventMouseMotion and dragging:
		if pencil_mode:
			_set_pencil(e.position)
			accept_event()
			return
		center_geo += Vector2(-e.relative.x, e.relative.y) / _scale()
		center_geo.x = clampf(center_geo.x,-65,110)
		center_geo.y = clampf(center_geo.y,-55,58)
		queue_redraw()
		accept_event()

func _scale() -> float:
	return minf(size.x/165.0,size.y/120.0)*zoom

func _pos(lon: float, lat: float) -> Vector2:
	return size*0.5 + Vector2(lon-center_geo.x,center_geo.y-lat)*_scale()

func _text(where: Vector2, s: String, px := 13, color := INK, font: Font=S.MONO) -> void:
	draw_string(font, where, s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),SEA)
	for polygon in Coastline.RINGS:
		var pts := PackedVector2Array()
		for point in polygon:
			pts.append(_pos(point[0],point[1]))
		if Geometry2D.triangulate_polygon(pts).size()>0:
			draw_colored_polygon(pts,LAND)
		pts.append(pts[0])
		draw_polyline(pts,INK,1.2,true)
	var grid := 20 if zoom < 2.0 else (1 if pencil_mode else 5)
	for degree in range(-180,181,grid):
		var x := _pos(degree,0).x
		draw_line(Vector2(x,0),Vector2(x,size.y),GRID,1)
		if x>4 and x<size.x-32:
			_text(Vector2(x+3,size.y-7),"%d°%s" % [absi(degree),"W" if degree<0 else "E"],11)
	for degree in range(-80,81,grid):
		var y := _pos(0,degree).y
		draw_line(Vector2(0,y),Vector2(size.x,y),GRID,1)
		if y>18 and y<size.y-8:
			_text(Vector2(5,y-3),"%d°%s" % [absi(degree),"S" if degree<0 else "N"],11)
	if zoom < 2.0:
		_text(_pos(-46,28),"N. ATLANTIC",18,INK,S.SERIF)
		_text(_pos(-36,-24),"S. ATLANTIC",18,INK,S.SERIF)
		_text(_pos(60,-17),"INDIAN OCEAN",18,INK,S.SERIF)
		_text(_pos(10,12),"AFRICA",14)
		_text(_pos(-61,-14),"BRAZIL",13)
	for site in [[-5.06,50.15,"Falmouth"],[18.50,-34.35,"Cape of Good Hope"]]:
		var pt := _pos(site[0],site[1])
		draw_circle(pt,3,INK)
		_text(pt+Vector2(7,-3),site[2],17,INK,S.PENCIL)
	for mark in data.get("marks",[]):
		if not mark is Dictionary or not mark.has("lon") or not mark.has("lat") or not _available(int(mark.get("day",0))): continue
		var p := _pos(mark.lon,mark.lat)
		var is_beacon:bool=mark.get("kind","")=="beacon"
		var tint:=Color("#728a8588") if is_beacon else Color("#9c6d42")
		var radius:=2.0 if is_beacon else 4.0
		draw_line(p-Vector2(radius,radius),p+Vector2(radius,radius),tint,1)
		draw_line(p+Vector2(-radius,radius),p+Vector2(radius,-radius),tint,1)
	if not data.get("kit_track",[]).is_empty():
		_track(data.kit_track,Color("#27677c"),true)
	_track(data.get("track",[]),TRACK,false)
	if not selected.is_empty():
		draw_arc(_pos(selected.lon,selected.lat),8,0,TAU,30,TRACK,2,true)
	if data.get("gps",false) and data.has("lon"):
		draw_arc(_pos(data.lon,data.lat),8,0,TAU,24,INK,1.5,true)
	if point_set:
		var pen := _pos(pencil_at.x,pencil_at.y)
		draw_arc(pen,6,0,TAU,28,TRACK,1.5,true)
		draw_line(pen-Vector2(13,0),pen+Vector2(13,0),TRACK,1.5,true)
		draw_line(pen-Vector2(0,13),pen+Vector2(0,13),TRACK,1.5,true)
	var c := Vector2(size.x-38,41)
	draw_line(c+Vector2(0,13),c-Vector2(0,11),INK,1.2)
	draw_colored_polygon(PackedVector2Array([c-Vector2(0,16),c+Vector2(-4,4),c,c+Vector2(4,4)]),INK)
	_text(c+Vector2(-4,-19),"N",12)

func _track(entries: Array, color: Color, dashed: bool) -> void:
	var prev := Vector2.ZERO
	var first := true
	for entry in entries:
		if not entry is Dictionary or not entry.has("lon") or not entry.has("lat") or not _available(int(entry.get("day",0))):
			continue
		var p := _pos(entry.lon,entry.lat)
		if not first and p.distance_to(prev)>0.05:
			if dashed:
				draw_dashed_line(prev,p,color,2,5)
			else:
				draw_line(prev,p,color,1.8,true)
		draw_circle(p,1.6,color,true,-1,true)
		prev = p
		first = false
	if not first:
		draw_arc(prev,5,0,TAU,24,color,1.5,true)
