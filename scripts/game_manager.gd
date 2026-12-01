extends Node

## Horde spawner / game manager.
##
## Keeps at most `max_enemies` alive and trickles new ones in over time at
## random walkable spots that are a good distance from the player.

const EnemyScene := preload("res://scenes/enemy.tscn")

@export var max_enemies := 10
@export var spawn_interval := 1.8
@export var initial_wave := 4
@export var spawn_min_dist := 12.0
@export var spawn_max_dist := 50.0
@export var arena_half := 28.0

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
	enemy.position = spot
	_spawn_parent.add_child(enemy)


func _pick_spawn_point() -> Variant:
	for attempt in range(30):
		var angle := randf() * TAU
		var dist := randf_range(spawn_min_dist, spawn_max_dist)
		var candidate: Vector3 = _player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * dist
		if absf(candidate.x) > arena_half or absf(candidate.z) > arena_half:
			continue
		if _nav != null and _nav.is_solid(_nav.world_to_cell(candidate)):
			continue
		if _nav != null and not _nav.is_reachable_cell(_nav.world_to_cell(candidate)):
			continue
		var clear := true
		for other in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(other) and other.global_position.distance_to(candidate) < 2.0:
				clear = false
				break
		if clear:
			return candidate
	return null
