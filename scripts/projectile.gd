extends Node3D

## Fast ballistic projectile, designed to be pooled.
##
## Rather than an instant raycast at the cursor, this node advances along its
## direction each physics frame (a lerped step) and raycasts the segment it just
## crossed. It is therefore stopped by the first enemy (or wall) in its path.
##
## The player keeps a pool of these and calls fire()/deactivate() instead of
## creating and freeing a node for every shot (a big win on the single-threaded
## web build).

var active := false
var direction := Vector3.FORWARD
var speed := 140.0
var max_range := 60.0
var damage := 30.0
var exclude_rid: RID = RID()

var _travelled := 0.0
var _shooter = null

# Shared across every pooled projectile; created once.
static var _mesh: SphereMesh
static var _mat: StandardMaterial3D


func _ready() -> void:
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 0.09
		_mesh.height = 0.18
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(1.0, 0.9, 0.4)
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.7, 0.2)
		_mat.emission_energy_multiplier = 6.0
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mesh := MeshInstance3D.new()
	mesh.mesh = _mesh
	mesh.material_override = _mat
	add_child(mesh)
	visible = false


func fire(dir: Vector3, spd: float, rng: float, dmg: float, exclude: RID, shooter = null) -> void:
	direction = dir.normalized()
	speed = spd
	max_range = rng
	damage = dmg
	exclude_rid = exclude
	_shooter = shooter
	_travelled = 0.0
	active = true
	visible = true


func deactivate() -> void:
	active = false
	visible = false


func _physics_process(delta: float) -> void:
	if not active:
		return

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
		if _shooter != null and is_instance_valid(_shooter) and _shooter.has_method("show_impact"):
			_shooter.show_impact(global_position)
		deactivate()
		return

	global_position = to
	_travelled += step.length()
	if _travelled >= max_range:
		deactivate()
