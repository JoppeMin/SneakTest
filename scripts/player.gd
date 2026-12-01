extends CharacterBody3D

const ProjectileScript := preload("res://scripts/projectile.gd")
const SoundEmitter := preload("res://scripts/sound_emitter.gd")

## Top-down player controller.
##
## WASD moves relative to the camera, Shift runs, C sneaks (silent).
## The mouse aims: the body and gun rotate to face the cursor, and left click
## shoots through the cursor. Running/walking makes noise that enemies can
## hear; sneaking does not.

@export var walk_speed := 5.0
@export var run_speed := 9.0
@export var sneak_speed := 2.6
@export var acceleration := 50.0
@export var gravity := 25.0

@export var knockback_decay := 9.0
@export var knockback_max := 10.0

@export var shoot_range := 60.0
@export var projectile_speed := 140.0
@export var fire_rate := 0.12
@export var max_health := 100.0
@export var shot_damage := 30.0
@export var pickup_range := 2.6
@export var clip_size := 8
@export var reserve_start := 16
@export var max_reserve := 40
@export var reload_time := 1.15

## Horizontal aim direction (unit vector on the XZ plane).
var aim_dir := Vector3(0.0, 0.0, -1.0)
## World-space point under the cursor on the ground plane (for camera framing).
var aim_world := Vector3.ZERO
## How far enemies can currently hear this player (0 = silent).
var noise_radius := 0.0
var health := 100.0
var is_dead := false
var has_key := false

var _camera: Camera3D
var clip := 8
var reserve := 16
var reloading := false
var _reload_timer := 0.0
var _dry_fire := 0.0
var _last_shot := -10.0
var _move_vel := Vector3.ZERO
var _knockback := Vector3.ZERO
var _shot_noise := 0.0
var _gun_recoil := 0.0
var _spawn_position := Vector3.ZERO
var _dead_timer := 0.0
var _hit_flash := 0.0
var _body_mat: StandardMaterial3D
var _held = null
var _bullet_pool: Array = []
var _bullet_cursor := 0
var _impact_fx: MeshInstance3D
var _impact_timer := 0.0
var _door_range := 2.8

var _body: Node3D
var _gun: Node3D
var _muzzle: Node3D
var _muzzle_light: OmniLight3D
var _lantern: OmniLight3D
var _vision_spot: SpotLight3D

var _footstep_sfx: AudioStreamPlayer
var _gunshot_sfx: AudioStreamPlayer
var _reload_sfx: AudioStreamPlayer
var _step_dist := 0.0

signal fired(origin: Vector3, direction: Vector3, noise: float)


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 3
	health = max_health
	clip = clip_size
	reserve = reserve_start
	_spawn_position = global_position
	_build_body()
	_build_gun()
	_build_lantern()
	_build_audio()
	_build_combat_fx()


func _build_body() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.6
	collision.shape = capsule
	collision.position = Vector3(0.0, 0.8, 0.0)
	add_child(collision)

	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	var mesh := MeshInstance3D.new()
	var body_capsule := CapsuleMesh.new()
	body_capsule.radius = 0.4
	body_capsule.height = 1.6
	mesh.mesh = body_capsule
	mesh.position = Vector3(0.0, 0.8, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.55, 0.90)
	mat.roughness = 0.5
	_body_mat = mat
	mesh.material_override = mat
	_body.add_child(mesh)

	# A little wedge on the front so the facing direction reads clearly.
	var nose := MeshInstance3D.new()
	var nose_box := BoxMesh.new()
	nose_box.size = Vector3(0.22, 0.18, 0.42)
	nose.mesh = nose_box
	nose.position = Vector3(0.0, 0.95, -0.55)
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.95, 0.85, 0.25)
	nose.material_override = nose_mat
	_body.add_child(nose)


