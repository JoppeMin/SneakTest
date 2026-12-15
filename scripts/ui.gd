class_name CAUi
extends RefCounted

## Shared colours, theme and drawing helpers.

const BG := Color(0.032, 0.043, 0.078)
const PANEL := Color(0.070, 0.094, 0.149)
const PANEL_2 := Color(0.096, 0.126, 0.196)
const LINE := Color(0.165, 0.212, 0.318)
const LINE_2 := Color(0.244, 0.302, 0.431)
const TEXT := Color(0.953, 0.965, 0.992)
const MUTED := Color(0.624, 0.675, 0.804)
const ACCENT := Color(0.357, 0.914, 0.792)
const GOLD := Color(1.0, 0.812, 0.388)
const GREEN := Color(0.431, 0.949, 0.694)
const RED := Color(1.0, 0.471, 0.525)
const STAR_EMPTY := Color(0.286, 0.337, 0.475)


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14

	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.border_color = LINE
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(18)
	panel.set_content_margin_all(14)
	panel.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	panel.shadow_size = 10
	panel.shadow_offset = Vector2(0.0, 4.0)
	theme.set_stylebox("panel", "PanelContainer", panel)

	var normal := StyleBoxFlat.new()
	normal.bg_color = PANEL_2
	normal.border_color = LINE_2
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(14)
	normal.set_content_margin_all(10)

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.128, 0.172, 0.264)
	hover.border_color = Color(0.32, 0.43, 0.58)
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.166, 0.224, 0.329)
	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = Color(0.072, 0.095, 0.145)
	disabled.border_color = Color(0.122, 0.160, 0.237)

	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("disabled", "Button", disabled)
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", TEXT)
	theme.set_color("font_pressed_color", "Button", TEXT)
	theme.set_color("font_disabled_color", "Button", Color(0.49, 0.55, 0.69))
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_color", "CheckButton", TEXT)
	theme.set_color("font_color", "CheckBox", TEXT)
	theme.set_constant("separation", "HBoxContainer", 8)
	theme.set_constant("separation", "VBoxContainer", 8)
	return theme


