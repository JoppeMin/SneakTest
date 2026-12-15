class_name CAArenaView
extends Control

## Draws the camera view of the world in a tilted 2.5D presentation.
## Simulation still runs on the flat world XY plane; this view only projects it.

const GROUND_TILT := 0.62
const GROUND_PERSPECTIVE := 0.00018
const GROUND_TILE := 160.0
const VIEW_WIDTH := 1000.0
const VIEW_HEIGHT := 560.0
const SPRITE_SCALE := 1.36

const TILE_A := Color(0.082, 0.133, 0.162)
const TILE_B := Color(0.068, 0.113, 0.143)
const GRID_COLOR := Color(0.38, 0.64, 0.70, 0.22)
const BOUNDARY_COLOR := Color(0.36, 0.88, 0.77, 0.82)
const VOID_TOP := Color(0.030, 0.044, 0.082)
const VOID_BOTTOM := Color(0.055, 0.082, 0.128)
const FOG_COLOR := Color(0.028, 0.041, 0.075, 0.86)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.34)

var game = null

var _scale := 1.0
var _center := Vector2.ZERO
var _camera := Vector2.ZERO
var _view_world := Rect2()
var _hint_rect := Rect2()
var _hint_visible := false
var _hint_action := ""
var hint_enabled := true
var _props: Array = []

var _backdrop_tex: GradientTexture2D
var _fog_tex: GradientTexture2D
var _spot_tex: GradientTexture2D
var _buff_style: StyleBoxFlat
var _hint_style: StyleBoxFlat
var _hint_button_style: StyleBoxFlat


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	_backdrop_tex = _make_vertical_gradient(VOID_TOP, VOID_BOTTOM)
	_fog_tex = _make_vertical_gradient(FOG_COLOR, Color(FOG_COLOR.r, FOG_COLOR.g, FOG_COLOR.b, 0.0))
	_spot_tex = _make_radial_glow(Color(0.30, 0.80, 0.68, 0.13))
	_buff_style = CAUi.style_panel(Color(0.043, 0.062, 0.098, 0.9), Color(0.23, 0.33, 0.43, 0.75), 14, 10)
	_hint_style = CAUi.style_panel(Color(0.047, 0.069, 0.11, 0.94), Color(0.24, 0.37, 0.46, 0.85), 20, 18)
	_hint_button_style = CAUi.style_panel(CAUi.ACCENT, CAUi.ACCENT, 14, 10)
	_build_props()


func _process(_delta: float) -> void:
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hint_visible and _hint_rect.has_point(motion.position) else Control.CURSOR_CROSS
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var mouse_event := event as InputEventMouseButton
	_sync_view()
	if _hint_visible and _hint_rect.has_point(mouse_event.position) and game != null:
		if game.has_method("_select_tab") and _hint_action != "":
			game._select_tab(_hint_action)
		accept_event()
		return
	var picked := _pick_fighter_at(mouse_event.position)
	if picked >= 0 and game != null:
		game.select_field(picked)
		accept_event()
		return
	var world := view_to_world(mouse_event.position)
	var world_rect := Rect2(Vector2.ZERO, Vector2(float(CAConfig.WORLD["width"]), float(CAConfig.WORLD["height"])))
	if world_rect.has_point(world) and game != null:
		game._on_arena_click(world)
	accept_event()


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return

	_sync_view()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	_draw_ground()
	_draw_ground_glow()
	_draw_fog()
	_draw_world_bounds()
	_draw_entities()
	_draw_projectiles()
	_draw_effects()
	_draw_damage_texts()
	_draw_run_buffs()
	_draw_overlay_hints()


func _sync_view() -> void:
	var view_w := maxf(size.x, 8.0)
	var view_h := maxf(size.y, 8.0)
	_scale = maxf(0.25, minf(view_w / VIEW_WIDTH, view_h / VIEW_HEIGHT))
	_center = Vector2(view_w, view_h) * 0.5
	_camera = CAConfig.WORLD["center"]
	if game != null:
		_camera = game.camera_center
	var c0 := view_to_world(Vector2.ZERO)
	var c1 := view_to_world(Vector2(view_w, 0.0))
	var c2 := view_to_world(Vector2(view_w, view_h))
	var c3 := view_to_world(Vector2(0.0, view_h))
	_view_world = Rect2(
		Vector2(minf(minf(c0.x, c1.x), minf(c2.x, c3.x)), minf(minf(c0.y, c1.y), minf(c2.y, c3.y))),
		Vector2(
			maxf(maxf(c0.x, c1.x), maxf(c2.x, c3.x)) - minf(minf(c0.x, c1.x), minf(c2.x, c3.x)),
			maxf(maxf(c0.y, c1.y), maxf(c2.y, c3.y)) - minf(minf(c0.y, c1.y), minf(c2.y, c3.y))
		)
	)


