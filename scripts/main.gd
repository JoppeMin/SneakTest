extends Node3D

## Test level for the top-down controller.
##
## Sets up:
##   - a dark arena with a top-down camera,
##   - traditional fog + a dark volumetric "fog of war" layer,
##   - a lighter animated volumetric smoke layer that reacts to movement,
##   - the player (with a gun and a lantern) and a handful of enemies.

const PlayerScene := preload("res://scenes/player.tscn")
const ThrowableScript := preload("res://scripts/throwable.gd")
const SoundTrapScript := preload("res://scripts/sound_trap.gd")
const NavGridScript := preload("res://scripts/nav_grid.gd")

# --- Tuning ------------------------------------------------------------------

# Traditional fog is the cheap way to hide distant things (fog of war).
const TRADITIONAL_FOG_DENSITY := 0.055
const TRADITIONAL_FOG_COLOR := Color(0.015, 0.02, 0.035)
# Primary volumetric layer: dark.
const WAR_FOG_DENSITY := 0.05
const WAR_FOG_ALBEDO := Color(0.03, 0.035, 0.06)
# Secondary volumetric layer: lighter + animated.
const SMOKE_DENSITY := 0.035
const SMOKE_ALBEDO := Color(0.5, 0.55, 0.6)

const CAMERA_OFFSET := Vector3(0.0, 16.0, 8.0)
const ARENA_HALF := 30.0
## How far the player can see enemies (on top of line of sight).
const VISION_RANGE := 14.0

var _player = null
var _camera: Camera3D
var _smoke_mat: ShaderMaterial
var _volumetric_available := true
var _shot_pulse := 0.0
var _shot_pos := Vector3.ZERO
var _nav = null
var _nav_obstacles: Array = []
var _health_bar: ProgressBar
var _death_label: Label


func _ready() -> void:
	_setup_cursor()
	_setup_environment()
	_setup_camera()
	_build_level()
	_build_nav_grid()
	_setup_fog()
	_spawn_player()
	_setup_hud()
	$GameManager.setup(_player, _nav, self)


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_smoke(delta)
	_update_visibility()
	_update_hud()


func _setup_cursor() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)


# --- Environment -------------------------------------------------------------

func _setup_environment() -> void:
	# Volumetric fog (and FogVolumes) only exist in the Forward+ / Mobile
	# renderers. The Web platform is Compatibility-only, so detect that and
	# fall back to traditional fog + the script-side fog-of-war visibility.
	_volumetric_available = RenderingServer.get_rendering_device() != null

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()

	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.02)

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.20, 0.30)
	env.ambient_light_energy = 0.10

	# Traditional fog hides the distance and is very cheap. It works in every
	# renderer, including Compatibility (Web).
	env.fog_enabled = true
	env.fog_light_color = TRADITIONAL_FOG_COLOR
	env.fog_density = TRADITIONAL_FOG_DENSITY
	env.fog_sky_affect = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_aerial_perspective = 0.0

	# Volumetric fog must be enabled for FogVolumes to render. Keep the global
	# density at 0 and let the two FogVolumes provide the actual fog.
	if _volumetric_available:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0
		env.volumetric_fog_albedo = Color(0.55, 0.60, 0.68)
		env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
		env.volumetric_fog_emission_energy = 0.0
		env.volumetric_fog_gi_inject = 0.0
		env.volumetric_fog_anisotropy = 0.2
		env.volumetric_fog_length = 48.0
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_temporal_reprojection_enabled = true
		env.volumetric_fog_temporal_reprojection_amount = 0.85

	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 0.9

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1

	world_env.environment = env
	add_child(world_env)

	# A very dim, shadowless fill light so silhouettes have a little shape.
	var sun := DirectionalLight3D.new()
	sun.name = "FillLight"
	sun.rotation_degrees = Vector3(-60.0, -40.0, 0.0)
	sun.light_color = Color(0.6, 0.7, 1.0)
	sun.light_energy = 0.10
	sun.shadow_enabled = false
	sun.light_volumetric_fog_energy = 0.0
	add_child(sun)


