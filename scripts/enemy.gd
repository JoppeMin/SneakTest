extends CharacterBody3D

## Fog-dwelling enemy with an investigation-based awareness model.
##
## Hearing a sound does NOT reveal the player. `hear_sound` gives the enemy an
## *estimate* of where the sound came from; the enemy scouts that spot (looking
## around) and only switches to a real chase when it actually sees the player.
## This lets the player make noise and then flank.

const RagdollScript := preload("res://scripts/ragdoll.gd")
const SoundPulse := preload("res://scripts/sound_pulse.gd")

enum State { WANDER, INVESTIGATE, CHASE, RELOCATE }

@export var wander_speed := 2.4
@export var investigate_speed := 3.6
@export var chase_speed := 5.8
@export var sight_range := 9.0
@export var contact_range := 1.25
@export var contact_damage := 20.0
@export var wander_radius := 9.0
@export var max_health := 90.0
@export var repath_interval := 0.35
@export var investigate_duration := 7.0
@export var search_duration := 2.6
@export var lose_sight_time := 1.2
@export var blocked_time_limit := 1.2
@export var relocate_duration_min := 2.0
@export var relocate_duration_max := 3.5

## Assigned by the level (a NavGrid instance).
var nav_grid = null
## Fixed room/hub points the enemy roams between (assigned by the manager).
var patrol_points: Array = []

var _player = null
var _spawn := Vector3.ZERO

var _footstep: AudioStreamPlayer3D
var _alert_sfx: AudioStreamPlayer3D
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D

var _state := State.WANDER
var _health := 0.0
var _dead := false
var _step_timer := 0.0
var _contact_cd := 0.0
var _hit_flash := 0.0
var _stagger := 0.0
var _wander_target := Vector3.ZERO
var _wander_wait := 0.0
var _stuck_time := 0.0

var _investigate_target := Vector3.ZERO
var _investigate_timer := 0.0
var _searching := false
var _search_timer := 0.0
var _scan_spin := 1.6

var _last_seen_pos := Vector3.ZERO
var _lose_sight_timer := 0.0
var _blocked_time := 0.0

var _relocate_timer := 0.0
var _relocate_target := Vector3.ZERO

var _path := PackedVector3Array()
var _path_index := 0
var _repath_timer := 0.0
var _last_hit_dir := Vector3.ZERO


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 2
	collision_mask = 3
	_spawn = global_position
	_health = max_health
	_build_body()
	_build_audio()
	_pick_wander_target()
	_wander_wait = randf_range(0.5, 2.0)
	_repath_timer = randf_range(0.0, repath_interval)
	_state = State.WANDER


func _build_body() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.5
	collision.shape = capsule
	collision.position = Vector3(0.0, 0.75, 0.0)
	add_child(collision)

	_mesh = MeshInstance3D.new()
	var body_capsule := CapsuleMesh.new()
	body_capsule.radius = 0.42
	body_capsule.height = 1.5
	_mesh.mesh = body_capsule
	_mesh.position = Vector3(0.0, 0.75, 0.0)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.62, 0.16, 0.16)
	_mat.roughness = 0.7
	_mat.emission_enabled = false
	_mesh.material_override = _mat
	add_child(_mesh)

	var nose := MeshInstance3D.new()
	var nose_box := BoxMesh.new()
	nose_box.size = Vector3(0.18, 0.16, 0.34)
	nose.mesh = nose_box
	nose.position = Vector3(0.0, 0.9, -0.5)
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.85, 0.78, 0.7)
	nose.material_override = nose_mat
	add_child(nose)


