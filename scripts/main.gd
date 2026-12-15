extends Control

## Capsule Arena — Godot rewrite.
##
## States:
##   PREP      — buy/open capsules, merge star tiers, field a team, then Start Run.
##   RUNNING   — the team fights automatically; enemies spawn; game over on a wipe.
##   GAMEOVER  — spawning stops, the party is gone; the next run starts at level 1.

enum State { PREP, RUNNING, GAMEOVER }

const MAX_FIELD := 5
const TREE_CELL := 50
const TREE_DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

# --- run / meta state -------------------------------------------------------
var state: State = State.PREP
var coins := float(CAConfig.START["coins"])
var capsules_bought := 0
var capsule_stock := 0
var free_capsule_ready := true
var pending := {}

var field: Array[CAFighter] = []
var inventory: Array[CAFighter] = []
var enemies: Array[CAEnemy] = []
var projectiles: Array = []
var effects: Array = []
var damage_texts: Array = []
var buffs := {"rage_until": 0.0, "volley_until": 0.0}

# --- run pickups / boosts ---------------------------------------------------
var pickups: Array = []
var run_buffs := {"damage": 0.0, "attack_speed": 0.0, "move": 0.0, "crit": 0.0, "armor": 0.0}
var coin_fly: Array = []

# --- flocking / camera ------------------------------------------------------
var camera_center := Vector2.ZERO
var flock_center := Vector2.ZERO
var flock_heading := Vector2(0.0, -1.0)
var flock_goal := Vector2.ZERO
var flock_goal_timer := 0.0
var last_party_center := Vector2.ZERO

var quick_buy := false
## Owned skill-tree nodes: node id -> true. Revealed nodes are derived from
## these (the centre plus the four orthogonal neighbours of every owned node).
var tree_owned := {}
var tree_selected := ""
var time := 0.0
var wave := 0
var wave_clock := 0.0
var run_level := 1
var level_spawn_remaining := 0.0
var level_clear_timer_active := false
var level_clear_timer := 0.0
var level_prompt_open := false
var run_to_death := false
var kills := 0
var spawn_timer := 0.0
var next_id := 1
var best_wave := 0
var best_level := 0
var money_mult := 1.0

var selected_field_id := -1
var selected_inv_key := ""

var skills := {}
var enemy_grid := {}

var ui_timer := 0.0
var merge_timer := 0.0
var field_dirty := true
var inv_dirty := true
var detail_dirty := true
var status_override := ""
var status_timer := 0.0
var gameover_level := 0
var save_timer := 0.0

# --- UI references ----------------------------------------------------------
var arena: CAArenaView
var capsule_visual: CACapsuleVisual
var page_stack: Control
var tab_pages := {}
var tab_buttons := {}
var current_tab := "battle"
var phase_panel: PanelContainer
var battle_hud: PanelContainer
var run_progress: ProgressBar
var lbl_run_goal: Label
var status_panel: PanelContainer
var field_box: HBoxContainer
var inv_box: VBoxContainer
var field_cards: Array[CAFieldCard] = []
var quick_popup: PanelContainer
var quick_popup_title: Label
var quick_popup_list: VBoxContainer
var quick_popup_timer := 0.0
var coin_layer: CACoinFlyLayer

var detail_content: VBoxContainer
var detail_hint: Label
var detail_avatar: CAAvatar
var detail_name: Label
var detail_stars: CAStarRow
var detail_sub: Label
var detail_xp: Label
var detail_values := {}
var detail_skill1: Label
var detail_skill2: Label
var btn_bench: Button
var btn_field: Button
var btn_merge: Button

var btn_buy: Button
var btn_buy10: Button
var btn_open: Button
var _free_style: StyleBoxFlat
var _free_hover: StyleBoxFlat
var _free_pressed: StyleBoxFlat
var btn_start_run: Button

var lbl_coins: Label
var lbl_level: Label
var lbl_kills: Label
var lbl_team: Label
var lbl_money: Label
var lbl_best: Label
var lbl_phase: Label
var lbl_status: Label
var lbl_field_count: Label
var lbl_inv_count: Label
var lbl_capsule_count: Label
var lbl_price: Label
var quick_buy_check: CheckButton
var btn_merge_all: Button
var btn_tree: Button
var btn_settings: MenuButton
var tree_overlay: Control
var tree_coins: Label
var tree_grid_area: Control
var tree_node_buttons := {}
var tree_detail_title: Label
var tree_detail_desc: Label
var tree_detail_status: Label
var tree_buy: Button
var tree_close: Button
var tree_feedback: Label
var tree_live_label: Label
var tree_hint: Label
var level_overlay: Control
var level_title: Label
var level_body: Label
var run_mode_overlay: Control

var gameover_overlay: Control
var gameover_body: Label
var result_overlay: Control
var result_avatar: CAAvatar
var result_name: Label
var result_race: Label
var result_skill: Label
var result_live_label: Label
var btn_result_add: Button
var btn_result_inventory: Button
var bulk_overlay: Control
var bulk_subtitle: Label
var bulk_live_label: Label
var bulk_list: VBoxContainer
var new_game_dialog: ConfirmationDialog
var merge_overlay: Control
var merge_title: Label
var merge_subtitle: Label
var merge_hint: Label
var merge_slots: Array = []
var merge_pending := {}
var merge_all_mode := false
var merge_all_done := 0


func _ready() -> void:
	skills = CASkills.all()
	theme = CAUi.make_theme()
	_build_ui()
	coin_layer = CACoinFlyLayer.new()
	coin_layer.game = self
	add_child(coin_layer)
	coin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var loaded := _load_progress()
	if not loaded:
		_reset_free_capsule_eligibility()
	_refresh_money_mult()
	_reset_flock()
	_refresh_ui()
	if loaded:
		_flash_status("Progress loaded.")
		_refresh_ui()
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		push_warning("Capsule Arena: browser storage is unavailable; progress will not persist.")
		_flash_status("Browser storage unavailable — progress will not persist.")
	set_process(true)


func _process(delta: float) -> void:
	_tick(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if is_node_ready():
			_save_progress()


## Esc dismisses only overlays that have a safe cancel/close meaning. The run
## is never paused for any overlay, so the simulation keeps advancing here too.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
			if _dismiss_active_overlay():
				get_viewport().set_input_as_handled()


func _dismiss_active_overlay() -> bool:
	if merge_overlay != null and merge_overlay.visible:
		_on_merge_cancel()
		return true
	if bulk_overlay != null and bulk_overlay.visible:
		_on_bulk_continue()
		return true
	if run_mode_overlay != null and run_mode_overlay.visible:
		_on_cancel_run_mode()
		return true
	if gameover_overlay != null and gameover_overlay.visible:
		return false
	if result_overlay != null and result_overlay.visible:
		return false
	if level_overlay != null and level_overlay.visible:
		return false
	if current_tab == "upgrades":
		_on_close_tree()
		return true
	return false


func _on_overlay_backdrop_input(event: InputEvent, action: Callable) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		action.call()


func _alive_party_count() -> int:
	var count := 0
	for f in field:
		if f.alive:
			count += 1
	return count


# ===========================================================================
#  UI construction
# ===========================================================================
func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	return button


func _style_primary_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", CAUi.style_panel(CAUi.ACCENT, CAUi.ACCENT, 16, 12))
	button.add_theme_stylebox_override("hover", CAUi.style_panel(Color(0.44, 0.97, 0.85), Color(0.70, 1.0, 0.93), 16, 12))
	button.add_theme_stylebox_override("pressed", CAUi.style_panel(Color(0.28, 0.75, 0.65), CAUi.ACCENT, 16, 12))
	button.add_theme_color_override("font_color", Color(0.025, 0.075, 0.065))
	button.add_theme_color_override("font_hover_color", Color(0.025, 0.075, 0.065))
	button.add_theme_color_override("font_pressed_color", Color(0.025, 0.075, 0.065))


func _style_danger_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", CAUi.style_panel(Color(0.20, 0.09, 0.12), Color(0.52, 0.21, 0.27), 16, 12))
	button.add_theme_stylebox_override("hover", CAUi.style_panel(Color(0.29, 0.11, 0.15), CAUi.RED, 16, 12))
	button.add_theme_stylebox_override("pressed", CAUi.style_panel(Color(0.37, 0.12, 0.17), CAUi.RED, 16, 12))
	button.add_theme_color_override("font_color", Color(1.0, 0.83, 0.84))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.94))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.94))


func _add_run_mode_option(parent: HBoxContainer, title: String, caption: String, caption_color: Color, danger: bool, tooltip: String, callback: Callable) -> Button:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	parent.add_child(column)
	var button := _button(title, callback)
	button.custom_minimum_size = Vector2(0, 48)
	button.tooltip_text = tooltip
	if danger:
		_style_danger_button(button)
	else:
		_style_primary_button(button)
	column.add_child(button)
	var note := _label(caption, 11, caption_color)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)
	return button


func _build_ui() -> void:
	_build_background()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 8)
	margin.add_child(root_box)

	_build_top_hud(root_box)

	page_stack = Control.new()
	page_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_stack.clip_contents = true
	root_box.add_child(page_stack)

	_build_battle_page()
	_build_squad_page()
	_build_capsules_page()
	_build_tree_page()
	_build_quick_popup(page_stack)
	_build_status_toast(page_stack)
	_build_bottom_nav(root_box)
	_build_overlays()
	_select_tab("battle", false)


func _build_background() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.024, 0.035, 0.073),
		Color(0.038, 0.058, 0.101),
		Color(0.066, 0.047, 0.094),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_LINEAR
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 1.0)
	var backdrop := TextureRect.new()
	backdrop.texture = texture
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)


func _build_top_hud(parent: VBoxContainer) -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", CAUi.style_panel(Color(0.047, 0.067, 0.107, 0.95), Color(0.20, 0.28, 0.385, 0.86), 24, 8))
	parent.add_child(bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	bar.add_child(row)

	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 4)
	row.add_child(brand)
	brand.add_child(_label("CAPSULE", 21, CAUi.TEXT))
	brand.add_child(_label("ARENA", 21, CAUi.ACCENT))

	lbl_phase = _label("CAMP", 11, CAUi.ACCENT)
	lbl_phase.tooltip_text = "CAMP is preparation. BATTLE means a run is live."
	phase_panel = PanelContainer.new()
	phase_panel.add_theme_stylebox_override("panel", CAUi.style_panel(Color(0.060, 0.100, 0.118, 0.95), Color(0.23, 0.45, 0.42, 0.88), 12, 6))
	phase_panel.tooltip_text = "CAMP is preparation. BATTLE means a run is live."
	phase_panel.add_child(lbl_phase)
	row.add_child(phase_panel)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 7)
	row.add_child(chips)
	lbl_coins = _make_hud_chip(chips, "COINS", "0.0", CAUi.GOLD, true, "Coins available to spend.")
	lbl_money = _make_hud_chip(chips, "COIN BONUS", "x1.00", CAUi.ACCENT, false, "Multiplies every coin pickup. Rises as you push deeper.")
	lbl_best = _make_hud_chip(chips, "BEST", "0", CAUi.TEXT, false, "Highest level cleared so far.")

	btn_settings = MenuButton.new()
	btn_settings.text = "Settings"
	btn_settings.tooltip_text = "Game menu."
	btn_settings.add_theme_stylebox_override("normal", CAUi.style_panel(CAUi.PANEL_2, CAUi.LINE, 14, 8))
	btn_settings.add_theme_stylebox_override("hover", CAUi.style_panel(Color(0.128, 0.172, 0.264), CAUi.LINE_2, 14, 8))
	btn_settings.add_theme_stylebox_override("pressed", CAUi.style_panel(Color(0.166, 0.224, 0.329), CAUi.LINE_2, 14, 8))
	btn_settings.add_theme_color_override("font_color", CAUi.TEXT)
	btn_settings.add_theme_color_override("font_hover_color", CAUi.TEXT)
	btn_settings.add_theme_color_override("font_pressed_color", CAUi.TEXT)
	var settings_popup := btn_settings.get_popup()
	settings_popup.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL_2, CAUi.LINE_2, 12, 6))
	settings_popup.add_theme_stylebox_override("hover", CAUi.style_panel(Color(0.128, 0.172, 0.264), CAUi.ACCENT, 10, 6))
	settings_popup.add_theme_color_override("font_color", CAUi.TEXT)
	settings_popup.add_theme_color_override("font_hover_color", CAUi.TEXT)
	settings_popup.add_item("Clear current progress", 0)
	settings_popup.id_pressed.connect(_on_settings_menu_pressed)
	row.add_child(btn_settings)


func _make_hud_chip(parent: HBoxContainer, caption: String, value: String, color: Color, highlight: bool, tooltip: String) -> Label:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.tooltip_text = tooltip
	var bg := Color(0.119, 0.103, 0.070, 0.96) if highlight else Color(0.064, 0.088, 0.138, 0.95)
	var border := Color(0.45, 0.35, 0.18, 0.95) if highlight else Color(0.185, 0.248, 0.345, 0.9)
	panel.add_theme_stylebox_override("panel", CAUi.style_panel(bg, border, 14, 6))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var cap_label := _label(caption, 9, CAUi.MUTED)
	cap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(cap_label)
	var value_label := _label(value, 20 if highlight else 17, color)
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(value_label)
	parent.add_child(panel)
	return value_label


func _make_hud_small_stat(parent: HBoxContainer, caption: String) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var cap_label := _label(caption, 9, CAUi.MUTED)
	cap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(cap_label)
	var value_label := _label("0", 20, CAUi.TEXT)
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(value_label)
	return value_label


func _make_page(id: String) -> Control:
	var page := Control.new()
	page.name = "Tab_" + id
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.visible = false
	page_stack.add_child(page)
	tab_pages[id] = page
	return page


func _build_battle_page() -> void:
	var page := _make_page("battle")

	arena = CAArenaView.new()
	arena.game = self
	arena.custom_minimum_size = Vector2(400, 260)
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(arena)

	battle_hud = PanelContainer.new()
	battle_hud.anchor_left = 0.0
	battle_hud.anchor_right = 0.0
	battle_hud.anchor_top = 0.0
	battle_hud.anchor_bottom = 0.0
	battle_hud.offset_left = 14.0
	battle_hud.offset_top = 14.0
	battle_hud.offset_right = 372.0
	battle_hud.offset_bottom = 128.0
	battle_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_hud.add_theme_stylebox_override("panel", CAUi.style_panel(Color(0.040, 0.062, 0.098, 0.88), Color(0.24, 0.35, 0.43, 0.7), 16, 10))
	battle_hud.visible = false
	arena.add_child(battle_hud)
	var hud_box := VBoxContainer.new()
	hud_box.add_theme_constant_override("separation", 6)
	hud_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_hud.add_child(hud_box)
	var hud_row := HBoxContainer.new()
	hud_row.add_theme_constant_override("separation", 20)
	hud_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_box.add_child(hud_row)
	lbl_level = _make_hud_small_stat(hud_row, "LEVEL")
	lbl_kills = _make_hud_small_stat(hud_row, "KILLS")
	lbl_team = _make_hud_small_stat(hud_row, "PARTY")

	run_progress = ProgressBar.new()
	run_progress.min_value = 0.0
	run_progress.max_value = 1.0
	run_progress.step = 0.001
	run_progress.show_percentage = false
	run_progress.custom_minimum_size = Vector2(0, 8)
	run_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prog_bg := CAUi.style_panel(Color(0.025, 0.038, 0.061, 0.92), Color(0.0, 0.0, 0.0, 0.0), 5, 0)
	prog_bg.set_content_margin_all(0)
	var prog_fill := CAUi.style_panel(CAUi.ACCENT, CAUi.ACCENT, 5, 0)
	prog_fill.set_content_margin_all(0)
	run_progress.add_theme_stylebox_override("background", prog_bg)
	run_progress.add_theme_stylebox_override("fill", prog_fill)
	hud_box.add_child(run_progress)

	lbl_run_goal = _label("", 10, CAUi.MUTED)
	lbl_run_goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_box.add_child(lbl_run_goal)

	btn_start_run = _button("START RUN", _on_start_run)
	btn_start_run.custom_minimum_size = Vector2(260, 62)
	btn_start_run.anchor_left = 0.5
	btn_start_run.anchor_right = 0.5
	btn_start_run.anchor_top = 1.0
	btn_start_run.anchor_bottom = 1.0
	btn_start_run.offset_left = -130.0
	btn_start_run.offset_top = -88.0
	btn_start_run.offset_right = 130.0
	btn_start_run.offset_bottom = -26.0
	btn_start_run.grow_horizontal = Control.GROW_DIRECTION_BOTH
	btn_start_run.grow_vertical = Control.GROW_DIRECTION_BEGIN
	btn_start_run.add_theme_font_size_override("font_size", 18)
	_style_primary_button(btn_start_run)
	arena.add_child(btn_start_run)


func _build_quick_popup(parent: Control) -> void:
	quick_popup = PanelContainer.new()
	quick_popup.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	quick_popup.offset_left = -298.0
	quick_popup.offset_top = -304.0
	quick_popup.offset_right = -12.0
	quick_popup.offset_bottom = -12.0
	quick_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick_popup.visible = false
	quick_popup.add_theme_stylebox_override("panel", CAUi.style_panel(Color(0.047, 0.074, 0.108, 0.96), Color(0.27, 0.41, 0.43, 0.9), 16, 10))
	parent.add_child(quick_popup)
	var quick_box := VBoxContainer.new()
	quick_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick_box.add_theme_constant_override("separation", 3)
	quick_popup.add_child(quick_box)
	quick_popup_title = _label("CAPSULE REWARDS", 10, CAUi.ACCENT)
	quick_popup_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick_box.add_child(quick_popup_title)
	quick_popup_list = VBoxContainer.new()
	quick_popup_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick_popup_list.add_theme_constant_override("separation", 2)
	quick_box.add_child(quick_popup_list)


func _build_squad_page() -> void:
	var page := _make_page("squad")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_right", 2)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	page.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	left.add_child(header)
	var title := _label("SQUAD", 26, CAUi.TEXT)
	header.add_child(title)
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	lbl_field_count = _label("0 / 5 · XP gain 100%", 12, CAUi.MUTED)
	header.add_child(lbl_field_count)
	btn_merge_all = _button("Merge all", _on_merge_all)
	header.add_child(btn_merge_all)

	var party_panel := PanelContainer.new()
	party_panel.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL, CAUi.LINE, 22, 16))
	left.add_child(party_panel)
	var party_v := VBoxContainer.new()
	party_v.add_theme_constant_override("separation", 8)
	party_panel.add_child(party_v)
	party_v.add_child(_label("PARTY", 11, CAUi.MUTED))
	field_box = HBoxContainer.new()
	field_box.add_theme_constant_override("separation", 8)
	field_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	party_v.add_child(field_box)

	var inv_panel := PanelContainer.new()
	inv_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_panel.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL, CAUi.LINE, 22, 16))
	left.add_child(inv_panel)
	var inv_v := VBoxContainer.new()
	inv_v.add_theme_constant_override("separation", 8)
	inv_panel.add_child(inv_v)
	var inv_header := HBoxContainer.new()
	inv_v.add_child(inv_header)
	inv_header.add_child(_label("INVENTORY", 11, CAUi.MUTED))
	lbl_inv_count = _label("0", 12, CAUi.TEXT)
	lbl_inv_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_inv_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inv_header.add_child(lbl_inv_count)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inv_v.add_child(scroll)
	inv_box = VBoxContainer.new()
	inv_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inv_box)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(370, 0)
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_build_detail_panel(right)


func _build_capsules_page() -> void:
	var page := _make_page("capsules")
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	center.add_child(row)
	_build_capsule_panel(row)
	_build_capsule_info_panel(row)


func _build_capsule_panel(parent: Container) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL, CAUi.LINE, 24, 22))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	box.add_child(_label("CAPSULES", 11, CAUi.MUTED))
	var title := _label("Summon a new hero", 26, CAUi.TEXT)
	box.add_child(title)
	box.add_child(_label("New heroes go to your inventory.", 12, CAUi.MUTED))

	capsule_visual = CACapsuleVisual.new()
	capsule_visual.custom_minimum_size = Vector2(280, 200)
	capsule_visual.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(capsule_visual)

	_free_style = CAUi.style_panel(CAUi.GOLD, Color(1.0, 0.93, 0.6), 16, 12)
	_free_hover = CAUi.style_panel(Color(1.0, 0.89, 0.5), Color(1.0, 0.96, 0.75), 16, 12)
	_free_pressed = CAUi.style_panel(Color(0.9, 0.7, 0.28), Color(1.0, 0.93, 0.6), 16, 12)

	btn_buy = _button("BUY · 20", _on_buy_pressed)
	btn_buy.custom_minimum_size = Vector2(0, 58)
	btn_buy.add_theme_font_size_override("font_size", 17)
	box.add_child(btn_buy)

	btn_buy10 = _button("BUY 10 · 200", _on_buy10_pressed)
	btn_buy10.custom_minimum_size = Vector2(0, 46)
	box.add_child(btn_buy10)

	btn_open = _button("OPEN CAPSULE", _on_open_pressed)
	btn_open.custom_minimum_size = Vector2(0, 58)
	btn_open.add_theme_font_size_override("font_size", 17)
	_style_primary_button(btn_open)
	btn_open.visible = false
	box.add_child(btn_open)

	var meta := HBoxContainer.new()
	box.add_child(meta)
	lbl_capsule_count = _label("Bought 0", 11, CAUi.MUTED)
	meta.add_child(lbl_capsule_count)
	var meta_spacer := Control.new()
	meta_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.add_child(meta_spacer)
	lbl_price = _label("Next 20", 12, CAUi.MUTED)
	lbl_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(lbl_price)


