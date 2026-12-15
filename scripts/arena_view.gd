class_name CAArenaView
extends Control

## Draws the camera view of the world and forwards clicks to the game.

var game = null

var _scale := 1.0
var _offset := Vector2.ZERO
var _origin := Vector2.ZERO
var _view_world := Rect2()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS


func _process(_delta: float) -> void:
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var mouse_event := event as InputEventMouseButton
	var view_rect := Rect2(_offset, Vector2(float(CAConfig.ARENA["width"]), float(CAConfig.ARENA["height"])) * _scale)
	if not view_rect.has_point(mouse_event.position):
		return
	var world := (mouse_event.position - _origin) / _scale
	var world_rect := Rect2(Vector2.ZERO, Vector2(float(CAConfig.WORLD["width"]), float(CAConfig.WORLD["height"])))
	if world_rect.has_point(world) and game != null:
		game._on_arena_click(world)
	accept_event()


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return

	var aw := float(CAConfig.ARENA["width"])
	var ah := float(CAConfig.ARENA["height"])
	_scale = minf(size.x / aw, size.y / ah)
	_offset = (size - Vector2(aw, ah) * _scale) * 0.5

	var camera: Vector2 = CAConfig.WORLD["center"]
	if game != null:
		camera = game.camera_center
	_view_world = Rect2(camera - Vector2(aw, ah) * 0.5, Vector2(aw, ah))
	_origin = _offset + (Vector2(aw, ah) * 0.5 - camera) * _scale

	draw_set_transform(_origin, 0.0, Vector2(_scale, _scale))

	_draw_world_background(camera)
	_draw_world_grid()
	_draw_world_bounds()

	if game != null:
		_draw_pickups()
		_draw_enemies()
		_draw_fighters()
		_draw_projectiles()
		_draw_effects()
		_draw_damage_texts()

	draw_rect(_view_world, Color(0.28, 0.35, 0.6, 0.7), false, 2.0)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_run_buffs()
	_draw_overlay_hints()


func _draw_pickups() -> void:
	for p in game.pickups:
		var pos: Vector2 = p["pos"]
		if not _visible(pos, 24.0):
			continue
		var color: Color = p["color"]
		var pulse := 0.5 + 0.5 * sin(game.time * 6.0 + pos.x * 0.07)
		if String(p["kind"]) == "coin":
			draw_circle(pos, 7.0 + pulse * 1.5, Color(1.0, 0.83, 0.37, 0.16))
			draw_circle(pos, 5.0, color)
			draw_arc(pos, 7.0, 0.0, TAU, 16, Color(1.0, 0.95, 0.7, 0.7), 1.2, true)
		else:
			var radius := 7.0 + pulse * 1.5
			draw_colored_polygon(PackedVector2Array([
				pos + Vector2(0.0, -radius),
				pos + Vector2(radius, 0.0),
				pos + Vector2(0.0, radius),
				pos + Vector2(-radius, 0.0),
			]), color)
			draw_circle(pos, 2.6, Color(1.0, 1.0, 1.0, 0.8))
			draw_arc(pos, radius + 3.0, 0.0, TAU, 12, Color(color.r, color.g, color.b, 0.4), 1.2, true)


func _draw_run_buffs() -> void:
	if game == null:
		return
	var entries: Array = []
	for key in game.run_buffs:
		var value := float(game.run_buffs[key])
		if value <= 0.0:
			continue
		var data: Dictionary = CAConfig.PICKUPS["stats"][key]
		entries.append([String(data["label"]), value, data["color"]])
	if entries.is_empty():
		return
	var origin := _offset + Vector2(10.0, 10.0)
	var height := 26.0 + float(entries.size()) * 16.0
	var panel := Rect2(origin, Vector2(158.0, height))
	draw_rect(panel, Color(0.04, 0.06, 0.11, 0.88))
	draw_rect(panel, Color(0.24, 0.3, 0.48, 0.8), false, 1.0)
	CAUi.draw_text_left(self, origin + Vector2(10.0, 6.0), "RUN BOOSTS", 9, CAUi.MUTED)
	for i in range(entries.size()):
		var entry: Array = entries[i]
		var entry_color: Color = entry[2]
		var y := origin.y + 24.0 + float(i) * 16.0
		CAUi.draw_text_left(self, Vector2(origin.x + 10.0, y), String(entry[0]), 10, entry_color)
		CAUi.draw_text_left(self, Vector2(origin.x + 120.0, y), "+%d%%" % int(round(float(entry[1]) * 100.0)), 10, CAUi.TEXT)