func _setup_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "TopDownCamera"
	_camera.fov = 70.0
	_camera.near = 0.1
	_camera.far = 220.0
	_camera.current = true
	add_child(_camera)
	_camera.global_position = Vector3(-24.0, CAMERA_OFFSET.y, 24.0 + CAMERA_OFFSET.z)


func _update_camera(delta: float) -> void:
	if _player == null or _camera == null:
		return
	var vel: Vector3 = Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	var lead: Vector3 = vel * 0.10
	var target: Vector3 = _player.global_position + CAMERA_OFFSET + lead
	_camera.global_position = _camera.global_position.lerp(target, 1.0 - exp(-8.0 * delta))
	var look: Vector3 = _player.global_position + Vector3(0.0, 1.0, 0.0) + lead
	_camera.look_at(look, Vector3.UP)


# --- Fog volumes -------------------------------------------------------------

func _setup_fog() -> void:
	if not _volumetric_available:
		# Compatibility (Web): skip FogVolumes/volumetric fog; traditional fog
		# and the script-side sight checks still give a fog-of-war feel.
		return

	# Primary layer: dark volumetric fog of war hugging the ground.
	var war := FogVolume.new()
	war.name = "WarFog"
	war.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	war.size = Vector3(72.0, 5.5, 72.0)
	war.position = Vector3(0.0, 1.5, 0.0)
	var war_mat := FogMaterial.new()
	war_mat.density = WAR_FOG_DENSITY
	war_mat.albedo = WAR_FOG_ALBEDO
	war_mat.edge_fade = 0.4
	war_mat.height_falloff = 0.3
	war.material = war_mat
	add_child(war)

	# Secondary layer: lighter, animated smoke that reacts to movement.
	var smoke := FogVolume.new()
	smoke.name = "DynamicSmoke"
	smoke.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	smoke.size = Vector3(72.0, 5.0, 72.0)
	smoke.position = Vector3(0.0, 1.6, 0.0)
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = load("res://shaders/dynamic_fog.gdshader")
	_smoke_mat.set_shader_parameter("albedo_color", SMOKE_ALBEDO)
	_smoke_mat.set_shader_parameter("base_density", SMOKE_DENSITY)
	_smoke_mat.set_shader_parameter("disturb_point", Vector3(0.0, 1.0, 0.0))
	_smoke_mat.set_shader_parameter("disturb_radius", 4.0)
	_smoke_mat.set_shader_parameter("disturb_amount", 0.0)
	smoke.material = _smoke_mat
	add_child(smoke)


func _update_smoke(delta: float) -> void:
	if _smoke_mat == null or _player == null:
		return
	var horizontal_speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	var amount: float = clampf(horizontal_speed / 9.0, 0.0, 1.0)

	_shot_pulse = maxf(_shot_pulse - delta * 2.5, 0.0)
	var point: Vector3 = _player.global_position + Vector3(0.0, 1.0, 0.0)
	if _shot_pulse > 0.0:
		amount = maxf(amount, _shot_pulse)
		point = _shot_pos

	_smoke_mat.set_shader_parameter("disturb_point", point)
	_smoke_mat.set_shader_parameter("disturb_amount", amount)
	_smoke_mat.set_shader_parameter("disturb_radius", 4.0 + 2.5 * amount)


func _on_player_fired(origin: Vector3, _direction: Vector3, _noise: float) -> void:
	_shot_pulse = 1.0
	_shot_pos = origin


# --- Level -------------------------------------------------------------------

