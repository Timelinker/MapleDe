extends Control
## 简易血条 / 蓝条：深色底 + 彩色填充

var ratio := 1.0
var fill_color := Color.html("#ff6b86")
var back_color := Color.html("#3d2b44")
var border_color := Color.html("#2a1e33")

func set_ratio(v: float) -> void:
	ratio = clampf(v, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), border_color)
	draw_rect(Rect2(1, 1, size.x - 2, size.y - 2), back_color)
	var w: float = (size.x - 2.0) * ratio
	if w > 0.0:
		draw_rect(Rect2(1, 1, w, size.y - 2.0), fill_color)
