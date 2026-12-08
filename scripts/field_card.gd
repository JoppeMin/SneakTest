class_name CAFieldCard
extends Control

var game = null
var fighter: CAFighter = null
var selected := false

var _card_style: StyleBoxFlat
var _selected_style: StyleBoxFlat
var _empty_style: StyleBoxFlat


func _init(p_game = null, p_fighter: CAFighter = null) -> void:
	game = p_game
	fighter = p_fighter
	custom_minimum_size = Vector2(0, 94)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_card_style = CAUi.style_panel(Color(0.063, 0.086, 0.145), Color(0.145, 0.188, 0.286), 10, 0)
	_selected_style = CAUi.style_panel(Color(0.078, 0.106, 0.188), CAUi.ACCENT, 10, 0)
	_empty_style = CAUi.style_panel(Color(0.06, 0.08, 0.13, 0.55), Color(0.2, 0.25, 0.36, 0.7), 10, 0)


func set_fighter(p_fighter: CAFighter) -> void:
	fighter = p_fighter
	queue_redraw()


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if game != null and fighter != null:
			game.select_field(fighter.id)
		accept_event()


func _draw() -> void:
	if fighter == null:
		draw_style_box(_empty_style, Rect2(Vector2.ZERO, size))
		CAUi.draw_text_center(self, size * 0.5, "+", 22, Color(0.42, 0.48, 0.62))
		return

	draw_style_box(_selected_style if selected else _card_style, Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(size.x, 2.0)), CAUi.level_color(fighter.level))

	var downed := not fighter.alive
	if downed:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05, 0.35))

	CAUi.draw_avatar(self, Vector2(size.x * 0.5, 28.0), 16.0, fighter.role, fighter.race, fighter.level)
	CAUi.draw_text_center(self, Vector2(size.x * 0.5, 54.0), String(CAConfig.ROLES[fighter.role]["name"]), 10, CAUi.TEXT)
	CAUi.draw_text_center(self, Vector2(size.x * 0.5, 66.0), String(CAConfig.RACES[fighter.race]["name"]), 9, CAUi.MUTED)

	var pct := fighter.hp / fighter.max_hp if fighter.max_hp > 0.0 else 0.0
	var fill := CAUi.GREEN if pct > 0.35 else Color(1.0, 0.72, 0.30)
	if downed:
		fill = CAUi.RED
	CAUi.draw_hp_bar(self, Rect2(Vector2(8.0, size.y - 10.0), Vector2(size.x - 16.0, 4.0)), pct, fill)

	if downed:
		CAUi.draw_text_center(self, Vector2(size.x * 0.5, 78.0), "%ds" % int(ceil(fighter.down_timer)), 10, Color(1.0, 0.61, 0.61))
