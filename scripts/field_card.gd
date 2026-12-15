class_name CAFieldCard
extends Control

## A party slot. Clicking a filled card selects the character; roster changes
## happen only through the explicit buttons in the detail panel.

var game = null
var fighter: CAFighter = null
var selected := false
var _hovered := false

var _card_style: StyleBoxFlat
var _hover_style: StyleBoxFlat
var _selected_style: StyleBoxFlat
var _empty_style: StyleBoxFlat


func _init(p_game = null, p_fighter: CAFighter = null) -> void:
	game = p_game
	fighter = p_fighter
	custom_minimum_size = Vector2(0, 152)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_card_style = CAUi.style_panel(Color(0.063, 0.086, 0.145), Color(0.145, 0.188, 0.286), 10, 0)
	_hover_style = CAUi.style_panel(Color(0.074, 0.099, 0.169), CAUi.LINE_2, 10, 0)
	_selected_style = CAUi.style_panel(Color(0.078, 0.106, 0.188), CAUi.ACCENT, 10, 0)
	_empty_style = CAUi.style_panel(Color(0.06, 0.08, 0.13, 0.55), Color(0.2, 0.25, 0.36, 0.7), 10, 0)
	_update_cursor()


func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func set_fighter(p_fighter: CAFighter) -> void:
	fighter = p_fighter
	_update_cursor()
	queue_redraw()


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _update_cursor() -> void:
	if fighter != null:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "Click to view stats."
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		tooltip_text = ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if game != null and fighter != null:
			game.click_field(fighter.id)
		accept_event()


func _draw() -> void:
	if fighter == null:
		draw_style_box(_empty_style, Rect2(Vector2.ZERO, size))
		CAUi.draw_text_center(self, size * 0.5, "Empty slot", 10, Color(0.42, 0.48, 0.62))
		return

	var style := _selected_style if selected else (_hover_style if _hovered else _card_style)
	draw_style_box(style, Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 2.0)), CAUi.level_color(fighter.level))

	var downed := not fighter.alive
	if downed:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05, 0.35))

	var w := size.x
	var center_x := w * 0.5
	CAUi.draw_stars(self, Vector2(18.0, 12.0), fighter.tier, 3.2, 7.5)
	CAUi.draw_avatar(self, Vector2(center_x, 25.0), 15.0, fighter.role, fighter.race, fighter.level)
	CAUi.draw_text_center(self, Vector2(center_x, 46.0), String(CAConfig.ROLES[fighter.role]["name"]), 11, CAUi.TEXT)
	CAUi.draw_text_center(self, Vector2(center_x, 58.0), String(CAConfig.RACES[fighter.race]["name"]), 9, CAUi.MUTED)

	var pad := 6.0 if w < 128.0 else 12.0
	var bar_width := maxf(8.0, w - pad * 2.0)

	# Ability rows use the full card width: name on the left, state on the right.
	_draw_skill_row(67.0, pad, bar_width, fighter.skill1, fighter.skill1_timer)
	_draw_skill_row(87.0, pad, bar_width, fighter.skill3, fighter.skill3_timer)

	# Health and XP have their own labelled rows so the bottom bars are readable.
	var hp_pct := clampf(fighter.hp / maxf(1.0, fighter.max_hp), 0.0, 1.0)
	var hp_fill := CAUi.GREEN if hp_pct > 0.35 else Color(1.0, 0.72, 0.30)
	if downed:
		hp_fill = CAUi.RED
	var xp_need := fighter.xp_required()
	var xp_pct := 1.0 if xp_need <= 0 else clampf(fighter.xp / float(xp_need), 0.0, 1.0)
	var xp_text := "XP MAX" if xp_need <= 0 else "XP %s / %d" % [_xp_value(fighter.xp), xp_need]
	var xp_color := CAUi.GOLD if xp_need <= 0 else CAUi.ACCENT

	var xp_bar_y := size.y - 9.0
	var xp_label_y := xp_bar_y - 12.0
	var hp_bar_y := xp_label_y - 7.0
	var hp_label_y := hp_bar_y - 12.0

	CAUi.draw_text_fit_left(self, Vector2(pad, hp_label_y), "HP %d / %d" % [int(ceil(fighter.hp)), int(ceil(fighter.max_hp))], 10, CAUi.TEXT, bar_width)
	CAUi.draw_hp_bar(self, Rect2(Vector2(pad, hp_bar_y), Vector2(bar_width, 4.0)), hp_pct, hp_fill)
	CAUi.draw_text_fit_left(self, Vector2(pad, xp_label_y), xp_text, 10, xp_color, bar_width)
	CAUi.draw_hp_bar(self, Rect2(Vector2(pad, xp_bar_y), Vector2(bar_width, 3.0)), xp_pct, xp_color)

	if downed:
		CAUi.draw_text_center(self, Vector2(center_x, hp_label_y - 8.0), "%ds" % int(ceil(fighter.down_timer)), 10, Color(1.0, 0.61, 0.61))


func _draw_skill_row(row_y: float, pad: float, bar_width: float, skill_id: String, timer: float) -> void:
	if skill_id == "":
		CAUi.draw_text_fit_left(self, Vector2(pad, row_y), "Unlocks at Lv 3", 10, CAUi.MUTED, bar_width)
		return
	if game == null or not game.skills.has(skill_id):
		return
	var display_name := ""
	var state_text := ""
	var state_color := CAUi.MUTED
	var frac := 0.0

	var skill = game.skills[skill_id]
	display_name = String(skill.display_name)
	if timer > 0.0:
		state_text = "%.1fs" % timer
		state_color = CAUi.ACCENT
		frac = clampf(1.0 - timer / maxf(0.01, float(skill.cooldown)), 0.0, 1.0)
	else:
		state_text = "Ready"
		state_color = CAUi.GREEN
		frac = 1.0

	var compact := bar_width < 111.0
	var label_font := 9 if compact else 10
	var state_w := CAUi.text_width(state_text, label_font)
	var gap := 4.0
	var name_width := maxf(8.0, bar_width - state_w - gap)
	CAUi.draw_text_fit_left(self, Vector2(pad, row_y), display_name, label_font, CAUi.TEXT, name_width)
	CAUi.draw_text_right(self, Vector2(pad + bar_width, row_y + 0.5), state_text, label_font, state_color)
	CAUi.draw_hp_bar(self, Rect2(Vector2(pad, row_y + 14.0), Vector2(bar_width, 3.0)), frac, state_color)


func _xp_value(value: float) -> String:
	if absf(value - round(value)) < 0.05:
		return str(int(round(value)))
	return "%.1f" % value
