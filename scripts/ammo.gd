extends Node3D

## A scarce ammo pickup. Walk over it to add rounds to the reserve; it respawns
## after a while so the map keeps offering a little ammo.

const SoundPulse := preload("res://scripts/sound_pulse.gd")

@export var amount := 8
@export var respawn_time := 25.0

var _t := 0.0
var _player = null
var _taken := false
var _respawn := 0.0


func _ready() -> void:
	add_to_group("ammo_pickups")
	_build()


func _build() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.7, 0.25)
	mat.metallic = 0.8
	mat.roughness = 0.3
	mat.emission_enabled = true
	mat.emission = Color(0.8, 0.6, 0.15)
	mat.emission_energy_multiplier = 0.9

	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.42, 0.26, 0.5)
	box.mesh = bm
	box.material_override = mat
	add_child(box)

	for i in range(3):
		var tip := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.045
		cyl.bottom_radius = 0.045
		cyl.height = 0.22
		tip.mesh = cyl
		tip.material_override = mat
		tip.position = Vector3(-0.12 + i * 0.12, 0.22, 0.0)
		add_child(tip)


func _physics_process(delta: float) -> void:
	if _taken:
		_respawn -= delta
		if _respawn <= 0.0:
			_taken = false
			visible = true
		return

	_t += delta
	rotation.y += delta * 1.2
	position.y = 0.55 + sin(_t * 2.2) * 0.08

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	var d: Vector3 = _player.global_position - global_position
	d.y = 0.0
	if d.length() <= 1.6:
		_pickup()


func _pickup() -> void:
	_taken = true
	_respawn = respawn_time
	if _player != null and _player.has_method("give_ammo"):
		_player.give_ammo(amount)
	SoundPulse.spawn(global_position, Color(1.0, 0.85, 0.3, 0.8), 2.5, 0.35)

	var sfx := AudioStreamPlayer.new()
	sfx.stream = load("res://audio/key_pickup.wav")
	sfx.pitch_scale = 1.25
	sfx.volume_db = -8.0
	get_parent().add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)
	visible = false