func _build_gun() -> void:
	_gun = Node3D.new()
	_gun.name = "Gun"
	_gun.position = Vector3(0.34, 0.95, -0.25)
	_body.add_child(_gun)

	var barrel := MeshInstance3D.new()
	var barrel_mesh := BoxMesh.new()
	barrel_mesh.size = Vector3(0.14, 0.14, 0.78)
	barrel.mesh = barrel_mesh
	barrel.position = Vector3(0.0, 0.0, -0.3)
	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.albedo_color = Color(0.12, 0.12, 0.15)
	barrel_mat.metallic = 0.6
	barrel_mat.roughness = 0.35
	barrel.material_override = barrel_mat
	_gun.add_child(barrel)

	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, 0.0, -0.72)
	_gun.add_child(_muzzle)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.42)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 5.0
	_muzzle_light.shadow_enabled = false
	_muzzle_light.light_volumetric_fog_energy = 0.0
	_muzzle.add_child(_muzzle_light)


func _build_lantern() -> void:
	_lantern = OmniLight3D.new()
	_lantern.name = "Lantern"
	_lantern.position = Vector3(0.0, 1.7, 0.0)
	_lantern.light_color = Color(1.0, 0.92, 0.80)
	_lantern.light_energy = 3.5
	_lantern.omni_range = 8.0
	_lantern.shadow_enabled = false
	_lantern.light_volumetric_fog_energy = 1.6
	add_child(_lantern)

	# A downward spotlight above the player: this is the visible "vision cone"
	# that makes the volumetric fog read as a volume.
	_vision_spot = SpotLight3D.new()
	_vision_spot.name = "VisionSpot"
	_vision_spot.position = Vector3(0.0, 6.0, 0.0)
	_vision_spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_vision_spot.light_color = Color(1.0, 0.90, 0.75)
	_vision_spot.light_energy = 4.0
	_vision_spot.spot_range = 10.0
	_vision_spot.spot_angle = 45.0
	_vision_spot.spot_angle_attenuation = 1.0
	_vision_spot.shadow_enabled = false
	_vision_spot.light_volumetric_fog_energy = 2.0
	add_child(_vision_spot)


func _build_audio() -> void:
	_footstep_sfx = AudioStreamPlayer.new()
	var stream := load("res://audio/footstep_player.wav")
	if stream != null:
		_footstep_sfx.stream = stream
	add_child(_footstep_sfx)

	_gunshot_sfx = AudioStreamPlayer.new()
	var shot_stream := load("res://audio/gunshot.wav")
	if shot_stream != null:
		_gunshot_sfx.stream = shot_stream
	_gunshot_sfx.volume_db = -6.0
	add_child(_gunshot_sfx)

	_reload_sfx = AudioStreamPlayer.new()
	var reload_stream := load("res://audio/throw_impact.wav")
	if reload_stream != null:
		_reload_sfx.stream = reload_stream
	_reload_sfx.volume_db = -12.0
	add_child(_reload_sfx)


func _physics_process(delta: float) -> void:
	_update_reload(delta)
	if is_dead:
		_update_death(delta)
		return

	_update_aim()
	_update_noise(delta)

	var wish := _get_wish_dir()
	var speed := _current_speed()

	_move_vel.x = move_toward(_move_vel.x, wish.x * speed, acceleration * delta)
	_move_vel.z = move_toward(_move_vel.z, wish.z * speed, acceleration * delta)

	_knockback = _knockback.move_toward(Vector3.ZERO, knockback_decay * delta)

	velocity.x = _move_vel.x + _knockback.x
	velocity.z = _move_vel.z + _knockback.z
	velocity.y -= gravity * delta

	move_and_slide()

	_update_body(delta)
	_update_footsteps(delta)
	_handle_interaction()

	if Input.is_action_pressed("shoot"):
		_try_shoot()


# --- Aim ---------------------------------------------------------------------