func _build_capsule_info_panel(parent: Container) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL, CAUi.LINE, 24, 20))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	box.add_child(_label("GOOD TO KNOW", 11, CAUi.MUTED))
	var tip := _label("New heroes go to your inventory.\nMatching duplicates can be merged into star tiers.", 13, CAUi.MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(tip)

	quick_buy_check = CheckButton.new()
	quick_buy_check.button_pressed = quick_buy
	quick_buy_check.toggled.connect(_on_quick_buy_toggled)
	_update_quick_buy_label()
	box.add_child(quick_buy_check)

	box.add_child(_label("DROP RATES", 11, CAUi.MUTED))
	box.add_child(_label("Lv 1–5:  70 / 25 / 4 / 0.95 / 0.05%", 13, CAUi.TEXT))
	box.add_child(_label("A single capsule can be free when your inventory is empty and you cannot afford one.", 12, CAUi.MUTED))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(fill)


func _build_detail_panel(parent: Container) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 0)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	box.add_child(_label("HERO", 11, CAUi.MUTED))

	detail_hint = _label("Click a party card or inventory row to view stats.", 12, CAUi.MUTED)
	detail_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(detail_hint)

	detail_content = VBoxContainer.new()
	detail_content.add_theme_constant_override("separation", 6)
	detail_content.visible = false
	box.add_child(detail_content)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	detail_content.add_child(header)

	detail_avatar = CAAvatar.new()
	detail_avatar.custom_minimum_size = Vector2(64, 64)
	header.add_child(detail_avatar)

	var header_info := VBoxContainer.new()
	header_info.add_theme_constant_override("separation", 0)
	header_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_info)
	detail_name = _label("", 18, CAUi.TEXT)
	header_info.add_child(detail_name)
	detail_stars = CAStarRow.new(0, 4.5)
	detail_stars.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	header_info.add_child(detail_stars)
	detail_sub = _label("", 11, CAUi.MUTED)
	detail_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_info.add_child(detail_sub)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 3)
	detail_content.add_child(grid)
	var stat_defs := [
		["HP", "HP"], ["DMG", "DMG"], ["ATK", "ATK"],
		["CRIT", "CRIT"], ["RNG", "RNG"], ["MOV", "MOV"],
	]
	for pair in stat_defs:
		var caption := _label(String(pair[0]), 10, CAUi.MUTED)
		grid.add_child(caption)
		var value := _label("-", 11, CAUi.TEXT)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(value)
		detail_values[String(pair[1])] = value

	detail_xp = _label("", 11, CAUi.ACCENT)
	detail_xp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_content.add_child(detail_xp)

	detail_skill1 = _label("", 11, CAUi.MUTED)
	detail_skill1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_content.add_child(detail_skill1)
	detail_skill2 = _label("", 11, CAUi.MUTED)
	detail_skill2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_skill2.visible = false
	detail_content.add_child(detail_skill2)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	detail_content.add_child(actions)
	btn_bench = _button("Move to inventory", _on_bench_selected)
	btn_bench.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(btn_bench)
	btn_field = _button("Add to party", _on_field_selected)
	btn_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_primary_button(btn_field)
	btn_field.visible = false
	actions.add_child(btn_field)
	btn_merge = _button("Merge", _on_merge_selected)
	btn_merge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(btn_merge)


func _build_tree_page() -> void:
	var page := _make_page("upgrades")
	tree_overlay = page
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(center)

	var tree_panel := PanelContainer.new()
	tree_panel.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL, CAUi.LINE_2, 24, 14))
	center.add_child(tree_panel)
	var tree_box := VBoxContainer.new()
	tree_box.add_theme_constant_override("separation", 8)
	tree_panel.add_child(tree_box)

	var tree_head := HBoxContainer.new()
	tree_head.add_theme_constant_override("separation", 10)
	tree_box.add_child(tree_head)
	var tree_title := _label("UPGRADES", 22, CAUi.TEXT)
	tree_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_head.add_child(tree_title)
	tree_live_label = _label("", 11, CAUi.GOLD)
	tree_live_label.visible = false
	tree_live_label.tooltip_text = "The run keeps going while this panel is open."
	tree_head.add_child(tree_live_label)
	tree_coins = _label("", 12, CAUi.GOLD)
	tree_head.add_child(tree_coins)
	tree_hint = _label("Buy the centre upgrade to reveal its neighbours.", 11, CAUi.MUTED)
	tree_box.add_child(tree_hint)

	var tree_body := HBoxContainer.new()
	tree_body.add_theme_constant_override("separation", 14)
	tree_box.add_child(tree_body)

	tree_grid_area = Control.new()
	tree_grid_area.custom_minimum_size = Vector2(TREE_CELL * 3, TREE_CELL * 3)
	tree_grid_area.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tree_grid_area.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tree_body.add_child(tree_grid_area)

	var tree_detail := VBoxContainer.new()
	tree_detail.custom_minimum_size = Vector2(250, 0)
	tree_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_detail.add_theme_constant_override("separation", 8)
	tree_body.add_child(tree_detail)

	tree_detail_title = _label("Select an upgrade.", 16, CAUi.MUTED)
	tree_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tree_detail.add_child(tree_detail_title)

	tree_detail_desc = _label("", 11, CAUi.MUTED)
	tree_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tree_detail.add_child(tree_detail_desc)

	tree_detail_status = _label("", 11, CAUi.TEXT)
	tree_detail_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tree_detail.add_child(tree_detail_status)

	tree_buy = _button("BUY", _on_tree_buy_pressed)
	tree_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_buy.visible = false
	tree_detail.add_child(tree_buy)

	tree_feedback = _label("", 11, CAUi.ACCENT)
	tree_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tree_feedback.custom_minimum_size = Vector2(0, 18)
	tree_box.add_child(tree_feedback)

	tree_close = _button("BACK TO BATTLE (ESC)", _on_close_tree)
	tree_close.tooltip_text = "Return to the battle tab (Esc)."
	tree_box.add_child(tree_close)


func _build_bottom_nav(parent: VBoxContainer) -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", CAUi.style_panel(Color(0.045, 0.065, 0.104, 0.95), Color(0.19, 0.27, 0.37, 0.9), 26, 6))
	parent.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	bar.add_child(row)
	var defs := [["battle", "Battle"], ["squad", "Squad"], ["capsules", "Capsules"], ["upgrades", "Upgrades"]]
	for entry in defs:
		var id := String(entry[0])
		var button := Button.new()
		button.text = String(entry[1])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 50)
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_stylebox_override("focus", CAUi.style_panel(Color(0.0, 0.0, 0.0, 0.0), CAUi.ACCENT, 16, 8))
		button.pressed.connect(_on_tab_pressed.bind(id))
		match id:
			"battle":
				button.tooltip_text = "Watch the arena and start runs."
			"squad":
				button.tooltip_text = "Inspect heroes, add them to the party and merge duplicates."
			"capsules":
				button.tooltip_text = "Buy and open capsules."
			"upgrades":
				button.tooltip_text = "Spend coins on permanent upgrades."
		row.add_child(button)
		tab_buttons[id] = button
		if id == "upgrades":
			btn_tree = button


func _build_status_toast(parent: Control) -> void:
	status_panel = PanelContainer.new()
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.anchor_left = 0.5
	status_panel.anchor_right = 0.5
	status_panel.anchor_top = 0.0
	status_panel.anchor_bottom = 0.0
	status_panel.offset_left = -270.0
	status_panel.offset_right = 270.0
	status_panel.offset_top = 16.0
	status_panel.offset_bottom = 60.0
	status_panel.add_theme_stylebox_override("panel", CAUi.style_panel(Color(0.043, 0.082, 0.101, 0.96), Color(0.26, 0.65, 0.58, 0.82), 18, 9))
	status_panel.visible = false
	parent.add_child(status_panel)
	lbl_status = _label("", 12, CAUi.TEXT)
	lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.add_child(lbl_status)


func _style_tab_button(button: Button, active: bool) -> void:
	if active:
		button.add_theme_stylebox_override("normal", CAUi.style_panel(Color(0.094, 0.268, 0.247, 0.98), Color(0.32, 0.78, 0.68, 0.9), 16, 8))
		button.add_theme_stylebox_override("hover", CAUi.style_panel(Color(0.118, 0.315, 0.288, 0.98), Color(0.43, 0.9, 0.79, 0.95), 16, 8))
		button.add_theme_stylebox_override("pressed", CAUi.style_panel(Color(0.070, 0.205, 0.191, 0.98), Color(0.32, 0.78, 0.68, 0.9), 16, 8))
		button.add_theme_color_override("font_color", Color(0.92, 1.0, 0.97))
		button.add_theme_color_override("font_hover_color", Color(0.97, 1.0, 0.99))
		button.add_theme_color_override("font_pressed_color", Color(0.92, 1.0, 0.97))
	else:
		button.add_theme_stylebox_override("normal", CAUi.style_panel(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 16, 8))
		button.add_theme_stylebox_override("hover", CAUi.style_panel(Color(0.080, 0.120, 0.180, 0.7), Color(0.21, 0.31, 0.39, 0.6), 16, 8))
		button.add_theme_stylebox_override("pressed", CAUi.style_panel(Color(0.094, 0.145, 0.215, 0.85), Color(0.21, 0.31, 0.39, 0.6), 16, 8))
		button.add_theme_color_override("font_color", CAUi.MUTED)
		button.add_theme_color_override("font_hover_color", CAUi.TEXT)
		button.add_theme_color_override("font_pressed_color", CAUi.TEXT)


func _select_tab(id: String, refresh: bool = true) -> void:
	if not tab_pages.has(id):
		return
	current_tab = id
	for key in tab_pages.keys():
		var page: Control = tab_pages[key]
		page.visible = String(key) == id
	for key in tab_buttons.keys():
		_style_tab_button(tab_buttons[key], String(key) == id)
	if id == "upgrades" and refresh:
		_prepare_tree_page()
	if refresh:
		_update_ui(0.0)


func _on_tab_pressed(id: String) -> void:
	_select_tab(id)


func _prepare_tree_page() -> void:
	if tree_selected != "" and not (_tree_node_owned(tree_selected) or _tree_node_revealed(tree_selected)):
		tree_selected = ""
	if tree_selected == "":
		var centre := _tree_centre_id()
		if centre != "" and not _tree_node_owned(centre):
			tree_selected = centre
		else:
			var revealed := _tree_revealed_ids()
			tree_selected = String(revealed[0]) if not revealed.is_empty() else ""
			if tree_selected == "":
				var owned := _tree_owned_ids()
				tree_selected = String(owned[0]) if not owned.is_empty() else ""
	tree_feedback.text = ""
	_refresh_tree()
	_focus_tree_selection.call_deferred()


func _build_overlays() -> void:
	# game over
	gameover_overlay = Control.new()
	gameover_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gameover_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	gameover_overlay.visible = false
	add_child(gameover_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	gameover_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gameover_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := _label("RUN OVER", 30, CAUi.RED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	gameover_body = _label("", 13, CAUi.MUTED)
	gameover_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gameover_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(gameover_body)

	var cont := _button("CONTINUE TO PREP", _on_continue)
	cont.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(cont)

	# capsule result
	result_overlay = Control.new()
	result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	result_overlay.visible = false
	add_child(result_overlay)

	var result_dim := ColorRect.new()
	result_dim.color = Color(0.0, 0.0, 0.0, 0.72)
	result_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	result_overlay.add_child(result_dim)

	var result_center := CenterContainer.new()
	result_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.add_child(result_center)

	var result_panel := PanelContainer.new()
	result_panel.custom_minimum_size = Vector2(420, 0)
	result_center.add_child(result_panel)
	var result_box := VBoxContainer.new()
	result_box.add_theme_constant_override("separation", 8)
	result_panel.add_child(result_box)

	var kicker := _label("CAPSULE OPENED", 11, CAUi.ACCENT)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(kicker)

	result_live_label = _label("", 10, CAUi.GOLD)
	result_live_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_live_label.visible = false
	result_live_label.tooltip_text = "The run keeps going while this panel is open."
	result_box.add_child(result_live_label)

	# The avatar's level badge is drawn above its own rect; keep it clear of the kicker.
	var result_avatar_spacer := Control.new()
	result_avatar_spacer.custom_minimum_size = Vector2(0.0, 14.0)
	result_avatar_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_box.add_child(result_avatar_spacer)

	result_avatar = CAAvatar.new()
	result_avatar.custom_minimum_size = Vector2(84, 84)
	result_avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	result_box.add_child(result_avatar)

	result_name = _label("", 20, CAUi.TEXT)
	result_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(result_name)

	result_race = _label("", 12, CAUi.MUTED)
	result_race.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(result_race)

	result_skill = _label("", 12, CAUi.MUTED)
	result_skill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_skill.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_box.add_child(result_skill)

	var result_actions := HBoxContainer.new()
	result_actions.add_theme_constant_override("separation", 6)
	result_box.add_child(result_actions)
	btn_result_add = _button("Add to party", _on_result_add)
	btn_result_add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_primary_button(btn_result_add)
	result_actions.add_child(btn_result_add)
	btn_result_inventory = _button("Move to inventory", _on_result_bench)
	btn_result_inventory.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_actions.add_child(btn_result_inventory)

	# bulk capsule results (10x)
	bulk_overlay = Control.new()
	bulk_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bulk_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	bulk_overlay.visible = false
	add_child(bulk_overlay)

	var bulk_dim := ColorRect.new()
	bulk_dim.color = Color(0.0, 0.0, 0.0, 0.72)
	bulk_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bulk_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	bulk_dim.gui_input.connect(_on_overlay_backdrop_input.bind(_on_bulk_continue))
	bulk_overlay.add_child(bulk_dim)

	var bulk_center := CenterContainer.new()
	bulk_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bulk_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bulk_overlay.add_child(bulk_center)

	var bulk_panel := PanelContainer.new()
	bulk_panel.custom_minimum_size = Vector2(560, 0)
	bulk_center.add_child(bulk_panel)
	var bulk_box := VBoxContainer.new()
	bulk_box.add_theme_constant_override("separation", 8)
	bulk_panel.add_child(bulk_box)

	var bulk_title := _label("CAPSULES OPENED", 20, CAUi.TEXT)
	bulk_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bulk_box.add_child(bulk_title)
	bulk_subtitle = _label("", 11, CAUi.MUTED)
	bulk_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bulk_box.add_child(bulk_subtitle)
	bulk_live_label = _label("", 10, CAUi.GOLD)
	bulk_live_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bulk_live_label.visible = false
	bulk_live_label.tooltip_text = "The run keeps going while this panel is open."
	bulk_box.add_child(bulk_live_label)
	bulk_list = VBoxContainer.new()
	bulk_list.add_theme_constant_override("separation", 4)
	bulk_box.add_child(bulk_list)
	var bulk_continue := _button("CONTINUE (ESC)", _on_bulk_continue)
	bulk_continue.tooltip_text = "Close the results (Esc or click outside)."
	bulk_continue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bulk_box.add_child(bulk_continue)

	# run level checkpoint
	level_overlay = Control.new()
	level_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	level_overlay.visible = false
	add_child(level_overlay)

	var level_dim := ColorRect.new()
	level_dim.color = Color(0.0, 0.0, 0.0, 0.78)
	level_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	level_overlay.add_child(level_dim)

	var level_center := CenterContainer.new()
	level_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_overlay.add_child(level_center)

	var level_panel := PanelContainer.new()
	level_panel.custom_minimum_size = Vector2(620, 0)
	level_center.add_child(level_panel)
	var level_box := VBoxContainer.new()
	level_box.add_theme_constant_override("separation", 10)
	level_panel.add_child(level_box)

	level_title = _label("LEVEL COMPLETE", 28, CAUi.ACCENT)
	level_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_box.add_child(level_title)

	level_body = _label("", 13, CAUi.MUTED)
	level_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	level_box.add_child(level_body)

	var level_actions := HBoxContainer.new()
	level_actions.add_theme_constant_override("separation", 8)
	level_box.add_child(level_actions)
	var extract_btn := _button("EXTRACT PARTY", _on_extract_party)
	extract_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_actions.add_child(extract_btn)
	var keep_btn := _button("KEEP GOING", _on_keep_going)
	keep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_actions.add_child(keep_btn)

	# start-run mode choice
	run_mode_overlay = Control.new()
	run_mode_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	run_mode_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	run_mode_overlay.visible = false
	add_child(run_mode_overlay)

	var run_mode_dim := ColorRect.new()
	run_mode_dim.color = Color(0.0, 0.0, 0.0, 0.78)
	run_mode_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	run_mode_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	run_mode_dim.gui_input.connect(_on_overlay_backdrop_input.bind(_on_cancel_run_mode))
	run_mode_overlay.add_child(run_mode_dim)

	var run_mode_center := CenterContainer.new()
	run_mode_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	run_mode_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	run_mode_overlay.add_child(run_mode_center)

	var run_mode_panel := PanelContainer.new()
	run_mode_panel.custom_minimum_size = Vector2(660, 0)
	run_mode_center.add_child(run_mode_panel)
	var run_mode_box := VBoxContainer.new()
	run_mode_box.add_theme_constant_override("separation", 10)
	run_mode_panel.add_child(run_mode_box)

	var run_mode_title := _label("START RUN", 26, CAUi.ACCENT)
	run_mode_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_mode_box.add_child(run_mode_title)

	var run_mode_body := _label("Extract after a cleared level, or risk the whole party to push deeper.", 12, CAUi.MUTED)
	run_mode_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_mode_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	run_mode_box.add_child(run_mode_body)

	var run_mode_columns := HBoxContainer.new()
	run_mode_columns.add_theme_constant_override("separation", 12)
	run_mode_box.add_child(run_mode_columns)
	_add_run_mode_option(
		run_mode_columns,
		"REGULAR RUN",
		"Extract after each cleared level, or keep going.",
		CAUi.MUTED,
		false,
		"Every cleared level pauses and offers Extract Party or Keep Going.",
		_on_start_run_regular
	)
	_add_run_mode_option(
		run_mode_columns,
		"RUN TO THE DEATH",
		"No extraction. A wipe loses every fielded hero.",
		CAUi.RED,
		true,
		"No level-complete prompts. The run continues until the whole party is wiped out.",
		_on_start_run_to_death
	)

	var run_mode_cancel_row := HBoxContainer.new()
	run_mode_cancel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	run_mode_box.add_child(run_mode_cancel_row)
	var cancel_run_btn := _button("Cancel (Esc)", _on_cancel_run_mode)
	cancel_run_btn.tooltip_text = "Return to prep without starting a run (Esc or click outside)."
	cancel_run_btn.custom_minimum_size = Vector2(160, 0)
	run_mode_cancel_row.add_child(cancel_run_btn)

	# merge confirmation
	merge_overlay = Control.new()
	merge_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	merge_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	merge_overlay.visible = false
	add_child(merge_overlay)

	var merge_dim := ColorRect.new()
	merge_dim.color = Color(0.0, 0.0, 0.0, 0.78)
	merge_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	merge_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	merge_dim.gui_input.connect(_on_overlay_backdrop_input.bind(_on_merge_cancel))
	merge_overlay.add_child(merge_dim)

	var merge_center := CenterContainer.new()
	merge_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	merge_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	merge_overlay.add_child(merge_center)

	var merge_panel := PanelContainer.new()
	merge_panel.custom_minimum_size = Vector2(780, 0)
	merge_center.add_child(merge_panel)
	var merge_box := VBoxContainer.new()
	merge_box.add_theme_constant_override("separation", 8)
	merge_panel.add_child(merge_box)

	merge_title = _label("MERGE", 20, CAUi.TEXT)
	merge_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	merge_box.add_child(merge_title)
	merge_subtitle = _label("", 11, CAUi.MUTED)
	merge_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	merge_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	merge_box.add_child(merge_subtitle)

	var merge_row := HBoxContainer.new()
	merge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	merge_row.add_theme_constant_override("separation", 10)
	merge_box.add_child(merge_row)
	merge_slots.clear()
	merge_slots.append(_build_merge_slot(merge_row, "CONSUMED", false))
	merge_slots.append(_build_merge_slot(merge_row, "CONSUMED", false))
	var merge_arrow := _label("→", 28, CAUi.ACCENT)
	merge_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	merge_row.add_child(merge_arrow)
	merge_slots.append(_build_merge_slot(merge_row, "NEW CHARACTER", true))

	merge_hint = _label("", 11, CAUi.MUTED)
	merge_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	merge_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	merge_box.add_child(merge_hint)

	var merge_actions := HBoxContainer.new()
	merge_actions.add_theme_constant_override("separation", 8)
	merge_box.add_child(merge_actions)
	var merge_cancel := _button("CANCEL (ESC)", _on_merge_cancel)
	merge_cancel.tooltip_text = "Cancel this merge (Esc or click outside)."
	merge_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merge_actions.add_child(merge_cancel)
	var merge_confirm := _button("MERGE", _on_merge_confirm)
	merge_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merge_actions.add_child(merge_confirm)

	# clear-progress confirm (opened from the Settings menu)
	new_game_dialog = ConfirmationDialog.new()
	new_game_dialog.title = "Clear current progress"
	new_game_dialog.dialog_text = "Clear all saved progress?\nCoins, roster, skill-tree upgrades, capsule purchases and the best-level multiplier will be reset."
	new_game_dialog.ok_button_text = "Clear progress"
	new_game_dialog.cancel_button_text = "Cancel"
	new_game_dialog.confirmed.connect(_on_reset_confirmed)
	add_child(new_game_dialog)


func _build_merge_slot(parent: HBoxContainer, kicker: String, highlight: bool) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(200, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border := CAUi.ACCENT if highlight else CAUi.LINE
	panel.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL_2, border, 10, 10))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var kicker_label := _label(kicker, 9, CAUi.ACCENT if highlight else CAUi.MUTED)
	kicker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(kicker_label)
	# Clearance for the avatar's level badge, which draws above the circle.
	var avatar_spacer := Control.new()
	avatar_spacer.custom_minimum_size = Vector2(0.0, 12.0)
	avatar_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(avatar_spacer)
	var avatar := CAAvatar.new()
	avatar.custom_minimum_size = Vector2(72, 72)
	avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(avatar)
	var name_label := _label("", 15, CAUi.TEXT)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var stars := CAStarRow.new(0, 4.5)
	stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(stars)
	var info_label := _label("", 11, CAUi.MUTED)
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info_label)
	var where_label := _label("", 10, CAUi.GOLD)
	where_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(where_label)
	return {
		"panel": panel,
		"avatar": avatar,
		"name": name_label,
		"stars": stars,
		"info": info_label,
		"where": where_label,
	}


