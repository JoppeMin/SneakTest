extends RefCounted

## Reusable expanding "sound wave" ring drawn on the ground.
## Used for enemy footsteps (hidden enemies), thrown-box impacts and traps.

static var _mesh: TorusMesh


static func spawn(parent: Node, world_pos: Vector3, color: Color, max_scale: float, duration: float) -> void:
	if parent == null:
		return
	if _mesh == null:
		_mesh = TorusMesh.new()
		_mesh.inner_radius = 0.55
		_mesh.outer_radius = 0.72
		_mesh.rings = 24
		_mesh.ring_segments = 8

	var ring := MeshInstance3D.new()
	ring.mesh = _mesh
	ring.add_to_group("sound_rings")
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.no_depth_test = true
	ring.material_override = mat
	ring.scale = Vector3(0.35, 1.0, 0.35)
	parent.add_child(ring)
	ring.global_position = world_pos + Vector3(0.0, 0.08, 0.0)

	var tween := ring.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(a: float) -> void:
		var s := 0.35 + a * max_scale
		ring.scale = Vector3(s, 1.0, s)
		mat.albedo_color = Color(color.r, color.g, color.b, color.a * (1.0 - a))
	, 0.0, 1.0, duration)
	tween.tween_callback(ring.queue_free)