# --- projection --------------------------------------------------------------

## Project a world-floor position into local arena pixels. The depth factor is a
## gentle perspective term tied to the local Y offset; X stays directly aligned
## with the world X axis, so movement/aiming still reads as the original XY game.
func project_ground(world_position: Vector2) -> Vector2:
	var p := world_position - _camera
	var denom := maxf(0.25, 1.0 - GROUND_PERSPECTIVE * p.y)
	return _center + Vector2(p.x, p.y * GROUND_TILT) / denom * _scale


func view_to_world(view_position: Vector2) -> Vector2:
	var p := (view_position - _center) / _scale
	var denom := GROUND_TILT + p.y * GROUND_PERSPECTIVE
	if absf(denom) < 0.02:
		denom = 0.02 if denom >= 0.0 else -0.02
	var dy := p.y / denom
	var depth := 1.0 - GROUND_PERSPECTIVE * dy
	return _camera + Vector2(p.x * depth, dy)


func world_to_view(world_position: Vector2) -> Vector2:
	return project_ground(world_position)


func _depth_at(world_y: float) -> float:
	var denom := 1.0 - GROUND_PERSPECTIVE * (world_y - _camera.y)
	return 1.0 / maxf(0.25, denom)


func _sprite_scale(world_position: Vector2) -> float:
	return _scale * _depth_at(world_position.y) * SPRITE_SCALE


func _visible(position: Vector2, margin: float) -> bool:
	var view := project_ground(position)
	return Rect2(Vector2(-margin, -margin), size + Vector2(margin * 2.0, margin * 2.0)).has_point(view)


## Picking is done against the visible upright avatar, not just its ground
## footprint, so clicking a billboard selects the character the player sees.
func _pick_fighter_at(view_position: Vector2) -> int:
	if game == null:
		return -1
	var best_id := -1
	var best_distance := INF
	for f: CAFighter in game.field:
		var foot := project_ground(f.position)
		var px := _sprite_scale(f.position)
		var radius := 14.0 * px
		var body := foot - Vector2(0.0, radius * 0.95)
		var distance := view_position.distance_to(body)
		if distance <= radius * 1.16 and distance < best_distance:
			best_distance = distance
			best_id = f.id
	return best_id


# --- ground ------------------------------------------------------------------

func _draw_ground() -> void:
	if _backdrop_tex != null:
		draw_texture_rect(_backdrop_tex, Rect2(Vector2.ZERO, size), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), VOID_TOP)

	var world_w := float(CAConfig.WORLD["width"])
	var world_h := float(CAConfig.WORLD["height"])
	var tile := GROUND_TILE
	var columns := int(ceil(world_w / tile))
	var rows := int(ceil(world_h / tile))
	var left := _view_world.position.x
	var right := _view_world.end.x
	var top := _view_world.position.y
	var bottom := _view_world.end.y
	var tx0 := clampi(int(floor((left - tile) / tile)), 0, columns - 1)
	var tx1 := clampi(int(floor((right + tile) / tile)), 0, columns - 1)
	var ty0 := clampi(int(floor((top - tile) / tile)), 0, rows - 1)
	var ty1 := clampi(int(floor((bottom + tile) / tile)), 0, rows - 1)

	for ty in range(ty0, ty1 + 1):
		for tx in range(tx0, tx1 + 1):
			var x0 := float(tx) * tile
			var y0 := float(ty) * tile
			var x1 := minf(x0 + tile, world_w)
			var y1 := minf(y0 + tile, world_h)
			if x0 >= world_w or y0 >= world_h:
				continue
			var color := TILE_A if (tx + ty) % 2 == 0 else TILE_B
			draw_colored_polygon(PackedVector2Array([
				project_ground(Vector2(x0, y0)),
				project_ground(Vector2(x1, y0)),
				project_ground(Vector2(x1, y1)),
				project_ground(Vector2(x0, y1)),
			]), color)

	# One subtle line pass makes the checkerboard read as a built arena floor.
	var line_top := clampf(top - tile, 0.0, world_h)
	var line_bottom := clampf(bottom + tile, 0.0, world_h)
	var line_left := clampf(left - tile, 0.0, world_w)
	var line_right := clampf(right + tile, 0.0, world_w)
	var x := floorf(line_left / tile) * tile
	while x <= line_right:
		draw_line(project_ground(Vector2(x, line_top)), project_ground(Vector2(x, line_bottom)), GRID_COLOR, 1.2, true)
		x += tile
	var y := floorf(line_top / tile) * tile
	while y <= line_bottom:
		draw_line(project_ground(Vector2(line_left, y)), project_ground(Vector2(line_right, y)), GRID_COLOR, 1.2, true)
		y += tile