# ===========================================================================
#  Tick
# ===========================================================================
func _tick(delta: float) -> void:
	save_timer += delta
	if save_timer >= CASaveData.AUTOSAVE_SECONDS:
		save_timer = 0.0
		_save_progress()

	status_timer = maxf(0.0, status_timer - delta)
	if status_timer <= 0.0:
		status_override = ""

	quick_popup_timer = maxf(0.0, quick_popup_timer - delta)
	if quick_popup_timer <= 0.0 and quick_popup.visible:
		quick_popup.visible = false

	if state == State.RUNNING and not level_prompt_open:
		_tick_run(delta)

	_update_camera(delta)

	_update_effects(delta)
	_update_damage_texts(delta)
	_update_coin_fly(delta)
	if coin_layer != null:
		coin_layer.queue_redraw()

	_update_ui(delta)


func _tick_run(delta: float) -> void:
	time += delta

	if level_spawn_remaining > 0.0:
		var spawn_step := minf(delta, level_spawn_remaining)
		level_spawn_remaining -= spawn_step
		wave_clock += spawn_step
		_sync_wave_clock()
		_update_spawns(spawn_step)

	_update_fighters(delta)
	_update_enemies(delta)
	_build_enemy_grid()
	_update_projectiles(delta)
	_collect_pickups()
	_check_gameover()
	if state == State.RUNNING:
		_update_level_clear(delta)


func _sync_wave_clock() -> void:
	var wave_time := maxf(0.1, float(CAConfig.ENEMIES["wave_time"]))
	var w := int(floor(wave_clock / wave_time))
	if w != wave:
		wave = w
		if wave > best_wave:
			best_wave = wave
			_refresh_money_mult()


func _update_level_clear(delta: float) -> void:
	if level_prompt_open or level_spawn_remaining > 0.0:
		return
	if not enemies.is_empty():
		level_clear_timer_active = false
		level_clear_timer = 0.0
		return
	if not level_clear_timer_active:
		level_clear_timer_active = true
		level_clear_timer = maxf(0.0, float(CAConfig.RUN["clear_delay"]))
		if level_clear_timer <= 0.0:
			_complete_level()
		return
	level_clear_timer -= delta
	if level_clear_timer <= 0.0:
		level_clear_timer = 0.0
		_complete_level()


# ===========================================================================
#  Economy / capsule
# ===========================================================================
func _capsule_base_price() -> int:
	return int(CAConfig.CAPSULE["base_price"])


func _capsule_price() -> int:
	if _free_capsule_active():
		return 0
	return _capsule_base_price()


func _free_capsule_active() -> bool:
	# The one-time free capsule is not banked: once the player can afford the
	# flat price, the entitlement is gone for good, even if coins are spent later.
	_forfeit_free_capsule_if_affordable()
	return free_capsule_ready and inventory.is_empty() and _capsule_available()


func _forfeit_free_capsule_if_affordable() -> void:
	if free_capsule_ready and coins >= _capsule_base_price():
		free_capsule_ready = false


## Fresh game / Continue after a wipe: arm the free capsule only when there are
## no unfielded characters and the player cannot afford a capsule.
func _reset_free_capsule_eligibility() -> void:
	free_capsule_ready = inventory.is_empty() and coins < _capsule_base_price()


func _capsule_price_10() -> int:
	return _capsule_base_price() * int(CAConfig.CAPSULE["bulk_count"])


func _capsule_available() -> bool:
	return state == State.PREP or state == State.RUNNING


func _coin_shortfall_text(shortfall: float, target: String) -> String:
	var amount := int(ceil(shortfall))
	return "Need %s more %s for %s." % [CAUi.format_num(amount), "coin" if amount == 1 else "coins", target]


## Visible capsule hint: the next purchase the player is short of. Empty while
## the free capsule is the next step, a capsule is ready, or both are affordable.
func _capsule_shortfall_text() -> String:
	if not _capsule_available() or capsule_stock > 0 or not pending.is_empty():
		return ""
	if _free_capsule_active():
		return ""
	var single_price := _capsule_price()
	if coins < single_price:
		return _coin_shortfall_text(single_price - coins, "a capsule")
	var bulk_price := _capsule_price_10()
	if coins < bulk_price:
		return _coin_shortfall_text(bulk_price - coins, "10 capsules")
	return ""


func _roll_capsule_level() -> int:
	var rates: Dictionary = CAConfig.CAPSULE["level_rates"]
	var total := 0.0
	for level in rates:
		total += float(rates[level])
	if total <= 0.0:
		return 1
	var roll := randf() * total
	var cumulative := 0.0
	for level in rates:
		cumulative += float(rates[level])
		if roll < cumulative:
			return int(level)
	return 1


func _roll_capsule() -> Dictionary:
	var roles: Array = CAConfig.ROLES.keys()
	var races: Array = CAConfig.RACES.keys()
	return {
		"role": String(roles[randi_range(0, roles.size() - 1)]),
		"race": String(races[randi_range(0, races.size() - 1)]),
		"level": _roll_capsule_level(),
		"tier": 0,
		"xp": 0.0,
	}


func _refresh_money_mult() -> void:
	money_mult = 1.0 + float(best_wave) * float(CAConfig.ECONOMY["money_mult_per_wave"])


## Coin totals keep their fractional part; below 50 the display shows one
## decimal, at 50+ the decimal is dropped (the fraction still counts).
func _format_coin_amount(amount: float) -> String:
	if amount >= 50.0:
		return CAUi.format_num(int(floor(amount)))
	return "%.1f" % amount


func _on_buy_pressed() -> void:
	if not _capsule_available():
		return
	if capsule_stock > 0 or not pending.is_empty():
		return
	var price := _capsule_price()
	if coins < price:
		_flash_status("Not enough coins.")
		return
	coins -= price
	free_capsule_ready = false
	capsules_bought += 1
	if quick_buy:
		var rolled := _roll_capsule()
		_inventory_add(String(rolled["role"]), String(rolled["race"]), int(rolled["level"]))
		_show_quick_rewards([rolled])
	else:
		capsule_stock += 1
	_refresh_ui()
	_save_progress()


func _on_buy10_pressed() -> void:
	if not _capsule_available():
		return
	if capsule_stock > 0 or not pending.is_empty():
		return
	var total := _capsule_price_10()
	if coins < total:
		_flash_status("Not enough coins for 10 capsules.")
		return
	coins -= total
	free_capsule_ready = false
	capsules_bought += int(CAConfig.CAPSULE["bulk_count"])
	if quick_buy:
		var results: Array = []
		for i in range(int(CAConfig.CAPSULE["bulk_count"])):
			var rolled := _roll_capsule()
			_inventory_add(String(rolled["role"]), String(rolled["race"]), int(rolled["level"]))
			results.append(rolled)
		_show_quick_rewards(results)
	else:
		capsule_stock += int(CAConfig.CAPSULE["bulk_count"])
		_flash_status("10 capsules ready — open them.")
	_refresh_ui()
	_save_progress()


func _on_open_pressed() -> void:
	if not _capsule_available() or capsule_stock <= 0:
		return
	var count := capsule_stock
	capsule_stock = 0
	if quick_buy:
		var results: Array = []
		for i in range(count):
			var rolled := _roll_capsule()
			_inventory_add(String(rolled["role"]), String(rolled["race"]), int(rolled["level"]))
			results.append(rolled)
		_show_quick_rewards(results)
	elif count == 1:
		pending = _roll_capsule()
		_show_result()
	else:
		var results: Array = []
		for i in range(count):
			var rolled := _roll_capsule()
			_inventory_add(String(rolled["role"]), String(rolled["race"]), int(rolled["level"]))
			results.append(rolled)
		_show_bulk_results(results)
	_refresh_ui()
	_save_progress()


func _on_quick_buy_toggled(enabled: bool) -> void:
	quick_buy = enabled
	_update_quick_buy_label()
	_save_progress()


func _update_quick_buy_label() -> void:
	if quick_buy_check == null:
		return
	quick_buy_check.text = "Quick buy: %s" % ("On" if quick_buy else "Off")
	quick_buy_check.tooltip_text = "On: capsule pulls skip the reveal and go straight to your inventory.\nOff: show the full reveal before storing a character."


