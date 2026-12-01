extends StaticBody3D

## A sealed door that needs the key. Opening it is very loud and pulls every
## enemy in earshot to its position.

const SoundEmitter := preload("res://scripts/sound_emitter.gd")
const SoundPulse := preload("res://scripts/sound_pulse.gd")

@export var nav_radius := 2.3

var nav_grid = null
var _open := false
var _mesh: MeshInstance3D
var _collision: CollisionShape3D
var _label: Label3D
var _mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("doors")
	collision_layer = 1
	collision_mask = 1
	_build()


func _build() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 4.8, 4.0)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = box
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.12, 0.45, 0.55)
	_mat.emission_enabled = true
	_mat.emission = Color(0.1, 0.6, 0.75)
	_mat.emission_energy_multiplier = 1.2
	_mat.metallic = 0.5
	_mat.roughness = 0.3
	_mesh.material_override = _mat
	add_child(_mesh)

	_collision = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 4.8, 4.0)
	_collision.shape = shape
	add_child(_collision)

	_label = Label3D.new()
	_label.text = "LOCKED\nFind the key"
	_label.font_size = 40
	_label.pixel_size = 0.007
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = Color(1.0, 0.35, 0.3)
	_label.outline_size = 12
	_label.position = Vector3(0.0, 3.0, 0.0)
	add_child(_label)


func try_open(player) -> void:
	if _open:
		return
	if player == null or not player.has_key:
		_label.text = "LOCKED\nNeed the key"
		_mat.emission = Color(1.0, 0.2, 0.15)
		await get_tree().create_timer(0.35).timeout
		if not _open:
			_mat.emission = Color(0.1, 0.6, 0.75)
		return
	player.consume_key()
	_open_door()


func _open_door() -> void:
	_open = true
	_label.visible = false

	# Very loud: enemies across the map hear and investigate the door.
	SoundEmitter.emit(get_tree(), global_position, 34.0, 0.5)
	SoundPulse.spawn(global_position + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.55, 0.2, 0.9), 9.0, 0.9)
	SoundPulse.spawn(global_position + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.8, 0.3, 0.7), 6.0, 0.6)

	var sfx := AudioStreamPlayer.new()
	sfx.stream = load("res://audio/door_open.wav")
	sfx.volume_db = 2.0
	get_parent().add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)

	if nav_grid != null:
		nav_grid.unblock_circle(global_position, nav_radius)

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "position:y", position.y - 5.2, 0.8)
	tween.tween_callback(func() -> void:
		_collision.disabled = true
		_mesh.visible = false
	)