func _build_level() -> void:
	# Ground.
	_make_box(Vector3(0.0, -0.5, 0.0), Vector3(76.0, 1.0, 76.0), Color(0.28, 0.30, 0.33), "Ground", false)

	# Perimeter walls.
	_make_box(Vector3(0.0, 2.5, -ARENA_HALF), Vector3(61.0, 5.0, 1.0), Color(0.20, 0.22, 0.26), "WallNorth")
	_make_box(Vector3(0.0, 2.5, ARENA_HALF), Vector3(61.0, 5.0, 1.0), Color(0.20, 0.22, 0.26), "WallSouth")
	_make_box(Vector3(-ARENA_HALF, 2.5, 0.0), Vector3(1.0, 5.0, 61.0), Color(0.20, 0.22, 0.26), "WallWest")
	_make_box(Vector3(ARENA_HALF, 2.5, 0.0), Vector3(1.0, 5.0, 61.0), Color(0.20, 0.22, 0.26), "WallEast")

	# Interior walls (a broken square around the middle).
	_make_box(Vector3(0.0, 2.5, -12.0), Vector3(16.0, 5.0, 1.0), Color(0.24, 0.26, 0.30), "InnerNorth")
	_make_box(Vector3(0.0, 2.5, 12.0), Vector3(16.0, 5.0, 1.0), Color(0.24, 0.26, 0.30), "InnerSouth")
	_make_box(Vector3(-12.0, 2.5, 0.0), Vector3(1.0, 5.0, 16.0), Color(0.24, 0.26, 0.30), "InnerWest")
	_make_box(Vector3(12.0, 2.5, 0.0), Vector3(1.0, 5.0, 16.0), Color(0.24, 0.26, 0.30), "InnerEast")

	# Pillars.
	_make_box(Vector3(9.0, 2.5, 9.0), Vector3(2.0, 5.0, 2.0), Color(0.30, 0.32, 0.36), "PillarSE")
	_make_box(Vector3(-9.0, 2.5, 9.0), Vector3(2.0, 5.0, 2.0), Color(0.30, 0.32, 0.36), "PillarSW")
	_make_box(Vector3(9.0, 2.5, -9.0), Vector3(2.0, 5.0, 2.0), Color(0.30, 0.32, 0.36), "PillarNE")
	_make_box(Vector3(-9.0, 2.5, -9.0), Vector3(2.0, 5.0, 2.0), Color(0.30, 0.32, 0.36), "PillarNW")

	# Low crates for cover.
	_make_box(Vector3(5.0, 0.75, -5.0), Vector3(3.0, 1.5, 3.0), Color(0.34, 0.30, 0.24), "CrateA")
	_make_box(Vector3(-5.0, 0.75, 5.0), Vector3(3.0, 1.5, 3.0), Color(0.34, 0.30, 0.24), "CrateB")
	_make_box(Vector3(18.0, 0.75, -22.0), Vector3(3.0, 1.5, 3.0), Color(0.34, 0.30, 0.24), "CrateC")
	_make_box(Vector3(-22.0, 0.75, 18.0), Vector3(3.0, 1.5, 3.0), Color(0.34, 0.30, 0.24), "CrateD")

	# Throwable distraction boxes.
	var box_spots := [
		Vector3(-19.0, 0.25, 20.0),
		Vector3(-26.0, 0.25, 12.0),
		Vector3(-14.0, 0.25, 22.0),
		Vector3(0.0, 0.25, 16.0),
		Vector3(16.0, 0.25, 10.0),
		Vector3(18.0, 0.25, 0.0),
		Vector3(-8.0, 0.25, -18.0),
		Vector3(8.0, 0.25, -18.0),
	]
	for spot in box_spots:
		_make_throwable(spot)

	# Loud alarm traps (shoot them, or step too close).
	var trap_spots := [
		Vector3(-22.0, 0.0, 8.0),
		Vector3(10.0, 0.0, 18.0),
		Vector3(-6.0, 0.0, -20.0),
		Vector3(20.0, 0.0, -12.0),
	]
	for spot in trap_spots:
		_make_trap(spot)

	# Instruction signs near the spawn.
	_make_label(Vector3(-24.0, 2.6, 24.0), "WASD move   |   Shift run   |   Ctrl sneak")
	_make_label(Vector3(-22.0, 2.0, 26.0), "Mouse aim   |   Left click shoot")
	_make_label(Vector3(-20.0, 1.5, 22.0), "E pick up box / Right-click throw\nShoot red traps or throw boxes to lure enemies.")
	_make_label(Vector3(-18.0, 1.1, 24.0), "Enemies investigate noise - sneak and flank!")


