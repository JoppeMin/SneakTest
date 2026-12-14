class_name CAStarRow
extends Control

## Compact row of the character's three star slots.

var tier := 0
var star_radius := 4.0


func _init(p_tier: int = 0, p_radius: float = 4.0) -> void:
	tier = p_tier
	star_radius = p_radius
	custom_minimum_size = Vector2(star_radius * 7.6, star_radius * 2.6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_tier(value: int) -> void:
	if tier == value:
		return
	tier = value
	queue_redraw()


func _draw() -> void:
	CAUi.draw_stars(self, size * 0.5, tier, star_radius)
