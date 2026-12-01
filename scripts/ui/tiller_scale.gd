extends HSlider
const S=preload("res://scripts/ui/print.gd")

func _ready()->void:
	min_value=-1.
	max_value=1.
	step=.01
	scrollable=false
	accessibility_name="Tiller"
	tooltip_text="Tiller · drag left or right to steer"
	mouse_default_cursor_shape=Control.CURSOR_HSIZE
	for state in ["slider","grabber_area","grabber_area_highlight"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var empty:=PlaceholderTexture2D.new()
	empty.size=Vector2(1,1)
	for state in ["grabber","grabber_highlight","grabber_disabled"]:
		add_theme_icon_override(state,empty)
	value_changed.connect(func(_v): queue_redraw())

func _draw()->void:
	var mid:=size*.5
	var span:=size.x*.42
	draw_colored_polygon(PackedVector2Array([Vector2(7,6),Vector2(size.x,6),Vector2(size.x-7,size.y-5),Vector2(0,size.y-5)]),Color("#0b111ca8"))
	for i in range(-4,5):
		var x:=mid.x+span*i/4.
		draw_line(Vector2(x,mid.y-3),Vector2(x,mid.y+(8 if i%2==0 else 4)),Color("#c6d4c9"),1.)
	draw_line(Vector2(mid.x-span,mid.y),Vector2(mid.x+span,mid.y),S.IVORY,1.)
	var p:=Vector2(mid.x+span*value,mid.y)
	draw_colored_polygon(PackedVector2Array([p+Vector2(0,4),p+Vector2(-5,-3),p+Vector2(-5,-12),p+Vector2(5,-12),p+Vector2(5,-3)]),S.AMBER)
	if has_focus():draw_rect(Rect2(Vector2(1,5),size-Vector2(3,10)),S.CYAN,false,2.)
