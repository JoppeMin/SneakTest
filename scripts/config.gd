class_name CAConfig
extends RefCounted

## ===========================================================================
## CAPSULE ARENA — balance configuration
## Every tunable number lives here. Behaviour lives in the scripts.
## ===========================================================================

## Logical camera viewport. The world is much larger and scrolls under it.
const ARENA := {
	"width": 960.0,
	"height": 620.0,
}

## The map the flock and the enemies roam.
const WORLD := {
	"width": 2400.0,
	"height": 1600.0,
	"center": Vector2(1200.0, 800.0),
	"margin": 140.0,
}

const CAMERA := {
	"follow_speed": 3.2,
}

## Global movement multiplier applied to both sides' base speed.
const GLOBAL := {
	"move_mult": 2.0,
}

## A run is split into levels. Each level has a spawn phase of
## `waves_per_level` hidden wave lengths; spawning then stops and the level
## only ends once every living enemy is dead. After the last kill, a short
## pickup window runs before extraction/keep-going is offered.
const RUN := {
	"waves_per_level": 3,
	"clear_delay": 5.0,
}

## Classic Reynolds boids: every fighter steers by separation, alignment and
## cohesion, plus a shared wander goal and a weak role-rank preference
## (melee front, mages middle, rangers back). With no ground pickup remaining
## and the nearest enemy beyond the avoidance radius, the shared target becomes
## that enemy until close-range avoidance takes over.
const FLOCK := {
	"neighbor_radius": 100.0,
	"separation_radius": 34.0,
	"separation_weight": 1.8,
	"alignment_weight": 1.0,
	"cohesion_weight": 0.9,
	"seek_weight": 1.4,
	"role_weight": 1.0,
	"role_gain": 1.5,
	"boundary_weight": 2.5,
	"boundary_margin": 140.0,
	"max_force_mult": 2.6,
	"min_cruise_fraction": 0.6,
	"enemy_avoid_radius": 110.0,
	"enemy_avoid_weight": 3.6,
	"arrive_radius": 110.0,
	"goal_min_distance": 600.0,
	"goal_timeout": 14.0,
}

## No starting coins. At a fresh game or after a wipe/Continue, the free single
## capsule is offered only while the inventory is empty and coins are below the
## flat single-capsule price; it is forfeited once the player can afford one.
const START := {
	"coins": 0,
}

## Flat capsule pricing: every pull costs `base_price`, with no escalation.
const CAPSULE := {
	"base_price": 20,
	"bulk_count": 10,
	"level_rates": {1: 70, 2: 25, 3: 4, 4: 0.95, 5: 0.05},
}

## Permanent coin sink between runs. One entry per effect line: display text
## and the level cap. Party size starts at 1 (base) and each level adds one
## slot (max 5). Costs live on the grid nodes in SKILL_GRID.
const SKILL_EFFECTS := {
	"party": {"label": "Party size", "short": "Party", "desc": "+1 party slot", "max_level": 4},
	"coin": {"label": "Coin value", "short": "Coin", "desc": "+10% coin value", "max_level": 5},
	"move": {"label": "Move speed", "short": "Move", "desc": "+6% party move speed", "max_level": 5},
	"attack": {"label": "Attack speed", "short": "Attack", "desc": "+6% party attack speed", "max_level": 5},
	"pickup": {"label": "Pickup range", "short": "Pickup", "desc": "+15% coin & boost pickup range", "max_level": 5},
	"elves": {"label": "Elven tempo", "short": "Elven", "desc": "With 3+ elves in the party: +50% attack speed", "max_level": 1},
	"orcs": {"label": "Orcish fury", "short": "Orc", "desc": "With 3+ orcs in the party: double all damage", "max_level": 1},
	"humans": {"label": "Human stride", "short": "Human", "desc": "With 3+ humans in the party: +50% move speed", "max_level": 1},
	"dwarves": {"label": "Dwarven resilience", "short": "Dwarf", "desc": "With 3+ dwarves in the party: regenerate 2% HP/s", "max_level": 1},
}

