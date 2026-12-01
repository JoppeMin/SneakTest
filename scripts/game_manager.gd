extends Node

## Horde spawner / game manager.
##
## Keeps at most `max_enemies` alive and trickles new ones in over time at
## random walkable spots that are a good distance from the player.

const EnemyScene := preload("res://scenes/enemy.tscn")

@export var max_enemies := 8
@export var spawn_interval := 1.8
@export var initial_wave := 4
@export var spawn_min_dist := 12.0
@export var spawn_max_dist := 50.0
@export var arena_half := 28.0

## Fixed spawn/patrol spots spread across the rooms, hub and alcoves. Enemies
## spawn at one of these (when it is reachable and away from the player) and
## roam between them.
@export var spawn_points: Array[Vector3] = [
	Vector3(-9.0, 0.5, -26.0),
	Vector3(9.0, 0.5, -26.0),
	Vector3(-23.0, 0.5, -8.0),
	Vector3(-23.0, 0.5, 8.0),
	Vector3(-5.0, 0.5, 0.0),
	Vector3(5.0, 0.5, 0.0),
	Vector3(7.5, 0.5, -13.0),
	Vector3(-7.5, 0.5, 13.0),
	Vector3(-6.0, 0.5, 26.0),
	Vector3(6.0, 0.5, 26.0),
	Vector3(23.0, 0.5, -6.0),
	Vector3(23.0, 0.5, 6.0),
]

var _player = null
var _nav = null
var _spawn_parent: Node = null
var _timer := 0.0
var _reach_timer := 0.0
var _active := false


func setup(player, nav, spawn_parent: Node) -> void:
	_player = player
	_nav = nav
	_spawn_parent = spawn_parent
	_active = true
	if _nav != null and _player != null:
		_nav.compute_reachability(_player.global_position)
	for i in range(initial_wave):
		_spawn_one()
	_timer = spawn_interval
	_reach_timer = 5.0


func _process(delta: float) -> void:
	if not _active or _player == null or _spawn_parent == null:
		return

	# Refresh the reachable set occasionally so newly opened doors / corpse
	# blockages are respected.
	_reach_timer -= delta
	if _reach_timer <= 0.0:
		_reach_timer = 5.0
		if _nav != null:
			_nav.compute_reachability(_player.global_position)

	_timer -= delta
	if _timer > 0.0:
		return
	_timer = spawn_interval
	if get_tree().get_nodes_in_group("enemies").size() >= max_enemies:
		return
	_spawn_one()


func _spawn_one() -> void:
	if _player == null or _spawn_parent == null:
		return
	var spot = _pick_spawn_point()
	if spot == null:
		return
	var enemy = EnemyScene.instantiate()
	enemy.nav_grid = _nav
	enemy.patrol_points = spawn_points
	enemy.position = spot
	_spawn_parent.add_child(enemy)


func _pick_spawn_point() -> Variant:
	var valid: Array = []
	for spot in spawn_points:
		if not _spot_is_free(spot):
			continue
		if _player != null and _player.global_position.distance_to(spot) < spawn_min_dist:
			continue
		valid.append(spot)
	if not valid.is_empty():
		return valid[randi() % valid.size()]

	# Fallback for the rare case every fixed spot is blocked or too close.
	for attempt in range(30):
		var angle := randf() * TAU
		var dist := randf_range(spawn_min_dist, spawn_max_dist)
		var candidate: Vector3 = _player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * dist
		if absf(candidate.x) > arena_half or absf(candidate.z) > arena_half:
			continue
		if not _spot_is_free(candidate):
			continue
		return candidate
	return null


func _spot_is_free(spot: Vector3) -> bool:
	if _nav != null:
		var cell: Vector2i = _nav.world_to_cell(spot)
		if _nav.is_solid(cell):
			return false
		if not _nav.is_reachable_cell(cell):
			return false
	for other in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(other) and other.global_position.distance_to(spot) < 2.0:
			return false
	return true
