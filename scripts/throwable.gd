extends RigidBody3D

## Small throwable box. Press E to pick up, right-click to throw it toward the
## cursor. On landing it emits a sound cue (see SoundEmitter) that nearby
## enemies will investigate, making it a reusable distraction.

const SoundEmitter := preload("res://scripts/sound_emitter.gd")
const SoundPulse := preload("res://scripts/sound_pulse.gd")

enum State { IDLE, HELD, THROWN }

@export var sound_radius := 16.0
@export var sound_accuracy := 1.5

var state := State.IDLE

var _holder = null
var _thrown_age := 0.0
var _landed := false
var _mesh: MeshInstance3D
var _sfx: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("throwables")
	collision_layer = 8
	collision_mask = 1
	gravity_scale = 1.0
	linear_damp = 0.1
	angular_damp = 0.5

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 0.5, 0.5)
	collision.shape = shape
	add_child(collision)

	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.62, 0.25)
	mat.roughness = 0.7
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.4, 0.1)
	mat.emission_energy_multiplier = 0.4
	_mesh.material_override = mat
	add_child(_mesh)

	_sfx = AudioStreamPlayer3D.new()
	var stream := load("res://audio/throw_impact.wav")
	if stream != null:
		_sfx.stream = stream
	_sfx.volume_db = -4.0
	_sfx.unit_size = 8.0
	_sfx.max_distance = 30.0
	_sfx.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_sfx)


func _physics_process(delta: float) -> void:
	if state == State.THROWN:
		_thrown_age += delta
		if _thrown_age > 0.12 and linear_velocity.length() < 0.8:
			_on_landed()
	elif state == State.IDLE:
		if global_position.y < -5.0:
			queue_free()


func is_idle() -> bool:
	return state == State.IDLE


func pick_up(holder: Node3D) -> void:
	if state != State.IDLE:
		return
	state = State.HELD
	_holder = holder
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


func release() -> void:
	if state != State.HELD:
		return
	state = State.IDLE
	_holder = null
	freeze = false
	collision_layer = 8
	collision_mask = 1
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


func throw_at(target: Vector3) -> void:
	if state != State.HELD:
		return
	state = State.THROWN
	_holder = null
	_thrown_age = 0.0
	_landed = false
	freeze = false
	collision_layer = 8
	collision_mask = 1

	var to_target := target - global_position
	var flat := Vector3(to_target.x, 0.0, to_target.z)
	var dist := flat.length()
	var launch := flat.normalized() * clampf(6.0 + dist * 0.9, 7.0, 18.0)
	launch.y = 2.0 + dist * 0.18
	linear_velocity = launch
	angular_velocity = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))


func _on_landed() -> void:
	if _landed:
		return
	_landed = true
	state = State.IDLE
	SoundEmitter.emit(get_tree(), global_position, sound_radius, sound_accuracy)
	SoundPulse.spawn(global_position, Color(1.0, 0.85, 0.4, 0.65), 4.0, 0.45)

	# A box landing on/near an alarm trap sets it off.
	for trap in get_tree().get_nodes_in_group("sound_traps"):
		if not is_instance_valid(trap):
			continue
		if trap.global_position.distance_to(global_position) <= 2.5 and trap.has_method("trigger"):
			trap.trigger()
	if _sfx != null and _sfx.stream != null:
		_sfx.pitch_scale = randf_range(0.9, 1.1)
		_sfx.play()