func _build_audio() -> void:
	_footstep = AudioStreamPlayer3D.new()
	var foot_stream := load("res://audio/footstep_enemy.wav")
	if foot_stream != null:
		_footstep.stream = foot_stream
	_footstep.volume_db = -7.0
	_footstep.unit_size = 10.0
	_footstep.max_distance = 34.0
	_footstep.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_footstep)

	_alert_sfx = AudioStreamPlayer3D.new()
	var alert_stream := load("res://audio/enemy_alert.wav")
	if alert_stream != null:
		_alert_sfx.stream = alert_stream
	_alert_sfx.volume_db = -9.0
	_alert_sfx.unit_size = 12.0
	_alert_sfx.max_distance = 36.0
	_alert_sfx.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_alert_sfx)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_ensure_player()

	_contact_cd = maxf(_contact_cd - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	_stagger = maxf(_stagger - delta, 0.0)
	_update_flash()

	var dist := 9999.0
	var seen := false
	var player_alive := false
	if _player != null:
		player_alive = not _player.is_dead
		dist = global_position.distance_to(_player.global_position)
		if player_alive and dist <= sight_range:
			seen = _has_line_of_sight()

	if seen:
		_last_seen_pos = _player.global_position
		_lose_sight_timer = 0.0
		if _state != State.CHASE and _state != State.RELOCATE:
			_enter_chase()
	elif _state == State.CHASE:
		_lose_sight_timer += delta
		if _lose_sight_timer > lose_sight_time:
			_enter_investigate(_last_seen_pos, true)

	var wish := Vector3.ZERO
	var speed := wander_speed

	match _state:
		State.WANDER:
			var direct := _wander_dir(delta)
			_repath_to(_wander_target, delta)
			wish = _follow_path()
			if wish == Vector3.ZERO:
				wish = direct
			speed = wander_speed
		State.INVESTIGATE:
			_investigate_timer -= delta
			if _investigate_timer <= 0.0:
				_state = State.WANDER
			elif _searching:
				_search_timer += delta
				if _search_timer >= search_duration:
					_state = State.WANDER
				else:
					rotation.y += _scan_spin * delta
			else:
				_repath_to(_investigate_target, delta)
				wish = _follow_path()
				if wish == Vector3.ZERO:
					wish = _flat_direction_to(_investigate_target)
				speed = investigate_speed
				if global_position.distance_to(_investigate_target) < 1.3:
					_searching = true
					_search_timer = 0.0
					_scan_spin = 1.6 if randf() < 0.5 else -1.6
		State.CHASE:
			_repath_to(_player.global_position, delta)
			wish = _follow_path()
			if wish == Vector3.ZERO:
				wish = _direction_to_player()
			speed = chase_speed

			var horizontal_speed := Vector2(velocity.x, velocity.z).length()
			var blocked := horizontal_speed < 0.4
			if _path.is_empty() and dist > 3.0:
				blocked = true
			if blocked:
				_blocked_time += delta
			else:
				_blocked_time = 0.0
			if _blocked_time > blocked_time_limit:
				_enter_relocate()
		State.RELOCATE:
			_relocate_timer -= delta
			if _relocate_timer <= 0.0:
				_enter_investigate(_last_seen_pos, true)
			else:
				_repath_to(_relocate_target, delta)
				wish = _follow_path()
				if wish == Vector3.ZERO:
					wish = _flat_direction_to(_relocate_target)
				speed = chase_speed
				if global_position.distance_to(_relocate_target) < 1.5:
					_relocate_timer = 0.0

	if _stagger > 0.0:
		speed *= 0.35
	velocity.x = move_toward(velocity.x, wish.x * speed, 30.0 * delta)
	velocity.z = move_toward(velocity.z, wish.z * speed, 30.0 * delta)
	velocity.y -= 25.0 * delta
	move_and_slide()

	if not (_state == State.INVESTIGATE and _searching):
		_rotate_toward(wish, delta)
	_update_footsteps(delta)

	if player_alive and dist < contact_range and _contact_cd <= 0.0:
		_bump_player()


# --- Sound events ------------------------------------------------------------

func hear_sound(position: Vector3, radius: float, accuracy: float) -> void:
	if _dead or _state == State.CHASE or _state == State.RELOCATE:
		return
	var d := global_position.distance_to(position)
	if d > radius:
		return

	# The farther the sound, the less precise the estimate.
	var scaled := accuracy * clampf(d / maxf(radius, 0.001), 0.35, 1.0)
	var estimate := position + Vector3(randf_range(-scaled, scaled), 0.0, randf_range(-scaled, scaled))
	estimate.y = 0.0

	var was_wandering := _state == State.WANDER
	_state = State.INVESTIGATE
	_investigate_target = estimate
	_investigate_timer = investigate_duration
	_searching = false
	_search_timer = 0.0
	_path = PackedVector3Array()
	_repath_timer = 0.0

	if was_wandering:
		_play_alert()


func _enter_chase() -> void:
	if _state != State.CHASE:
		_play_alert()
	_state = State.CHASE
	_blocked_time = 0.0
	_searching = false
	_path = PackedVector3Array()
	_repath_timer = 0.0


func _enter_investigate(target: Vector3, with_jitter: bool) -> void:
	_state = State.INVESTIGATE
	_searching = false
	_search_timer = 0.0
	_investigate_timer = investigate_duration
	var point := target
	if with_jitter:
		point += Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
	point.y = 0.0
	_investigate_target = point
	_path = PackedVector3Array()
	_repath_timer = 0.0


func _enter_relocate() -> void:
	_state = State.RELOCATE
	_blocked_time = 0.0
	_relocate_timer = randf_range(relocate_duration_min, relocate_duration_max)
	_relocate_target = _pick_relocate_target()
	_path = PackedVector3Array()
	_repath_timer = 0.0


# --- Perception --------------------------------------------------------------

func _ensure_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")


func _has_line_of_sight() -> bool:
	if _player == null:
		return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 1.1, 0.0)
	var to: Vector3 = _player.global_position + Vector3(0.0, 1.0, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	query.exclude = [get_rid(), _player.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty()


# --- Pathfinding -------------------------------------------------------------

func _repath_to(target: Vector3, delta: float) -> void:
	_repath_timer -= delta
	if _repath_timer > 0.0 and not _path.is_empty():
		return
	_repath_timer = repath_interval
	if nav_grid == null:
		_path = PackedVector3Array()
		return
	_path = nav_grid.find_path(global_position, target)
	_path_index = 0
	if _path.size() > 1:
		var first: Vector3 = _path[0]
		if Vector2(first.x - global_position.x, first.z - global_position.z).length() < 1.2:
			_path_index = 1


func _follow_path() -> Vector3:
	while _path_index < _path.size():
		var waypoint: Vector3 = _path[_path_index]
		var to_waypoint := Vector3(waypoint.x - global_position.x, 0.0, waypoint.z - global_position.z)
		if to_waypoint.length() < 0.7:
			_path_index += 1
			continue
		return to_waypoint.normalized()
	return Vector3.ZERO


func _pick_relocate_target() -> Vector3:
	if nav_grid == null:
		return global_position + Vector3(randf_range(-12.0, 12.0), 0.0, randf_range(-12.0, 12.0))
	for attempt in range(20):
		var angle := randf() * TAU
		var dist := randf_range(16.0, 36.0)
		var candidate: Vector3 = global_position + Vector3(cos(angle), 0.0, sin(angle)) * dist
		if absf(candidate.x) > 28.0 or absf(candidate.z) > 28.0:
			continue
		if nav_grid.is_solid(nav_grid.world_to_cell(candidate)):
			continue
		return candidate
	return global_position + Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0))


