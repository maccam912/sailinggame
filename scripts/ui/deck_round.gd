extends VBoxContainer

signal adjusted

const S = preload("res://scripts/ui/print.gd")
const CHECKS := [
	["gland","Bilge pump","drains","Drag the handle down and back up three times to clear the water around the shaft seal.",["Pump handle"]],
	["halyard","Mast and halyard","mast","Drag the sail-hoisting line through the guide until the marked section sits inside it.",["Feed line"]],
	["headstay","Bow shackle","bow","Slide the pin left into the shackle, then swing the keeper down across it.",["Shackle pin","Pin keeper"]]
]

var part:=0
var travel:=0.
var keeper:=0.
var strokes:=0
var pump_loaded:=false
var drawing:Control
var indicator:Label
var travel_slider:HSlider
var keeper_slider:HSlider
var dragging:=false
var dragging_keeper:=false

func setup(index:int)->void:
	part=index
	travel=.24 if part==1 else 0.
	var check:Array=CHECKS[part]
	S.label(self,check[3],19,S.IVORY,S.BODY,true)
	drawing=Control.new()
	drawing.custom_minimum_size=Vector2(0,112)
	drawing.mouse_default_cursor_shape=Control.CURSOR_DRAG
	add_child(drawing)
	drawing.draw.connect(_draw_fitting)
	drawing.gui_input.connect(_handle_fitting)
	travel_slider=_slider(check[4][0],travel,_set_travel)
	if part==2:
		keeper_slider=_slider(check[4][1],0.,_set_keeper)
		keeper_slider.editable=false
	indicator=S.label(self,"",18,S.CYAN,S.OSD)
	_refresh()

func quality()->float:
	match part:
		0: return strokes/3.
		1: return 1.-smoothstep(.075,.36,absf(travel-.66))
		2: return smoothstep(.58,.96,travel)*lerpf(.31,1.,smoothstep(.25,.88,keeper))
	return 0.

func _slider(words:String,initial:float,change:Callable)->HSlider:
	var row:=S.row(self,12)
	var title:=S.label(row,words,18,S.IVORY,S.HEAD)
	title.custom_minimum_size.x=118.
	var slider:=HSlider.new()
	slider.max_value=1.
	slider.step=.01
	slider.value=initial
	slider.scrollable=false
	slider.accessibility_name=words
	slider.custom_minimum_size=Vector2(0,44)
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var track:=S.box(Color("#3a5260"),Color("#5f7981"),1,2)
	track.content_margin_top=4.
	track.content_margin_bottom=4.
	slider.add_theme_stylebox_override("slider",track)
	slider.add_theme_stylebox_override("grabber_area",S.box(S.AMBER,Color.TRANSPARENT,0,2))
	slider.add_theme_stylebox_override("grabber_area_highlight",S.box(S.CYAN,Color.TRANSPARENT,0,2))
	row.add_child(slider)
	slider.value_changed.connect(change)
	return slider

func _set_travel(value:float)->void:
	travel=value
	if part==0:
		if value>=.88: pump_loaded=true
		elif value<=.12 and pump_loaded:
			pump_loaded=false
			strokes=mini(3,strokes+1)
	if part==2:
		keeper_slider.editable=value>=.88
		if not keeper_slider.editable:
			keeper=0.
			keeper_slider.set_value_no_signal(0.)
	_refresh()
	adjusted.emit()

func _set_keeper(value:float)->void:
	keeper=value
	_refresh()
	adjusted.emit()

func _handle_fitting(event:InputEvent)->void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		dragging=event.pressed
		var center:=drawing.size.x*.5
		dragging_keeper=part==2 and keeper_slider.editable and event.position.x>center+18. and event.position.y<58.
		drawing.accept_event()
	elif event is InputEventMouseMotion and dragging:
		match part:
			0: travel_slider.value+=event.relative.y/65.
			1: travel_slider.value+=event.relative.x/(drawing.size.x*.62)
			2:
				if dragging_keeper: keeper_slider.value+=event.relative.y/55.
				else: travel_slider.value-=event.relative.x/70.
		drawing.accept_event()

func _refresh()->void:
	match part:
		0: indicator.text="BILGE CLEAR" if strokes==3 else ("RETURN THE HANDLE" if pump_loaded else "STROKES   %d / 3"%strokes)
		1: indicator.text="SOUND LINE IN GUIDE" if quality()>.92 else ("FEED LESS LINE" if travel>.66 else "FEED MORE LINE")
		2: indicator.text="PIN SECURED" if quality()>.93 else ("CLOSE THE KEEPER" if keeper_slider.editable else "SEAT THE PIN")
	drawing.queue_redraw()

func _draw_fitting()->void:
	var width:=drawing.size.x
	var center:=Vector2(width*.5,53)
	var iron:=Color("#78909b")
	drawing.draw_rect(Rect2(0,0,width,112),Color("#152733"))
	match part:
		0:
			var pivot:=center+Vector2(-108,17)
			var lever:=pivot+Vector2(108,-59).rotated(travel*.82)
			drawing.draw_rect(Rect2(pivot-Vector2(31,13),Vector2(62,40)),iron)
			drawing.draw_line(pivot,lever,S.AMBER,9.,true)
			drawing.draw_circle(pivot,9,Color("#324653"),true,-1.,true)
			drawing.draw_line(lever-Vector2(10,0),lever+Vector2(14,0),S.IVORY,12.,true)
			var tank:=Rect2(width-111,19,71,76)
			var level:=(1.-strokes/3.)*67.
			drawing.draw_rect(Rect2(tank.position+Vector2(5,71.-level),Vector2(61.,level)),Color("#31879b"))
			drawing.draw_rect(tank,iron,false,2.)
		1:
			var mark:=(travel-.66)*width*.62
			var rope_center:=center.x+mark
			drawing.draw_line(Vector2(30,57),Vector2(width-30,57),Color("#ae9472"),15.,true)
			var band:=Rect2(rope_center-width*.105,49,width*.21,16)
			drawing.draw_rect(band,S.AMBER)
			drawing.draw_rect(Rect2(rope_center+width*.225,49,width*.08,16),Color("#8d5444"))
			for i in range(20):
				var x:=45.+fposmod(i*(width-82.)/20.+travel*width*.62,width-82.)
				drawing.draw_line(Vector2(x,51),Vector2(x+7,63),Color("#755a45"),2.,true)
			var guide:=Rect2(center.x-10,38,20,38)
			drawing.draw_rect(guide,iron,false,3.)
			drawing.draw_line(Vector2(center.x,21),Vector2(center.x,34),S.IVORY,2.,true)
		2:
			drawing.draw_arc(center-Vector2(0,2),32,0.,PI,28,iron,10.,true)
			for side:float in [-1.,1.]:
				drawing.draw_circle(center+Vector2(32.*side,-5),8.,iron,true,-1.,true)
			var pin:=center+Vector2(104.-travel*70.,-5)
			drawing.draw_line(pin-Vector2(68,0),pin,S.AMBER,7.,true)
			drawing.draw_circle(pin,8.,S.AMBER,true,-1.,true)
			var hinge:=center+Vector2(40,-18)
			drawing.draw_line(hinge,hinge+Vector2(1,-28).rotated(keeper*2.96),S.IVORY,6.,true)