func _update_aim() -> void:
	var cam := _get_camera()
	if cam == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var ray_origin := cam.project_ray_origin(mouse)
	var ray_normal := cam.project_ray_normal(mouse)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_normal)
	if hit == null:
		return
	var ground := hit as Vector3
	aim_world = ground
	var dir := ground - global_position
	dir.y = 0.0
	if dir.length_squared() > 0.0004:
		aim_dir = dir.normalized()


func _get_camera() -> Camera3D:
	if _camera == null or not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_3d()
	return _camera


# --- Movement ----------------------------------------------------------------

func _get_wish_dir() -> Vector3:
	# The top-down camera is fixed and axis aligned, so WASD maps directly to
	# world axes: W = -Z (screen up), S = +Z, A = -X, D = +X.
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := Vector3(input.x, 0.0, input.y)
	wish.y = 0.0
	if wish.length_squared() > 0.0001:
		wish = wish.normalized()
	return wish


func _current_speed() -> float:
	if Input.is_action_pressed("run"):
		return run_speed
	if Input.is_action_pressed("sneak"):
		return sneak_speed
	return walk_speed


func _update_body(delta: float) -> void:
	var target_yaw := atan2(-aim_dir.x, -aim_dir.z)
	_body.rotation.y = lerp_angle(_body.rotation.y, target_yaw, 22.0 * delta)

	_gun_recoil = move_toward(_gun_recoil, 0.0, 7.0 * delta)
	_gun.position.z = -0.25 + _gun_recoil * 0.10

	_muzzle_light.light_energy = move_toward(_muzzle_light.light_energy, 0.0, 45.0 * delta)
	_update_hit_flash(delta)

	_impact_timer = maxf(_impact_timer - delta, 0.0)
	if _impact_fx != null and _impact_timer <= 0.0:
		_impact_fx.visible = false


func _update_hit_flash(delta: float) -> void:
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	if _body_mat == null:
		return
	var on := _hit_flash > 0.0
	_body_mat.emission_enabled = on
	if on:
		_body_mat.emission = Color(1.0, 0.15, 0.15)
		_body_mat.emission_energy_multiplier = 2.5


func _update_noise(delta: float) -> void:
	var moving := Vector3(velocity.x, 0.0, velocity.z).length() > 0.4
	var radius := 0.0
	if moving and not Input.is_action_pressed("sneak"):
		radius = 15.0 if Input.is_action_pressed("run") else 8.0

	_shot_noise = maxf(_shot_noise - delta, 0.0)
	if _shot_noise > 0.0:
		radius = maxf(radius, 20.0)
	noise_radius = radius


func _update_footsteps(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).length()
	if horizontal < 0.4 or Input.is_action_pressed("sneak"):
		_step_dist = 0.0
		return

	_step_dist += horizontal * delta
	var interval := 2.8
	if Input.is_action_pressed("run"):
		interval = 2.0
	if _step_dist >= interval:
		_step_dist = 0.0
		_play_footstep(Input.is_action_pressed("run"))


func _play_footstep(running: bool) -> void:
	if _footstep_sfx == null or _footstep_sfx.stream == null:
		return
	_footstep_sfx.pitch_scale = randf_range(0.9, 1.12)
	_footstep_sfx.volume_db = -9.0 if running else -13.0
	_footstep_sfx.play()
	if noise_radius > 0.0:
		SoundEmitter.emit(get_tree(), global_position, noise_radius, 3.5)


# --- Interaction -------------------------------------------------------------

func _handle_interaction() -> void:
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	if Input.is_action_just_pressed("interact"):
		var door = _nearest_door()
		if door != null:
			door.try_open(self)
		else:
			_toggle_pickup()
	if Input.is_action_just_pressed("throw") and _held != null and is_instance_valid(_held):
		var target := _resolve_shot_target()
		_held.throw_at(target)
		_held = null
	_update_held_position()


func _update_held_position() -> void:
	if _held == null:
		return
	if not is_instance_valid(_held):
		_held = null
		return
	var hold := global_position + Vector3(0.0, 0.9, 0.0) + aim_dir * 0.9
	_held.global_position = hold