## Invisible grid: width x height cells (y grows downward). The centre node is
## the only one available at first; buying a node reveals the nodes on the four
## orthogonally adjacent cells (recursively). `level` is the stack index of that
## node within its `effect` line (1..max_level); a node above level 1 can only be
## bought once the previous level of that line is owned. Costs rise with the
## node's depth: the move line is discounted (it only buys quality of life),
## level 4 nodes cost 1.5x the old price and level 5 nodes 2x (the deep end is
## where late-run income lands, so the tree stays a goal through the new level
## cap), and the four race conditionals each have their own price.
const SKILL_GRID := {
	"width": 11, "height": 11, "center": Vector2i(5, 5),
	"nodes": {
		"party_1": {"effect": "party", "level": 1, "cost": 50, "cell": Vector2i(5, 5)},
		"party_2": {"effect": "party", "level": 2, "cost": 120, "cell": Vector2i(5, 4)},
		"party_3": {"effect": "party", "level": 3, "cost": 250, "cell": Vector2i(4, 4)},
		"party_4": {"effect": "party", "level": 4, "cost": 750, "cell": Vector2i(4, 3)},
		"attack_1": {"effect": "attack", "level": 1, "cost": 40, "cell": Vector2i(5, 3)},
		"attack_2": {"effect": "attack", "level": 2, "cost": 80, "cell": Vector2i(5, 2)},
		"attack_3": {"effect": "attack", "level": 3, "cost": 160, "cell": Vector2i(5, 1)},
		"attack_4": {"effect": "attack", "level": 4, "cost": 480, "cell": Vector2i(5, 0)},
		"attack_5": {"effect": "attack", "level": 5, "cost": 1280, "cell": Vector2i(6, 0)},
		"coin_1": {"effect": "coin", "level": 1, "cost": 40, "cell": Vector2i(6, 5)},
		"coin_2": {"effect": "coin", "level": 2, "cost": 80, "cell": Vector2i(7, 5)},
		"coin_3": {"effect": "coin", "level": 3, "cost": 160, "cell": Vector2i(8, 5)},
		"coin_4": {"effect": "coin", "level": 4, "cost": 480, "cell": Vector2i(9, 5)},
		"coin_5": {"effect": "coin", "level": 5, "cost": 1280, "cell": Vector2i(10, 5)},
		"move_1": {"effect": "move", "level": 1, "cost": 30, "cell": Vector2i(5, 6)},
		"move_2": {"effect": "move", "level": 2, "cost": 60, "cell": Vector2i(5, 7)},
		"move_3": {"effect": "move", "level": 3, "cost": 120, "cell": Vector2i(5, 8)},
		"move_4": {"effect": "move", "level": 4, "cost": 360, "cell": Vector2i(5, 9)},
		"move_5": {"effect": "move", "level": 5, "cost": 960, "cell": Vector2i(5, 10)},
		"pickup_1": {"effect": "pickup", "level": 1, "cost": 30, "cell": Vector2i(4, 5)},
		"pickup_2": {"effect": "pickup", "level": 2, "cost": 60, "cell": Vector2i(3, 5)},
		"pickup_3": {"effect": "pickup", "level": 3, "cost": 120, "cell": Vector2i(2, 5)},
		"pickup_4": {"effect": "pickup", "level": 4, "cost": 360, "cell": Vector2i(1, 5)},
		"pickup_5": {"effect": "pickup", "level": 5, "cost": 960, "cell": Vector2i(0, 5)},
		"elves": {"effect": "elves", "level": 1, "cost": 150, "cell": Vector2i(6, 4)},
		"orcs": {"effect": "orcs", "level": 1, "cost": 300, "cell": Vector2i(6, 3)},
		"dwarves": {"effect": "dwarves", "level": 1, "cost": 250, "cell": Vector2i(6, 6)},
		"humans": {"effect": "humans", "level": 1, "cost": 100, "cell": Vector2i(4, 6)},
	},
}