# --- Direction helpers -------------------------------------------------------

func _direction_to_player() -> Vector3:
	if _player == null:
		return Vector3.ZERO
	return _flat_direction_to(_player.global_position)


func _flat_direction_to(target: Vector3) -> Vector3:
	var d := target - global_position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return Vector3.ZERO
	return d.normalized()


# --- Wandering ---------------------------------------------------------------

func _wander_dir(delta: float) -> Vector3:
	var to_target: Vector3 = _wander_target - global_position
	to_target.y = 0.0
	if to_target.length() < 1.2:
		# Pause at the destination, then head for another room.
		_wander_wait -= delta
		if _wander_wait <= 0.0:
			_pick_wander_target()
			_wander_wait = randf_range(1.5, 3.5)
			to_target = _wander_target - global_position
			to_target.y = 0.0
		else:
			return Vector3.ZERO
	if to_target.length_squared() < 0.0001:
		return Vector3.ZERO
	return to_target.normalized()


func _pick_wander_target() -> void:
	if not patrol_points.is_empty():
		var candidates: Array = []
		for p in patrol_points:
			var point: Vector3 = p
			if point.distance_to(global_position) < 6.0:
				continue
			if nav_grid != null:
				var cell = nav_grid.world_to_cell(point)
				if nav_grid.is_solid(cell) or not nav_grid.is_reachable_cell(cell):
					continue
			candidates.append(point)
		if not candidates.is_empty():
			_wander_target = candidates[randi() % candidates.size()]
			return
	_wander_target = _spawn + Vector3(
		randf_range(-wander_radius, wander_radius),
		0.0,
		randf_range(-wander_radius, wander_radius)
	)


