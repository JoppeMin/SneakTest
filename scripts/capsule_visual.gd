class_name CACapsuleVisual
extends Control

var capsule_ready := false
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(130, 100)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func set_ready(value: bool) -> void:
	if capsule_ready == value:
		return
	capsule_ready = value
	set_process(value)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var h := minf(size.y * 0.76, 118.0)
	var w := h * 0.62
	var shake := sin(_t * 26.0) * 2.0 if capsule_ready else 0.0
	var rect := Rect2(center - Vector2(w * 0.5, h * 0.5) + Vector2(shake, 0.0), Vector2(w, h))

	if capsule_ready:
		var glow := 0.5 + 0.5 * sin(_t * 6.0)
		draw_circle(center, w * 1.05 + 5.0 * glow, Color(0.49, 0.55, 1.0, 0.08 + 0.07 * glow))

	var top := StyleBoxFlat.new()
	top.bg_color = Color(0.17, 0.72, 0.60)
	top.border_color = Color(0.35, 0.39, 0.53)
	top.set_border_width_all(2)
	top.set_corner_radius_all(int(w * 0.5))
	top.corner_radius_bottom_left = 0
	top.corner_radius_bottom_right = 0

	var bottom := StyleBoxFlat.new()
	bottom.bg_color = Color(0.55, 0.60, 0.79)
	bottom.border_color = Color(0.35, 0.39, 0.53)
	bottom.set_border_width_all(2)
	bottom.set_corner_radius_all(int(w * 0.5))
	bottom.corner_radius_top_left = 0
	bottom.corner_radius_top_right = 0

	draw_style_box(top, Rect2(rect.position, Vector2(w, h * 0.5)))
	draw_style_box(bottom, Rect2(rect.position + Vector2(0.0, h * 0.5), Vector2(w, h * 0.5)))
	draw_rect(Rect2(rect.position + Vector2(0.0, h * 0.5 - 4.0), Vector2(w, 8.0)), Color(0.043, 0.063, 0.11, 0.95))
