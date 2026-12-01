extends RefCounted

## Modular sound-cue broadcaster.
##
## Any system can broadcast a "sound". Every enemy in the `enemies` group
## receives it with the world position, a hearing radius, and how accurately
## they can estimate the source (metres of uncertainty). This keeps sound
## sources (footsteps, gunfire, thrown boxes, traps, ...) decoupled from AI.

static func emit(tree: SceneTree, position: Vector3, radius: float, accuracy: float) -> void:
	if tree == null:
		return
	tree.call_group("enemies", "hear_sound", position, radius, accuracy)