func _draw_ground_glow() -> void:
	if _spot_tex == null:
		return
	var glow_size := Vector2(minf(size.x * 1.08, 1180.0), minf(size.y * 1.08, 860.0))
	draw_texture_rect(_spot_tex, Rect2(_center - glow_size * 0.5 + Vector2(0.0, 12.0), glow_size), false)


func _draw_fog() -> void:
	if _fog_tex == null:
		return
	draw_texture_rect(_fog_tex, Rect2(Vector2.ZERO, Vector2(size.x, size.y * 0.34)), false)


func _draw_world_bounds() -> void:
	var w := float(CAConfig.WORLD["width"])
	var h := float(CAConfig.WORLD["height"])
	var points := PackedVector2Array([
		project_ground(Vector2(0.0, 0.0)),
		project_ground(Vector2(w, 0.0)),
		project_ground(Vector2(w, h)),
		project_ground(Vector2(0.0, h)),
		project_ground(Vector2(0.0, 0.0)),
	])
	draw_polyline(points, Color(BOUNDARY_COLOR.r, BOUNDARY_COLOR.g, BOUNDARY_COLOR.b, 0.16), 9.0, true)
	draw_polyline(points, BOUNDARY_COLOR, 2.2, true)


# --- entity rendering --------------------------------------------------------

func _draw_entities() -> void:
	var items: Array = []
	for prop in _props:
		items.append({"y": float(prop["pos"].y), "kind": "prop", "ref": prop})
	for p in game.pickups:
		items.append({"y": float(p["pos"].y), "kind": "pickup", "ref": p})
	for e: CAEnemy in game.enemies:
		if e.dead:
			continue
		items.append({"y": e.position.y, "kind": "enemy", "ref": e})
	for f: CAFighter in game.field:
		items.append({"y": f.position.y, "kind": "fighter", "ref": f})
	items.sort_custom(func(a, b): return float(a["y"]) < float(b["y"]))
	for item in items:
		match String(item["kind"]):
			"pickup":
				_draw_pickup(item["ref"])
			"enemy":
				_draw_enemy(item["ref"])
			"fighter":
				_draw_fighter(item["ref"])
			"prop":
				_draw_prop(item["ref"])


func _draw_pickup(p) -> void:
	var pos: Vector2 = p["pos"]
	if not _visible(pos, 30.0):
		return
	var foot := project_ground(pos)
	var px := _sprite_scale(pos)
	var color: Color = p["color"]
	var pulse := 0.5 + 0.5 * sin(game.time * 6.0 + pos.x * 0.07)
	if String(p["kind"]) == "coin":
		_draw_ground_ellipse(foot + Vector2(0.0, 2.0 * px), 7.0 * px, 2.6 * px, SHADOW_COLOR)
		var spin := 0.35 + 0.65 * absf(cos(game.time * 4.4 + pos.x * 0.03 + pos.y * 0.02))
		var coin_r := 5.2 * px
		var coin_y := foot.y - (4.0 + pulse * 1.3) * px
		_draw_ground_ellipse(Vector2(foot.x, coin_y), coin_r * spin, coin_r, color)
		_draw_ground_ellipse(Vector2(foot.x, coin_y), coin_r * spin * 0.55, coin_r * 0.55, Color(1.0, 0.96, 0.78, 0.55))
	else:
		var radius := (6.0 + pulse * 1.5) * px
		var gem_y := foot.y - (10.0 + pulse * 2.0) * px
		_draw_ground_ellipse(foot + Vector2(0.0, 2.0 * px), 6.0 * px, 2.3 * px, SHADOW_COLOR)
		draw_circle(Vector2(foot.x, gem_y), radius * 1.65, Color(color.r, color.g, color.b, 0.14))
		draw_colored_polygon(PackedVector2Array([
			Vector2(foot.x, gem_y - radius),
			Vector2(foot.x + radius, gem_y),
			Vector2(foot.x, gem_y + radius),
			Vector2(foot.x - radius, gem_y),
		]), color)
		draw_circle(Vector2(foot.x, gem_y), radius * 0.32, Color(1.0, 1.0, 1.0, 0.8))