# --- Combat / death ----------------------------------------------------------

func _bump_player() -> void:
	_contact_cd = 0.9
	var dir := _direction_to_player()
	if dir == Vector3.ZERO:
		dir = Vector3(0.0, 0.0, 1.0)
	if _player != null and not _player.is_dead and _player.has_method("take_hit"):
		_player.take_hit(contact_damage, dir)
	velocity.x -= dir.x * 3.0
	velocity.z -= dir.z * 3.0


func take_damage(amount: float, dir: Vector3, _point: Vector3) -> void:
	if _dead:
		return
	_last_hit_dir = dir
	_health -= amount
	_hit_flash = 0.12
	_stagger = 0.18
	if _player != null and _state != State.CHASE:
		# Being hit hints at roughly where the shot came from.
		hear_sound(_player.global_position, 999.0, 2.0)
	if _player != null:
		var away: Vector3 = global_position - _player.global_position
		away.y = 0.0
		if away.length_squared() > 0.001:
			velocity += away.normalized() * 3.0
	if _health <= 0.0:
		_die()


func _die() -> void:
	if _dead:
		return
	_dead = true
	_spawn_ragdoll()
	queue_free()


func _spawn_ragdoll() -> void:
	var parent := get_parent()
	if parent == null:
		return

	var ragdoll = RagdollScript.new()
	ragdoll.nav_grid = nav_grid
	ragdoll.hit_direction = _last_hit_dir
	parent.add_child(ragdoll)
	ragdoll.global_position = global_position + Vector3(0.0, 0.75, 0.0)


# --- Visuals / audio ---------------------------------------------------------

func _rotate_toward(wish: Vector3, delta: float) -> void:
	if wish.length_squared() > 0.0001:
		var target_yaw := atan2(-wish.x, -wish.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 10.0 * delta)


func _update_footsteps(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).length()
	if horizontal < 0.4:
		_step_timer = 0.0
		return
	_step_timer -= delta
	if _step_timer <= 0.0:
		var interval := 0.32 if _state != State.WANDER else 0.55
		_step_timer = interval
		var played := false
		if _footstep != null and _footstep.stream != null:
			_footstep.pitch_scale = randf_range(0.85, 1.15)
			_footstep.play()
			played = true
		if played and _should_show_sound_ring():
			SoundPulse.spawn(global_position, Color(0.55, 0.8, 1.0, 0.55), 3.0, interval)


func _should_show_sound_ring() -> bool:
	if visible:
		return false
	if _player == null:
		return false
	if global_position.distance_to(_player.global_position) > 24.0:
		return false
	return true


func _play_alert() -> void:
	var played := false
	if _alert_sfx != null and _alert_sfx.stream != null:
		_alert_sfx.pitch_scale = randf_range(0.9, 1.1)
		_alert_sfx.play()
		played = true
	if played and _should_show_sound_ring():
		SoundPulse.spawn(global_position, Color(0.55, 0.8, 1.0, 0.55), 4.5, 0.45)


func _update_flash() -> void:
	if _mat == null:
		return
	var flashing := _hit_flash > 0.0
	_mat.emission_enabled = flashing
	if flashing:
		_mat.emission = Color(1.0, 1.0, 1.0)
		_mat.emission_energy_multiplier = 3.0
