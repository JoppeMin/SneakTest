class_name CASkill
extends RefCounted

## Base class for skills. `cast` returns true when the skill fired (and should
## consume its cooldown); returning false leaves the cooldown ready.

var id := ""
var display_name := ""
var min_level := 1
var cooldown := 5.0


func cast(_fighter: CAFighter, _game) -> bool:
	return false
