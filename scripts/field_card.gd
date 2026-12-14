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
	custom_minimum_size = Vector2(0, 112)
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
			game.click_field(fighter.id)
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

	CAUi.draw_avatar(self, Vector2(size.x * 0.5, 25.0), 15.0, fighter.role, fighter.race, fighter.level)
	CAUi.draw_stars(self, Vector2(18.0, 12.0), fighter.tier, 3.2, 7.5)
	CAUi.draw_text_center(self, Vector2(size.x * 0.5, 50.0), String(CAConfig.ROLES[fighter.role]["name"]), 10, CAUi.TEXT)
	CAUi.draw_text_center(self, Vector2(size.x * 0.5, 61.0), String(CAConfig.RACES[fighter.race]["name"]), 9, CAUi.MUTED)

	var half := size.x * 0.5
	var cd1 := 0.0
	var t1 := fighter.skill1_timer
	var name1 := "Skill"
	if game != null and game.skills.has(fighter.skill1):
		var skill1 = game.skills[fighter.skill1]
		cd1 = float(skill1.cooldown)
		name1 = String(skill1.display_name)
	var ready1 := t1 <= 0.0
	var frac1 := 1.0 if ready1 else clampf(1.0 - t1 / maxf(0.01, cd1), 0.0, 1.0)
	var color1: Color = CAUi.GREEN if ready1 else CAUi.ACCENT
	CAUi.draw_text_left(self, Vector2(8.0, 71.0), "%s %s" % [name1, "READY" if ready1 else "%.1f" % t1], 8, color1)
	CAUi.draw_hp_bar(self, Rect2(Vector2(8.0, 76.0), Vector2(half - 12.0, 3.0)), frac1, color1)

	var has3 := fighter.skill3 != ""
	var cd3 := 0.0
	var t3 := fighter.skill3_timer
	var name3 := "Locked"
	var ready3 := false
	var frac3 := 0.0
	var color3: Color = CAUi.MUTED
	if has3 and game != null and game.skills.has(fighter.skill3):
		var skill3 = game.skills[fighter.skill3]
		cd3 = float(skill3.cooldown)
		name3 = String(skill3.display_name)
		ready3 = t3 <= 0.0
		frac3 = 1.0 if ready3 else clampf(1.0 - t3 / maxf(0.01, cd3), 0.0, 1.0)
		color3 = CAUi.GREEN if ready3 else CAUi.ACCENT
	var label3 := name3
	if has3:
		label3 = "%s %s" % [name3, "READY" if ready3 else "%.1f" % t3]
	CAUi.draw_text_left(self, Vector2(half + 4.0, 71.0), label3, 8, color3)
	CAUi.draw_hp_bar(self, Rect2(Vector2(half + 4.0, 76.0), Vector2(half - 12.0, 3.0)), frac3, color3)

	var pct := fighter.hp / fighter.max_hp if fighter.max_hp > 0.0 else 0.0
	var fill := CAUi.GREEN if pct > 0.35 else Color(1.0, 0.72, 0.30)
	if downed:
		fill = CAUi.RED
	CAUi.draw_hp_bar(self, Rect2(Vector2(8.0, size.y - 10.0), Vector2(size.x - 16.0, 4.0)), pct, fill)
	var xp_pct := 0.0
	var xp_need := fighter.xp_required()
	if xp_need > 0:
		xp_pct = clampf(float(fighter.xp) / float(xp_need), 0.0, 1.0)
	else:
		xp_pct = 1.0
	CAUi.draw_hp_bar(self, Rect2(Vector2(8.0, size.y - 17.0), Vector2(size.x - 16.0, 2.0)), xp_pct, CAUi.ACCENT)

	if downed:
		CAUi.draw_text_center(self, Vector2(size.x * 0.5, 90.0), "%ds" % int(ceil(fighter.down_timer)), 10, Color(1.0, 0.61, 0.61))