## Node ids of one effect line, ordered by `level` (1..max_level).
static func nodes_for_effect(effect: String, grid: Dictionary = SKILL_GRID) -> Array:
	var ids: Array = []
	if not SKILL_EFFECTS.has(effect):
		return ids
	for id in grid["nodes"].keys():
		if String(grid["nodes"][id]["effect"]) == effect:
			ids.append(String(id))
	ids.sort_custom(func(a, b): return int(grid["nodes"][a]["level"]) < int(grid["nodes"][b]["level"]))
	return ids

## Consistency check for the hand-written grid. Returns a list of problems;
## an empty list means the grid is valid. Used by the headless tree probe.
static func validate_skill_grid(grid: Dictionary = SKILL_GRID) -> Array:
	var problems: Array = []
	var width := int(grid["width"])
	var height := int(grid["height"])
	var centre: Vector2i = grid["center"]
	if centre.x < 0 or centre.y < 0 or centre.x >= width or centre.y >= height:
		problems.append("centre cell out of bounds")
	var nodes: Dictionary = grid["nodes"]
	var cells := {}
	var centre_ids := 0
	for id in nodes.keys():
		var node: Dictionary = nodes[id]
		var cell: Vector2i = node["cell"]
		if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
			problems.append("%s cell out of bounds" % id)
		if cells.has(cell):
			problems.append("%s shares cell %s with %s" % [id, cell, cells[cell]])
		cells[cell] = id
		if cell == centre:
			centre_ids += 1
		var effect := String(node["effect"])
		if not SKILL_EFFECTS.has(effect):
			problems.append("%s has unknown effect %s" % [id, effect])
			continue
		var max_level := int(SKILL_EFFECTS[effect]["max_level"])
		var level := int(node["level"])
		if level < 1 or level > max_level:
			problems.append("%s level %d outside 1..%d" % [id, level, max_level])
		if int(node["cost"]) <= 0:
			problems.append("%s has non-positive cost" % id)
	if centre_ids != 1:
		problems.append("centre must hold exactly one node (found %d)" % centre_ids)
	for effect in SKILL_EFFECTS.keys():
		var ids := nodes_for_effect(String(effect), grid)
		var max_level := int(SKILL_EFFECTS[effect]["max_level"])
		if ids.size() != max_level:
			problems.append("%s has %d nodes, max_level is %d" % [effect, ids.size(), max_level])
		for i in range(ids.size()):
			if int(nodes[ids[i]]["level"]) != i + 1:
				problems.append("%s levels are not contiguous 1..%d" % [effect, max_level])
				break
	# Every node must be reachable from the centre through orthogonally adjacent
	# node cells. Empty cells are not part of the graph.
	var reached := {}
	if cells.has(centre):
		var queue: Array = [centre]
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_front()
			if reached.has(cell) or not cells.has(cell):
				continue
			reached[cell] = true
			for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var next_cell: Vector2i = cell + offset
				if cells.has(next_cell) and not reached.has(next_cell):
					queue.append(next_cell)
	for id in nodes.keys():
		if not reached.has(nodes[id]["cell"]):
			problems.append("%s is unreachable from the centre" % id)
	return problems

## Ground pickups. Every enemy drops a coin; a small fraction also drops a
## run-only stat boost. Characters collect both with a generous radius.
const PICKUPS := {
	"max": 400,
	"coin_radius": 54.0,
	"coin_attract_radius": 400.0,
	"coin_weight": 2.2,
	"stat_drop_chance": 0.05,
	"stat_radius": 52.0,
	"stat_weight": 2.6,
	"stats": {
		"damage": {"label": "DMG", "amount": 0.10, "color": Color(1.0, 0.42, 0.42)},
		"attack_speed": {"label": "ATK SPD", "amount": 0.08, "color": Color(1.0, 0.69, 0.40)},
		"move": {"label": "MOVE", "amount": 0.08, "color": Color(0.50, 0.83, 1.0)},
		"crit": {"label": "CRIT", "amount": 0.02, "color": Color(0.79, 0.65, 1.0)},
		"armor": {"label": "ARMOR", "amount": 0.05, "color": Color(0.62, 1.0, 0.54)},
	},
}

