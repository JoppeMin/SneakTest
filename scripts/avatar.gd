class_name CAAvatar
extends Control

var role := "warrior"
var race := "human"
var level := 1


func _init(p_role: String = "warrior", p_race: String = "human", p_level: int = 1) -> void:
	role = p_role
	race = p_race
	level = p_level
	custom_minimum_size = Vector2(46, 46)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_unit(p_role: String, p_race: String, p_level: int) -> void:
	role = p_role
	race = p_race
	level = p_level
	queue_redraw()


func _draw() -> void:
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	if radius <= 0.0:
		return
	CAUi.draw_avatar(self, size * 0.5, radius, role, race, level)