func _draw_world_background(_camera: Vector2) -> void:
	draw_rect(_view_world, Color(0.02, 0.031, 0.051))


func _draw_world_grid() -> void:
	var spacing := 64.0
	var color := Color(0.35, 0.47, 0.78, 0.07)
	var view_left := _view_world.position.x
	var view_right := _view_world.end.x
	var view_top := _view_world.position.y
	var view_bottom := _view_world.end.y

	var x := floorf(view_left / spacing) * spacing
	while x <= view_right:
		draw_line(Vector2(x, view_top), Vector2(x, view_bottom), color, 1.0)
		x += spacing
	var y := floorf(view_top / spacing) * spacing
	while y <= view_bottom:
		draw_line(Vector2(view_left, y), Vector2(view_right, y), color, 1.0)
		y += spacing


func _draw_world_bounds() -> void:
	var world_width := float(CAConfig.WORLD["width"])
	var world_height := float(CAConfig.WORLD["height"])
	var color := Color(0.42, 0.5, 0.82, 0.8)
	var left := _view_world.position.x
	var right := _view_world.end.x
	var top := _view_world.position.y
	var bottom := _view_world.end.y

	if left <= 0.5:
		draw_line(Vector2(0.0, top), Vector2(0.0, bottom), color, 2.0)
	if right >= world_width - 0.5:
		draw_line(Vector2(world_width, top), Vector2(world_width, bottom), color, 2.0)
	if top <= 0.5:
		draw_line(Vector2(left, 0.0), Vector2(right, 0.0), color, 2.0)
	if bottom >= world_height - 0.5:
		draw_line(Vector2(left, world_height), Vector2(right, world_height), color, 2.0)


func _visible(position: Vector2, margin: float) -> bool:
	return _view_world.grow(margin).has_point(position)


## Converts a world position to canvas/global coordinates for the coin flight
## overlay. Uses the transform from the latest draw.
func world_to_global(world_position: Vector2) -> Vector2:
	return get_global_transform() * (_origin + world_position * _scale)


func _draw_enemies() -> void:
	for e: CAEnemy in game.enemies:
		if e.dead or not _visible(e.position, e.radius + 18.0):
			continue
		var color: Color = Color(1.0, 1.0, 1.0) if e.hit_flash > 0.0 else e.color
		if e.shape == "triangle":
			var points := PackedVector2Array([
				e.position + Vector2(0.0, -e.radius),
				e.position + Vector2(e.radius * 0.9, e.radius * 0.8),
				e.position + Vector2(-e.radius * 0.9, e.radius * 0.8),
			])
			draw_colored_polygon(points, color)
		elif e.shape == "square":
			draw_rect(Rect2(e.position - Vector2(e.radius, e.radius), Vector2(e.radius * 2.0, e.radius * 2.0)), color)
		else:
			draw_circle(e.position, e.radius, color)

		var pct := e.hp / e.max_hp if e.max_hp > 0.0 else 0.0
		CAUi.draw_hp_bar(self, Rect2(e.position + Vector2(-e.radius, -e.radius - 8.0), Vector2(e.radius * 2.0, 3.0)), pct, CAUi.RED)


func _draw_fighters() -> void:
	for f: CAFighter in game.field:
		if not _visible(f.position, 34.0):
			continue
		var downed := not f.alive
		if game.selected_field_id == f.id:
			draw_arc(f.position, 21.0, 0.0, TAU, 40, CAUi.ACCENT, 2.0, true)

		CAUi.draw_avatar(self, f.position, 14.0, f.role, f.race, f.level)

		if downed:
			draw_circle(f.position, 14.0, Color(0.14, 0.16, 0.22, 0.62))
			CAUi.draw_text_center(self, f.position + Vector2(0.0, -24.0), "%ds" % int(ceil(f.down_timer)), 10, Color(1.0, 0.61, 0.61))
			draw_arc(f.position, 20.0, 0.0, TAU, 32, Color(1.0, 0.42, 0.42, 0.6), 1.5, true)

		var pct := f.hp / f.max_hp if f.max_hp > 0.0 else 0.0
		var fill := CAUi.GREEN if pct > 0.35 else Color(1.0, 0.72, 0.30)
		if downed:
			fill = CAUi.RED
		CAUi.draw_hp_bar(self, Rect2(f.position + Vector2(-15.0, 19.0), Vector2(30.0, 4.0)), pct, fill)

		if f.hit_flash > 0.0:
			draw_arc(f.position, 17.0, 0.0, TAU, 30, Color(1.0, 1.0, 1.0, f.hit_flash / 0.12), 2.0, true)