func _toggle_pickup() -> void:
	if _held != null and is_instance_valid(_held):
		_held.release()
		_held = null
		return

	var nearest = null
	var nearest_dist := pickup_range
	for box in get_tree().get_nodes_in_group("throwables"):
		if not is_instance_valid(box):
			continue
		if not box.is_idle():
			continue
		var d: float = box.global_position.distance_to(global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest = box
	if nearest != null:
		nearest.pick_up(self)
		_held = nearest


func _nearest_door():
	var nearest = null
	var nearest_dist := _door_range
	for door in get_tree().get_nodes_in_group("doors"):
		if not is_instance_valid(door):
			continue
		var delta: Vector3 = door.global_position - global_position
		delta.y = 0.0
		var d := delta.length()
		if d < nearest_dist:
			nearest_dist = d
			nearest = door
	return nearest


func give_key() -> void:
	has_key = true


func consume_key() -> void:
	has_key = false


# --- Combat ------------------------------------------------------------------

func _try_shoot() -> void:
	if is_dead or reloading:
		return
	if clip <= 0:
		if reserve > 0:
			_start_reload()
		elif _dry_fire <= 0.0:
			_dry_fire = 0.35
			_play_dry_fire()
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_shot < fire_rate:
		return
	_last_shot = now
	_shoot()


func _shoot() -> void:
	var muzzle := _muzzle.global_position

	# Aim at the exact point under the cursor; the moving projectile is then
	# interrupted by the first body along that line.
	var target := _resolve_shot_target()
	var to_target := target - muzzle
	var distance := to_target.length()
	var dir := aim_dir
	if distance > 0.4:
		dir = to_target / distance
		distance = minf(distance + 1.0, shoot_range)
	else:
		distance = shoot_range

	var bullet = _get_bullet()
	if bullet != null:
		bullet.fire(dir, projectile_speed, distance, shot_damage, get_rid(), self)
		bullet.global_position = muzzle

	_play_gunshot()
	SoundEmitter.emit(get_tree(), muzzle, 20.0, 2.0)
	_muzzle_light.light_energy = 4.0
	_gun_recoil = 1.0
	_shot_noise = 0.4
	noise_radius = maxf(noise_radius, 20.0)
	fired.emit(muzzle, dir, 20.0)
	clip -= 1
	if clip <= 0:
		_start_reload()


func _start_reload() -> void:
	if reloading or clip >= clip_size or reserve <= 0:
		return
	reloading = true
	_reload_timer = reload_time


func _update_reload(delta: float) -> void:
	_dry_fire = maxf(_dry_fire - delta, 0.0)
	if not reloading:
		return
	_reload_timer -= delta
	if _reload_timer > 0.0:
		return
	reloading = false
	var need := clip_size - clip
	var take := mini(need, reserve)
	clip += take
	reserve -= take
	_play_reload()


func give_ammo(amount: int) -> void:
	reserve = mini(max_reserve, reserve + amount)
	if clip <= 0 and reserve > 0 and not reloading:
		_start_reload()


func _play_reload() -> void:
	if _reload_sfx == null or _reload_sfx.stream == null:
		return
	_reload_sfx.pitch_scale = randf_range(1.4, 1.6)
	_reload_sfx.volume_db = -12.0
	_reload_sfx.play()


func _play_dry_fire() -> void:
	if _reload_sfx == null or _reload_sfx.stream == null:
		return
	_reload_sfx.pitch_scale = 2.0
	_reload_sfx.volume_db = -22.0
	_reload_sfx.play()


func _resolve_shot_target() -> Vector3:
	var cam := _get_camera()
	if cam == null:
		return global_position + aim_dir * shoot_range
	var mouse := get_viewport().get_mouse_position()
	var ray_origin := cam.project_ray_origin(mouse)
	var ray_normal := cam.project_ray_normal(mouse)
	var ray_end := ray_origin + ray_normal * 200.0

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collision_mask = 1 | 2 | 4
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		return hit.get("position", ray_end)

	var ground: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_normal)
	if ground != null:
		return ground as Vector3
	return global_position + aim_dir * shoot_range


