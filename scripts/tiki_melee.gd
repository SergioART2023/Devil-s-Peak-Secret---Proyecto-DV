class_name TikiMelee
extends Enemy
## Guerrero tiki cuerpo a cuerpo con maza de obsidiana: persigue evitando la lava,
## rodea en grupo y golpea con ataques melee telegrafiados en 8 direcciones.

# Indices de octante (0=E, 1=SE, 2=S, 3=SW, 4=W, 5=NW, 6=N, 7=NE)
const ANIM_IDLE: Array[StringName] = [
	&"iso_idle_right_right",
	&"iso_idle_southeast_right",
	&"iso_idle_down_right",
	&"Idle Southwest_right",
	&"Idle Left_right",
	&"Idle Northwest_right",
	&"iso_idle_up_right",
	&"iso_idle_northeast_right",
]
const ANIM_WALK: Array[StringName] = [
	&"iso_walk_right_right",
	&"iso_walk_southeast_right",
	&"iso_walk_down_right",
	&"Walk Southwest_right",
	&"Walk Left_right",
	&"Walk Northwest_right",
	&"iso_walk_northeast_right",  # iso_walk_up_right no tiene frames en el .tres
	&"iso_walk_northeast_right",
]
const ANIM_ATTACK: Array[StringName] = [
	&"Attack Right_right",
	&"Attack Southeast_right",
	&"Attack Down_right",
	&"Attack Southwest_right",
	&"Attack Left_right",
	&"Attack Northwest_right",
	&"Attack Up_right",
	&"Attack Northeast_right",
]

const SEPARATION_RADIUS := 42.0
const SEPARATION_WEIGHT := 1.35

@export var move_speed := 82.0
@export var sight_range := 1200.0
@export var attack_trigger_dist := 44.0
@export var attack_reach := 46.0
@export var attack_damage := 1
@export var attack_cooldown := 0.95
@export var attack_speed_scale := 1.75

var attacking := false
var _cd := 0.35
var _facing_octant := 2
var _base_scale := Vector2(0.24, 0.24)

@onready var anim_sprite: AnimatedSprite2D = $Sprite2D


func _ready() -> void:
	contact_damage = 0
	super._ready()
	if anim_sprite != null:
		_base_scale = anim_sprite.scale
	_play_state_anim("idle", _facing_octant, 1.0)


func _ai(delta: float) -> void:
	if attacking:
		velocity = Vector2.ZERO
		return
	if player == null or player.state == Player.State.DEAD or player.state == Player.State.LOCKED:
		velocity = Vector2.ZERO
		_play_state_anim("idle", _facing_octant, 1.0)
		return

	_cd = maxf(_cd - delta, 0.0)
	var to_player := player.global_position - global_position
	var dist := to_player.length()
	var dir_to_player := to_player / maxf(dist, 0.001)

	if dist <= attack_trigger_dist and _cd <= 0.0:
		_start_smash(dir_to_player)
		return

	if dist < sight_range:
		var sep := _separation_force() * SEPARATION_WEIGHT
		var safe_dir := steer_toward(player.global_position, true, sep, delta)
		if safe_dir != Vector2.ZERO:
			velocity = safe_dir * move_speed
			_facing_octant = _dir_to_octant(safe_dir)
			_play_state_anim("walk", _facing_octant, 1.15)
		else:
			velocity = Vector2.ZERO
			_facing_octant = _dir_to_octant(dir_to_player)
			_play_state_anim("idle", _facing_octant, 1.0)
	else:
		velocity = Vector2.ZERO
		_play_state_anim("idle", _facing_octant, 1.0)


func _start_smash(aim_dir: Vector2) -> void:
	attacking = true
	velocity = Vector2.ZERO
	var strike_dir := aim_dir.normalized()
	_facing_octant = _dir_to_octant(strike_dir)
	_play_state_anim("attack", _facing_octant, attack_speed_scale, true)

	await get_tree().create_timer(0.24, false).timeout
	if dead or not is_inside_tree():
		attacking = false
		return
	Game.play_sound(preload("res://assets/audio/darttiki.wav"))
	if player != null and is_instance_valid(player) \
			and player.state != Player.State.DEAD and player.state != Player.State.LOCKED:
		var hit_center := global_position + strike_dir * 18.0
		if player.global_position.distance_to(hit_center) <= attack_reach \
				or player.global_position.distance_to(global_position) <= 30.0:
			player.take_damage(attack_damage, global_position)

	await get_tree().create_timer(0.32, false).timeout
	if not dead and is_inside_tree():
		_cd = attack_cooldown + randf_range(-0.1, 0.2)
		attacking = false


func _pick_safe_direction(desired: Vector2) -> Vector2:
	var angles: Array[float] = [0.0, 0.55, -0.55, 1.1, -1.1, 1.7, -1.7]
	for a in angles:
		var cand := desired.rotated(a).normalized()
		if not _hits_lava(global_position + cand * 20.0):
			return cand
	return Vector2.ZERO


func _hits_lava(pos: Vector2) -> bool:
	if _room == null:
		return false
	return _room.is_lava(_room.pos_to_cell(pos + Vector2(0.0, 6.0)))


func _separation_force() -> Vector2:
	var push := Vector2.ZERO
	for node in get_tree().get_nodes_in_group("enemy"):
		var other := node as Enemy
		if other == null or other == self or other.dead:
			continue
		var diff := global_position - other.global_position
		var d := diff.length()
		if d < SEPARATION_RADIUS:
			if d < 0.01:
				push += Vector2.from_angle(float(get_instance_id() % 360) * 0.01745)
			else:
				push += (diff / d) * ((SEPARATION_RADIUS - d) / SEPARATION_RADIUS)
	return push


func _dir_to_octant(dir: Vector2) -> int:
	if dir.length_squared() < 0.0001:
		return _facing_octant
	return posmod(int(round(dir.angle() / (PI / 4.0))), 8)


func _play_state_anim(anim_state: String, oct: int, speed_sc: float, restart: bool = false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	var anim_name: StringName = ANIM_IDLE[oct]
	var scale_mult := 1.0
	var y_off := -4.0
	if anim_state == "walk":
		anim_name = ANIM_WALK[oct]
		scale_mult = 1.06
		y_off = 2.0
	elif anim_state == "attack":
		anim_name = ANIM_ATTACK[oct]
		scale_mult = 0.92
		y_off = -12.0
	if not anim_sprite.sprite_frames.has_animation(anim_name) \
			or anim_sprite.sprite_frames.get_frame_count(anim_name) == 0:
		anim_name = ANIM_IDLE[oct]
		scale_mult = 1.0
		y_off = -4.0
	anim_sprite.scale = _base_scale * scale_mult
	anim_sprite.offset = Vector2(0.0, y_off)
	anim_sprite.speed_scale = speed_sc
	if anim_sprite.sprite_frames.has_animation(anim_name):
		if restart:
			anim_sprite.stop()
			anim_sprite.frame = 0
			anim_sprite.play(anim_name)
		elif anim_sprite.animation != anim_name or not anim_sprite.is_playing():
			anim_sprite.play(anim_name)


func _death_animation() -> void:
	Game.play_sound(preload("res://assets/audio/tikideath.mp3"))
	if anim_sprite != null:
		anim_sprite.stop()
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector2(_base_scale.x * 1.4, _base_scale.y * 0.15), 0.25)
	tw.parallel().tween_property(sprite, "modulate:a", 0.0, 0.25)
	await tw.finished
