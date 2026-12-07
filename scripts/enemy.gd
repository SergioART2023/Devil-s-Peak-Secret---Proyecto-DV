class_name Enemy
extends CharacterBody2D
## Clase base de enemigos: vida, dano por contacto, retroceso y muerte.
## Los enemigos concretos sobreescriben _ai(delta).

signal died(enemy: Enemy)

@export var max_hp := 2
@export var contact_damage := 1
@export var immune_to_lava := false

var hp := 2
var player: Player
var knock := Vector2.ZERO
var knock_time := 0.0
var dead := false
var _room: Room
var _lava_cd := 0.0

@onready var sprite: Node2D = $Sprite2D


func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	_room = _find_room()


func setup(p: Player) -> void:
	player = p


func _physics_process(delta: float) -> void:
	if dead:
		return
	_lava_cd = maxf(_lava_cd - delta, 0.0)
	if knock_time > 0.0:
		knock_time -= delta
		velocity = knock
	else:
		_ai(delta)
	move_and_slide()
	_check_lava()
	_contact_check()


func _check_lava() -> void:
	if immune_to_lava or _lava_cd > 0.0 or _room == null or dead:
		return
	var foot := global_position + Vector2(0.0, 6.0)
	var cell := _room.pos_to_cell(foot)
	if _room.is_lava(cell):
		_lava_cd = 0.75
		# Rebota hacia una casilla segura cercana (no hacia mas lava)
		var escape_dir := Vector2.ZERO
		var neighbors: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
		for n in neighbors:
			if _room.is_cell_walkable(cell + n):
				escape_dir = Vector2(n)
				break
		if escape_dir == Vector2.ZERO:
			escape_dir = -velocity.normalized()
		if escape_dir.length_squared() < 0.01:
			escape_dir = Vector2.UP
		take_damage(1, global_position - escape_dir * 16.0)


func _find_room() -> Room:
	var n: Node = get_parent()
	while n != null:
		if n is Room:
			return n
		n = n.get_parent()
	return null


func _ai(_delta: float) -> void:
	velocity = Vector2.ZERO


func _contact_check() -> void:
	if contact_damage > 0 and player != null and player.state != Player.State.DEAD \
			and global_position.distance_to(player.global_position) < 22.0:
		player.take_damage(contact_damage, global_position)


func take_damage(amount: int, from_pos: Vector2) -> void:
	if dead:
		return
	hp -= amount
	knock = (global_position - from_pos).normalized() * 260.0
	knock_time = 0.18
	sprite.modulate = Color(1.0, 0.35, 0.35)
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.2)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	set_deferred("collision_layer", 0)
	var hb := get_node_or_null("Hurtbox") as Area2D
	if hb != null:
		hb.set_deferred("collision_layer", 0)
		hb.set_deferred("monitorable", false)
	died.emit(self)
	await _death_animation()
	queue_free()


## Animacion de muerte por defecto; los enemigos con hoja propia la sobreescriben.
func _death_animation() -> void:
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector2(3.0, 0.2), 0.25)
	tw.parallel().tween_property(sprite, "modulate:a", 0.0, 0.25)
	await tw.finished
