class_name CASaveData
extends RefCounted

## Versioned progression save.
##
## The file lives under user://, which is a normal file on desktop and Godot's
## IndexedDB-backed persistent filesystem in the Web build. Character entries
## store only content ids and progression values (role, race, level, xp, tier),
## never derived stats, so stat/balance changes recalculate automatically.

const FORMAT := "capsule_arena"
const VERSION := 5
const SAVE_PATH := "user://capsule_arena_save.json"
const AUTOSAVE_SECONDS := 5.0


static func read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("Capsule Arena: save file is not valid JSON; starting fresh.")
		return {}
	var parsed = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Capsule Arena: save file is unreadable; starting fresh.")
		return {}
	var data: Dictionary = parsed
	if String(data.get("format", "")) != FORMAT:
		return {}
	return migrate(data)


static func write_save(data: Dictionary) -> bool:
	var payload := data.duplicate(true)
	payload["format"] = FORMAT
	payload["version"] = VERSION
	payload["saved_at"] = Time.get_unix_time_from_system()
	payload["engine"] = String(Engine.get_version_info().get("string", ""))
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Capsule Arena: could not write save (%s)." % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


static func erase_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## Schema migration hook. Add one block per version bump and upgrade in place.
## Prefer keeping unknown keys and falling back to defaults: the loader reads
## every field defensively so old saves keep working after content changes.
static func migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 1))
	if version < 2:
		# v1 stored wave-based run progress only. Add the level counters; the
		# loader still derives the new run fields when they are absent.
		var meta = data.get("meta", null)
		if typeof(meta) == TYPE_DICTIONARY and not meta.has("best_level"):
			var per_level := maxi(1, int(CAConfig.RUN["waves_per_level"]))
			meta["best_level"] = maxi(0, int(int(meta.get("best_wave", 0)) / per_level))
		var run_state = data.get("state", null)
		if typeof(run_state) == TYPE_DICTIONARY and not run_state.has("wave_clock"):
			run_state["wave_clock"] = float(run_state.get("time", 0.0))
		version = 2
	if version < 3:
		# v2 had only regular runs; older saves default to regular mode.
		var state_v3 = data.get("state", null)
		if typeof(state_v3) == TYPE_DICTIONARY and not state_v3.has("run_to_death"):
			state_v3["run_to_death"] = false
		version = 3
	if version < 4:
		# v3 stored one level count per skill-tree effect (tree_levels). v4
		# stores the ids of the owned grid nodes (tree_owned); grant the first
		# N nodes of each effect, ordered by level.
		var meta_v4 = data.get("meta", null)
		if typeof(meta_v4) == TYPE_DICTIONARY:
			if not meta_v4.has("tree_owned"):
				var owned: Array = []
				var old_levels = meta_v4.get("tree_levels", null)
				if typeof(old_levels) == TYPE_DICTIONARY:
					for effect in CAConfig.SKILL_EFFECTS.keys():
						var want := int(old_levels.get(String(effect), 0))
						if want <= 0:
							continue
						var ids := CAConfig.nodes_for_effect(String(effect))
						for i in range(mini(want, ids.size())):
							owned.append(String(ids[i]))
				meta_v4["tree_owned"] = owned
			meta_v4.erase("tree_levels")
		version = 4
	if version < 5:
		# v4 could select a death run and showed a prompt at each cleared level.
		# v5 treats every run as endless and adds an explicit retreat order.
		# Keep the legacy prompt flag: the loader still uses it only to derive
		# run_level for pre-level-counter saves. Old mode flags are otherwise
		# ignored; new saves do not write them.
		var state_v5 = data.get("state", null)
		if typeof(state_v5) == TYPE_DICTIONARY and not state_v5.has("retreat_requested"):
			state_v5["retreat_requested"] = false
		version = 5
	if version < 1:
		version = 1
	data["version"] = version
	return data