func _draw_projectiles() -> void:
	for p in game.projectiles:
		var pos: Vector2 = p["pos"]
		if not _visible(pos, 16.0):
			continue
		var vel: Vector2 = p["vel"]
		var color: Color = p["color"]
		var kind := String(p["kind"])
		if kind == "arrow":
			var direction := vel.normalized()
			var side := direction.orthogonal()
			draw_line(pos - direction * 7.0, pos + direction * 7.0, color, 2.0, true)
			draw_colored_polygon(PackedVector2Array([
				pos + direction * 9.0,
				pos + direction * 3.0 + side * 3.0,
				pos + direction * 3.0 - side * 3.0,
			]), color)
		elif kind == "slash":
			var direction := vel.normalized()
			draw_line(pos - direction * 10.0, pos + direction * 10.0, color, 3.0, true)
			draw_circle(pos, 3.0, color)
		else:
			var radius := 7.0 if kind == "fireball" else 4.0
			draw_circle(pos, radius, color)


func _draw_effects() -> void:
	for e in game.effects:
		var t := float(e["t"])
		var duration := maxf(float(e["duration"]), 0.001)
		var a := clampf(t / duration, 0.0, 1.0)
		var pos: Vector2 = e["pos"]
		var color: Color = e["color"]
		var radius := float(e["radius"])
		if not _visible(pos, radius + 8.0):
			continue
		var kind := String(e["type"])

		if kind == "ring":
			var c := color
			c.a *= (1.0 - a)
			draw_arc(pos, radius * (0.3 + 0.7 * a), 0.0, TAU, 64, c, 3.0, true)
		elif kind == "slash":
			var c := color
			c.a *= (1.0 - a)
			draw_arc(pos, 16.0, -0.9, 0.9, 12, c, 3.0, true)
		elif kind == "burst":
			var c := color
			c.a *= 0.8 * (1.0 - a)
			draw_circle(pos, radius * (0.4 + a), c)
		elif kind == "ko":
			var c := Color(1.0, 0.42, 0.42, 1.0 - a)
			var r := 10.0
			draw_line(pos + Vector2(-r, -r), pos + Vector2(r, r), c, 3.0, true)
			draw_line(pos + Vector2(r, -r), pos + Vector2(-r, r), c, 3.0, true)


func _draw_damage_texts() -> void:
	for d in game.damage_texts:
		var pos: Vector2 = d["pos"]
		if not _visible(pos, 30.0):
			continue
		var t := float(d["t"])
		var duration := maxf(float(d["duration"]), 0.001)
		var alpha := 1.0 - clampf(t / duration, 0.0, 1.0)
		var color: Color = d["color"]
		color.a *= alpha
		var crit := bool(d["crit"])
		CAUi.draw_text_center(self, pos, String(d["text"]), 15 if crit else 12, color)


func _draw_overlay_hints() -> void:
	if game == null:
		return
	if game.is_prep() and game.field.is_empty():
		var has_inventory: bool = game._inv_total() > 0
		var panel_rect := Rect2(size * 0.5 - Vector2(220.0, 50.0), Vector2(440.0, 100.0))
		draw_rect(panel_rect, Color(0.04, 0.06, 0.11, 0.9))
		draw_rect(panel_rect, Color(0.2, 0.25, 0.37, 0.8), false, 1.0)
		CAUi.draw_text_center(self, size * 0.5 + Vector2(0.0, -14.0), "ADD A CHARACTER TO THE PARTY" if has_inventory else "OPEN YOUR CAPSULES", 18, CAUi.TEXT)
		CAUi.draw_text_center(self, size * 0.5 + Vector2(0.0, 14.0), _empty_state_hint(), 12, CAUi.MUTED)


## Sub-hint for the empty-prep overlay. Kept out of drawing so it is testable
## and ready capsule stock is handled in one place.
func _empty_state_hint() -> String:
	if game == null:
		return ""
	if game._inv_total() > 0:
		return "Use Add to party on an inventory row, then Start Run."
	if game.capsule_stock > 0:
		var many: bool = int(game.capsule_stock) > 1
		return "Open the ready capsule%s above, then add the character%s to your party." % ["" if not many else "s", "" if not many else "s"]
	if not game._free_capsule_active():
		return "Buy a capsule above, open it, then add the character to your party."
	return "Click FREE CAPSULE above, then add the character to your party."