static func style_panel(bg: Color, border: Color, radius: int, margin: int = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


static func role_color(role: String) -> Color:
	return CAConfig.ROLES[role]["color"] as Color


static func race_color(race: String) -> Color:
	return CAConfig.RACES[race]["color"] as Color


## Character level label: the cap (20) is shown as MAX everywhere.
static func level_text(level: int) -> String:
	return "MAX" if level >= int(CAConfig.LEVEL["max"]) else str(level)


static func level_label(level: int) -> String:
	return "MAX" if level >= int(CAConfig.LEVEL["max"]) else "Lv %d" % level


## Level colour ramp: grey at 0, green at half the cap, golden yellow at the cap.
static func level_color(level: int) -> Color:
	var max_level := maxf(1.0, float(CAConfig.LEVEL["max"]))
	var t := clampf(float(level) / max_level, 0.0, 1.0)
	var grey := Color(0.58, 0.62, 0.68)
	var green := Color(0.361, 0.949, 0.659)
	var gold := Color(1.0, 0.831, 0.369)
	if t < 0.5:
		return grey.lerp(green, t * 2.0)
	return green.lerp(gold, (t - 0.5) * 2.0)


static func format_num(n: int) -> String:
	if absi(n) < 1000:
		return str(n)
	var units := ["K", "M", "B", "T", "Qa", "Qi", "Sx"]
	var value := float(n)
	var i := -1
	while absf(value) >= 1000.0 and i < units.size() - 1:
		value /= 1000.0
		i += 1
	var digits := 0 if absf(value) >= 100.0 else (1 if absf(value) >= 10.0 else 2)
	return ("%." + str(digits) + "f") % value + units[i]


static func draw_text_center(canvas: CanvasItem, center: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	canvas.draw_string(font, Vector2(center.x - text_size.x * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func draw_text_left(canvas: CanvasItem, position: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var baseline := position.y + font.get_ascent(font_size)
	canvas.draw_string(font, Vector2(position.x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func draw_text_right(canvas: CanvasItem, right_position: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := right_position.y + font.get_ascent(font_size)
	canvas.draw_string(font, Vector2(right_position.x - width, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func text_width(text: String, font_size: int) -> float:
	var font := ThemeDB.fallback_font
	if font == null:
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Clips a single line to max_width, adding an ellipsis only when needed.
static func fit_text(text: String, font_size: int, max_width: float) -> String:
	var font := ThemeDB.fallback_font
	if font == null or max_width <= 0.0:
		return text
	if text_width(text, font_size) <= max_width:
		return text
	var ellipsis := "…"
	var trimmed := text
	while trimmed.length() > 1 and text_width(trimmed + ellipsis, font_size) > max_width:
		trimmed = trimmed.left(trimmed.length() - 1)
	return trimmed.strip_edges() + ellipsis


static func draw_text_fit_left(canvas: CanvasItem, position: Vector2, text: String, font_size: int, color: Color, max_width: float) -> void:
	draw_text_left(canvas, position, fit_text(text, font_size, max_width), font_size, color)


static func draw_avatar(canvas: CanvasItem, center: Vector2, radius: float, role: String, race: String, level: int) -> void:
	var role_col := role_color(role)
	var race_col := race_color(race)
	canvas.draw_circle(center, radius, role_col)
	canvas.draw_arc(center, radius, 0.0, TAU, 40, race_col, maxf(2.0, radius * 0.16), true)

	var glyph := String(CAConfig.ROLES[role]["glyph"])
	var glyph_size := int(clampf(radius * 0.95, 9.0, 42.0))
	draw_text_center(canvas, center, glyph, glyph_size, Color(0.039, 0.051, 0.086))

	var level_col := level_color(level)
	var level_label := level_text(level)
	var badge_radius := maxf(7.0, radius * 0.5)
	if level_label.length() > 2:
		badge_radius = maxf(badge_radius, radius * 0.62)
	var badge_center := center + Vector2(radius * 0.92, -radius * 0.92)
	canvas.draw_circle(badge_center, badge_radius, Color(0.043, 0.063, 0.125))
	canvas.draw_arc(badge_center, badge_radius, 0.0, TAU, 24, level_col, 1.4, true)
	var badge_font := int(maxf(8.0, badge_radius * 1.15))
	if level_label.length() > 2:
		badge_font = int(maxf(7.0, badge_radius * 0.9))
	draw_text_center(canvas, badge_center, level_label, badge_font, level_col)


static func draw_hp_bar(canvas: CanvasItem, rect: Rect2, pct: float, fill: Color) -> void:
	canvas.draw_rect(rect, Color(0.0, 0.0, 0.0, 0.55))
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(pct, 0.0, 1.0), rect.size.y)), fill)


static func star_polygon(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(10):
		var point_radius := radius if i % 2 == 0 else radius * 0.45
		var angle := -PI * 0.5 + float(i) * PI / 5.0
		points.append(center + Vector2(cos(angle), sin(angle)) * point_radius)
	return points


## Draws the character's merge tier as a row of stars. Three star slots are
## always shown; the first `filled` stars are gold.
static func draw_stars(canvas: CanvasItem, center: Vector2, filled: int, radius: float = 4.0, spacing: float = 0.0) -> void:
	var total := int(CAConfig.TIER["max"])
	var gap := spacing if spacing > 0.0 else radius * 2.4
	var start_x := center.x - gap * float(total - 1) * 0.5
	for i in range(total):
		var star_center := Vector2(start_x + float(i) * gap, center.y)
		var color := GOLD if i < filled else STAR_EMPTY
		canvas.draw_colored_polygon(star_polygon(star_center, radius), color)
