extends Control
## Analogue electronics drawn into the field broadcast's instrument strip.

var kind := "signal"
var level := 0.0
var ink := Color("#7bcada")


func setup(meter_kind: String, value: float, tint: Color) -> void:
	kind = meter_kind
	ink = tint
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(60, 16)
	set_value(value)


func set_value(value: float) -> void:
	level = clampf(value, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var area := Rect2(Vector2(1, 1), size - Vector2(2, 2))
	if area.size.x < 4 or area.size.y < 4:
		return
	var phosphor := Color(ink, 0.22)
	match kind:
		"level":
			# Eight detents with a small peak witness above the last illuminated block.
			var pitch := area.size.x / 8.0
			var lit := roundi(level * 8.0)
			for i in 8:
				var block := Rect2(area.position + Vector2(i * pitch, area.size.y * 0.30),
					Vector2(maxf(1, pitch - 2), area.size.y * 0.60))
				draw_rect(block, ink if i < lit else phosphor)
				if i == lit - 1:
					draw_line(block.position - Vector2(0, 2), block.position + Vector2(block.size.x, -2), ink, 1.5)
		"tuning":
			var baseline := area.end.y - 2
			draw_line(Vector2(area.position.x, baseline), Vector2(area.end.x, baseline), phosphor, 1)
			for i in 21:
				var x := lerpf(area.position.x, area.end.x, i / 20.0)
				var tick := area.size.y * (0.56 if i % 5 == 0 else 0.30)
				draw_line(Vector2(x, baseline), Vector2(x, baseline - tick), ink, 1)
			var x := lerpf(area.position.x + 2, area.end.x - 2, level)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 3, 1), Vector2(x + 3, 1), Vector2(x, 5)]), ink)
			draw_line(Vector2(x, 5), Vector2(x, baseline + 1), ink, 2)
		_:
			# Familiar radio signal staircase, each taller bar one additional division.
			var pitch := area.size.x / 6.0
			var lit := roundi(level * 6.0)
			for i in 6:
				var height := lerpf(0.23, 1.0, i / 5.0) * area.size.y
				var bar := Rect2(Vector2(area.position.x + i * pitch, area.end.y - height),
					Vector2(maxf(1, pitch - 2), height))
				draw_rect(bar, ink if i < lit else phosphor)