func _draw_fighter(f: CAFighter) -> void:
	if not _visible(f.position, 40.0):
		return
	var foot := project_ground(f.position)
	var px := _sprite_scale(f.position)
	var radius := 14.0 * px
	var body := foot - Vector2(0.0, radius * 0.95)
	_draw_ground_ellipse(foot + Vector2(0.0, 3.0 * px), radius * 0.95, radius * 0.34, SHADOW_COLOR)

	if game.selected_field_id == f.id:
		_draw_ground_ring(foot + Vector2(0.0, 2.0 * px), radius * 1.25, radius * 0.45, CAUi.ACCENT, 2.4)
	if not f.alive:
		draw_circle(body, radius, Color(0.13, 0.15, 0.22, 0.72))
	else:
		CAUi.draw_avatar(self, body, radius, f.role, f.race, f.level)

	var pct := clampf(f.hp / maxf(1.0, f.max_hp), 0.0, 1.0)
	var fill := CAUi.GREEN if pct > 0.35 else Color(1.0, 0.72, 0.30)
	if not f.alive:
		fill = CAUi.RED
		CAUi.draw_text_center(self, body + Vector2(0.0, -radius - 15.0 * px), "%ds" % int(ceil(f.down_timer)), 11, Color(1.0, 0.61, 0.61))
	var bar_w := radius * 1.9
	var bar := Rect2(Vector2(body.x - bar_w * 0.5, body.y - radius - 8.0 * px), Vector2(bar_w, 4.5 * px))
	CAUi.draw_hp_bar(self, bar, pct, fill)
	if f.hit_flash > 0.0:
		draw_arc(body, radius + 2.0, 0.0, TAU, 30, Color(1.0, 1.0, 1.0, f.hit_flash / 0.12), 2.0, true)


func _draw_enemy(e: CAEnemy) -> void:
	if not _visible(e.position, maxf(24.0, e.radius + 18.0)):
		return
	var foot := project_ground(e.position)
	var px := _sprite_scale(e.position)
	var radius := e.radius * px
	var body := foot - Vector2(0.0, radius * 0.95)
	_draw_ground_ellipse(foot + Vector2(0.0, 2.0 * px), radius * 0.85, radius * 0.32, SHADOW_COLOR)

	var color: Color = Color(1.0, 1.0, 1.0) if e.hit_flash > 0.0 else e.color
	if e.shape == "triangle":
		draw_colored_polygon(PackedVector2Array([
			body + Vector2(0.0, -radius),
			body + Vector2(radius * 0.9, radius * 0.8),
			body + Vector2(-radius * 0.9, radius * 0.8),
		]), color)
	elif e.shape == "square":
		draw_rect(Rect2(body - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)), color)
	else:
		draw_circle(body, radius, color)

	# A highlight and two tiny eyes give the simple shapes a little more life.
	draw_circle(body + Vector2(-radius * 0.30, -radius * 0.34), maxf(1.3, radius * 0.22), Color(1.0, 1.0, 1.0, 0.16))
	var eye_r := maxf(1.2, radius * 0.12)
	var eye_y := body.y - radius * 0.12
	draw_circle(Vector2(body.x - radius * 0.30, eye_y), eye_r, Color(0.035, 0.045, 0.08))
	draw_circle(Vector2(body.x + radius * 0.30, eye_y), eye_r, Color(0.035, 0.045, 0.08))

	var pct := clampf(e.hp / maxf(1.0, e.max_hp), 0.0, 1.0)
	if pct < 0.999:
		var bar_w := radius * 1.9
		CAUi.draw_hp_bar(self, Rect2(Vector2(body.x - bar_w * 0.5, body.y - radius - 8.0 * px), Vector2(bar_w, 3.5 * px)), pct, CAUi.RED)