func _show_quick_rewards(results: Array) -> void:
	for child in quick_popup_list.get_children():
		quick_popup_list.remove_child(child)
		child.queue_free()
	var sorted := results.duplicate()
	sorted.sort_custom(_sort_bulk)
	quick_popup_title.text = "CAPSULE REWARD" if sorted.size() <= 1 else "%d CAPSULE REWARDS" % sorted.size()
	for i in range(sorted.size()):
		var rolled: Dictionary = sorted[i]
		var role := String(rolled["role"])
		var race := String(rolled["race"])
		var level := int(rolled["level"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quick_popup_list.add_child(row)
		var avatar := CAAvatar.new(role, race, level)
		avatar.custom_minimum_size = Vector2(22, 22)
		row.add_child(avatar)
		var name_label := _label(String(CAConfig.ROLES[role]["name"]), 10, CAUi.TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_label)
		var level_label := _label(CAUi.level_label(level), 10, CAUi.level_color(level))
		level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(level_label)
		if i == 0 and sorted.size() > 1:
			var best := _label("BEST", 8, CAUi.GOLD)
			best.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(best)
	quick_popup.visible = true
	quick_popup_timer = 4.0


func _show_bulk_results(results: Array) -> void:
	for child in bulk_list.get_children():
		bulk_list.remove_child(child)
		child.queue_free()
	var sorted := results.duplicate()
	sorted.sort_custom(_sort_bulk)
	bulk_subtitle.text = "%d capsules · best first" % sorted.size()
	for i in range(sorted.size()):
		var rolled: Dictionary = sorted[i]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", CAUi.style_panel(CAUi.PANEL, CAUi.LINE, 8, 6))
		bulk_list.add_child(row)
		var row_box := HBoxContainer.new()
		row_box.add_theme_constant_override("separation", 8)
		row.add_child(row_box)
		var role := String(rolled["role"])
		var race := String(rolled["race"])
		var level := int(rolled["level"])
		var avatar := CAAvatar.new(role, race, level)
		avatar.custom_minimum_size = Vector2(34, 34)
		row_box.add_child(avatar)
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_box.add_child(info)
		info.add_child(_label(String(CAConfig.ROLES[role]["name"]), 13, CAUi.TEXT))
		info.add_child(_label("%s · %s" % [String(CAConfig.RACES[race]["name"]), CAUi.level_label(level)], 10, CAUi.level_color(level)))
		if i == 0:
			var best := _label("BEST", 10, CAUi.GOLD)
			best.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row_box.add_child(best)
	bulk_overlay.visible = true


func _sort_bulk(a, b) -> bool:
	var level_a := int(a["level"])
	var level_b := int(b["level"])
	if level_a != level_b:
		return level_a > level_b
	var role_a := String(a["role"])
	var role_b := String(b["role"])
	if role_a != role_b:
		return role_a < role_b
	return String(a["race"]) < String(b["race"])


func _on_bulk_continue() -> void:
	bulk_overlay.visible = false


func _show_result() -> void:
	if pending.is_empty():
		return
	var role := String(pending["role"])
	var race := String(pending["race"])
	var level := int(pending["level"])
	var role_data: Dictionary = CAConfig.ROLES[role]
	var race_data: Dictionary = CAConfig.RACES[race]
	result_avatar.set_unit(role, race, level)
	result_name.text = String(role_data["name"])
	result_race.text = "%s · %s · %s" % [String(race_data["name"]), CAUi.level_label(level), String(race_data["desc"])]
	result_race.add_theme_color_override("font_color", CAUi.level_color(level))
	var s1 := String(role_data["skill1"])
	var s3 := String(role_data["skill3"])
	if level >= 3:
		result_skill.text = "Skills: %s + %s" % [String(CAConfig.SKILLS[s1]["name"]), String(CAConfig.SKILLS[s3]["name"])]
	else:
		result_skill.text = "Skill: %s · level 3 adds %s" % [String(CAConfig.SKILLS[s1]["name"]), String(CAConfig.SKILLS[s3]["name"])]
	var party_full := field.size() >= _party_limit()
	btn_result_add.visible = state == State.PREP
	btn_result_add.text = "Party full" if party_full else "Add to party"
	btn_result_add.disabled = party_full
	btn_result_add.tooltip_text = _party_full_reason() if party_full else "Add this character to the party."
	btn_result_inventory.tooltip_text = "Move this character to the inventory."
	result_overlay.visible = true


func _on_result_add() -> void:
	if pending.is_empty():
		return
	if state != State.PREP:
		_flash_status("Cannot add to party during a run — move to inventory.")
		return
	if field.size() >= _party_limit():
		_flash_status(_party_full_reason())
		return
	var role := String(pending["role"])
	var race := String(pending["race"])
	var level := int(pending["level"])
	var tier := int(pending.get("tier", 0))
	var xp := float(pending.get("xp", 0.0))
	pending = {}
	var fighter := _make_fighter(role, race, level, _random_central_pos(), tier, xp)
	field.append(fighter)
	selected_field_id = fighter.id
	selected_inv_key = ""
	field_dirty = true
	detail_dirty = true
	result_overlay.visible = false
	_refresh_ui()
	_save_progress()


func _on_result_bench() -> void:
	if pending.is_empty():
		return
	_inventory_add(String(pending["role"]), String(pending["race"]), int(pending["level"]), int(pending.get("tier", 0)), float(pending.get("xp", 0.0)))
	pending = {}
	result_overlay.visible = false
	_refresh_ui()
	_save_progress()


# ===========================================================================
#  Run lifecycle
# ===========================================================================
func _on_start_run() -> void:
	if state != State.PREP:
		return
	if field.is_empty():
		_flash_status("Add at least one character to the party first.")
		return
	run_mode_overlay.visible = true


func _on_start_run_regular() -> void:
	if state != State.PREP:
		return
	run_mode_overlay.visible = false
	_start_run(false)


func _on_start_run_to_death() -> void:
	if state != State.PREP:
		return
	run_mode_overlay.visible = false
	_start_run(true)


func _on_cancel_run_mode() -> void:
	run_mode_overlay.visible = false


func _start_run(p_run_to_death: bool = false) -> void:
	_flush_coin_fly()
	run_mode_overlay.visible = false
	run_to_death = p_run_to_death
	state = State.RUNNING
	time = 0.0
	wave = 0
	wave_clock = 0.0
	run_level = 1
	level_spawn_remaining = _spawn_window_seconds()
	level_clear_timer_active = false
	level_clear_timer = 0.0
	level_prompt_open = false
	level_overlay.visible = false
	kills = 0
	spawn_timer = float(CAConfig.ENEMIES["first_spawn_delay"])
	enemies.clear()
	projectiles.clear()
	effects.clear()
	damage_texts.clear()
	pickups.clear()
	_reset_run_buffs()
	buffs["rage_until"] = 0.0
	buffs["volley_until"] = 0.0
	for f in field:
		f.alive = true
		f.hp = f.max_hp
		f.down_timer = 0.0
		f.attack_timer = randf_range(0.0, 0.3)
		f.skill1_timer = randf_range(0.0, 1.5)
		f.skill3_timer = randf_range(0.0, 2.5)
	_reset_flock()
	_flash_status("Run to the death started — level 1." if run_to_death else "Run started — level 1.")
	_refresh_ui()
	if current_tab != "battle":
		_select_tab("battle")
	_save_progress()


func _check_gameover() -> void:
	if field.is_empty():
		_end_run()


func _end_run() -> void:
	if state != State.RUNNING:
		return
	_flush_coin_fly()
	state = State.GAMEOVER
	gameover_level = run_level
	level_clear_timer_active = false
	level_clear_timer = 0.0
	if wave > best_wave:
		best_wave = wave
	_refresh_money_mult()

	spawn_timer = 0.0
	enemies.clear()
	projectiles.clear()
	effects.clear()
	damage_texts.clear()
	pickups.clear()
	_reset_run_buffs()

	if not pending.is_empty():
		_inventory_add(String(pending["role"]), String(pending["race"]), int(pending["level"]), int(pending.get("tier", 0)), float(pending.get("xp", 0.0)))
		pending = {}
	result_overlay.visible = false
	bulk_overlay.visible = false
	merge_overlay.visible = false
	level_prompt_open = false
	level_overlay.visible = false
	merge_pending = {}
	merge_all_mode = false
	merge_all_done = 0

	field.clear()
	selected_field_id = -1
	selected_inv_key = ""
	field_dirty = true
	inv_dirty = true
	detail_dirty = true

	gameover_body.text = "Reached level %d · %s kills · Money multiplier x%.2f (best level %d).\nYour party was wiped out — fallen characters are gone forever. Rebuild from your inventory and capsules." % [
		gameover_level,
		CAUi.format_num(kills),
		money_mult,
		best_level,
	]
	status_override = ""
	status_timer = 0.0
	gameover_overlay.visible = true
	_refresh_ui()
	_save_progress()


func _on_continue() -> void:
	gameover_overlay.visible = false
	level_prompt_open = false
	level_overlay.visible = false
	state = State.PREP
	_clear_run_progress()
	_reset_free_capsule_eligibility()
	_flash_status("Prep — rebuild from your inventory and capsules, then Start Run.")
	_refresh_ui()
	_save_progress()


func _waves_per_level() -> int:
	return maxi(1, int(CAConfig.RUN["waves_per_level"]))


func _spawn_window_seconds() -> float:
	return maxf(1.0, float(CAConfig.ENEMIES["wave_time"]) * float(_waves_per_level()))


func _advance_to_next_level() -> void:
	level_prompt_open = false
	level_overlay.visible = false
	run_level += 1
	level_spawn_remaining = _spawn_window_seconds()
	level_clear_timer_active = false
	level_clear_timer = 0.0
	spawn_timer = float(CAConfig.ENEMIES["first_spawn_delay"])


func _complete_level() -> void:
	level_clear_timer_active = false
	level_clear_timer = 0.0
	best_level = maxi(best_level, run_level)
	if run_to_death:
		_advance_to_next_level()
		_flash_status("Level %d — keep going." % run_level)
		_refresh_ui()
	else:
		_open_level_prompt()
	_save_progress()


func _open_level_prompt() -> void:
	level_prompt_open = true
	best_level = maxi(best_level, run_level)
	level_title.text = "LEVEL %d COMPLETE" % run_level
	level_body.text = "Extract your %d fielded character%s to the inventory with their XP, levels and stars intact. This ends the run and resets its level progression.\n\nOr keep going into level %d: enemy spawns keep climbing and the money multiplier keeps rising as you push deeper (now x%.2f). Coins, best level, skill-tree upgrades and the inventory are kept either way." % [
		field.size(),
		"" if field.size() == 1 else "s",
		run_level + 1,
		money_mult,
	]
	level_overlay.visible = true
	_refresh_ui()


func _on_keep_going() -> void:
	if not level_prompt_open:
		return
	_advance_to_next_level()
	_flash_status("Level %d — keep going." % run_level)
	_refresh_ui()
	_save_progress()


func _on_extract_party() -> void:
	if state != State.RUNNING or not level_prompt_open or run_to_death:
		return
	var extracted := field.size()
	for f in field:
		_inventory_add(f.role, f.race, f.level, f.tier, f.xp)
	field.clear()
	if not pending.is_empty():
		_inventory_add(String(pending["role"]), String(pending["race"]), int(pending["level"]), int(pending.get("tier", 0)), float(pending.get("xp", 0.0)))
		pending = {}
	level_prompt_open = false
	level_overlay.visible = false
	result_overlay.visible = false
	bulk_overlay.visible = false
	merge_overlay.visible = false
	merge_pending = {}
	_flush_coin_fly()
	_clear_run_progress()
	state = State.PREP
	selected_field_id = -1
	selected_inv_key = ""
	field_dirty = true
	inv_dirty = true
	detail_dirty = true
	_flash_status("Extracted %d character%s — run reset." % [extracted, "" if extracted == 1 else "s"])
	_reset_flock()
	_refresh_ui()
	_save_progress()


func _clear_run_progress() -> void:
	time = 0.0
	wave = 0
	wave_clock = 0.0
	run_level = 1
	level_spawn_remaining = 0.0
	level_clear_timer_active = false
	level_clear_timer = 0.0
	kills = 0
	spawn_timer = 0.0
	enemies.clear()
	projectiles.clear()
	effects.clear()
	damage_texts.clear()
	pickups.clear()
	_reset_run_buffs()
	buffs["rage_until"] = 0.0
	buffs["volley_until"] = 0.0
	run_to_death = false


func _on_settings_menu_pressed(id: int) -> void:
	if id == 0:
		_on_new_game()


func _on_new_game() -> void:
	new_game_dialog.popup_centered(Vector2i(540, 190))


func _on_reset_confirmed() -> void:
	coins = float(CAConfig.START["coins"])
	capsules_bought = 0
	capsule_stock = 0
	tree_owned.clear()
	tree_selected = ""
	pending = {}
	field.clear()
	inventory.clear()
	_reset_free_capsule_eligibility()
	enemies.clear()
	projectiles.clear()
	effects.clear()
	damage_texts.clear()
	pickups.clear()
	_reset_run_buffs()
	buffs = {"rage_until": 0.0, "volley_until": 0.0}
	quick_buy = false
	quick_buy_check.button_pressed = false
	quick_popup.visible = false
	quick_popup_timer = 0.0
	time = 0.0
	wave = 0
	wave_clock = 0.0
	run_level = 1
	level_spawn_remaining = 0.0
	level_clear_timer_active = false
	level_clear_timer = 0.0
	kills = 0
	level_prompt_open = false
	run_to_death = false
	spawn_timer = 0.0
	next_id = 1
	best_wave = 0
	best_level = 0
	money_mult = 1.0
	gameover_level = 0
	selected_field_id = -1
	selected_inv_key = ""
	state = State.PREP
	status_override = ""
	status_timer = 0.0
	gameover_overlay.visible = false
	result_overlay.visible = false
	bulk_overlay.visible = false
	merge_overlay.visible = false
	level_overlay.visible = false
	run_mode_overlay.visible = false
	coin_fly.clear()
	merge_pending = {}
	merge_all_mode = false
	merge_all_done = 0
	_reset_flock()
	_refresh_ui()
	_select_tab("battle")
	save_timer = 0.0
	CASaveData.erase_save()
	_save_progress()


# ===========================================================================
#  Roster / merging
# ===========================================================================
func _unit_key(u: CAFighter) -> String:
	return "%s|%s|%d|%d|%.3f" % [u.role, u.race, u.tier, u.level, u.xp]


func _parse_inv_key(key: String) -> Dictionary:
	var parts := key.split("|")
	if parts.size() < 5:
		return {"role": "warrior", "race": "human", "tier": 0, "level": 1, "xp": 0.0}
	return {"role": parts[0], "race": parts[1], "tier": int(parts[2]), "level": int(parts[3]), "xp": float(parts[4])}


func _inventory_add(role: String, race: String, level: int, tier: int = 0, xp: float = 0.0) -> CAFighter:
	var unit := CAFighter.new(role, race, level, Vector2.ZERO, tier, xp)
	inventory.append(unit)
	free_capsule_ready = false
	inv_dirty = true
	return unit


func _inventory_find(key: String) -> CAFighter:
	for unit in inventory:
		if _unit_key(unit) == key:
			return unit
	return null


func _inventory_units_for_key(key: String) -> Array:
	var units: Array = []
	for unit in inventory:
		if _unit_key(unit) == key:
			units.append(unit)
	return units


func _inventory_take_unit(key: String) -> CAFighter:
	var unit := _inventory_find(key)
	if unit != null:
		inventory.erase(unit)
		inv_dirty = true
	return unit


func _inv_total() -> int:
	return inventory.size()


func _make_fighter(role: String, race: String, level: int, position: Vector2, tier: int = 0, xp: float = 0.0) -> CAFighter:
	var fighter := CAFighter.new(role, race, level, position, tier, xp)
	fighter.id = next_id
	next_id += 1
	_apply_fighter_mods(fighter)
	return fighter


func _find_fighter(id: int) -> CAFighter:
	for f in field:
		if f.id == id:
			return f
	return null


func _xp_required_for_level(level: int) -> int:
	return CAConfig.xp_required_for_level(level)


func _xp_gain_multiplier(party_size: int = -1) -> float:
	var count := party_size
	if count < 0:
		count = 0
		for f in field:
			if f.alive:
				count += 1
	return clampf(
		1.0 - float(CAConfig.XP["per_member_reduction"]) * float(count),
		float(CAConfig.XP["min_gain_mult"]),
		1.0
	)


func _xp_progress_text(level: int, xp: float) -> String:
	var need := _xp_required_for_level(level)
	if need <= 0:
		return "MAX"
	var shown := "%.1f" % xp
	if absf(xp - round(xp)) < 0.05:
		shown = str(int(round(xp)))
	return "XP %s / %d" % [shown, need]


func _unit_matches(a: CAFighter, b: CAFighter) -> bool:
	return a != b and a.role == b.role and a.race == b.race and a.tier == b.tier and a.tier < int(CAConfig.TIER["max"])


func _can_merge_unit(u: CAFighter) -> bool:
	if u == null or u.tier >= int(CAConfig.TIER["max"]):
		return false
	for f in field:
		if _unit_matches(u, f):
			return true
	for inv in inventory:
		if _unit_matches(u, inv):
			return true
	return false


func _closest_merge_candidate(unit: CAFighter, candidates: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_diff := 999999
	var best_xp := -1
	for cand in candidates:
		var other: CAFighter = cand["unit"]
		var diff := absi(unit.level - other.level)
		if best.is_empty() or diff < best_diff or (diff == best_diff and other.xp > best_xp):
			best = cand
			best_diff = diff
			best_xp = other.xp
	return best


func _find_merge_partner(sel: Dictionary) -> Dictionary:
	var unit: CAFighter = sel["unit"]
	var where := String(sel["where"])
	if unit == null or unit.tier >= int(CAConfig.TIER["max"]):
		return {}
	var candidates: Array = []
	if where == "field":
		for f in field:
			if _unit_matches(unit, f):
				candidates.append({"unit": f, "where": "field"})
		if candidates.is_empty():
			for inv in inventory:
				if _unit_matches(unit, inv):
					candidates.append({"unit": inv, "where": "inventory"})
	else:
		for inv in inventory:
			if _unit_matches(unit, inv):
				candidates.append({"unit": inv, "where": "inventory"})
		if candidates.is_empty():
			for f in field:
				if _unit_matches(unit, f):
					candidates.append({"unit": f, "where": "field"})
	if candidates.is_empty():
		return {}
	return _closest_merge_candidate(unit, candidates)


func _closest_pair_in_list(refs: Array) -> Dictionary:
	var best := {}
	var best_diff := 999999
	var best_xp := -1
	for i in range(refs.size()):
		for j in range(i + 1, refs.size()):
			var a: CAFighter = refs[i]["unit"]
			var b: CAFighter = refs[j]["unit"]
			var diff := absi(a.level - b.level)
			var xp_sum := a.xp + b.xp
			if best.is_empty() or diff < best_diff or (diff == best_diff and xp_sum > best_xp):
				best = {"a": refs[i], "b": refs[j]}
				best_diff = diff
				best_xp = xp_sum
	return best


func _closest_cross_pair(list_a: Array, list_b: Array) -> Dictionary:
	var best := {}
	var best_diff := 999999
	var best_xp := -1
	for ra in list_a:
		var a: CAFighter = ra["unit"]
		for rb in list_b:
			var b: CAFighter = rb["unit"]
			var diff := absi(a.level - b.level)
			var xp_sum := a.xp + b.xp
			if best.is_empty() or diff < best_diff or (diff == best_diff and xp_sum > best_xp):
				best = {"a": ra, "b": rb}
				best_diff = diff
				best_xp = xp_sum
	return best


func _find_any_merge_pair() -> Dictionary:
	for tier in range(0, int(CAConfig.TIER["max"])):
		for role in CAConfig.ROLES.keys():
			for race in CAConfig.RACES.keys():
				var field_units: Array = []
				for f in field:
					if f.role == role and f.race == race and f.tier == tier:
						field_units.append({"unit": f, "where": "field"})
				var inv_units: Array = []
				for inv in inventory:
					if inv.role == role and inv.race == race and inv.tier == tier:
						inv_units.append({"unit": inv, "where": "inventory"})
				if field_units.size() + inv_units.size() < 2:
					continue
				var pair := {}
				if field_units.size() >= 2:
					pair = _closest_pair_in_list(field_units)
				elif field_units.size() >= 1 and inv_units.size() >= 1:
					pair = _closest_cross_pair(field_units, inv_units)
				else:
					pair = _closest_pair_in_list(inv_units)
				if not pair.is_empty():
					return pair
	return {}


func _merge_result(a: CAFighter, b: CAFighter) -> Dictionary:
	var max_level := int(CAConfig.LEVEL["max"])
	var new_tier := mini(int(CAConfig.TIER["max"]), a.tier + 1)
	var new_level := clampi(int(round(float(a.level + b.level) * 0.5)), 1, max_level)
	var new_xp := (a.xp + b.xp) * 0.5
	if new_level >= max_level:
		new_xp = 0.0
	else:
		new_xp = clampf(new_xp, 0.0, maxf(0.0, float(_xp_required_for_level(new_level)) - 0.001))
	return {
		"role": a.role,
		"race": a.race,
		"tier": new_tier,
		"level": new_level,
		"xp": new_xp,
	}


func _selected_unit_ref() -> Dictionary:
	if selected_field_id >= 0:
		var f := _find_fighter(selected_field_id)
		if f != null:
			return {"unit": f, "where": "field"}
	if selected_inv_key != "":
		var unit := _inventory_find(selected_inv_key)
		if unit != null:
			return {"unit": unit, "where": "inventory"}
	return {}


func _request_merge_for_unit(unit: CAFighter, where: String) -> void:
	if state != State.PREP:
		_flash_status("Merging is prep-only.")
		return
	if unit == null:
		return
	if unit.tier >= int(CAConfig.TIER["max"]):
		_flash_status("Already at max stars.")
		return
	var partner := _find_merge_partner({"unit": unit, "where": where})
	if partner.is_empty():
		_flash_status("No matching pair.")
		return
	merge_all_mode = false
	merge_all_done = 0
	_show_merge_preview({"unit": unit, "where": where}, partner)


func _show_merge_preview(a_ref: Dictionary, b_ref: Dictionary) -> void:
	var a: CAFighter = a_ref["unit"]
	var b: CAFighter = b_ref["unit"]
	var result := _merge_result(a, b)
	var result_where := "field" if (String(a_ref["where"]) == "field" or String(b_ref["where"]) == "field") else "inventory"
	merge_pending = {"a": a_ref, "b": b_ref, "result": result}
	merge_title.text = ("MERGE ALL — STEP %d" % (merge_all_done + 1)) if merge_all_mode else "MERGE — CONFIRM"
	merge_subtitle.text = "Merging consumes both characters. One star is added and the levels are averaged. Star stat multipliers: 1 star ×1.25, 2 stars ×1.5, 3 stars ×2."
	_fill_merge_slot(merge_slots[0], a, "CONSUMED · " + ("PARTY" if String(a_ref["where"]) == "field" else "INVENTORY"))
	_fill_merge_slot(merge_slots[1], b, "CONSUMED · " + ("PARTY" if String(b_ref["where"]) == "field" else "INVENTORY"))
	_fill_merge_slot(merge_slots[2], result, "NEW · " + ("PARTY" if result_where == "field" else "INVENTORY"))
	merge_hint.text = "New level = round((%d + %d) / 2) = %d. Both consumed characters are gone permanently.\n%s." % [
		a.level,
		b.level,
		int(result["level"]),
		"The new character stays on the field" if result_where == "field" else "The new character goes to the inventory",
	]
	merge_overlay.visible = true


func _fill_merge_slot(slot: Dictionary, data, where_text: String) -> void:
	var role: String
	var race: String
	var level: int
	var tier: int
	var xp: float
	if data is CAFighter:
		var unit: CAFighter = data
		role = unit.role
		race = unit.race
		level = unit.level
		tier = unit.tier
		xp = unit.xp
	else:
		var info: Dictionary = data
		role = String(info["role"])
		race = String(info["race"])
		level = int(info["level"])
		tier = int(info["tier"])
		xp = float(info["xp"])
	var avatar: CAAvatar = slot["avatar"]
	avatar.set_unit(role, race, level)
	var name_label: Label = slot["name"]
	name_label.text = String(CAConfig.ROLES[role]["name"])
	var stars: CAStarRow = slot["stars"]
	stars.set_tier(tier)
	var info_label: Label = slot["info"]
	var info_text := "%s · %s" % [String(CAConfig.RACES[race]["name"]), CAUi.level_label(level)]
	if level < int(CAConfig.LEVEL["max"]):
		info_text += "\n" + _xp_progress_text(level, xp)
	info_label.text = info_text
	var where_label: Label = slot["where"]
	where_label.text = where_text


func _execute_merge(a_ref: Dictionary, b_ref: Dictionary, result: Dictionary) -> void:
	var a: CAFighter = a_ref["unit"]
	var b: CAFighter = b_ref["unit"]
	var role := String(result["role"])
	var race := String(result["race"])
	var new_tier := int(result["tier"])
	var new_level := int(result["level"])
	var new_xp := float(result["xp"])
	var a_field := String(a_ref["where"]) == "field"
	var b_field := String(b_ref["where"]) == "field"
	if a_field and b_field:
		var pos := a.position
		field.erase(a)
		field.erase(b)
		var merged := _make_fighter(role, race, new_level, pos, new_tier, new_xp)
		merged.hp = merged.max_hp
		field.append(merged)
		selected_field_id = merged.id
		selected_inv_key = ""
	elif a_field or b_field:
		var field_unit: CAFighter = a if a_field else b
		var inv_unit: CAFighter = b if a_field else a
		inventory.erase(inv_unit)
		field_unit.tier = new_tier
		field_unit.level = new_level
		field_unit.xp = new_xp
		_apply_fighter_mods(field_unit)
		field_unit.hp = field_unit.max_hp
		selected_field_id = field_unit.id
		selected_inv_key = ""
	else:
		inventory.erase(a)
		inventory.erase(b)
		var merged := _inventory_add(role, race, new_level, new_tier, new_xp)
		selected_field_id = -1
		selected_inv_key = _unit_key(merged)
	field_dirty = true
	inv_dirty = true
	detail_dirty = true


func _on_merge_selected() -> void:
	if state != State.PREP:
		return
	var sel := _selected_unit_ref()
	if sel.is_empty():
		_flash_status("Select a character to merge.")
		return
	var unit: CAFighter = sel["unit"]
	_request_merge_for_unit(unit, String(sel["where"]))


func _on_merge_confirm() -> void:
	if merge_pending.is_empty():
		return
	var a_ref: Dictionary = merge_pending["a"]
	var b_ref: Dictionary = merge_pending["b"]
	var result: Dictionary = merge_pending["result"]
	_execute_merge(a_ref, b_ref, result)
	merge_pending = {}
	if merge_all_mode:
		merge_all_done += 1
		var pair := _find_any_merge_pair()
		if pair.is_empty():
			var done := merge_all_done
			merge_all_mode = false
			merge_all_done = 0
			merge_overlay.visible = false
			_flash_status("Merged %d pair%s." % [done, "" if done == 1 else "s"])
			_refresh_ui()
		else:
			_refresh_ui()
			_show_merge_preview(pair["a"], pair["b"])
	else:
		merge_overlay.visible = false
		_refresh_ui()
	_save_progress()


func _on_merge_cancel() -> void:
	var stopped := merge_all_mode and merge_all_done > 0
	var done := merge_all_done
	merge_overlay.visible = false
	merge_pending = {}
	merge_all_mode = false
	merge_all_done = 0
	if stopped:
		_flash_status("Merge all stopped after %d merge%s." % [done, "" if done == 1 else "s"])
	else:
		_flash_status("Merge cancelled.")
	_refresh_ui()


func _on_merge_all() -> void:
	if state != State.PREP:
		_flash_status("Merging is prep-only.")
		return
	var pair := _find_any_merge_pair()
	if pair.is_empty():
		_flash_status("Nothing to merge.")
		return
	merge_all_mode = true
	merge_all_done = 0
	_show_merge_preview(pair["a"], pair["b"])


# ===========================================================================
#  Skill tree
# ===========================================================================
## Number of owned nodes on one effect line (also the effect's current level).
func _tree_level(effect: String) -> int:
	var count := 0
	for id in tree_owned.keys():
		if _tree_node_owned(String(id)) and String(CAConfig.SKILL_GRID["nodes"][id]["effect"]) == effect:
			count += 1
	return count


func _tree_node_owned(id: String) -> bool:
	return CAConfig.SKILL_GRID["nodes"].has(id) and bool(tree_owned.get(id, false))


func _tree_owned_ids() -> Array:
	var ids: Array = []
	for id in tree_owned.keys():
		if _tree_node_owned(String(id)):
			ids.append(String(id))
	ids.sort()
	return ids


## Node on the centre cell; it is the only one available on a fresh tree.
func _tree_centre_id() -> String:
	var centre: Vector2i = CAConfig.SKILL_GRID["center"]
	for id in CAConfig.SKILL_GRID["nodes"].keys():
		if CAConfig.SKILL_GRID["nodes"][id]["cell"] == centre:
			return String(id)
	return ""


func _tree_owned_cells() -> Dictionary:
	var cells := {}
	for id in _tree_owned_ids():
		cells[CAConfig.SKILL_GRID["nodes"][id]["cell"]] = true
	return cells


## A node is revealed when it is the centre, already owned, or sits on one of
## the four orthogonal cells next to an owned node. Unknown ids are never shown.
func _tree_node_revealed(id: String) -> bool:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if not nodes.has(id):
		return false
	if _tree_node_owned(id) or id == _tree_centre_id():
		return true
	var cell: Vector2i = nodes[id]["cell"]
	var owned_cells := _tree_owned_cells()
	for offset in TREE_DIRS:
		if owned_cells.has(cell + offset):
			return true
	return false


## Revealed and not yet owned: candidates for selection and purchase. Purchase
## may still be blocked by the order rule, cost or the rosterless guard.
func _tree_revealed_ids() -> Array:
	var ids: Array = []
	for id in CAConfig.SKILL_GRID["nodes"].keys():
		if not _tree_node_owned(String(id)) and _tree_node_revealed(String(id)):
			ids.append(String(id))
	ids.sort()
	return ids


func _tree_node_cost(id: String) -> int:
	if not CAConfig.SKILL_GRID["nodes"].has(id):
		return -1
	return int(CAConfig.SKILL_GRID["nodes"][id]["cost"])


func _tree_is_conditional(effect: String) -> bool:
	return effect in ["elves", "orcs", "humans", "dwarves"]


## Valid node cells one step beyond the revealed frontier. They are drawn as
## inert "?" cells so a small early tree reads as a discovery board, not a
## mostly empty canvas.
func _tree_ghost_cells() -> Array:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	var shown_cells := _tree_owned_cells()
	for id in _tree_revealed_ids():
		shown_cells[nodes[id]["cell"]] = true
	var ghosts: Array = []
	for raw_id in nodes.keys():
		var id := String(raw_id)
		if _tree_node_owned(id) or _tree_node_revealed(id):
			continue
		var cell: Vector2i = nodes[id]["cell"]
		for offset in TREE_DIRS:
			if shown_cells.has(cell + offset):
				ghosts.append(cell)
				break
	return ghosts


func _tree_cell_sort(a: String, b: String) -> bool:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	var cell_a: Vector2i = nodes[a]["cell"]
	var cell_b: Vector2i = nodes[b]["cell"]
	if cell_a.y != cell_b.y:
		return cell_a.y < cell_b.y
	return cell_a.x < cell_b.x


## Owned and revealed nodes in reading order (top-to-bottom, left-to-right).
func _tree_shown_ids() -> Array:
	var ids: Array = _tree_owned_ids()
	for id in _tree_revealed_ids():
		if not ids.has(id):
			ids.append(String(id))
	ids.sort_custom(_tree_cell_sort)
	return ids


## Bounding box of the nodes and ghost frontier, in grid cells.
func _tree_visible_bounds() -> Rect2i:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	var cells: Array = []
	for id in _tree_shown_ids():
		cells.append(nodes[id]["cell"])
	for cell in _tree_ghost_cells():
		cells.append(cell)
	if cells.is_empty():
		var centre: Vector2i = CAConfig.SKILL_GRID["center"]
		return Rect2i(centre, Vector2i.ONE)
	var low: Vector2i = cells[0]
	var high: Vector2i = cells[0]
	for raw_cell in cells:
		var cell: Vector2i = raw_cell
		low.x = mini(low.x, cell.x)
		low.y = mini(low.y, cell.y)
		high.x = maxi(high.x, cell.x)
		high.y = maxi(high.y, cell.y)
	return Rect2i(low, high - low + Vector2i.ONE)


## Previous-level node in the same effect line, or "" for level 1 / unknown ids.
func _tree_prerequisite_id(id: String) -> String:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if not nodes.has(id):
		return ""
	var node: Dictionary = nodes[id]
	var level := int(node["level"])
	if level <= 1:
		return ""
	var ids: Array = CAConfig.nodes_for_effect(String(node["effect"]))
	var index := level - 2
	if index < 0 or index >= ids.size():
		return ""
	return String(ids[index])


## Empty when the order rule allows the node; otherwise explains the missing
## prerequisite. This is also used by the detail panel and BUY tooltip.
func _tree_prerequisite_reason(id: String) -> String:
	if not CAConfig.SKILL_GRID["nodes"].has(id):
		return ""
	var node: Dictionary = CAConfig.SKILL_GRID["nodes"][id]
	var level := int(node["level"])
	if level <= 1:
		return ""
	var prereq := _tree_prerequisite_id(id)
	if prereq != "" and _tree_node_owned(prereq):
		return ""
	var effect := String(node["effect"])
	var info: Dictionary = CAConfig.SKILL_EFFECTS.get(effect, {})
	var label := String(info.get("label", effect))
	return "Requires %s Lv %d first." % [label, level - 1]


## Rosterless safety: with no characters and no capsule path, a purchase may not
## leave fewer coins than one flat capsule. Ready stock, a pending result or an
## available free capsule is a capsule path and bypasses this guard.
func _tree_rosterless_guard_reason(cost: int) -> String:
	if not field.is_empty() or not inventory.is_empty():
		return ""
	if capsule_stock > 0 or not pending.is_empty() or _free_capsule_active():
		return ""
	if coins - float(cost) < float(_capsule_base_price()):
		return "No characters — keep %s coins for a capsule." % CAUi.format_num(_capsule_base_price())
	return ""


## Empty when BUY is allowed; otherwise the reason shown in the detail panel.
func _tree_buy_block_reason(id: String) -> String:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if not nodes.has(id):
		return "Unknown upgrade."
	if _tree_node_owned(id):
		return "This upgrade is already owned."
	if not _tree_node_revealed(id):
		return "This upgrade is not revealed yet."
	var prereq_reason := _tree_prerequisite_reason(id)
	if prereq_reason != "":
		return prereq_reason
	var cost := _tree_node_cost(id)
	if coins < float(cost):
		return "Need %s more coins." % CAUi.format_num(int(ceil(float(cost) - coins)))
	return _tree_rosterless_guard_reason(cost)


func _party_limit() -> int:
	return mini(MAX_FIELD, 1 + _tree_level("party"))


func _party_full_reason() -> String:
	return "Party is full (%d/%d). Move someone to the inventory first." % [field.size(), _party_limit()]


func _merge_unavailable_reason() -> String:
	return "Merge needs a matching duplicate: same role, race and stars."


func _merge_block_reason(unit) -> String:
	if unit != null and int(unit.tier) >= int(CAConfig.TIER["max"]):
		return "Already at max stars."
	return _merge_unavailable_reason()


func _merge_block_short(unit) -> String:
	if unit != null and int(unit.tier) >= int(CAConfig.TIER["max"]):
		return "Max stars"
	return "No match"


func _race_count(race: String) -> int:
	var n := 0
	for f in field:
		if f.alive and f.race == race:
			n += 1
	return n


func _conditional_active(id: String) -> bool:
	if _tree_level(id) <= 0:
		return false
	var race := id
	if id == "elves":
		race = "elf"
	elif id == "orcs":
		race = "orc"
	elif id == "humans":
		race = "human"
	elif id == "dwarves":
		race = "dwarf"
	return _race_count(race) >= 3


func _tree_move_mult() -> float:
	var mult := 1.0 + 0.06 * float(_tree_level("move"))
	if _conditional_active("humans"):
		mult *= 1.5
	return mult


func _tree_attack_mult() -> float:
	var mult := 1.0 + 0.06 * float(_tree_level("attack"))
	if _conditional_active("elves"):
		mult *= 1.5
	return mult


func _tree_damage_mult() -> float:
	return 2.0 if _conditional_active("orcs") else 1.0


func _tree_coin_mult() -> float:
	return 1.0 + 0.10 * float(_tree_level("coin"))


func _tree_pickup_mult() -> float:
	return 1.0 + 0.15 * float(_tree_level("pickup"))


func _apply_fighter_mods(f: CAFighter) -> void:
	f.recompute_stats()
	f.damage *= _tree_damage_mult()
	f.attack_interval /= _tree_attack_mult()
	f.move_speed *= _tree_move_mult()


func _apply_tree_to_party() -> void:
	for f in field:
		_apply_fighter_mods(f)
	field_dirty = true
	inv_dirty = true
	detail_dirty = true


func _on_skill_tree_pressed() -> void:
	_select_tab("upgrades")


func _on_close_tree() -> void:
	_select_tab("battle")
	if tab_buttons.has("battle"):
		var battle_button: Button = tab_buttons["battle"]
		battle_button.grab_focus()


func _on_tree_node_pressed(id: String) -> void:
	if not (_tree_node_owned(id) or _tree_node_revealed(id)):
		return
	tree_selected = id
	# Selection only restyles the grid: rebuilding here would drop keyboard focus
	# and swallow a click on the node the player just chose.
	_refresh_tree_node_states()
	_update_tree_detail()


func _on_tree_buy_pressed() -> void:
	if tree_selected == "":
		return
	_buy_tree_node(tree_selected)


func _tree_effect_color(effect: String) -> Color:
	match effect:
		"party":
			return CAUi.GREEN
		"coin":
			return CAUi.GOLD
		"move":
			return Color(0.50, 0.83, 1.0)
		"attack":
			return CAUi.RED
		"pickup":
			return Color(0.79, 0.65, 1.0)
		"elves":
			return CAUi.race_color("elf")
		"orcs":
			return CAUi.race_color("orc")
		"humans":
			return CAUi.race_color("human")
		"dwarves":
			return CAUi.race_color("dwarf")
	return CAUi.TEXT


func _refresh_tree() -> void:
	if tree_grid_area == null:
		return
	var bounds := _tree_visible_bounds()
	tree_grid_area.custom_minimum_size = Vector2(bounds.size) * TREE_CELL
	tree_coins.text = "%s coins" % _format_coin_amount(coins)
	for child in tree_grid_area.get_children():
		tree_grid_area.remove_child(child)
		child.queue_free()
	tree_node_buttons.clear()
	for id in _tree_shown_ids():
		_add_tree_node_button(String(id), bounds.position)
	for cell in _tree_ghost_cells():
		_add_tree_ghost_slot(cell, bounds.position)
	_update_tree_hint()
	_update_tree_detail()


func _add_tree_node_button(id: String, origin: Vector2i) -> void:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if not nodes.has(id):
		return
	var node: Dictionary = nodes[id]
	var cell: Vector2i = node["cell"]
	var button := Button.new()
	button.add_theme_font_size_override("font_size", 10)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(_on_tree_node_pressed.bind(id))
	tree_grid_area.add_child(button)
	button.position = Vector2(cell.x - origin.x, cell.y - origin.y) * TREE_CELL
	button.size = Vector2(TREE_CELL - 6, TREE_CELL - 6)
	tree_node_buttons[id] = button
	_apply_tree_node_state(button, id)


func _add_tree_ghost_slot(cell: Vector2i, origin: Vector2i) -> void:
	var ghost := Label.new()
	ghost.text = "?"
	ghost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ghost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ghost.add_theme_font_size_override("font_size", 11)
	ghost.add_theme_color_override("font_color", Color(0.38, 0.44, 0.58))
	ghost.add_theme_stylebox_override("normal", CAUi.style_panel(Color(0.05, 0.07, 0.12, 0.55), Color(0.18, 0.22, 0.32, 0.65), 6, 0))
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tree_grid_area.add_child(ghost)
	ghost.position = Vector2(cell.x - origin.x, cell.y - origin.y) * TREE_CELL
	ghost.size = Vector2(TREE_CELL - 6, TREE_CELL - 6)


func _tree_node_caption(id: String) -> String:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if not nodes.has(id):
		return "?"
	var node: Dictionary = nodes[id]
	var info: Dictionary = CAConfig.SKILL_EFFECTS[String(node["effect"])]
	var effect := String(node["effect"])
	var second := CAUi.format_num(_tree_node_cost(id))
	if _tree_node_owned(id):
		second = "ACTIVE" if _tree_is_conditional(effect) and _conditional_active(effect) else "OWNED"
	return "%s\n%s" % [String(info["short"]), second]


func _tree_node_tooltip(id: String) -> String:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if not nodes.has(id):
		return ""
	var node: Dictionary = nodes[id]
	var info: Dictionary = CAConfig.SKILL_EFFECTS[String(node["effect"])]
	var tip := "%s · Lv %d of %d\n%s" % [
		String(info["label"]), int(node["level"]), int(info["max_level"]), String(info["desc"]),
	]
	if _tree_node_owned(id):
		tip += "\nACTIVE" if _tree_is_conditional(String(node["effect"])) and _conditional_active(String(node["effect"])) else "\nOWNED"
	else:
		var block_reason := _tree_buy_block_reason(id)
		if block_reason != "":
			tip += "\n" + block_reason
	return tip


func _apply_tree_node_state(button: Button, id: String) -> void:
	button.text = _tree_node_caption(id)
	button.tooltip_text = _tree_node_tooltip(id)
	_tree_style_node_button(button, id)


func _refresh_tree_node_states() -> void:
	for raw_id in tree_node_buttons.keys():
		var button: Button = tree_node_buttons[raw_id]
		if is_instance_valid(button):
			_apply_tree_node_state(button, String(raw_id))


func _focus_tree_selection() -> void:
	if tree_selected != "" and tree_node_buttons.has(tree_selected):
		var button: Button = tree_node_buttons[tree_selected]
		if is_instance_valid(button):
			button.grab_focus()
			return
	if tree_buy != null and tree_buy.visible and not tree_buy.disabled:
		tree_buy.grab_focus()
	elif tree_close != null:
		tree_close.grab_focus()


func _tree_style_node_button(button: Button, id: String) -> void:
	var owned := _tree_node_owned(id)
	var selected := id == tree_selected
	var blocked := not owned and _tree_buy_block_reason(id) != ""
	var normal_bg := CAUi.PANEL if owned else CAUi.PANEL_2
	var normal_border := CAUi.GREEN if owned else (CAUi.GOLD.darkened(0.35) if blocked else CAUi.LINE_2)
	var hover_border := CAUi.GREEN if owned and not selected else CAUi.ACCENT
	var normal := CAUi.style_panel(normal_bg, normal_border, 6, 3)
	var hover := CAUi.style_panel(Color(0.125, 0.165, 0.267), hover_border, 6, 3)
	var pressed := CAUi.style_panel(Color(0.165, 0.208, 0.337), hover_border, 6, 3)
	var focus := CAUi.style_panel(Color(0, 0, 0, 0), CAUi.GOLD, 6, 0)
	focus.set_border_width_all(2)
	if selected:
		normal = CAUi.style_panel(normal_bg, CAUi.ACCENT, 6, 3)
		hover = CAUi.style_panel(Color(0.125, 0.165, 0.267), CAUi.ACCENT, 6, 3)
		pressed = CAUi.style_panel(Color(0.165, 0.208, 0.337), CAUi.ACCENT, 6, 3)
		normal.set_border_width_all(2)
		hover.set_border_width_all(2)
		pressed.set_border_width_all(2)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	_tree_style_node_text(button, id)


## Effect-coloured label. Affordability is carried by the border and the BUY
## action, so the 10px label stays readable in every state.
func _tree_style_node_text(button: Button, id: String) -> void:
	var base := _tree_effect_color(String(CAConfig.SKILL_GRID["nodes"][id]["effect"]))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, base)


## Live refresh while the overlay is open (no rebuild, so clicks are not eaten).
func _update_tree_live() -> void:
	if tree_overlay == null or not tree_overlay.visible:
		return
	tree_coins.text = "%s coins" % _format_coin_amount(coins)
	_refresh_tree_node_states()
	_update_tree_hint()
	_update_tree_detail()


func _update_tree_hint() -> void:
	if tree_hint == null:
		return
	var total := CAConfig.SKILL_GRID["nodes"].size()
	if _tree_owned_ids().size() >= total:
		tree_hint.text = "All %d upgrades owned." % total
		return
	var centre := _tree_centre_id()
	if centre != "" and not _tree_node_owned(centre):
		tree_hint.text = "Buy the centre upgrade to reveal its neighbours.  ? = not revealed yet."
	else:
		tree_hint.text = "Select an upgrade to inspect it.  ? = not revealed yet."


func _update_tree_detail() -> void:
	if tree_detail_title == null:
		return
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if tree_selected == "" or not nodes.has(tree_selected):
		tree_detail_title.text = "Select an upgrade."
		tree_detail_title.add_theme_color_override("font_color", CAUi.MUTED)
		tree_detail_desc.text = ""
		tree_detail_status.text = ""
		tree_buy.visible = false
		tree_buy.disabled = true
		return
	var id := tree_selected
	var node: Dictionary = nodes[id]
	var effect := String(node["effect"])
	var info: Dictionary = CAConfig.SKILL_EFFECTS[effect]
	var owned := _tree_node_owned(id)
	var cost := _tree_node_cost(id)
	var block_reason := "" if owned else _tree_buy_block_reason(id)
	tree_detail_title.text = "%s · Lv %d of %d" % [String(info["label"]), int(node["level"]), int(info["max_level"])]
	tree_detail_title.add_theme_color_override("font_color", _tree_effect_color(effect))
	tree_detail_desc.text = String(info["desc"])
	var status_text := "OWNED" if owned else "Cost: %s" % CAUi.format_num(cost)
	var status_color := CAUi.GREEN if owned else CAUi.TEXT
	var conditional := _tree_is_conditional(effect)
	if not owned and block_reason != "":
		status_text += "\n" + block_reason
		status_color = CAUi.GOLD
	if conditional:
		# The four race conditionals also show their live activation state.
		var active := _conditional_active(effect)
		status_text += "\n%s — %d of 3 %s fielded" % ["ACTIVE" if active else "Not active", _race_count(_tree_conditional_race(effect)), effect]
		if owned:
			status_color = CAUi.GREEN if active else CAUi.MUTED
	tree_detail_status.text = status_text
	tree_detail_status.add_theme_color_override("font_color", status_color)
	tree_buy.visible = not owned
	if not owned:
		tree_buy.disabled = block_reason != ""
		tree_buy.text = "BUY · %s" % CAUi.format_num(cost)
		if block_reason != "":
			tree_buy.tooltip_text = block_reason
		else:
			tree_buy.tooltip_text = "Buy %s for %s coins." % [String(info["label"]), CAUi.format_num(cost)]


func _tree_conditional_race(id: String) -> String:
	match id:
		"elves":
			return "elf"
		"orcs":
			return "orc"
		"humans":
			return "human"
		"dwarves":
			return "dwarf"
	return ""


func _buy_tree_node(id: String) -> void:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	if not nodes.has(id):
		return
	if _tree_node_owned(id) or not _tree_node_revealed(id):
		return
	var prereq_reason := _tree_prerequisite_reason(id)
	if prereq_reason != "":
		_flash_status(prereq_reason)
		return
	var cost := _tree_node_cost(id)
	if coins < float(cost):
		_flash_status("Not enough coins.")
		return
	var guard_reason := _tree_rosterless_guard_reason(cost)
	if guard_reason != "":
		_flash_status(guard_reason)
		return
	var revealed_before := _tree_revealed_ids()
	coins -= float(cost)
	tree_owned[id] = true
	tree_selected = id
	_apply_tree_to_party()
	_refresh_ui()
	_refresh_tree()
	_focus_tree_selection.call_deferred()
	var newly_revealed := 0
	for other in _tree_revealed_ids():
		if not revealed_before.has(other):
			newly_revealed += 1
	var info: Dictionary = CAConfig.SKILL_EFFECTS[String(nodes[id]["effect"])]
	var message := ""
	if newly_revealed > 0:
		message = "%s bought — %d new upgrade%s revealed." % [
			String(info["label"]), newly_revealed, "" if newly_revealed == 1 else "s"
		]
	else:
		message = "%s bought — no new upgrades revealed here." % String(info["label"])
	tree_feedback.text = message
	_flash_status(message)
	_save_progress()


## Tolerant loader for saved tree state: Array of node ids (or a Dictionary
## whose keys are ids). Unknown ids are dropped, duplicates collapse, and an
## effect never ends up with more owned nodes than its max_level (the
## highest-level extras are dropped).
func _sanitize_tree_owned(raw) -> Dictionary:
	var nodes: Dictionary = CAConfig.SKILL_GRID["nodes"]
	var wanted := {}
	if typeof(raw) == TYPE_ARRAY:
		for entry in raw:
			if typeof(entry) != TYPE_STRING and typeof(entry) != TYPE_STRING_NAME:
				continue
			var entry_id := String(entry)
			if nodes.has(entry_id):
				wanted[entry_id] = true
	elif typeof(raw) == TYPE_DICTIONARY:
		for key in raw.keys():
			if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
				continue
			var key_id := String(key)
			if nodes.has(key_id):
				wanted[key_id] = true
	var owned := {}
	for effect in CAConfig.SKILL_EFFECTS.keys():
		var limit := int(CAConfig.SKILL_EFFECTS[effect]["max_level"])
		var granted := 0
		for id in CAConfig.nodes_for_effect(String(effect)):
			if granted >= limit:
				break
			if wanted.has(id):
				owned[id] = true
				granted += 1
	return owned


# ===========================================================================
#  Field / inventory actions
# ===========================================================================
func select_field(id: int) -> void:
	status_override = ""
	status_timer = 0.0
	selected_field_id = id
	selected_inv_key = ""
	field_dirty = true
	detail_dirty = true
	_refresh_ui()


func select_inv_key(key: String) -> void:
	status_override = ""
	status_timer = 0.0
	selected_inv_key = key
	selected_field_id = -1
	inv_dirty = true
	detail_dirty = true
	_refresh_ui()


## Clicking a party card only selects it. Moving a character to the inventory
## is an explicit action through the detail panel button.
func click_field(id: int) -> void:
	if _find_fighter(id) == null:
		return
	select_field(id)


## Clicking an inventory row only selects it. Adding a character to the party
## is an explicit action through the row's Add to party button.
func click_inv(key: String) -> void:
	if _inventory_find(key) == null:
		return
	select_inv_key(key)


func _on_bench_selected() -> void:
	if state != State.PREP or selected_field_id < 0:
		return
	var f := _find_fighter(selected_field_id)
	if f == null:
		return
	_inventory_add(f.role, f.race, f.level, f.tier, f.xp)
	field.erase(f)
	selected_field_id = -1
	field_dirty = true
	inv_dirty = true
	detail_dirty = true
	_refresh_ui()
	_flash_status("Moved %s to inventory." % String(CAConfig.ROLES[f.role]["name"]))
	_save_progress()


func _on_field_selected() -> void:
	if state != State.PREP or selected_inv_key == "":
		return
	if field.size() >= _party_limit():
		_flash_status(_party_full_reason())
		return
	var unit := _inventory_take_unit(selected_inv_key)
	if unit == null:
		return
	var fighter := _make_fighter(unit.role, unit.race, unit.level, _random_central_pos(), unit.tier, unit.xp)
	field.append(fighter)
	selected_field_id = fighter.id
	selected_inv_key = ""
	field_dirty = true
	inv_dirty = true
	detail_dirty = true
	_refresh_ui()
	_flash_status("Added %s to the party." % String(CAConfig.ROLES[fighter.role]["name"]))
	_save_progress()


func _on_inv_row_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		click_inv(key)


func _on_inv_field(key: String) -> void:
	if state != State.PREP:
		return
	if field.size() >= _party_limit():
		_flash_status(_party_full_reason())
		return
	var unit := _inventory_take_unit(key)
	if unit == null:
		return
	var fighter := _make_fighter(unit.role, unit.race, unit.level, _random_central_pos(), unit.tier, unit.xp)
	field.append(fighter)
	selected_field_id = fighter.id
	selected_inv_key = ""
	field_dirty = true
	inv_dirty = true
	detail_dirty = true
	_refresh_ui()
	_flash_status("Added %s to the party." % String(CAConfig.ROLES[fighter.role]["name"]))
	_save_progress()


func _on_inv_merge(key: String) -> void:
	if state != State.PREP:
		_flash_status("Merging is prep-only.")
		return
	var unit := _inventory_find(key)
	if unit == null:
		return
	selected_field_id = -1
	selected_inv_key = key
	_request_merge_for_unit(unit, "inventory")


func _on_arena_click(position: Vector2) -> void:
	var best: CAFighter = null
	var best_dist := 26.0 * 26.0
	for f in field:
		var distance := f.position.distance_squared_to(position)
		if distance < best_dist:
			best_dist = distance
			best = f
	if best != null:
		select_field(best.id)
	else:
		selected_field_id = -1
		selected_inv_key = ""
		field_dirty = true
		inv_dirty = true
		detail_dirty = true
		_refresh_ui()


func _random_central_pos() -> Vector2:
	var angle := randf() * TAU
	var radius := sqrt(randf()) * 70.0
	var center := _party_center()
	if center == Vector2.ZERO:
		center = camera_center
	return center + Vector2(cos(angle), sin(angle)) * radius


# ===========================================================================
#  Simulation — fighters
# ===========================================================================
func _update_fighters(delta: float) -> void:
	for f in field:
		_apply_fighter_mods(f)
	var total_speed := 0.0
	for f in field:
		total_speed += f.move_speed
	var team_speed := total_speed / float(field.size()) if not field.is_empty() else 0.0
	var volley := time < float(buffs["volley_until"])
	var volley_mult := float(CAConfig.SKILLS["volley"]["attack_speed_mult"]) if volley else 1.0
	var rage := time < float(buffs["rage_until"])
	var regen := 0.02 if _conditional_active("dwarves") else 0.0

	for f in field:
		f.hit_flash = maxf(0.0, f.hit_flash - delta)

		if not f.alive:
			continue

		if regen > 0.0:
			f.hp = minf(f.max_hp, f.hp + f.max_hp * regen * delta)

		f.skill1_timer -= delta * f.cooldown_mult
		if f.skill3 != "":
			f.skill3_timer -= delta * f.cooldown_mult
		f.attack_timer -= delta

		if f.attack_timer <= 0.0:
			var target: CAEnemy = nearest_enemy(f.position, f.attack_range)
			if target != null:
				_perform_attack(f, target, rage)
				f.attack_timer = f.attack_interval / (1.0 + float(run_buffs["attack_speed"])) / volley_mult

		var skill_1: CASkill = skills.get(f.skill1, null)
		if skill_1 != null and f.skill1_timer <= 0.0:
			if skill_1.cast(f, self):
				f.skill1_timer = skill_1.cooldown

		if f.skill3 != "":
			var skill_3: CASkill = skills.get(f.skill3, null)
			if skill_3 != null and f.skill3_timer <= 0.0:
				if skill_3.cast(f, self):
					f.skill3_timer = skill_3.cooldown

	_flock(delta, team_speed)


func _perform_attack(f: CAFighter, target: CAEnemy, rage: bool) -> void:
	var role_data: Dictionary = CAConfig.ROLES[f.role]
	var crit_chance := minf(1.0, f.crit + float(run_buffs["crit"]) + (float(CAConfig.SKILLS["rage"]["crit_bonus"]) if rage else 0.0))
	var is_crit := randf() < crit_chance
	var amount := f.damage * (float(CAConfig.COMBAT["crit_mult"]) if is_crit else 1.0)

	if String(role_data["projectile"]) != "":
		spawn_projectile(f.position, target, {
			"kind": String(role_data["projectile"]),
			"damage": amount,
			"crit": is_crit,
			"speed": float(role_data["projectile_speed"]),
			"radius": 6.0,
			"color": CAUi.role_color(f.role),
			"owner": f,
			"homing": true,
			"life": float(role_data.get("projectile_life", 1.6)),
		})
	else:
		hit_enemy(target, amount, f, is_crit)
		add_effect("slash", target.position, 26.0, CAUi.role_color(f.role), 0.18)


func _reset_flock() -> void:
	for f in field:
		f.velocity = Vector2.ZERO
	flock_center = _party_center()
	if flock_center == Vector2.ZERO:
		flock_center = CAConfig.WORLD["center"]
	last_party_center = flock_center
	flock_heading = Vector2(0.0, -1.0)
	camera_center = _clamp_camera(flock_center)
	_pick_flock_goal()


func _party_center() -> Vector2:
	var living_count := 0
	var living_center := Vector2.ZERO
	for f in field:
		if f.alive:
			living_count += 1
			living_center += f.position
	if living_count > 0:
		return living_center / float(living_count)
	if not field.is_empty():
		var all_center := Vector2.ZERO
		for f in field:
			all_center += f.position
		return all_center / float(field.size())
	return Vector2.ZERO


func _clamp_camera(position: Vector2) -> Vector2:
	var half := Vector2(float(CAConfig.ARENA["width"]), float(CAConfig.ARENA["height"])) * 0.5
	return Vector2(
		clampf(position.x, half.x, float(CAConfig.WORLD["width"]) - half.x),
		clampf(position.y, half.y, float(CAConfig.WORLD["height"]) - half.y)
	)


func _update_camera(delta: float) -> void:
	var target := _party_center()
	if target == Vector2.ZERO:
		return
	var blend := 1.0 - exp(-float(CAConfig.CAMERA["follow_speed"]) * delta)
	camera_center = camera_center.lerp(target, blend)
	camera_center = _clamp_camera(camera_center)


func _pick_flock_goal() -> void:
	var center := _party_center()
	if center == Vector2.ZERO:
		center = CAConfig.WORLD["center"]
	var margin := float(CAConfig.WORLD["margin"])
	var width := float(CAConfig.WORLD["width"])
	var height := float(CAConfig.WORLD["height"])
	var min_distance := float(CAConfig.FLOCK["goal_min_distance"])
	for _attempt in range(32):
		var candidate := Vector2(randf_range(margin, width - margin), randf_range(margin, height - margin))
		if candidate.distance_to(center) >= min_distance:
			flock_goal = candidate
			flock_goal_timer = 0.0
			return
	flock_goal = CAConfig.WORLD["center"]
	flock_goal_timer = 0.0


func _update_flock_goal(delta: float) -> void:
	flock_goal_timer += delta
	var center := _party_center()
	if flock_goal_timer >= float(CAConfig.FLOCK["goal_timeout"]):
		_pick_flock_goal()
	elif center != Vector2.ZERO and center.distance_to(flock_goal) <= float(CAConfig.FLOCK["arrive_radius"]):
		_pick_flock_goal()


func _steer(desired: Vector2, velocity: Vector2, max_force: float) -> Vector2:
	var force := desired - velocity
	if force.length() > max_force:
		force = force.normalized() * max_force
	return force


func _flock(delta: float, team_speed: float) -> void:
	if team_speed <= 0.01:
		return

	var living: Array[CAFighter] = []
	var center := Vector2.ZERO
	var average_velocity := Vector2.ZERO
	for f in field:
		if f.alive:
			living.append(f)
			center += f.position
			average_velocity += f.velocity
	if living.is_empty():
		return
	center /= float(living.size())
	average_velocity /= float(living.size())
	flock_center = center
	last_party_center = center
	if average_velocity.length() > 0.01:
		flock_heading = average_velocity.normalized()
	elif flock_heading.length_squared() < 0.0001:
		flock_heading = Vector2(0.0, -1.0)

	_update_flock_goal(delta)

	var max_speed := team_speed * (1.0 + float(run_buffs["move"]))
	var max_force := max_speed * float(CAConfig.FLOCK["max_force_mult"])
	var neighbor_radius := float(CAConfig.FLOCK["neighbor_radius"])
	var separation_radius := float(CAConfig.FLOCK["separation_radius"])
	var world_width := float(CAConfig.WORLD["width"])
	var world_height := float(CAConfig.WORLD["height"])
	var boundary_margin := float(CAConfig.FLOCK["boundary_margin"])
	var attract_radius := float(CAConfig.PICKUPS["coin_attract_radius"]) * _tree_pickup_mult()
	var enemy_avoid_radius := float(CAConfig.FLOCK["enemy_avoid_radius"])
	var enemy_avoid_weight := float(CAConfig.FLOCK["enemy_avoid_weight"])

	# Pickups: a boost item outranks coins; otherwise target the nearest coin.
	var pickup_target := Vector2.ZERO
	var pickup_weight := 0.0
	var stat_target := Vector2.ZERO
	var stat_best := INF
	var coin_target := Vector2.ZERO
	var coin_best := INF
	for p in pickups:
		var pickup_distance := center.distance_squared_to(p["pos"])
		if pickup_distance > attract_radius * attract_radius:
			continue
		if String(p["kind"]) == "stat":
			if pickup_distance < stat_best:
				stat_best = pickup_distance
				stat_target = p["pos"]
		elif pickup_distance < coin_best:
			coin_best = pickup_distance
			coin_target = p["pos"]
	if stat_best < INF:
		pickup_target = stat_target
		pickup_weight = float(CAConfig.PICKUPS["stat_weight"])
	elif coin_best < INF:
		pickup_target = coin_target
		pickup_weight = float(CAConfig.PICKUPS["coin_weight"])

	var accelerations := {}
	for f in living:
		var separation := Vector2.ZERO
		var alignment := Vector2.ZERO
		var cohesion := Vector2.ZERO
		var neighbor_count := 0
		var separation_count := 0
		for other in living:
			if other == f:
				continue
			var offset := f.position - other.position
			var distance := offset.length()
			if distance > 0.001 and distance < separation_radius:
				separation += offset / distance
				separation_count += 1
			if distance < neighbor_radius:
				alignment += other.velocity
				cohesion += other.position
				neighbor_count += 1

		var acceleration := Vector2.ZERO

		if separation_count > 0:
			acceleration += _steer(separation.normalized() * max_speed, f.velocity, max_force) * float(CAConfig.FLOCK["separation_weight"])

		if neighbor_count > 0 and alignment.length() > 0.01:
			acceleration += _steer(alignment.normalized() * max_speed, f.velocity, max_force) * float(CAConfig.FLOCK["alignment_weight"])

		if neighbor_count > 0:
			var cohesion_target := cohesion / float(neighbor_count)
			var cohesion_delta := cohesion_target - f.position
			if cohesion_delta.length() > 0.01:
				acceleration += _steer(cohesion_delta.normalized() * max_speed, f.velocity, max_force) * float(CAConfig.FLOCK["cohesion_weight"])

		var to_goal := flock_goal - f.position
		if to_goal.length() > 0.01:
			acceleration += _steer(to_goal.normalized() * max_speed, f.velocity, max_force) * float(CAConfig.FLOCK["seek_weight"])

		# Short-range enemy avoidance outranks pickups: when something gets
		# close, break off the coin/boost chase and move away from it.
		var enemy_threat := Vector2.ZERO
		var enemy_urgency := 0.0
		for enemy in enemies:
			var away := f.position - enemy.position
			var enemy_distance := away.length()
			if enemy_distance > 0.001 and enemy_distance < enemy_avoid_radius:
				var urgency := 1.0 - enemy_distance / enemy_avoid_radius
				enemy_threat += away / enemy_distance * (0.4 + urgency)
				enemy_urgency = maxf(enemy_urgency, urgency)
		var avoiding := enemy_urgency > 0.0
		if avoiding:
			acceleration += _steer(enemy_threat.normalized() * max_speed, f.velocity, max_force) * enemy_avoid_weight * (1.0 + enemy_urgency)

		# Ground pickups: gradually bend the flock toward dropped coins/boosts,
		# unless a nearby enemy has priority.
		if pickup_weight > 0.0 and not avoiding:
			var to_pickup := pickup_target - f.position
			if to_pickup.length() > 2.0:
				acceleration += _steer(to_pickup.normalized() * max_speed, f.velocity, max_force) * pickup_weight

		# Weak role-rank preference: melee ahead, mages middle, rangers behind.
		# Match the flock's velocity and add an offset correction, so a ranger
		# at the back still travels at the party's speed instead of being dragged.
		var rank := float(CAConfig.ROLES[f.role].get("rank", 0.0))
		var role_target := flock_center + flock_heading * rank
		var role_offset := role_target - f.position
		var role_desired := average_velocity + role_offset * float(CAConfig.FLOCK["role_gain"])
		role_desired = role_desired.limit_length(max_speed)
		acceleration += _steer(role_desired, f.velocity, max_force) * float(CAConfig.FLOCK["role_weight"])

		var boundary := Vector2.ZERO
		if f.position.x < boundary_margin:
			boundary.x += 1.0
		elif f.position.x > world_width - boundary_margin:
			boundary.x -= 1.0
		if f.position.y < boundary_margin:
			boundary.y += 1.0
		elif f.position.y > world_height - boundary_margin:
			boundary.y -= 1.0
		if boundary.length() > 0.01:
			acceleration += _steer(boundary.normalized() * max_speed, f.velocity, max_force) * float(CAConfig.FLOCK["boundary_weight"])

		if acceleration.length() > max_force:
			acceleration = acceleration.normalized() * max_force
		accelerations[f.id] = acceleration

	var velocities := {}
	for f in living:
		var acceleration: Vector2 = accelerations.get(f.id, Vector2.ZERO)
		velocities[f.id] = (f.velocity + acceleration * delta).limit_length(max_speed)

	# Cruise floor: keep the party from stalling when opposing steering forces
	# cancel each other out. While a threat is close, point the floor away from
	# it instead of toward a pickup.
	var flock_direction := flock_heading
	var group_threat := Vector2.ZERO
	for enemy in enemies:
		var away := center - enemy.position
		var enemy_distance := away.length()
		if enemy_distance > 0.001 and enemy_distance < enemy_avoid_radius * 1.3:
			group_threat += away / enemy_distance
	if group_threat.length() > 0.01:
		flock_direction = group_threat.normalized()
	elif pickup_weight > 0.0:
		var to_pickup_group := pickup_target - center
		if to_pickup_group.length() > 1.0:
			flock_direction = to_pickup_group.normalized()
	else:
		var to_goal_group := flock_goal - center
		if to_goal_group.length() > 1.0:
			flock_direction = to_goal_group.normalized()
	var average_speed := 0.0
	for f in living:
		var speed_vector: Vector2 = velocities[f.id]
		average_speed += speed_vector.length()
	average_speed /= float(living.size())
	var minimum_cruise := max_speed * float(CAConfig.FLOCK["min_cruise_fraction"])
	if average_speed < minimum_cruise and flock_direction.length_squared() > 0.0001:
		var boost := flock_direction * (minimum_cruise - average_speed)
		for f in living:
			var current: Vector2 = velocities[f.id]
			velocities[f.id] = (current + boost).limit_length(max_speed)

	for f in living:
		var velocity: Vector2 = velocities[f.id]
		if velocity.length() < minimum_cruise:
			var direction := velocity.normalized() if velocity.length() > 0.001 else flock_direction
			if direction.length_squared() < 0.0001:
				direction = flock_heading
			velocity = direction * minimum_cruise
		f.velocity = velocity
		f.position += velocity * delta
		f.position.x = clampf(f.position.x, 24.0, world_width - 24.0)
		f.position.y = clampf(f.position.y, 24.0, world_height - 24.0)


# ===========================================================================
#  Simulation — enemies
# ===========================================================================
func _update_spawns(delta: float) -> void:
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	var interval := maxf(
		float(CAConfig.ENEMIES["spawn_interval_min"]),
		float(CAConfig.ENEMIES["base_spawn_interval"]) / (1.0 + float(wave) * float(CAConfig.ENEMIES["spawn_interval_decay"]))
	)
	spawn_timer = interval
	var count := 1 + int(floor(float(wave) / float(CAConfig.ENEMIES["spawn_count_every"])))
	for i in range(count):
		if enemies.size() >= int(CAConfig.ENEMIES["max_active"]):
			break
		_spawn_enemy()


func _pick_enemy_type() -> String:
	var total := 0.0
	var entries: Array = []
	for type_id in CAConfig.ENEMIES["types"].keys():
		var data: Dictionary = CAConfig.ENEMIES["types"][type_id]
		var weight := float(data["weight"])
		if type_id == "runner":
			weight += float(wave) * 1.2
		elif type_id == "brute":
			weight += float(wave) * 2.0
		total += weight
		entries.append({"id": type_id, "up_to": total})
	var roll := randf() * total
	for entry in entries:
		if roll < float(entry["up_to"]):
			return String(entry["id"])
	return "grunt"


func _spawn_enemy() -> void:
	var type_id := _pick_enemy_type()
	var data: Dictionary = CAConfig.ENEMIES["types"][type_id]
	var hp := float(CAConfig.ENEMIES["base_hp"]) * pow(float(CAConfig.ENEMIES["hp_growth"]), float(wave)) * float(data["hp_mult"])
	var damage := float(CAConfig.ENEMIES["base_damage"]) * pow(float(CAConfig.ENEMIES["damage_growth"]), float(wave)) * float(data["dmg_mult"])
	var speed := float(CAConfig.ENEMIES["base_speed"]) * pow(float(CAConfig.ENEMIES["speed_growth"]), float(wave)) * float(data["speed_mult"])
	var coin := 1

	var center := _party_center()
	if center == Vector2.ZERO:
		center = CAConfig.WORLD["center"]
	var view_radius := Vector2(float(CAConfig.ARENA["width"]), float(CAConfig.ARENA["height"])).length() * 0.5
	var min_radius := view_radius * 1.12
	var max_radius := min_radius + 240.0
	var angle := randf() * TAU
	var radius := randf_range(min_radius, max_radius)
	var x := center.x + cos(angle) * radius
	var y := center.y + sin(angle) * radius
	x = clampf(x, 30.0, float(CAConfig.WORLD["width"]) - 30.0)
	y = clampf(y, 30.0, float(CAConfig.WORLD["height"]) - 30.0)

	var enemy := CAEnemy.new()
	enemy.id = next_id
	next_id += 1
	enemy.type_id = type_id
	enemy.position = Vector2(x, y)
	enemy.hp = hp
	enemy.max_hp = hp
	enemy.damage = damage
	enemy.speed = speed * float(CAConfig.GLOBAL["move_mult"])
	enemy.coin = coin
	enemy.radius = float(data["radius"])
	enemy.shape = String(data["shape"])
	enemy.color = data["color"]
	enemy.jitter = randf() * TAU
	enemies.append(enemy)


func _update_enemies(delta: float) -> void:
	var alive_fighters: Array[CAFighter] = []
	var current_center := Vector2.ZERO
	for f in field:
		if f.alive:
			alive_fighters.append(f)
			current_center += f.position
	if not alive_fighters.is_empty():
		current_center /= float(alive_fighters.size())
		last_party_center = current_center
	var fallback := last_party_center
	if fallback == Vector2.ZERO:
		fallback = CAConfig.WORLD["center"]

	for e in enemies:
		e.hit_flash = maxf(0.0, e.hit_flash - delta)

		if e.knockback.length() > 1.0:
			e.position += e.knockback * delta
			e.knockback = e.knockback.move_toward(Vector2.ZERO, float(CAConfig.ENEMIES["knockback_decay"]) * delta)
			e.position.x = clampf(e.position.x, 10.0, float(CAConfig.WORLD["width"]) - 10.0)
			e.position.y = clampf(e.position.y, 10.0, float(CAConfig.WORLD["height"]) - 10.0)
			continue

		var target: CAFighter = null
		var best := INF
		for f in alive_fighters:
			var distance := e.position.distance_squared_to(f.position)
			if distance < best:
				best = distance
				target = f

		var target_x := fallback.x
		var target_y := fallback.y
		if target != null:
			target_x = target.position.x
			target_y = target.position.y
			var distance := sqrt(best)
			if distance <= float(CAConfig.ENEMIES["attack_range"]) + e.radius:
				e.attack_timer -= delta
				if e.attack_timer <= 0.0:
					e.attack_timer = float(CAConfig.ENEMIES["attack_interval"])
					_damage_fighter(target, e.damage)
				continue

		var angle := atan2(target_y - e.position.y, target_x - e.position.x) + sin(time * 2.0 + e.jitter) * 0.18
		e.position += Vector2(cos(angle), sin(angle)) * e.speed * delta
		e.position.x = clampf(e.position.x, 10.0, float(CAConfig.WORLD["width"]) - 10.0)
		e.position.y = clampf(e.position.y, 10.0, float(CAConfig.WORLD["height"]) - 10.0)


func _damage_fighter(f: CAFighter, amount: float) -> void:
	if not f.alive:
		return
	var armor := clampf(float(run_buffs["armor"]), 0.0, 0.75)
	var real := amount * f.damage_taken * (1.0 - armor)
	f.hp -= real
	f.hit_flash = 0.12
	_add_damage_text(f.position + Vector2(0.0, -26.0), str(int(round(real))), Color(1.0, 0.54, 0.54), false)
	if f.hp <= 0.0:
		_kill_fighter(f)


func _kill_fighter(f: CAFighter) -> void:
	f.hp = 0.0
	f.alive = false
	add_effect("ko", f.position, 30.0, CAUi.RED, 0.7)
	_add_damage_text(f.position + Vector2(0.0, -32.0), "LOST", CAUi.RED, true)
	if selected_field_id == f.id:
		selected_field_id = -1
	field.erase(f)
	field_dirty = true
	inv_dirty = true
	detail_dirty = true


# ===========================================================================
#  Projectiles & combat API
# ===========================================================================
func _build_enemy_grid() -> void:
	enemy_grid.clear()
	for e in enemies:
		if e.dead:
			continue
		var key := Vector2i(int(e.position.x / 64.0), int(e.position.y / 64.0))
		if not enemy_grid.has(key):
			enemy_grid[key] = []
		enemy_grid[key].append(e)


func _find_enemy_hit(position: Vector2, radius: float) -> CAEnemy:
	var cell := Vector2i(int(position.x / 64.0), int(position.y / 64.0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key := cell + Vector2i(dx, dy)
			if not enemy_grid.has(key):
				continue
			for e in enemy_grid[key]:
				if e.dead:
					continue
				if e.position.distance_to(position) <= radius + e.radius:
					return e
	return null


func _update_projectiles(delta: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		var position: Vector2 = p["pos"]
		var velocity: Vector2 = p["vel"]
		var speed := float(p["speed"])

		if bool(p["homing"]):
			var target = p["target"]
			if target != null and not target.dead:
				var desired: Vector2 = (target.position - position).normalized() * speed
				velocity = velocity.lerp(desired, minf(1.0, delta * 12.0))

		position += velocity * delta
		p["pos"] = position
		p["vel"] = velocity
		p["life"] = float(p["life"]) - delta

		if float(p["life"]) <= 0.0:
			if float(p["aoe"]) > 0.0:
				_explode_projectile(p)
			projectiles.remove_at(i)
			continue

		var hit := _find_enemy_hit(position, float(p["radius"]))
		if hit != null:
			if float(p["aoe"]) > 0.0:
				_explode_projectile(p)
			else:
				hit_enemy(hit, float(p["damage"]), p["owner"], bool(p["crit"]))
			projectiles.remove_at(i)


func _explode_projectile(p: Dictionary) -> void:
	var position: Vector2 = p["pos"]
	var radius := float(p["aoe"])
	add_effect("burst", position, radius, p["color"], 0.3)
	for e in enemies.duplicate():
		if e.dead:
			continue
		if e.position.distance_to(position) <= radius + e.radius:
			hit_enemy(e, float(p["damage"]), p["owner"], bool(p["crit"]))


func enemies_in_radius(position: Vector2, radius: float) -> Array:
	var result: Array = []
	for e in enemies:
		if e.dead:
			continue
		if e.position.distance_to(position) <= radius:
			result.append(e)
	return result


func nearest_enemy(position: Vector2, max_distance: float) -> CAEnemy:
	var best: CAEnemy = null
	var best_distance := max_distance * max_distance
	for e in enemies:
		if e.dead:
			continue
		var distance := e.position.distance_squared_to(position)
		if distance < best_distance:
			best_distance = distance
			best = e
	return best


func hit_enemy(enemy: CAEnemy, amount: float, _source, crit: bool) -> void:
	if enemy == null or enemy.dead:
		return
	var real := amount * (1.0 + float(run_buffs["damage"]))
	enemy.hp -= real
	enemy.hit_flash = 0.12
	_add_damage_text(enemy.position + Vector2(0.0, -enemy.radius - 4.0), str(int(round(real))), CAUi.GOLD if crit else CAUi.TEXT, crit)
	if enemy.hp <= 0.0:
		_kill_enemy(enemy)


func _kill_enemy(enemy: CAEnemy) -> void:
	if enemy.dead:
		return
	enemy.dead = true
	var gain := float(enemy.coin) * money_mult * _tree_coin_mult()
	kills += 1
	_grant_kill_xp()
	_spawn_coin(enemy.position, gain)
	if randf() < float(CAConfig.PICKUPS["stat_drop_chance"]):
		_spawn_stat_pickup(enemy.position)
	add_effect("burst", enemy.position, enemy.radius + 10.0, enemy.color, 0.25)
	enemies.erase(enemy)


func _grant_kill_xp() -> void:
	var living := 0
	for f in field:
		if f.alive:
			living += 1
	if living <= 0:
		return
	var amount := float(CAConfig.XP["per_kill"]) * _xp_gain_multiplier(living)
	if amount <= 0.0:
		return
	for f in field:
		if f.alive:
			_grant_xp(f, amount)


func _grant_xp(f: CAFighter, amount: float) -> void:
	var max_level := int(CAConfig.LEVEL["max"])
	if f.level >= max_level:
		f.xp = 0.0
		return
	f.xp += amount
	var gained := 0
	while f.level < max_level:
		var need := float(f.xp_required())
		if need <= 0.0 or f.xp + 0.000001 < need:
			break
		f.xp -= need
		var old_max := f.max_hp
		f.level += 1
		gained += 1
		_apply_fighter_mods(f)
		f.hp = minf(f.max_hp, f.hp + maxf(0.0, f.max_hp - old_max))
		if f.level >= max_level:
			f.xp = 0.0
			break
	if f.xp < 0.0:
		f.xp = 0.0
	if gained > 0:
		add_effect("ring", f.position, 34.0, CAUi.GREEN, 0.45)
		var level_text := "MAX LEVEL" if f.level >= max_level else "LEVEL %d" % f.level
		_add_damage_text(f.position + Vector2(0.0, -30.0), level_text, CAUi.GREEN, true)
		detail_dirty = true
		_save_progress()


func _spawn_coin(position: Vector2, value: float) -> void:
	if pickups.size() >= int(CAConfig.PICKUPS["max"]):
		pickups.pop_front()
	pickups.append({
		"kind": "coin",
		"pos": position,
		"value": value,
		"stat": "",
		"color": CAUi.GOLD,
		"t": 0.0,
	})


func _spawn_stat_pickup(position: Vector2) -> void:
	var stats: Dictionary = CAConfig.PICKUPS["stats"]
	var types: Array = stats.keys()
	var type := String(types[randi_range(0, types.size() - 1)])
	var data: Dictionary = stats[type]
	if pickups.size() >= int(CAConfig.PICKUPS["max"]):
		pickups.pop_front()
	pickups.append({
		"kind": "stat",
		"pos": position + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
		"value": 0,
		"stat": type,
		"color": data["color"],
		"label": String(data["label"]),
		"t": 0.0,
	})


func _collect_pickups() -> void:
	if pickups.is_empty():
		return
	var living: Array[CAFighter] = []
	for f in field:
		if f.alive:
			living.append(f)
	if living.is_empty():
		return
	for i in range(pickups.size() - 1, -1, -1):
		var pickup: Dictionary = pickups[i]
		var pickup_pos: Vector2 = pickup["pos"]
		var pickup_color: Color = pickup["color"]
		var is_coin := String(pickup["kind"]) == "coin"
		var radius := (float(CAConfig.PICKUPS["coin_radius"]) if is_coin else float(CAConfig.PICKUPS["stat_radius"])) * _tree_pickup_mult()
		var nearest: CAFighter = null
		var best := radius * radius
		for f in living:
			var distance := f.position.distance_squared_to(pickup_pos)
			if distance < best:
				best = distance
				nearest = f
		if nearest == null:
			continue
		if is_coin:
			var value := float(pickup["value"])
			_spawn_coin_flight(pickup_pos, value)
			_add_damage_text(pickup_pos + Vector2(0.0, -14.0), "+" + _format_coin_amount(value), CAUi.GOLD, false)
			add_effect("ring", pickup_pos, 18.0, CAUi.GOLD, 0.3)
		else:
			_apply_stat_pickup(String(pickup["stat"]))
			_add_damage_text(pickup_pos + Vector2(0.0, -14.0), String(pickup["label"]), pickup_color, true)
			add_effect("burst", pickup_pos, 24.0, pickup_color, 0.4)
		pickups.remove_at(i)


func _apply_stat_pickup(type: String) -> void:
	var data: Dictionary = CAConfig.PICKUPS["stats"][type]
	var amount := float(data["amount"])
	if type == "armor":
		run_buffs["armor"] = minf(0.75, float(run_buffs["armor"]) + amount)
	elif type == "crit":
		run_buffs["crit"] = minf(0.5, float(run_buffs["crit"]) + amount)
	else:
		run_buffs[type] = float(run_buffs[type]) + amount
	_flash_status("%s +%d%%" % [String(data["label"]), int(round(amount * 100.0))])


func _reset_run_buffs() -> void:
	run_buffs = {"damage": 0.0, "attack_speed": 0.0, "move": 0.0, "crit": 0.0, "armor": 0.0}


func spawn_projectile(from: Vector2, target: CAEnemy, opts: Dictionary) -> void:
	if projectiles.size() >= int(CAConfig.PROJECTILES["max"]):
		return
	var speed := float(opts.get("speed", 400.0))
	var direction := (target.position - from).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	projectiles.append({
		"pos": from,
		"vel": direction * speed,
		"speed": speed,
		"damage": float(opts.get("damage", 1.0)),
		"crit": bool(opts.get("crit", false)),
		"kind": String(opts.get("kind", "orb")),
		"color": opts.get("color", CAUi.TEXT),
		"radius": float(opts.get("radius", 5.0)),
		"homing": bool(opts.get("homing", true)),
		"target": target,
		"owner": opts.get("owner", null),
		"aoe": float(opts.get("aoe", 0.0)),
		"life": float(opts.get("life", 1.6)),
	})


func spawn_projectile_dir(from: Vector2, angle: float, opts: Dictionary) -> void:
	if projectiles.size() >= int(CAConfig.PROJECTILES["max"]):
		return
	var speed := float(opts.get("speed", 400.0))
	projectiles.append({
		"pos": from,
		"vel": Vector2(cos(angle), sin(angle)) * speed,
		"speed": speed,
		"damage": float(opts.get("damage", 1.0)),
		"crit": bool(opts.get("crit", false)),
		"kind": String(opts.get("kind", "orb")),
		"color": opts.get("color", CAUi.TEXT),
		"radius": float(opts.get("radius", 5.0)),
		"homing": false,
		"target": null,
		"owner": opts.get("owner", null),
		"aoe": float(opts.get("aoe", 0.0)),
		"life": float(opts.get("life", 1.2)),
	})


func apply_team_buff(buff_id: String, duration: float) -> void:
	var until := time + duration
	if buff_id == "rage":
		buffs["rage_until"] = maxf(float(buffs["rage_until"]), until)
	elif buff_id == "volley":
		buffs["volley_until"] = maxf(float(buffs["volley_until"]), until)


func add_effect(kind: String, position: Vector2, radius: float, color: Color, duration: float) -> void:
	if effects.size() >= int(CAConfig.FX["max_effects"]):
		effects.pop_front()
	effects.append({
		"type": kind,
		"pos": position,
		"radius": radius,
		"color": color,
		"t": 0.0,
		"duration": duration,
	})


func _add_damage_text(position: Vector2, text: String, color: Color, crit: bool) -> void:
	if damage_texts.size() >= int(CAConfig.FX["max_damage_texts"]):
		damage_texts.pop_front()
	damage_texts.append({
		"pos": position,
		"text": text,
		"color": color,
		"t": 0.0,
		"duration": 0.8,
		"crit": crit,
	})


func _update_effects(delta: float) -> void:
	for i in range(effects.size() - 1, -1, -1):
		var effect: Dictionary = effects[i]
		effect["t"] = float(effect["t"]) + delta
		if float(effect["t"]) >= float(effect["duration"]):
			effects.remove_at(i)


func _update_damage_texts(delta: float) -> void:
	for i in range(damage_texts.size() - 1, -1, -1):
		var text: Dictionary = damage_texts[i]
		text["t"] = float(text["t"]) + delta
		var position: Vector2 = text["pos"]
		position.y -= 26.0 * delta
		text["pos"] = position
		if float(text["t"]) >= float(text["duration"]):
			damage_texts.remove_at(i)


func _spawn_coin_flight(world_position: Vector2, value: float) -> void:
	var start := world_position
	if arena != null:
		start = arena.world_to_global(world_position)
	coin_fly.append({
		"start": start,
		"value": value,
		"age": 0.0,
		"duration": float(CAConfig.COIN_FLY["duration"]),
		"radius": float(CAConfig.COIN_FLY["radius"]),
	})


func _update_coin_fly(delta: float) -> void:
	if coin_fly.is_empty():
		return
	for i in range(coin_fly.size() - 1, -1, -1):
		var entry: Dictionary = coin_fly[i]
		entry["age"] = float(entry["age"]) + delta
		if float(entry["age"]) >= float(entry["duration"]):
			coins += float(entry["value"])
			coin_fly.remove_at(i)
	_forfeit_free_capsule_if_affordable()


func _flush_coin_fly() -> void:
	for entry in coin_fly:
		coins += float(entry["value"])
	coin_fly.clear()
	_forfeit_free_capsule_if_affordable()


func _coin_target_position() -> Vector2:
	if lbl_coins == null:
		return Vector2.ZERO
	return lbl_coins.get_global_rect().get_center()


## Position along the coin flight at normalized time t. The path is a circular
## arc: both endpoints are slerped around a pivot below the chord, so the coin
## bows upward while it flies to the counter.
func _coin_fly_position(entry: Dictionary, t: float) -> Vector2:
	var from: Vector2 = entry["start"]
	var to := _coin_target_position()
	var delta := to - from
	if delta.length() < 0.5:
		return to
	var mid := (from + to) * 0.5
	var perp := delta.orthogonal().normalized()
	if perp.y < 0.0:
		perp = -perp
	var bend := minf(delta.length() * float(CAConfig.COIN_FLY["arc_fraction"]), float(CAConfig.COIN_FLY["arc_max"]))
	var pivot := mid + perp * bend
	var a := from - pivot
	var b := to - pivot
	var w := t * t * (3.0 - 2.0 * t)
	return pivot + a.slerp(b, w)


# ===========================================================================
#  Progress saving
# ===========================================================================
func _coin_fly_value() -> float:
	var total := 0.0
	for entry in coin_fly:
		total += float(entry["value"])
	return total


func _unit_to_save(unit: CAFighter, with_runtime: bool) -> Dictionary:
	var data := {
		"role": unit.role,
		"race": unit.race,
		"level": unit.level,
		"xp": unit.xp,
		"tier": unit.tier,
	}
	if with_runtime:
		data["hp"] = unit.hp
		data["pos"] = [unit.position.x, unit.position.y]
		data["attack_timer"] = unit.attack_timer
		data["skill1_timer"] = unit.skill1_timer
		data["skill3_timer"] = unit.skill3_timer
	return data


func _enemy_to_save(enemy: CAEnemy) -> Dictionary:
	return {
		"type_id": enemy.type_id,
		"pos": [enemy.position.x, enemy.position.y],
		"hp": enemy.hp,
		"max_hp": enemy.max_hp,
		"damage": enemy.damage,
		"speed": enemy.speed,
		"coin": enemy.coin,
		"attack_timer": enemy.attack_timer,
		"knockback": [enemy.knockback.x, enemy.knockback.y],
		"jitter": enemy.jitter,
	}


func _pickup_to_save(pickup: Dictionary) -> Dictionary:
	var pos: Vector2 = pickup["pos"]
	return {
		"kind": String(pickup.get("kind", "coin")),
		"pos": [pos.x, pos.y],
		"value": float(pickup.get("value", 0.0)),
		"stat": String(pickup.get("stat", "")),
	}


func _save_progress() -> void:
	if not is_node_ready():
		return
	var phase := "prep"
	if state == State.RUNNING:
		phase = "running"
	elif state == State.GAMEOVER:
		phase = "gameover"
	var meta := {
		"coins": coins + _coin_fly_value(),
		"best_wave": best_wave,
		"best_level": best_level,
		"capsules_bought": capsules_bought,
		"capsule_stock": capsule_stock,
		"free_capsule_ready": free_capsule_ready,
		"quick_buy": quick_buy,
		"tree_owned": _tree_owned_ids(),
		"pending": pending.duplicate(true),
	}
	var run_state := {
		"phase": phase,
		"time": time,
		"run_level": run_level,
		"wave_clock": wave_clock,
		"level_spawn_remaining": level_spawn_remaining,
		"level_clear_timer_active": level_clear_timer_active,
		"level_clear_timer": level_clear_timer,
		"kills": kills,
		"spawn_timer": spawn_timer,
		"level_prompt_open": level_prompt_open,
		"run_to_death": run_to_death,
		"rage_until": float(buffs["rage_until"]),
		"volley_until": float(buffs["volley_until"]),
		"run_buffs": run_buffs.duplicate(true),
	}
	var party: Array = []
	for f in field:
		party.append(_unit_to_save(f, true))
	var inv: Array = []
	for unit in inventory:
		inv.append(_unit_to_save(unit, false))
	var saved_enemies: Array = []
	for enemy in enemies:
		saved_enemies.append(_enemy_to_save(enemy))
	var saved_pickups: Array = []
	for pickup in pickups:
		saved_pickups.append(_pickup_to_save(pickup))
	CASaveData.write_save({
		"meta": meta,
		"state": run_state,
		"party": party,
		"inventory": inv,
		"enemies": saved_enemies,
		"pickups": saved_pickups,
	})


## Turns one saved character record into a validated record. Content ids are
## kept as strings; unknown roles/races fall back to the first configured one
## instead of discarding the character. Progression values are clamped to the
## current caps, so balance changes and new content never invalidate a save.
func _sanitize_unit_data(raw) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var role := String(raw.get("role", ""))
	var race := String(raw.get("race", ""))
	if not CAConfig.ROLES.has(role):
		var fallback_role := String(CAConfig.ROLES.keys()[0])
		push_warning("Capsule Arena save: unknown role '%s' -> '%s'." % [role, fallback_role])
		role = fallback_role
	if not CAConfig.RACES.has(race):
		var fallback_race := String(CAConfig.RACES.keys()[0])
		push_warning("Capsule Arena save: unknown race '%s' -> '%s'." % [race, fallback_race])
		race = fallback_race
	var level := clampi(int(raw.get("level", 1)), 1, int(CAConfig.LEVEL["max"]))
	var tier := clampi(int(raw.get("tier", 0)), 0, int(CAConfig.TIER["max"]))
	var xp := maxf(0.0, float(raw.get("xp", 0.0)))
	var need := _xp_required_for_level(level)
	if need <= 0:
		xp = 0.0
	else:
		xp = minf(xp, maxf(0.0, float(need) - 0.001))
	return {"role": role, "race": race, "level": level, "tier": tier, "xp": xp}


func _saved_unit_position(raw) -> Vector2:
	var world_w := float(CAConfig.WORLD["width"])
	var world_h := float(CAConfig.WORLD["height"])
	var pos_data = null
	if typeof(raw) == TYPE_DICTIONARY:
		pos_data = raw.get("pos", null)
	if typeof(pos_data) == TYPE_ARRAY and pos_data.size() >= 2:
		return Vector2(
			clampf(float(pos_data[0]), 24.0, world_w - 24.0),
			clampf(float(pos_data[1]), 24.0, world_h - 24.0)
		)
	return Vector2(world_w * 0.5, world_h * 0.5)


func _append_saved_enemy(raw) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var type_id := String(raw.get("type_id", "grunt"))
	if not CAConfig.ENEMIES["types"].has(type_id):
		type_id = String(CAConfig.ENEMIES["types"].keys()[0])
	var type_data: Dictionary = CAConfig.ENEMIES["types"][type_id]
	var enemy := CAEnemy.new()
	enemy.id = next_id
	next_id += 1
	enemy.type_id = type_id
	enemy.position = _saved_unit_position(raw)
	enemy.hp = maxf(1.0, float(raw.get("hp", 1.0)))
	enemy.max_hp = maxf(enemy.hp, float(raw.get("max_hp", enemy.hp)))
	enemy.damage = maxf(0.0, float(raw.get("damage", float(CAConfig.ENEMIES["base_damage"]) * float(type_data["dmg_mult"]))))
	enemy.speed = maxf(0.0, float(raw.get("speed", float(CAConfig.ENEMIES["base_speed"]) * float(type_data["speed_mult"]) * float(CAConfig.GLOBAL["move_mult"]))))
	enemy.coin = maxi(1, int(raw.get("coin", 1)))
	enemy.radius = float(type_data["radius"])
	enemy.shape = String(type_data["shape"])
	enemy.color = type_data["color"]
	enemy.attack_timer = maxf(0.0, float(raw.get("attack_timer", 0.0)))
	enemy.jitter = float(raw.get("jitter", 0.0))
	var kb = raw.get("knockback", null)
	if typeof(kb) == TYPE_ARRAY and kb.size() >= 2:
		enemy.knockback = Vector2(float(kb[0]), float(kb[1]))
	enemies.append(enemy)


func _append_saved_pickup(raw) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var kind := String(raw.get("kind", "coin"))
	var pos := _saved_unit_position(raw)
	if kind == "coin":
		pickups.append({
			"kind": "coin",
			"pos": pos,
			"value": maxf(0.0, float(raw.get("value", 1.0))),
			"stat": "",
			"color": CAUi.GOLD,
			"t": 0.0,
		})
	elif kind == "stat":
		var stat := String(raw.get("stat", ""))
		if not CAConfig.PICKUPS["stats"].has(stat):
			return
		var type_data: Dictionary = CAConfig.PICKUPS["stats"][stat]
		pickups.append({
			"kind": "stat",
			"pos": pos,
			"value": 0,
			"stat": stat,
			"color": type_data["color"],
			"label": String(type_data["label"]),
			"t": 0.0,
		})


func _load_progress() -> bool:
	var data := CASaveData.read_save()
	if data.is_empty():
		return false
	var meta: Dictionary = {}
	var raw_meta = data.get("meta", null)
	if typeof(raw_meta) == TYPE_DICTIONARY:
		meta = raw_meta
	var state_data: Dictionary = {}
	var raw_state = data.get("state", null)
	if typeof(raw_state) == TYPE_DICTIONARY:
		state_data = raw_state
	var saved_party: Array = []
	var raw_party = data.get("party", null)
	if typeof(raw_party) == TYPE_ARRAY:
		saved_party = raw_party
	var saved_inventory: Array = []
	var raw_inventory = data.get("inventory", null)
	if typeof(raw_inventory) == TYPE_ARRAY:
		saved_inventory = raw_inventory
	var saved_enemies: Array = []
	var raw_enemies = data.get("enemies", null)
	if typeof(raw_enemies) == TYPE_ARRAY:
		saved_enemies = raw_enemies
	var saved_pickups: Array = []
	var raw_pickups = data.get("pickups", null)
	if typeof(raw_pickups) == TYPE_ARRAY:
		saved_pickups = raw_pickups

	# Clear the in-memory session before applying the save.
	field.clear()
	inventory.clear()
	enemies.clear()
	projectiles.clear()
	effects.clear()
	damage_texts.clear()
	pickups.clear()
	coin_fly.clear()
	_reset_run_buffs()
	buffs = {"rage_until": 0.0, "volley_until": 0.0}
	time = 0.0
	wave = 0
	wave_clock = 0.0
	run_level = 1
	level_spawn_remaining = 0.0
	level_clear_timer_active = false
	level_clear_timer = 0.0
	kills = 0
	spawn_timer = 0.0
	level_prompt_open = false
	run_to_death = false
	next_id = 1
	selected_field_id = -1
	selected_inv_key = ""
	gameover_level = 0
	best_level = 0
	state = State.PREP
	status_override = ""
	status_timer = 0.0
	quick_popup.visible = false
	quick_popup_timer = 0.0
	gameover_overlay.visible = false
	result_overlay.visible = false
	bulk_overlay.visible = false
	merge_overlay.visible = false
	level_overlay.visible = false
	run_mode_overlay.visible = false
	merge_pending = {}
	merge_all_mode = false
	merge_all_done = 0
	save_timer = 0.0

	coins = maxf(0.0, float(meta.get("coins", 0.0)))
	best_wave = maxi(0, int(meta.get("best_wave", 0)))
	best_level = maxi(0, int(meta.get("best_level", int(best_wave / _waves_per_level()))))
	capsules_bought = maxi(0, int(meta.get("capsules_bought", 0)))
	capsule_stock = maxi(0, int(meta.get("capsule_stock", 0)))
	quick_buy = bool(meta.get("quick_buy", false))
	quick_buy_check.set_pressed_no_signal(quick_buy)

	# Skill tree: only owned node ids are stored; unknown ids are dropped and
	# per-effect totals are clamped to the current max levels.
	tree_owned.clear()
	tree_owned.merge(_sanitize_tree_owned(meta.get("tree_owned", null)))
	tree_selected = ""

	var saved_phase := String(state_data.get("phase", "prep"))
	for raw in saved_party:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info := _sanitize_unit_data(raw)
		if info.is_empty():
			continue
		var pos := _saved_unit_position(raw)
		var fighter := _make_fighter(String(info["role"]), String(info["race"]), int(info["level"]), pos, int(info["tier"]), float(info["xp"]))
		if saved_phase == "running":
			fighter.hp = clampf(float(raw.get("hp", fighter.max_hp)), 1.0, fighter.max_hp)
			fighter.attack_timer = maxf(0.0, float(raw.get("attack_timer", fighter.attack_timer)))
			fighter.skill1_timer = maxf(0.0, float(raw.get("skill1_timer", fighter.skill1_timer)))
			fighter.skill3_timer = maxf(0.0, float(raw.get("skill3_timer", fighter.skill3_timer)))
		else:
			fighter.hp = fighter.max_hp
		field.append(fighter)

	for raw in saved_inventory:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info := _sanitize_unit_data(raw)
		if info.is_empty():
			continue
		inventory.append(CAFighter.new(String(info["role"]), String(info["race"]), int(info["level"]), Vector2.ZERO, int(info["tier"]), float(info["xp"])))

	# A rolled-but-unclaimed capsule goes to the inventory on load.
	var raw_pending = meta.get("pending", null)
	if typeof(raw_pending) == TYPE_DICTIONARY and not raw_pending.is_empty():
		var pinfo := _sanitize_unit_data(raw_pending)
		if not pinfo.is_empty():
			inventory.append(CAFighter.new(String(pinfo["role"]), String(pinfo["race"]), int(pinfo["level"]), Vector2.ZERO, int(pinfo["tier"]), float(pinfo["xp"])))
	pending = {}

	# A reduced party cap moves extra party members back to the inventory.
	while field.size() > _party_limit():
		var extra: CAFighter = field.pop_back()
		inventory.append(CAFighter.new(extra.role, extra.race, extra.level, Vector2.ZERO, extra.tier, extra.xp))
	_apply_tree_to_party()

	if saved_phase == "running" and not field.is_empty():
		state = State.RUNNING
		run_to_death = bool(state_data.get("run_to_death", false))
		time = maxf(0.0, float(state_data.get("time", 0.0)))
		kills = maxi(0, int(state_data.get("kills", 0)))
		spawn_timer = maxf(0.0, float(state_data.get("spawn_timer", 0.0)))
		var spawn_window := _spawn_window_seconds()
		var wave_time := maxf(0.1, float(CAConfig.ENEMIES["wave_time"]))
		if state_data.has("run_level"):
			run_level = maxi(1, int(state_data.get("run_level", 1)))
			wave_clock = maxf(0.0, float(state_data.get("wave_clock", 0.0)))
			level_spawn_remaining = clampf(float(state_data.get("level_spawn_remaining", 0.0)), 0.0, spawn_window)
			level_clear_timer_active = bool(state_data.get("level_clear_timer_active", false))
			level_clear_timer = maxf(0.0, float(state_data.get("level_clear_timer", 0.0)))
		else:
			# Pre-clear-phase saves measured levels with the old time/wave clock.
			wave_clock = maxf(0.0, time)
			if bool(state_data.get("level_prompt_open", false)):
				run_level = maxi(1, int(time / spawn_window))
				level_spawn_remaining = 0.0
			else:
				run_level = int(wave_clock / spawn_window) + 1
				level_spawn_remaining = maxf(0.0, spawn_window - fmod(wave_clock, spawn_window))
			level_clear_timer_active = false
			level_clear_timer = 0.0
		wave = int(floor(wave_clock / wave_time))
		if wave > best_wave:
			best_wave = wave
		_refresh_money_mult()
		var raw_run_buffs = state_data.get("run_buffs", null)
		if typeof(raw_run_buffs) == TYPE_DICTIONARY:
			for key in run_buffs.keys():
				run_buffs[key] = maxf(0.0, float(raw_run_buffs.get(key, 0.0)))
		run_buffs["armor"] = clampf(float(run_buffs["armor"]), 0.0, 0.75)
		run_buffs["crit"] = clampf(float(run_buffs["crit"]), 0.0, 0.5)
		buffs["rage_until"] = maxf(0.0, float(state_data.get("rage_until", 0.0)))
		buffs["volley_until"] = maxf(0.0, float(state_data.get("volley_until", 0.0)))
		for raw in saved_enemies:
			_append_saved_enemy(raw)
		for raw in saved_pickups:
			_append_saved_pickup(raw)
		if bool(state_data.get("level_prompt_open", false)):
			_open_level_prompt()
	else:
		_clear_run_progress()
		_refresh_money_mult()

	var saved_free := bool(meta.get("free_capsule_ready", inventory.is_empty()))
	free_capsule_ready = saved_free and inventory.is_empty() and coins < _capsule_base_price()
	field_dirty = true
	inv_dirty = true
	detail_dirty = true
	return true


# ===========================================================================
#  UI refresh
# ===========================================================================
func _refresh_ui() -> void:
	field_dirty = true
	inv_dirty = true
	detail_dirty = true
	ui_timer = 0.0
	_update_ui(1.0)


func _flash_status(text: String) -> void:
	status_override = text
	status_timer = 2.2
	ui_timer = 0.0


func _update_ui(delta: float) -> void:
	ui_timer -= delta
	if ui_timer > 0.0:
		return
	ui_timer = 0.12

	_update_labels()
	_update_buttons()
	_update_detail_live()

	if field_dirty:
		field_dirty = false
		_rebuild_field()
	if inv_dirty:
		inv_dirty = false
		_rebuild_inventory()
	if detail_dirty:
		detail_dirty = false
		_update_detail()

	if tree_overlay.visible:
		_update_tree_live()

	for card in field_cards:
		card.queue_redraw()


func _update_labels() -> void:
	_update_quick_buy_label()
	var run_live := state == State.RUNNING
	tree_live_label.visible = run_live
	result_live_label.visible = run_live
	bulk_live_label.visible = run_live
	if run_live:
		tree_live_label.text = "● RUNNING · Lv %d · %d/%d alive" % [run_level, _alive_party_count(), field.size()]
		var live_text := "● RUNNING · the run continues (Lv %d)" % run_level
		result_live_label.text = live_text
		bulk_live_label.text = live_text
	lbl_coins.text = _format_coin_amount(coins)
	lbl_level.text = str(run_level)
	lbl_kills.text = str(kills)
	lbl_team.text = "%d / %d" % [field.size(), _party_limit()]
	lbl_money.text = "x%.2f" % money_mult
	lbl_best.text = str(best_level)
	lbl_capsule_count.text = "Bought %s" % CAUi.format_num(capsules_bought)
	var capsule_shortfall := _capsule_shortfall_text()
	if _free_capsule_active():
		lbl_price.text = "First free"
		lbl_price.add_theme_color_override("font_color", CAUi.MUTED)
	elif capsule_shortfall != "":
		lbl_price.text = capsule_shortfall
		lbl_price.add_theme_color_override("font_color", CAUi.GOLD)
	else:
		lbl_price.text = "Next %s" % CAUi.format_num(_capsule_price())
		lbl_price.add_theme_color_override("font_color", CAUi.MUTED)
	lbl_field_count.text = "%d / %d · XP gain %d%%" % [field.size(), _party_limit(), int(round(_xp_gain_multiplier() * 100.0))]
	lbl_inv_count.text = CAUi.format_num(_inv_total())
	if state == State.PREP:
		lbl_phase.text = "CAMP"
		lbl_phase.add_theme_color_override("font_color", CAUi.ACCENT)
	elif state == State.RUNNING and run_to_death:
		lbl_phase.text = "TO THE DEATH"
		lbl_phase.add_theme_color_override("font_color", CAUi.RED)
	elif state == State.RUNNING:
		lbl_phase.text = "BATTLE"
		lbl_phase.add_theme_color_override("font_color", CAUi.GREEN)
	else:
		lbl_phase.text = "RUN ENDED"
		lbl_phase.add_theme_color_override("font_color", CAUi.RED)

	battle_hud.visible = run_live
	if run_live:
		run_progress.value = _run_progress_ratio()
		lbl_run_goal.text = _run_goal_text()

	status_panel.visible = status_override != ""
	if status_override != "":
		lbl_status.text = status_override


func _run_progress_ratio() -> float:
	if state != State.RUNNING:
		return 0.0
	if level_spawn_remaining > 0.0:
		return 1.0 - clampf(level_spawn_remaining / _spawn_window_seconds(), 0.0, 1.0)
	if not enemies.is_empty():
		return 1.0
	if level_clear_timer_active:
		var delay := maxf(0.01, float(CAConfig.RUN["clear_delay"]))
		return 1.0 - clampf(level_clear_timer / delay, 0.0, 1.0)
	return 1.0


func _run_goal_text() -> String:
	if state != State.RUNNING:
		return ""
	if level_spawn_remaining > 0.0:
		return "Defeat the incoming enemies"
	if not enemies.is_empty():
		return "Clear the remaining enemies"
	if level_clear_timer_active:
		return "Grab the loot — %.1f s" % maxf(0.0, level_clear_timer)
	return "Level clear"


func _update_buttons() -> void:
	var free := _free_capsule_active()
	var price := _capsule_price()
	var bulk_price := _capsule_price_10()
	var available := _capsule_available()
	var busy := capsule_stock > 0 or not pending.is_empty()
	# Keep the single-capsule action as the bright "gold" action in both states.
	btn_buy.text = "FREE CAPSULE" if free else "BUY · %s" % CAUi.format_num(price)
	btn_buy.add_theme_stylebox_override("normal", _free_style)
	btn_buy.add_theme_stylebox_override("hover", _free_hover)
	btn_buy.add_theme_stylebox_override("pressed", _free_pressed)
	btn_buy.add_theme_color_override("font_color", Color(0.05, 0.06, 0.1))
	btn_buy.add_theme_color_override("font_hover_color", Color(0.05, 0.06, 0.1))
	btn_buy.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.1))
	btn_buy.disabled = not available or busy or coins < price
	btn_buy.visible = capsule_stock == 0
	if free:
		btn_buy.tooltip_text = "Open your free starter capsule."
	elif coins < price:
		btn_buy.tooltip_text = _coin_shortfall_text(float(price) - coins, "a capsule")
	else:
		btn_buy.tooltip_text = "Buy one capsule for %s coins." % CAUi.format_num(price)

	btn_buy10.text = "BUY 10 · %s" % CAUi.format_num(bulk_price)
	btn_buy10.disabled = not available or busy or coins < bulk_price
	btn_buy10.visible = capsule_stock == 0
	if coins < bulk_price:
		btn_buy10.tooltip_text = _coin_shortfall_text(float(bulk_price) - coins, "10 capsules")
	else:
		btn_buy10.tooltip_text = "Buy 10 capsules for %s coins." % CAUi.format_num(bulk_price)

	btn_open.visible = capsule_stock > 0
	btn_open.disabled = not available
	btn_open.text = "OPEN CAPSULE" if capsule_stock == 1 else "OPEN %d CAPSULES" % capsule_stock
	btn_open.tooltip_text = "Open your ready capsule." if capsule_stock == 1 else "Open your %d ready capsules." % capsule_stock
	capsule_visual.set_ready(capsule_stock > 0)

	btn_start_run.disabled = state != State.PREP or field.is_empty()
	btn_start_run.visible = state == State.PREP and not field.is_empty()
	btn_start_run.tooltip_text = "Add at least one character to the party first." if field.is_empty() else "Choose Regular Run or Run to the Death."
	btn_merge_all.disabled = state != State.PREP
	btn_merge_all.tooltip_text = "Merge every available duplicate one pair at a time." if state == State.PREP else "Merging is available during prep only."


func _rebuild_field() -> void:
	for child in field_box.get_children():
		field_box.remove_child(child)
		child.queue_free()
	field_cards.clear()

	for i in range(_party_limit()):
		var fighter: CAFighter = field[i] if i < field.size() else null
		var card := CAFieldCard.new(self, fighter)
		card.set_selected(fighter != null and fighter.id == selected_field_id)
		field_box.add_child(card)
		field_cards.append(card)


func _rebuild_inventory() -> void:
	for child in inv_box.get_children():
		inv_box.remove_child(child)
		child.queue_free()

	var counts := {}
	for unit in inventory:
		var key := _unit_key(unit)
		counts[key] = int(counts.get(key, 0)) + 1
	var keys: Array = counts.keys()
	keys.sort_custom(_inv_sort)

	if keys.is_empty():
		inv_box.add_child(_label("No spare characters yet.", 11, CAUi.MUTED))
		return

	for key in keys:
		_add_inventory_row(String(key), int(counts[key]))


func _inv_sort(a: String, b: String) -> bool:
	var pa := _parse_inv_key(a)
	var pb := _parse_inv_key(b)
	if int(pa["tier"]) != int(pb["tier"]):
		return int(pa["tier"]) > int(pb["tier"])
	if int(pa["level"]) != int(pb["level"]):
		return int(pa["level"]) > int(pb["level"])
	if String(pa["role"]) != String(pb["role"]):
		return String(pa["role"]) < String(pb["role"])
	if String(pa["race"]) != String(pb["race"]):
		return String(pa["race"]) < String(pb["race"])
	return float(pa["xp"]) > float(pb["xp"])


func _add_inventory_row(key: String, count: int) -> void:
	var p := _parse_inv_key(key)
	var role := String(p["role"])
	var race := String(p["race"])
	var level := int(p["level"])
	var tier := int(p["tier"])
	var xp := float(p["xp"])

	var row := PanelContainer.new()
	var style := CAUi.style_panel(CAUi.PANEL, CAUi.LINE, 9, 8)
	if key == selected_inv_key:
		style = CAUi.style_panel(Color(0.078, 0.106, 0.188), CAUi.ACCENT, 9, 8)
	row.add_theme_stylebox_override("panel", style)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.tooltip_text = "Click to view stats."
	row.gui_input.connect(_on_inv_row_input.bind(key))
	row.mouse_entered.connect(_on_inv_row_hover.bind(row, key, true))
	row.mouse_exited.connect(_on_inv_row_hover.bind(row, key, false))
	inv_box.add_child(row)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	row.add_child(h)

	var avatar := CAAvatar.new(role, race, level)
	avatar.custom_minimum_size = Vector2(32, 32)
	h.add_child(avatar)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(info)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(title_row)
	var name_label := _label(String(CAConfig.ROLES[role]["name"]), 12, CAUi.TEXT)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(name_label)
	var stars := CAStarRow.new(tier, 3.0)
	stars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(stars)
	var sub_text := "%s · %s" % [String(CAConfig.RACES[race]["name"]), CAUi.level_label(level)]
	if level < int(CAConfig.LEVEL["max"]):
		sub_text += " · " + _xp_progress_text(level, xp)
	var sub := _label(sub_text, 10, CAUi.level_color(level))
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(sub)

	var count_label := _label("x%d" % count, 12, CAUi.GOLD)
	count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(count_label)

	var party_full := field.size() >= _party_limit()
	var field_btn := _button("Add to party", _on_inv_field.bind(key))
	field_btn.custom_minimum_size = Vector2(94, 0)
	field_btn.visible = state == State.PREP
	field_btn.text = "Party full" if party_full else "Add to party"
	field_btn.disabled = party_full
	field_btn.tooltip_text = _party_full_reason() if party_full else "Add this character to the party."
	h.add_child(field_btn)

	var merge_btn := _button("Merge", _on_inv_merge.bind(key))
	merge_btn.custom_minimum_size = Vector2(64, 0)
	merge_btn.visible = state == State.PREP
	var sample := _inventory_find(key)
	var merge_ok := sample != null and _can_merge_unit(sample)
	merge_btn.text = "Merge" if merge_ok else _merge_block_short(sample)
	merge_btn.disabled = not merge_ok
	merge_btn.tooltip_text = "Merge this character with a matching duplicate." if merge_ok else _merge_block_reason(sample)
	h.add_child(merge_btn)


func _on_inv_row_hover(row: PanelContainer, key: String, hovered: bool) -> void:
	if not is_instance_valid(row) or key == selected_inv_key:
		return
	var style := CAUi.style_panel(CAUi.PANEL_2, CAUi.LINE_2, 9, 8) if hovered else CAUi.style_panel(CAUi.PANEL, CAUi.LINE, 9, 8)
	row.add_theme_stylebox_override("panel", style)


func _update_detail() -> void:
	if selected_field_id >= 0:
		var f := _find_fighter(selected_field_id)
		if f == null:
			selected_field_id = -1
			_show_detail_empty()
			return
		_show_detail_content(true)
		detail_avatar.set_unit(f.role, f.race, f.level)
		detail_stars.set_tier(f.tier)
		detail_name.text = String(CAConfig.ROLES[f.role]["name"])
		detail_sub.text = "%s · %s · %s" % [
			String(CAConfig.RACES[f.race]["name"]),
			CAUi.level_label(f.level),
			"Active" if f.alive else "Knocked out",
		]
		detail_sub.add_theme_color_override("font_color", CAUi.level_color(f.level))
		detail_values["HP"].text = "%d / %d" % [int(ceil(f.hp)), int(ceil(f.max_hp))]
		detail_values["DMG"].text = "%.1f" % f.damage
		detail_values["ATK"].text = "%.2fs" % f.attack_interval
		detail_values["CRIT"].text = "%d%%" % int(round(f.crit * 100.0))
		detail_values["RNG"].text = "%d" % int(f.attack_range)
		detail_values["MOV"].text = "%d" % int(f.move_speed)
		detail_xp.text = _xp_progress_text(f.level, f.xp)
		detail_skill1.text = _skill_label(f.skill1, f.skill1_timer, true)
		detail_skill2.visible = f.skill3 != ""
		detail_skill2.text = _skill_label(f.skill3, f.skill3_timer, true) if f.skill3 != "" else ""
		var field_merge_ok := _can_merge_unit(f)
		btn_bench.visible = state == State.PREP
		btn_bench.disabled = false
		btn_bench.tooltip_text = "Move this character to the inventory."
		btn_field.visible = false
		btn_merge.visible = state == State.PREP
		btn_merge.disabled = not field_merge_ok
		btn_merge.text = "Merge" if field_merge_ok else _merge_block_short(f)
		btn_merge.tooltip_text = "Merge this character with a matching duplicate." if field_merge_ok else _merge_block_reason(f)
	elif selected_inv_key != "":
		var f := _inventory_find(selected_inv_key)
		if f == null:
			selected_inv_key = ""
			_show_detail_empty()
			return
		var count := _inventory_units_for_key(selected_inv_key).size()
		_apply_fighter_mods(f)
		_show_detail_content(true)
		detail_avatar.set_unit(f.role, f.race, f.level)
		detail_stars.set_tier(f.tier)
		detail_name.text = String(CAConfig.ROLES[f.role]["name"])
		detail_sub.text = "%s · %s · x%d in inventory" % [
			String(CAConfig.RACES[f.race]["name"]),
			CAUi.level_label(f.level),
			count,
		]
		detail_sub.add_theme_color_override("font_color", CAUi.level_color(f.level))
		detail_values["HP"].text = "%d" % int(ceil(f.max_hp))
		detail_values["DMG"].text = "%.1f" % f.damage
		detail_values["ATK"].text = "%.2fs" % f.attack_interval
		detail_values["CRIT"].text = "%d%%" % int(round(f.crit * 100.0))
		detail_values["RNG"].text = "%d" % int(f.attack_range)
		detail_values["MOV"].text = "%d" % int(f.move_speed)
		detail_xp.text = _xp_progress_text(f.level, f.xp)
		detail_skill1.text = _skill_label(f.skill1, 0.0, false)
		detail_skill2.visible = f.skill3 != ""
		detail_skill2.text = _skill_label(f.skill3, 0.0, false) if f.skill3 != "" else ""
		var inv_merge_ok := _can_merge_unit(f)
		var party_full := field.size() >= _party_limit()
		btn_bench.visible = false
		btn_field.visible = state == State.PREP
		btn_field.text = "Party full" if party_full else "Add to party"
		btn_field.disabled = party_full
		btn_field.tooltip_text = _party_full_reason() if party_full else "Add this character to the party."
		btn_merge.visible = state == State.PREP
		btn_merge.disabled = not inv_merge_ok
		btn_merge.text = "Merge" if inv_merge_ok else _merge_block_short(f)
		btn_merge.tooltip_text = "Merge this character with a matching duplicate." if inv_merge_ok else _merge_block_reason(f)
	else:
		_show_detail_empty()


func _show_detail_content(visible: bool) -> void:
	detail_content.visible = visible
	detail_hint.visible = not visible


func _show_detail_empty() -> void:
	_show_detail_content(false)
	detail_hint.text = "Click a party card or inventory row to view stats."


func _skill_label(skill_id: String, timer: float, active: bool) -> String:
	if skill_id == "":
		return ""
	var data: Dictionary = CAConfig.SKILLS[skill_id]
	if active and timer > 0.05:
		return "%s — %.1fs" % [String(data["name"]), maxf(0.0, timer)]
	return "%s · ready" % String(data["name"])


func _update_detail_live() -> void:
	if selected_field_id < 0:
		return
	var f := _find_fighter(selected_field_id)
	if f == null:
		return
	detail_values["HP"].text = "%d / %d" % [int(ceil(f.hp)), int(ceil(f.max_hp))]
	detail_xp.text = _xp_progress_text(f.level, f.xp)
	detail_skill1.text = _skill_label(f.skill1, f.skill1_timer, true)
	if f.skill3 != "":
		detail_skill2.text = _skill_label(f.skill3, f.skill3_timer, true)


# ===========================================================================
#  Public helpers for the arena / skills
# ===========================================================================
func is_prep() -> bool:
	return state == State.PREP
