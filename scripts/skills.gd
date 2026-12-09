class_name CASkills
extends RefCounted

## All skill implementations. Add a new skill by adding an inner class and an
## entry in all(); point a role's skill1 / skill3 at the id.


class Stomp extends CASkill:
	func _init() -> void:
		id = "stomp"
		display_name = "Stomp"
		min_level = 1
		cooldown = float(CAConfig.SKILLS["stomp"]["cooldown"])

	func cast(fighter: CAFighter, game) -> bool:
		var data: Dictionary = CAConfig.SKILLS["stomp"]
		var targets: Array = game.enemies_in_radius(fighter.position, float(data["radius"]))
		if targets.is_empty():
			return false
		for e in targets:
			game.hit_enemy(e, fighter.damage * float(data["damage_mult"]), fighter, false)
			var away: Vector2 = e.position - fighter.position
			if away.length() > 0.001:
				e.knockback = away.normalized() * float(data["knockback"])
		game.add_effect("ring", fighter.position, float(data["radius"]), Color(1.0, 0.62, 0.42), 0.35)
		return true


class Rage extends CASkill:
	func _init() -> void:
		id = "rage"
		display_name = "Rage"
		min_level = 3
		cooldown = float(CAConfig.SKILLS["rage"]["cooldown"])

	func cast(fighter: CAFighter, game) -> bool:
		if game.enemies.is_empty():
			return false
		game.apply_team_buff("rage", float(CAConfig.SKILLS["rage"]["duration"]))
		game.add_effect("ring", fighter.position, 100.0, Color(1.0, 0.83, 0.37), 0.5)
		return true


class Fireball extends CASkill:
	func _init() -> void:
		id = "fireball"
		display_name = "Fireball"
		min_level = 1
		cooldown = float(CAConfig.SKILLS["fireball"]["cooldown"])

	func cast(fighter: CAFighter, game) -> bool:
		var data: Dictionary = CAConfig.SKILLS["fireball"]
		var target: CAEnemy = game.nearest_enemy(fighter.position, fighter.attack_range + 90.0)
		if target == null:
			return false
		game.spawn_projectile(fighter.position, target, {
			"kind": "fireball",
			"damage": fighter.damage * float(data["damage_mult"]),
			"speed": float(data["speed"]),
			"radius": 9.0,
			"aoe": float(data["radius"]),
			"color": Color(1.0, 0.62, 0.26),
			"owner": fighter,
			"homing": false,
			"life": 1.2,
		})
		return true


class Heal extends CASkill:
	func _init() -> void:
		id = "heal"
		display_name = "Heal"
		min_level = 3
		cooldown = float(CAConfig.SKILLS["heal"]["cooldown"])

	func cast(fighter: CAFighter, game) -> bool:
		var data: Dictionary = CAConfig.SKILLS["heal"]
		var radius := float(data["radius"])
		var healed := 0
		for ally in game.field:
			if not ally.alive or ally.hp >= ally.max_hp:
				continue
			if fighter.position.distance_to(ally.position) <= radius:
				ally.hp = minf(ally.max_hp, ally.hp + ally.max_hp * float(data["heal_pct"]))
				healed += 1
		if healed == 0:
			return false
		game.add_effect("ring", fighter.position, radius, Color(0.49, 1.0, 0.69), 0.6)
		return true


class TripleShot extends CASkill:
	func _init() -> void:
		id = "triple"
		display_name = "Triple Shot"
		min_level = 1
		cooldown = float(CAConfig.SKILLS["triple"]["cooldown"])

	func cast(fighter: CAFighter, game) -> bool:
		var data: Dictionary = CAConfig.SKILLS["triple"]
		var target: CAEnemy = game.nearest_enemy(fighter.position, fighter.attack_range + 60.0)
		if target == null:
			return false
		var base := (target.position - fighter.position).angle()
		var arrows := int(data["arrows"])
		for i in range(arrows):
			var angle := base + (float(i) - float(arrows - 1) * 0.5) * float(data["spread"])
			game.spawn_projectile_dir(fighter.position, angle, {
				"kind": "arrow",
				"damage": fighter.damage * float(data["damage_mult"]),
				"speed": float(data["speed"]),
				"radius": 5.0,
				"color": Color(0.42, 1.0, 0.70),
				"owner": fighter,
				"life": 1.1,
			})
		return true


class Volley extends CASkill:
	func _init() -> void:
		id = "volley"
		display_name = "Volley Command"
		min_level = 3
		cooldown = float(CAConfig.SKILLS["volley"]["cooldown"])

	func cast(fighter: CAFighter, game) -> bool:
		if game.enemies.is_empty():
			return false
		game.apply_team_buff("volley", float(CAConfig.SKILLS["volley"]["duration"]))
		game.add_effect("ring", fighter.position, 110.0, Color(0.49, 0.55, 1.0), 0.5)
		return true


static func all() -> Dictionary:
	return {
		"stomp": Stomp.new(),
		"rage": Rage.new(),
		"fireball": Fireball.new(),
		"heal": Heal.new(),
		"triple": TripleShot.new(),
		"volley": Volley.new(),
	}