func _build_props() -> void:
	_props.clear()
	var world_w := float(CAConfig.WORLD["width"])
	var world_h := float(CAConfig.WORLD["height"])
	var tile := GROUND_TILE
	var columns := int(floor(world_w / tile))
	var rows := int(floor(world_h / tile))
	var world_center: Vector2 = CAConfig.WORLD["center"]
	for ty in range(rows):
		for tx in range(columns):
			var hash := (tx * 73856093 + ty * 19349663 + tx * ty * 83492791) % 1000003
			if hash % 9 != 0:
				continue
			var pos := Vector2(
				float(tx) * tile + 24.0 + float((hash / 7) % 112),
				float(ty) * tile + 30.0 + float((hash / 13) % 100)
			)
			if pos.distance_to(world_center) < 240.0:
				continue
			_props.append({"pos": pos, "kind": hash % 3, "seed": hash})


func _draw_prop(prop: Dictionary) -> void:
	var pos: Vector2 = prop["pos"]
	if not _visible(pos, 90.0):
		return
	var foot := project_ground(pos)
	var px := _sprite_scale(pos)
	var kind := int(prop["kind"])
	var seed := int(prop["seed"])
	if kind == 0:
		_draw_prop_shadow(foot, px, 25.0)
		_draw_crystal_prop(foot, px, seed)
	elif kind == 1:
		_draw_prop_shadow(foot, px, 19.0)
		_draw_tuft_prop(foot, px, seed)
	else:
		_draw_prop_shadow(foot, px, 26.0)
		_draw_rock_prop(foot, px, seed)


func _draw_prop_shadow(foot: Vector2, px: float, radius: float) -> void:
	_draw_ground_ellipse(foot + Vector2(0.0, 3.0 * px), radius * px, radius * px * 0.34, Color(0.0, 0.0, 0.0, 0.30))


func _draw_crystal_prop(foot: Vector2, px: float, seed: int) -> void:
	var dark := Color(0.065, 0.23, 0.29)
	var mid := Color(0.11, 0.38, 0.42)
	var light := Color(0.28, 0.68, 0.61, 0.75)
	var shards := [
		[-12.0, 30.0 + float(seed % 13), 0.95],
		[2.0, 42.0 + float((seed / 3) % 17), 1.15],
		[14.0, 24.0 + float((seed / 7) % 11), 0.8],
	]
	for shard in shards:
		var x: float = shard[0] * px
		var h: float = float(shard[1]) * px
		var width: float = 7.0 * px * float(shard[2])
		var base_y := foot.y - 2.0 * px
		draw_colored_polygon(PackedVector2Array([
			Vector2(foot.x + x - width, base_y),
			Vector2(foot.x + x - width * 0.42, base_y - h * 0.55),
			Vector2(foot.x + x, base_y - h),
			Vector2(foot.x + x + width * 0.62, base_y - h * 0.45),
			Vector2(foot.x + x + width, base_y),
		]), mid if int(shard[2] * 100.0) % 2 == 0 else dark)
		draw_colored_polygon(PackedVector2Array([
			Vector2(foot.x + x - width * 0.35, base_y - h * 0.18),
			Vector2(foot.x + x, base_y - h),
			Vector2(foot.x + x + width * 0.18, base_y - h * 0.38),
			Vector2(foot.x + x - width * 0.10, base_y - h * 0.13),
		]), light)


func _draw_tuft_prop(foot: Vector2, px: float, seed: int) -> void:
	var color := Color(0.13, 0.39, 0.32, 0.82)
	var count := 4 + seed % 3
	for i in range(count):
		var t := float(i) / maxf(1.0, float(count - 1)) - 0.5
		var height := (17.0 + float((seed + i * 7) % 15)) * px
		var start := Vector2(foot.x + t * 20.0 * px, foot.y - 1.0 * px)
		var tip := Vector2(start.x + t * 8.0 * px, start.y - height)
		draw_line(start, tip, color, maxf(1.5, 2.0 * px), true)


