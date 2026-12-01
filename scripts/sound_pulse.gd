extends Node3D

## Pooled, allocation-free "sound wave" rings.
##
## Used for enemy footsteps (hidden enemies), thrown-box impacts, traps and the
## door. The old version created a MeshInstance3D + StandardMaterial3D + Tween
## for every ring; on the single-threaded Web build that churn stuttered. This
## pool creates a fixed set of rings once, shares one ShaderMaterial, and
## animates scale/alpha in _process with a per-instance colour.

static var active_pool = null

const RING_COUNT := 24

var _mesh: TorusMesh
var _mat: ShaderMaterial
var _rings: Array[MeshInstance3D] = []
var _time := PackedFloat32Array()
var _duration := PackedFloat32Array()
var _max_scale := PackedFloat32Array()
var _base_alpha := PackedFloat32Array()
var _colors := PackedColorArray()
var _active := PackedByteArray()
var _cursor := 0


func _ready() -> void:
	active_pool = self
	_mesh = TorusMesh.new()
	_mesh.inner_radius = 0.64
	_mesh.outer_radius = 0.665
	_mesh.rings = 24
	_mesh.ring_segments = 8

	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/sound_ring.gdshader")

	_time.resize(RING_COUNT)
	_duration.resize(RING_COUNT)
	_max_scale.resize(RING_COUNT)
	_base_alpha.resize(RING_COUNT)
	_colors.resize(RING_COUNT)
	_active.resize(RING_COUNT)

	for i in range(RING_COUNT):
		var ring := MeshInstance3D.new()
		ring.mesh = _mesh
		ring.material_override = _mat
		ring.visible = false
		add_child(ring)
		_rings.append(ring)

	_warm_up()


func _exit_tree() -> void:
	if active_pool == self:
		active_pool = null


static func spawn(world_pos: Vector3, color: Color, max_scale: float, duration: float) -> void:
	if active_pool != null:
		active_pool.play(world_pos, color, max_scale, duration)


func play(world_pos: Vector3, color: Color, max_scale: float, duration: float) -> void:
	var idx := -1
	for i in range(RING_COUNT):
		var j := (_cursor + i) % RING_COUNT
		if _active[j] == 0:
			idx = j
			break
	if idx < 0:
		idx = _cursor
	_cursor = (idx + 1) % RING_COUNT

	var ring := _rings[idx]
	ring.visible = true
	ring.global_position = world_pos + Vector3(0.0, 0.08, 0.0)
	ring.scale = Vector3(0.35, 1.0, 0.35)
	ring.set_instance_shader_parameter("ring_color", color)
	_time[idx] = 0.0
	_duration[idx] = maxf(duration, 0.05)
	_max_scale[idx] = max_scale
	_base_alpha[idx] = color.a
	_colors[idx] = color
	_active[idx] = 1


func _process(delta: float) -> void:
	for i in range(RING_COUNT):
		if _active[i] == 0:
			continue
		_time[i] += delta
		var a := _time[i] / _duration[i]
		if a >= 1.0:
			_active[i] = 0
			_rings[i].visible = false
			continue
		var s := 0.35 + a * _max_scale[i]
		_rings[i].scale = Vector3(s, 1.0, s)
		var c := _colors[i]
		_rings[i].set_instance_shader_parameter("ring_color", Color(c.r, c.g, c.b, _base_alpha[i] * (1.0 - a)))


func _warm_up() -> void:
	# Compile the ring shader during loading rather than on the first footstep.
	await get_tree().process_frame
	await get_tree().process_frame
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var ring := _rings[0]
	ring.global_position = player.global_position + Vector3(0.0, 1.0, 0.0)
	ring.scale = Vector3(0.2, 1.0, 0.2)
	ring.set_instance_shader_parameter("ring_color", Color(0.5, 0.5, 0.5, 0.001))
	ring.visible = true
	await get_tree().process_frame
	ring.visible = false
