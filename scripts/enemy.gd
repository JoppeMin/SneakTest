class_name CAEnemy
extends RefCounted

## A single enemy. Scaled stats are filled in by the game when it spawns.

var id := 0
var type_id := "grunt"
var position := Vector2.ZERO

var hp := 1.0
var max_hp := 1.0
var damage := 1.0
var speed := 10.0
var coin := 1

var radius := 12.0
var shape := "circle"
var color := Color(1.0, 0.37, 0.43)

var attack_timer := 0.0
var hit_flash := 0.0
var dead := false
var jitter := 0.0
var knockback := Vector2.ZERO