func _draw_rock_prop(foot: Vector2, px: float, seed: int) -> void:
	var rock := Color(0.16, 0.23, 0.30)
	var highlight := Color(0.30, 0.42, 0.48, 0.65)
	var big_r := (15.0 + float(seed % 7)) * px
	_draw_ground_ellipse(Vector2(foot.x - 7.0 * px, foot.y - 3.0 * px), big_r, big_r * 0.7, rock)
	_draw_ground_ellipse(Vector2(foot.x + 12.0 * px, foot.y - 1.5 * px), big_r * 0.58, big_r * 0.44, rock)
	_draw_ground_ellipse(Vector2(foot.x - 10.0 * px, foot.y - big_r * 0.55), big_r * 0.48, big_r * 0.22, highlight)


func _draw_projectiles() -> void:
	for p in game.projectiles:
		var pos: Vector2 = p["pos"]
		if not _visible(pos, 22.0):
			continue
		var foot := project_ground(pos)
		var px := _scale * _depth_at(pos.y)
		var vel: Vector2 = p["vel"]
		var color: Color = p["color"]
		var kind := String(p["kind"])
		if kind == "arrow":
			var dir_end := project_ground(pos + vel.normalized() * 13.0)
			var dir := (dir_end - foot).normalized()
			var side := dir.orthogonal()
			draw_line(foot - dir * 7.0, dir_end, color, 2.0 * px, true)
			draw_colored_polygon(PackedVector2Array([
				dir_end + dir * 4.0 * px,
				dir_end - dir * 3.0 * px + side * 3.0 * px,
				dir_end - dir * 3.0 * px - side * 3.0 * px,
			]), color)
		elif kind == "slash":
			var dir_end := project_ground(pos + vel.normalized() * 17.0)
			draw_line(foot - (dir_end - foot), dir_end, color, 3.0 * px, true)
			draw_circle(foot, 3.0 * px, color)
		else:
			var radius := (7.0 if kind == "fireball" else 4.0) * px
			var hover := foot - Vector2(0.0, 5.0 * px)
			draw_circle(hover, radius * 1.8, Color(color.r, color.g, color.b, 0.16))
			draw_circle(hover, radius, color)


func _draw_effects() -> void:
	for e in game.effects:
		var t := float(e["t"])
		var duration := maxf(float(e["duration"]), 0.001)
		var a := clampf(t / duration, 0.0, 1.0)
		var pos: Vector2 = e["pos"]
		var color: Color = e["color"]
		var radius := float(e["radius"])
		if not _visible(pos, radius + 40.0):
			continue
		var kind := String(e["type"])
		var foot := project_ground(pos)
		var px := _scale * _depth_at(pos.y)
		if kind == "ring":
			var c := color
			c.a *= (1.0 - a)
			_draw_ground_ring(foot, radius * px * (0.3 + 0.7 * a), radius * px * (0.3 + 0.7 * a) * 0.5, c, 3.0)
		elif kind == "slash":
			var c := color
			c.a *= (1.0 - a)
			draw_arc(foot - Vector2(0.0, 8.0 * px), 16.0 * px, -0.9, 0.9, 14, c, 3.0, true)
		elif kind == "burst":
			var c := color
			c.a *= 0.8 * (1.0 - a)
			_draw_ground_ellipse(foot, radius * px * (0.4 + a), radius * px * (0.4 + a) * 0.55, c)
		elif kind == "ko":
			var c := Color(1.0, 0.42, 0.42, 1.0 - a)
			var r := 12.0 * px
			var center := foot - Vector2(0.0, 36.0 * px)
			draw_line(center + Vector2(-r, -r), center + Vector2(r, r), c, 3.0, true)
			draw_line(center + Vector2(r, -r), center + Vector2(-r, r), c, 3.0, true)


func _draw_damage_texts() -> void:
	for d in game.damage_texts:
		var pos: Vector2 = d["pos"]
		if not _visible(pos, 50.0):
			continue
		var t := float(d["t"])
		var duration := maxf(float(d["duration"]), 0.001)
		var progress := clampf(t / duration, 0.0, 1.0)
		var alpha := 1.0 - progress
		var color: Color = d["color"]
		color.a *= alpha
		var crit := bool(d["crit"])
		var px := _scale * _depth_at(pos.y)
		var screen := project_ground(pos) - Vector2(0.0, (20.0 + 22.0 * progress) * px)
		CAUi.draw_text_center(self, screen, String(d["text"]), 15 if crit else 12, color)