## Collected coins arc ("slerp") to the coin counter before the value is banked.
const COIN_FLY := {
	"duration": 0.32,
	"radius": 6.0,
	"arc_fraction": 0.22,
	"arc_max": 150.0,
}

const TEAM := {
	"max_field": 5,
	"revive_time": 10.0,
}

const COMBAT := {
	"crit_mult": 1.75,
}

## Diminishing per-level scaling: 1 + step * (level - 1) ^ exp
const LEVEL := {
	"max": 20,
	"power_step": 0.30,
	"power_exp": 0.80,
	"hp_step": 0.28,
	"hp_exp": 0.80,
	"as_step": 0.10,
	"as_exp": 0.85,
	"crit_step": 0.015,
	"move_step": 0.04,
	"range_step": 0.01,
}

## Character levels are earned with XP while fielded. Every living party
## member gets `per_kill` XP for each enemy the party kills. The next level
## costs base_required * growth ^ (level - 1): exponential, with the first
## level tuned to roughly one cleared run level before the party-size penalty.
## Party size multiplies that XP by 1 - per_member_reduction * party_size
## (1 hero = 90%, 5 heroes = 50%), down to min_gain_mult.
const XP := {
	"per_kill": 1,
	"base_required": 29,
	"growth": 1.2,
	"per_member_reduction": 0.10,
	"min_gain_mult": 0.5,
}


static func xp_required_for_level(level: int) -> int:
	if level >= int(LEVEL["max"]):
		return 0
	return int(round(float(XP["base_required"]) * pow(float(XP["growth"]), float(level - 1))))


## Merge tiers. Every character starts at 0 stars; merging two characters of
## the same role, race and star tier adds one star, up to the max. The three
## stars are always shown (filled stars are the current tier). The table below
## multiplies every character stat (HP, damage, attack speed, range, crit,
## movement) by tier; index 0 is the unmerged base character.
const TIER := {
	"max": 3,
	"stat_multipliers": [1.0, 1.25, 1.5, 2.0],
}

const ROLES := {
	"warrior": {
		"name": "Warrior", "glyph": "W", "color": Color(1.0, 0.42, 0.42),
		"hp": 150.0, "damage": 11.0, "interval": 0.90, "range": 130.0, "move": 62.0, "crit": 0.05,
		"rank": 50.0,
		"projectile": "slash", "projectile_speed": 520.0, "projectile_life": 0.6, "skill1": "stomp", "skill3": "rage",
	},
	"mage": {
		"name": "Mage", "glyph": "A", "color": Color(0.56, 0.61, 1.0),
		"hp": 80.0, "damage": 24.0, "interval": 1.55, "range": 240.0, "move": 54.0, "crit": 0.08,
		"rank": 4.0,
		"projectile": "orb", "projectile_speed": 360.0, "skill1": "fireball", "skill3": "heal",
	},
	"ranger": {
		"name": "Ranger", "glyph": "R", "color": Color(0.36, 0.95, 0.66),
		"hp": 95.0, "damage": 9.0, "interval": 0.72, "range": 280.0, "move": 66.0, "crit": 0.10,
		"rank": -46.0,
		"projectile": "arrow", "projectile_speed": 560.0, "skill1": "triple", "skill3": "volley",
	},
}

