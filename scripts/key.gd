extends Node3D

## A floating key. Walk close to pick it up. The player then carries it until
## the locked door consumes it.

const SoundPulse := preload("res://scripts/sound_pulse.gd")

var _player = null
var _t := 0.0
var _taken := false


func _ready() -> void:
	add_to_group("keys")
	_build()


func _build() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.75, 0.2)
	mat.emission_energy_multiplier = 2.4
	mat.metallic = 0.7
	mat.roughness = 0.25

	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.16, 0.10, 0.62)
	body.mesh = box
	body.material_override = mat
	add_child(body)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.12
	torus.outer_radius = 0.18
	torus.rings = 12
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = mat
	ring.position = Vector3(0.0, 0.0, -0.38)
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(ring)


func _physics_process(delta: float) -> void:
	if _taken:
		return
	_t += delta
	rotation.y += delta * 1.8
	position.y = 0.9 + sin(_t * 2.0) * 0.12

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	if _player.global_position.distance_to(global_position) <= 1.7:
		_pickup()


func _pickup() -> void:
	_taken = true
	if _player != null and _player.has_method("give_key"):
		_player.give_key()
	SoundPulse.spawn(global_position, Color(1.0, 0.85, 0.3, 0.8), 3.2, 0.45)

	var sfx := AudioStreamPlayer.new()
	sfx.stream = load("res://audio/key_pickup.wav")
	sfx.volume_db = -4.0
	get_parent().add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)
	queue_free()
