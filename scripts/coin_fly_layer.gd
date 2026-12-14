class_name CACoinFlyLayer
extends Control

## Full-screen overlay that draws collected coins arcing to the coin counter.

var game = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if game == null:
		return
	for entry in game.coin_fly:
		var duration := maxf(float(entry["duration"]), 0.001)
		var t := clampf(float(entry["age"]) / duration, 0.0, 1.0)
		var radius := float(entry["radius"])
		for trail in range(4, 0, -1):
			var trail_t := maxf(0.0, t - float(trail) * 0.045)
			var trail_pos: Vector2 = game._coin_fly_position(entry, trail_t)
			var alpha := 0.16 * (1.0 - float(trail) / 5.0)
			draw_circle(trail_pos, radius * (1.0 - float(trail) * 0.12), Color(1.0, 0.83, 0.37, alpha))
		var pos: Vector2 = game._coin_fly_position(entry, t)
		draw_circle(pos, radius + 2.0, Color(1.0, 0.83, 0.37, 0.16))
		draw_circle(pos, radius, CAUi.GOLD)
		draw_arc(pos, radius, 0.0, TAU, 18, Color(1.0, 0.95, 0.7, 0.8), 1.2, true)
		draw_circle(pos + Vector2(-radius * 0.3, -radius * 0.3), radius * 0.28, Color(1.0, 0.96, 0.78, 0.9))
