extends StaticBody3D

## Alarm trap. Makes a loud sound when the player steps close to it or when it
## is shot. The noise is broadcast through the modular sound-cue system, so any
## nearby enemy will investigate the trap's location.

const SoundEmitter := preload("res://scripts/sound_emitter.gd")
const SoundPulse := preload("res://scripts/sound_pulse.gd")

@export var sound_radius := 40.0
@export var sound_accuracy := 0.6
@export var trigger_radius := 2.0
@export var cooldown := 6.0

var _cooldown := 0.0
var _flash := 0.0
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _sfx: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("sound_traps")

	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.35
	shape.height = 0.5
	collision.shape = shape
	collision.position = Vector3(0.0, 0.25, 0.0)
	add_child(collision)

	_mesh = MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.3
	cylinder.bottom_radius = 0.4
	cylinder.height = 0.5
	_mesh.mesh = cylinder
	_mesh.position = Vector3(0.0, 0.25, 0.0)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.75, 0.25, 0.12)
	_mat.roughness = 0.5
	_mat.emission_enabled = true
	_mat.emission = Color(0.9, 0.35, 0.1)
	_mat.emission_energy_multiplier = 0.8
	_mesh.material_override = _mat
	add_child(_mesh)

	_sfx = AudioStreamPlayer3D.new()
	var stream := load("res://audio/trap_alarm.wav")
	if stream != null:
		_sfx.stream = stream
	_sfx.volume_db = -2.0
	_sfx.unit_size = 18.0
	_sfx.max_distance = 60.0
	_sfx.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_sfx)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_flash = maxf(_flash - delta, 0.0)
	if _mat != null:
		_mat.emission_energy_multiplier = 0.8 + _flash * 4.0
	if _cooldown > 0.0:
		return
	var player = get_tree().get_first_node_in_group("player")
	if player != null and player.global_position.distance_to(global_position) < trigger_radius:
		_trigger()


func take_damage(_amount: float, _dir: Vector3, _point: Vector3) -> void:
	_trigger()


func trigger() -> void:
	_trigger()


func _trigger() -> void:
	if _cooldown > 0.0:
		return
	_cooldown = cooldown
	_flash = 1.0
	SoundEmitter.emit(get_tree(), global_position, sound_radius, sound_accuracy)
	SoundPulse.spawn(global_position, Color(1.0, 0.45, 0.15, 0.8), 10.0, 0.7)
	if _sfx != null and _sfx.stream != null:
		_sfx.pitch_scale = randf_range(0.95, 1.05)
		_sfx.play()