const RACES := {
	"human": {
		"name": "Human", "glyph": "H", "color": Color(0.50, 0.83, 1.0),
		"desc": "+25% attack speed",
		"attack_speed": 1.25, "cooldown": 1.0, "damage": 1.0, "damage_taken": 1.0,
	},
	"elf": {
		"name": "Elf", "glyph": "E", "color": Color(0.62, 1.0, 0.54),
		"desc": "+25% cooldown recovery",
		"attack_speed": 1.0, "cooldown": 1.25, "damage": 1.0, "damage_taken": 1.0,
	},
	"orc": {
		"name": "Orc", "glyph": "O", "color": Color(1.0, 0.69, 0.40),
		"desc": "+20% damage",
		"attack_speed": 1.0, "cooldown": 1.0, "damage": 1.2, "damage_taken": 1.0,
	},
	"dwarf": {
		"name": "Dwarf", "glyph": "D", "color": Color(0.79, 0.65, 1.0),
		"desc": "+20% damage resistance",
		"attack_speed": 1.0, "cooldown": 1.0, "damage": 1.0, "damage_taken": 0.8,
	},
}

const SKILLS := {
	"stomp": {
		"name": "Stomp", "min_level": 1, "cooldown": 5.0,
		"radius": 84.0, "damage_mult": 2.0, "knockback": 340.0,
	},
	"rage": {
		"name": "Rage", "min_level": 3, "cooldown": 10.0,
		"duration": 5.0, "crit_bonus": 0.50,
	},
	"fireball": {
		"name": "Fireball", "min_level": 1, "cooldown": 10.0,
		"radius": 64.0, "damage_mult": 3.0, "speed": 330.0,
	},
	"heal": {
		"name": "Heal", "min_level": 3, "cooldown": 20.0,
		"radius": 170.0, "heal_pct": 0.25,
	},
	"triple": {
		"name": "Triple Shot", "min_level": 1, "cooldown": 8.0,
		"arrows": 3, "spread": 0.22, "damage_mult": 0.8, "speed": 460.0,
	},
	"volley": {
		"name": "Volley Command", "min_level": 3, "cooldown": 15.0,
		"duration": 5.0, "attack_speed_mult": 2.0,
	},
}

const ENEMIES := {
	"wave_time": 18.0,
	"first_spawn_delay": 2.5,

	"base_hp": 28.0,
	"hp_growth": 1.07,
	"base_damage": 7.0,
	"damage_growth": 1.09,
	"base_speed": 34.0,
	"speed_growth": 1.012,
	"base_coin": 2.0,
	"coin_growth": 1.30,

	"base_spawn_interval": 2.0,
	"spawn_interval_min": 0.50,
	"spawn_interval_decay": 0.12,
	"spawn_count_every": 10,
	"max_active": 220,

	"attack_range": 30.0,
	"attack_interval": 0.9,
	"knockback_decay": 900.0,

	"types": {
		"grunt": {
			"weight": 100.0, "hp_mult": 1.0, "dmg_mult": 1.0, "speed_mult": 1.0,
			"coin_mult": 1.0, "radius": 13.0, "shape": "circle", "color": Color(1.0, 0.37, 0.43),
		},
		"runner": {
			"weight": 42.0, "hp_mult": 0.6, "dmg_mult": 0.85, "speed_mult": 1.55,
			"coin_mult": 0.9, "radius": 10.0, "shape": "triangle", "color": Color(1.0, 0.82, 0.40),
		},
		"brute": {
			"weight": 18.0, "hp_mult": 3.2, "dmg_mult": 1.7, "speed_mult": 0.7,
			"coin_mult": 2.6, "radius": 20.0, "shape": "square", "color": Color(0.69, 0.42, 1.0),
		},
	},
}

const ECONOMY := {
	## Every new best wave adds this much permanent coin income multiplier.
	"money_mult_per_wave": 0.06,
}

const PROJECTILES := {
	"max": 400,
}

const FX := {
	"max_damage_texts": 50,
	"max_effects": 80,
}
