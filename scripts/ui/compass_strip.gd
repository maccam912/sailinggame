extends Control
## One compact on-screen instrument. The fixed bow, wind barb, and rotating north share a bearing scale.
const S=preload("res://scripts/ui/print.gd")
var heading:=180.
var wind_from:=250.
var speed:=0.
var wind:=0.
var vane:=false
var is_clock:=false
var clock_text:="06:00"
var day:=1

func _draw() -> void:
	var w:=size.x
	var h:=size.y
	draw_colored_polygon(PackedVector2Array([Vector2(7,0),Vector2(w,0),Vector2(w-8,h),Vector2(0,h)]),Color("#0b111cce"))
	if is_clock:
		draw_line(Vector2(8,1),Vector2(w-2,1),Color("#cdd5cd96"),1)
		draw_texture_rect(S.icon_texture("calendar"),Rect2(10,9,21,21),false,S.IVORY)
		draw_string(S.OSD,Vector2(36,30),"%02d" % day,HORIZONTAL_ALIGNMENT_LEFT,-1,31,S.IVORY)
		draw_line(Vector2(69,8),Vector2(65,31),Color("#879ca6"),1)
		draw_texture_rect(S.icon_texture("clock"),Rect2(76,10,18,18),false,S.CYAN)
		draw_string(S.OSD,Vector2(99,30),clock_text,HORIZONTAL_ALIGNMENT_LEFT,-1,31,S.IVORY)
		return
	var c:=Vector2(42,h*.5)
	var r:=28.
	draw_arc(c,r,0,TAU,64,Color("#a3b3af"),1.2,true)
	for i in 24:
		var angle:=deg_to_rad(i*15.-heading)-PI*.5
		var spoke:=Vector2.from_angle(angle)
		draw_line(c+spoke*(r-(5.0 if i%6==0 else 2.3)),c+spoke*r,S.IVORY,1.3,true)
	var north:=Vector2.UP.rotated(deg_to_rad(-heading))
	draw_circle(c+north*(r-9),2.3,S.IVORY,true,-1,true)
	var incoming:=Vector2.UP.rotated(deg_to_rad(wind_from-heading))
	var perp:=incoming.orthogonal()
	var tip:=c+incoming*(r+4)
	draw_colored_polygon(PackedVector2Array([tip-incoming*10,tip+perp*4,tip-perp*4]),S.CYAN)
	draw_colored_polygon(PackedVector2Array([c+Vector2(0,-13),c+Vector2(-6.7,10),c+Vector2(0,7),c+Vector2(6.7,10)]),S.IVORY)
	draw_string(S.OSD,Vector2(83,34),"%.1f"%speed,HORIZONTAL_ALIGNMENT_LEFT,-1,39,S.IVORY)
	var after:=82.+S.OSD.get_string_size("%.1f"%speed,HORIZONTAL_ALIGNMENT_LEFT,-1,39).x
	draw_string(S.HEAD,Vector2(after+5,32),"kn",HORIZONTAL_ALIGNMENT_LEFT,-1,18,S.IVORY)
	draw_string(S.HEAD,Vector2(83,57),"%03d°"%posmod(roundi(heading),360),HORIZONTAL_ALIGNMENT_LEFT,-1,20,S.IVORY)
	draw_texture_rect(S.icon_texture("wind"),Rect2(132,40,19,19),false,S.CYAN)
	draw_string(S.HEAD,Vector2(154,57),str(roundi(wind)),HORIZONTAL_ALIGNMENT_LEFT,-1,20,S.CYAN)
	if vane:
		draw_texture_rect(S.icon_texture("vane"),Rect2(w-27,9,18,18),false,S.CYAN)
