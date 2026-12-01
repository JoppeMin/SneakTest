extends Node3D

## Fast ballistic projectile.
##
## Rather than an instant raycast at the cursor, this node advances along its
## direction each physics frame (a lerped step) and raycasts the segment it just
## crossed. It is therefore stopped by the first enemy (or wall) in its path.

var direction := Vector3.FORWARD
var speed := 140.0
var max_range := 60.0
var damage := 30.0
var exclude_rid: RID = RID()

var _travelled := 0.0


func setup(dir: Vector3, spd: float, rng: float, dmg: float, exclude: RID) -> void:
	direction = dir.normalized()
	speed = spd
	max_range = rng
	damage = dmg
	exclude_rid = exclude


func _ready() -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.9, 0.4)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.2)
	mat.emission_energy_multiplier = 6.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	add_child(mesh)


func _physics_process(delta: float) -> void:
	var from := global_position
	var step := direction * speed * delta
	var to := from + step

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1 | 2 | 4  # world + actors + ragdolls/corpses
	if exclude_rid.is_valid():
		query.exclude = [exclude_rid]
	var hit := space.intersect_ray(query)

	if not hit.is_empty():
		global_position = hit.get("position", to)
		var collider: Object = hit.get("collider")
		if collider != null and collider.has_method("take_damage"):
			collider.take_damage(damage, direction, global_position)
		_spawn_impact()
		queue_free()
		return

	global_position = to
	_travelled += step.length()
	if _travelled >= max_range:
		queue_free()


func _spawn_impact() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var spark := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	spark.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.9, 0.5)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.2)
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark.material_override = mat
	parent.add_child(spark)
	spark.global_position = global_position
	get_tree().create_timer(0.12).timeout.connect(spark.queue_free)