# --- screen-space HUD drawn inside the arena --------------------------------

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
	var width := 166.0
	var height := 30.0 + float(entries.size()) * 18.0
	var panel := Rect2(Vector2(size.x - width - 14.0, 14.0), Vector2(width, height))
	draw_style_box(_buff_style, panel)
	CAUi.draw_text_left(self, panel.position + Vector2(12.0, 8.0), "RUN BOOSTS", 9, CAUi.MUTED)
	for i in range(entries.size()):
		var entry: Array = entries[i]
		var entry_color: Color = entry[2]
		var y := panel.position.y + 26.0 + float(i) * 18.0
		CAUi.draw_text_left(self, Vector2(panel.position.x + 12.0, y), String(entry[0]), 10, entry_color)
		CAUi.draw_text_right(self, Vector2(panel.end.x - 12.0, y), "+%d%%" % int(round(float(entry[1]) * 100.0)), 10, CAUi.TEXT)


func _draw_overlay_hints() -> void:
	_hint_visible = false
	_hint_action = ""
	if not hint_enabled or game == null or not game.is_prep() or not game.field.is_empty():
		return
	var has_inventory: bool = game._inv_total() > 0
	_hint_action = "squad" if has_inventory else "capsules"
	var panel_rect := Rect2(size * 0.5 - Vector2(250.0, 104.0), Vector2(500.0, 208.0))
	_hint_rect = panel_rect
	_hint_visible = true
	draw_style_box(_hint_style, panel_rect)
	var center := panel_rect.get_center()
	CAUi.draw_text_center(self, center + Vector2(0.0, -52.0), "ADD A HERO" if has_inventory else "SUMMON YOUR FIRST HERO", 20, CAUi.TEXT)
	CAUi.draw_text_center(self, center + Vector2(0.0, -22.0), _empty_state_hint(), 12, CAUi.MUTED)
	var button_rect := Rect2(center.x - 102.0, center.y + 24.0, 204.0, 44.0)
	draw_style_box(_hint_button_style, button_rect)
	CAUi.draw_text_center(self, Vector2(center.x, center.y + 39.0), "OPEN SQUAD" if has_inventory else "OPEN CAPSULES", 13, Color(0.035, 0.06, 0.07))


## Sub-hint for the empty-prep overlay. Kept out of drawing so it is testable
## and ready capsule stock is handled in one place.
func _empty_state_hint() -> String:
	if game == null:
		return ""
	if game._inv_total() > 0:
		return "Open Squad and use Add to party on an inventory row."
	if game.capsule_stock > 0:
		var many: bool = int(game.capsule_stock) > 1
		return "Open Capsules and reveal your ready capsule%s." % ["" if not many else "s"]
	if not game._free_capsule_active():
		return "Open Capsules to summon a hero."
	return "Your first capsule is free. Open Capsules to get started."


# --- helpers -----------------------------------------------------------------

func _draw_ground_ellipse(center: Vector2, rx: float, ry: float, color: Color, segments: int = 22) -> void:
	if rx <= 0.05 or ry <= 0.05:
		return
	draw_colored_polygon(_ellipse_points(center, rx, ry, segments), color)


func _draw_ground_ring(center: Vector2, rx: float, ry: float, color: Color, width: float = 2.0, segments: int = 28) -> void:
	if rx <= 0.05 or ry <= 0.05:
		return
	var points := _ellipse_points(center, rx, ry, segments)
	points.append(points[0])
	draw_polyline(points, color, width, true)


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int = 22) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(segments):
		var angle := TAU * float(i) / float(segments)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


func _make_vertical_gradient(top: Color, bottom: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([top, bottom])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 16
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_LINEAR
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	return texture


func _make_radial_glow(color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		color,
		Color(color.r, color.g, color.b, color.a * 0.32),
		Color(color.r, color.g, color.b, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## Converts a world position to canvas/global coordinates for the coin-flight
## overlay. Uses the current projection so coins leave the tilted ground where
## the pickup visually sits.
func world_to_global(world_position: Vector2) -> Vector2:
	_sync_view()
	return get_global_transform() * project_ground(world_position)