func _build_combat_fx() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for i in range(12):
		var bullet = ProjectileScript.new()
		parent.add_child(bullet)
		bullet.deactivate()
		_bullet_pool.append(bullet)

	_impact_fx = MeshInstance3D.new()
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.08
	spark_mesh.height = 0.16
	_impact_fx.mesh = spark_mesh
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1.0, 0.9, 0.5)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(1.0, 0.7, 0.2)
	spark_mat.emission_energy_multiplier = 4.0
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_impact_fx.material_override = spark_mat
	_impact_fx.visible = false
	parent.add_child(_impact_fx)

	_warm_up_fx()


func _warm_up_fx() -> void:
	# Render each effect once during load so the Web build does not compile
	# their shaders on the first shot (which shows up as a hitch).
	if _bullet_pool.is_empty():
		return
	var probe: Node3D = _bullet_pool[0]
	probe.global_position = global_position + Vector3(0.0, 1.4, 0.0)
	probe.visible = true
	await get_tree().process_frame
	probe.visible = false
	if _impact_fx != null:
		_impact_fx.global_position = global_position + Vector3(0.0, 1.0, 0.0)
		_impact_fx.visible = true
		await get_tree().process_frame
		_impact_fx.visible = false


func _get_bullet():
	for i in range(_bullet_pool.size()):
		var idx: int = (_bullet_cursor + i) % _bullet_pool.size()
		var bullet = _bullet_pool[idx]
		if bullet != null and is_instance_valid(bullet) and not bullet.active:
			_bullet_cursor = (idx + 1) % _bullet_pool.size()
			return bullet
	if _bullet_pool.is_empty():
		return null
	var fallback = _bullet_pool[_bullet_cursor]
	_bullet_cursor = (_bullet_cursor + 1) % _bullet_pool.size()
	return fallback


func show_impact(pos: Vector3) -> void:
	if _impact_fx == null:
		return
	_impact_fx.global_position = pos
	_impact_fx.visible = true
	_impact_timer = 0.08


func _play_gunshot() -> void:
	if _gunshot_sfx != null and _gunshot_sfx.stream != null:
		_gunshot_sfx.pitch_scale = randf_range(0.94, 1.06)
		_gunshot_sfx.play()


func apply_knockback(impulse: Vector3) -> void:
	_knockback += impulse
	if _knockback.length() > knockback_max:
		_knockback = _knockback.normalized() * knockback_max


# --- Health ------------------------------------------------------------------

func take_hit(amount: float, from_dir: Vector3) -> void:
	if is_dead:
		return
	health = maxf(health - amount, 0.0)
	_hit_flash = 0.25
	var push := from_dir
	push.y = 0.0
	if push.length_squared() > 0.0001:
		apply_knockback(push.normalized() * 5.0)
	if health <= 0.0:
		_die()


func _die() -> void:
	is_dead = true
	_dead_timer = 2.5
	_move_vel = Vector3.ZERO
	_knockback = Vector3.ZERO
	velocity = Vector3.ZERO
	noise_radius = 0.0
	if _held != null and is_instance_valid(_held):
		_held.release()
		_held = null


func _respawn() -> void:
	is_dead = false
	health = max_health
	clip = clip_size
	reloading = false
	_reload_timer = 0.0
	global_position = _spawn_position
	velocity = Vector3.ZERO
	_move_vel = Vector3.ZERO
	_knockback = Vector3.ZERO
	_hit_flash = 0.0
	has_key = false


func _update_death(delta: float) -> void:
	_dead_timer -= delta
	velocity.x = 0.0
	velocity.z = 0.0
	velocity.y -= gravity * delta
	move_and_slide()
	_update_hit_flash(delta)
	if _dead_timer <= 0.0:
		_respawn()
