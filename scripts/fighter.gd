class_name CAFighter
extends RefCounted

## A fielded character. Stats are derived from role + race + level.

var id := 0
var role := "warrior"
var race := "human"
var level := 1
var tier := 0
var xp := 0
var position := Vector2.ZERO
var velocity := Vector2.ZERO

var hp := 0.0
var max_hp := 0.0
var alive := true
var down_timer := 0.0

var attack_timer := 0.0
var skill1_timer := 0.0
var skill3_timer := 0.0
var hit_flash := 0.0

var damage := 0.0
var attack_interval := 1.0
var attack_range := 0.0
var move_speed := 0.0
var crit := 0.0
var cooldown_mult := 1.0
var damage_taken := 1.0
var skill1 := ""
var skill3 := ""


func _init(p_role: String = "warrior", p_race: String = "human", p_level: int = 1, p_position: Vector2 = Vector2.ZERO, p_tier: int = 0, p_xp: int = 0) -> void:
	role = p_role
	race = p_race
	level = p_level
	tier = p_tier
	xp = p_xp
	position = p_position
	recompute_stats()
	hp = max_hp
	attack_timer = randf_range(0.0, 0.35)
	skill1_timer = randf_range(0.0, 1.5)
	skill3_timer = randf_range(0.0, 2.5)


## XP still needed to reach the next level. Returns 0 at the level cap.
func xp_required() -> int:
	if level >= int(CAConfig.LEVEL["max"]):
		return 0
	return int(CAConfig.XP["base_required"]) + int(CAConfig.XP["step_required"]) * (level - 1)


func recompute_stats() -> void:
	var base: Dictionary = CAConfig.ROLES[role]
	var race_data: Dictionary = CAConfig.RACES[race]
	var l := float(level - 1)

	var power := 1.0 + float(CAConfig.LEVEL["power_step"]) * pow(l, float(CAConfig.LEVEL["power_exp"]))
	var hp_power := 1.0 + float(CAConfig.LEVEL["hp_step"]) * pow(l, float(CAConfig.LEVEL["hp_exp"]))
	var as_mult := 1.0 + float(CAConfig.LEVEL["as_step"]) * pow(l, float(CAConfig.LEVEL["as_exp"]))
	var tier_mult := 1.0
	var tier_mults: Array = CAConfig.TIER["stat_multipliers"]
	if tier >= 0 and tier < tier_mults.size():
		tier_mult = float(tier_mults[tier])

	max_hp = float(base["hp"]) * hp_power * tier_mult
	damage = float(base["damage"]) * power * float(race_data["damage"]) * tier_mult
	attack_interval = float(base["interval"]) / as_mult / float(race_data["attack_speed"]) / tier_mult
	attack_range = float(base["range"]) * tier_mult
	move_speed = float(base["move"]) * (1.0 + float(CAConfig.LEVEL["move_step"]) * l) * float(CAConfig.GLOBAL["move_mult"]) * tier_mult
	crit = minf(1.0, (float(base["crit"]) + float(CAConfig.LEVEL["crit_step"]) * l) * tier_mult)
	cooldown_mult = float(race_data["cooldown"])
	damage_taken = float(race_data["damage_taken"])
	skill1 = String(base["skill1"])
	skill3 = String(base["skill3"]) if level >= 3 else ""