func _build_nav_grid() -> void:
	_nav = NavGridScript.new(Vector2(-32.0, -32.0), 64, 64)
	for obstacle in _nav_obstacles:
		var center: Vector3 = obstacle["center"]
		var half: Vector2 = obstacle["half"]
		_nav.block_rect(center, half, 0.5)


func _spawn_player() -> void:
	_player = PlayerScene.instantiate()
	_player.position = Vector3(-24.0, 0.5, 24.0)
	add_child(_player)
	if _player.has_signal("fired"):
		_player.fired.connect(_on_player_fired)


# --- Fog-of-war visibility & HUD --------------------------------------------

func _update_visibility() -> void:
	if _player == null:
		return
	var space := get_world_3d().direct_space_state
	var eye: Vector3 = _player.global_position + Vector3(0.0, 1.2, 0.0)
	var player_rid: RID = _player.get_rid()

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var target: Vector3 = enemy.global_position + Vector3(0.0, 0.8, 0.0)
		enemy.visible = _line_of_sight_clear(space, eye, target, player_rid, enemy.get_rid())

	for corpse in get_tree().get_nodes_in_group("corpses"):
		if not is_instance_valid(corpse):
			continue
		var target: Vector3 = corpse.global_position + Vector3(0.0, 0.4, 0.0)
		corpse.visible = _line_of_sight_clear(space, eye, target, player_rid, corpse.get_rid())


func _line_of_sight_clear(space: PhysicsDirectSpaceState3D, eye: Vector3, target: Vector3, player_rid: RID, target_rid: RID) -> bool:
	if eye.distance_to(target) > VISION_RANGE:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, target)
	query.collision_mask = 1  # world geometry only (actors don't occlude)
	query.exclude = [player_rid, target_rid]
	var hit := space.intersect_ray(query)
	return hit.is_empty()


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	_health_bar = ProgressBar.new()
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.position = Vector2(24.0, 24.0)
	_health_bar.size = Vector2(280.0, 26.0)
	_health_bar.show_percentage = false
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.82, 0.18, 0.18)
	fill.set_corner_radius_all(4)
	_health_bar.add_theme_stylebox_override("fill", fill)
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.08, 0.09, 0.12, 0.85)
	background.set_corner_radius_all(4)
	_health_bar.add_theme_stylebox_override("background", background)
	layer.add_child(_health_bar)

	_death_label = Label.new()
	_death_label.text = ""
	_death_label.add_theme_font_size_override("font_size", 72)
	_death_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))
	_death_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_death_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_death_label)


func _update_hud() -> void:
	if _player == null:
		return
	if _health_bar != null:
		_health_bar.max_value = _player.max_health
		_health_bar.value = _player.health
	if _death_label != null:
		_death_label.text = "YOU DIED" if _player.is_dead else ""


# --- Helpers -----------------------------------------------------------------

func _make_box(pos: Vector3, size: Vector3, color: Color, box_name: String, blocks_nav := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos

	if blocks_nav:
		_nav_obstacles.append({"center": pos, "half": Vector2(size.x * 0.5, size.z * 0.5)})

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material_override = mat
	body.add_child(mesh)

	add_child(body)
	return body


func _make_throwable(pos: Vector3) -> void:
	var box = ThrowableScript.new()
	box.position = pos
	add_child(box)


func _make_trap(pos: Vector3) -> void:
	var trap = SoundTrapScript.new()
	trap.position = pos
	add_child(trap)


func _make_label(pos: Vector3, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 1.0, 1.0)
	label.outline_size = 14
	label.position = pos
	add_child(label)
