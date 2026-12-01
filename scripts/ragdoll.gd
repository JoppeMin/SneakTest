extends RigidBody3D

## Physics ragdoll for a dead enemy.
##
## While tumbling it only collides with the world (layer 1) and *not* with the
## player or other enemies (layer 2), so it can never disturb them. Once it
## comes to rest it freezes, becomes a solid world obstacle, blocks navigation,
## and gently pushes any actor that was standing inside it out of the way.

var nav_grid = null
var hit_direction := Vector3.FORWARD
var block_radius := 0.85

var _frozen := false
var _settle := 0.0
var _age := 0.0
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _health := 60.0
var _bursting := false
var _flash := 0.0


func _ready() -> void:
	add_to_group("corpses")
	collision_layer = 4
	collision_mask = 1
	gravity_scale = 1.0
	linear_damp = 2.5
	angular_damp = 5.0

	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.5
	collision.shape = capsule
	add_child(collision)

	var mesh := MeshInstance3D.new()
	var body_capsule := CapsuleMesh.new()
	body_capsule.radius = 0.42
	body_capsule.height = 1.5
	mesh.mesh = body_capsule
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.12, 0.12)
	mat.roughness = 0.8
	mesh.material_override = mat
	add_child(mesh)
	_mesh = mesh
	_mat = mat

	var push := Vector3(hit_direction.x, 0.0, hit_direction.z)
	if push.length_squared() < 0.01:
		push = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	push = push.normalized()
	linear_velocity = push * 2.2 + Vector3(0.0, 1.4, 0.0)
	angular_velocity = Vector3(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0), randf_range(-3.0, 3.0))


func _physics_process(delta: float) -> void:
	_update_flash(delta)
	if _bursting or _frozen:
		return
	_age += delta
	if global_position.y < -10.0:
		queue_free()
		return

	if linear_velocity.length() < 0.4 and angular_velocity.length() < 1.0:
		_settle += delta
	else:
		_settle = 0.0

	if _settle >= 0.35 or _age > 5.0:
		_freeze()


func _freeze() -> void:
	_frozen = true
	freeze = true
	collision_layer = 1
	collision_mask = 1
	_push_out_actors()
	if nav_grid != null:
		nav_grid.block_circle(global_position, block_radius)


func _push_out_actors() -> void:
	var targets: Array = get_tree().get_nodes_in_group("enemies")
	var player = get_tree().get_first_node_in_group("player")
	if player != null:
		targets.append(player)

	var min_dist := block_radius + 0.5
	for body in targets:
		if not is_instance_valid(body):
			continue
		var to: Vector3 = body.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		if dist >= min_dist:
			continue
		var dir := to.normalized() if dist > 0.001 else Vector3.RIGHT
		var pos: Vector3 = global_position + dir * min_dist
		body.global_position = Vector3(pos.x, 0.0, pos.z)
		if body.has_method("apply_knockback"):
			body.apply_knockback(dir * 3.0)
		else:
			body.velocity += dir * 4.0


func take_damage(amount: float, _dir: Vector3, _point: Vector3) -> void:
	if _bursting or _health <= 0.0:
		return
	_health -= amount
	_flash = 0.12
	if _health <= 0.0:
		_burst()


func _update_flash(delta: float) -> void:
	if _mat == null:
		return
	_flash = maxf(_flash - delta, 0.0)
	var on := _flash > 0.0
	_mat.emission_enabled = on
	if on:
		_mat.emission = Color(1.0, 0.3, 0.3)
		_mat.emission_energy_multiplier = 2.0


func _burst() -> void:
	if _bursting:
		return
	_bursting = true
	_spawn_burst_particles()
	if _frozen and nav_grid != null:
		nav_grid.unblock_circle(global_position, block_radius)
	queue_free()


func _spawn_burst_particles() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = 18
	particles.lifetime = 0.55
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.initial_velocity_min = 2.5
	particles.initial_velocity_max = 6.0
	particles.gravity = Vector3(0.0, -14.0, 0.0)
	particles.scale_amount_min = 0.04
	particles.scale_amount_max = 0.10
	var part_mesh := SphereMesh.new()
	part_mesh.radius = 1.0
	part_mesh.height = 2.0
	var part_mat := StandardMaterial3D.new()
	part_mat.albedo_color = Color(0.55, 0.10, 0.10)
	part_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	part_mesh.material = part_mat
	particles.mesh = part_mesh
	parent.add_child(particles)
	particles.global_position = global_position
	particles.emitting = true
	get_tree().create_timer(0.8).timeout.connect(particles.queue_free)
