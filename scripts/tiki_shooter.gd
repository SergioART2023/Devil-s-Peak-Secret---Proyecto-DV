class_name TikiShooter
extends Enemy
## Guerrero tiki a distancia: se mueve manteniendo distancia segura (kiteo),
## evita lava y paredes, y dispara dardos con animaciones en las 8 direcciones.

const DART_SCENE := preload("res://scenes/projectiles/dart.tscn")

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
	&"iso_walk_up_right",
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

# Escala y desplazamiento vertical calibrados por octante para que Idle, Walk y Attack
# mantengan exactamente la misma altura de cuerpo y linea de pies en las 8 direcciones.
const IDLE_SCALE: Array[float] = [0.966, 0.952, 1.015, 0.957, 0.966, 0.980, 1.015, 0.985]
const WALK_SCALE: Array[float] = [1.290, 1.286, 1.286, 1.270, 1.299, 1.325, 1.325, 1.311]
const ATTACK_SCALE: Array[float] = [0.922, 0.907, 0.966, 0.909, 0.917, 0.955, 0.988, 0.962]
const IDLE_YOFF: Array[float] = [-1.5, 0.0, -1.5, 0.5, -1.5, 2.0, -0.5, 1.5]
const WALK_YOFF: Array[float] = [2.5, 5.2, 1.2, 4.8, 2.5, 5.5, 2.5, 5.8]
const ATTACK_YOFF: Array[float] = [2.5, 2.2, 2.5, 2.0, 3.0, 3.8, 5.2, 4.0]

@export var move_speed := 58.0
@export var retreat_dist := 125.0
@export var chase_dist := 255.0
@export var attack_range := 390.0
@export var sight_range := 1200.0
@export var fire_cooldown := 2.0
@export var attack_speed_scale := 1.55

var cooldown := 1.3
var attacking := false
var facing_octant := 2          # 2 = Sur (Down) por defecto
var strafe_sign := 1.0
var strafe_timer := 2.0
var _base_scale := Vector2(0.18, 0.18)

@onready var anim_sprite: AnimatedSprite2D = $Sprite2D


func _ready() -> void:
	super._ready()
	if anim_sprite != null:
		_base_scale = anim_sprite.scale
	strafe_sign = 1.0 if randf() > 0.5 else -1.0
	strafe_timer = randf_range(1.5, 3.0)
	_play_state_anim("idle", facing_octant, 1.0)


func _ai(delta: float) -> void:
	if player == null or player.state == Player.State.DEAD or player.state == Player.State.LOCKED:
		velocity = Vector2.ZERO
		if not attacking:
			_play_state_anim("idle", facing_octant, 1.0)
		return

	var to_player := player.global_position - global_position
	var dist := to_player.length()
	var dir_to_player := to_player / maxf(dist, 0.001)

	if attacking:
		velocity = Vector2.ZERO
		return

	cooldown -= delta
	strafe_timer -= delta
	if strafe_timer <= 0.0:
		strafe_sign = -strafe_sign
		strafe_timer = randf_range(1.6, 3.2)

	# Disparo si esta en rango y listo (prioriza retroceder si el jugador esta encima)
	if cooldown <= 0.0 and dist <= attack_range and dist > retreat_dist * 0.65:
		facing_octant = _dir_to_octant(dir_to_player)
		_shoot(dir_to_player)
		return

	# Comportamiento de kiteo: retroceder si esta cerca, rodear en rango optimo, acercarse si esta lejos
	var desired := Vector2.ZERO
	var speed := move_speed
	if dist < retreat_dist:
		# Retroceso con leve desplazamiento lateral para no encajonarse facilmente
		var perp := Vector2(-dir_to_player.y, dir_to_player.x) * strafe_sign
		desired = (-dir_to_player + perp * 0.35).normalized()
		speed = move_speed
	elif dist > chase_dist and dist < sight_range:
		desired = dir_to_player
		speed = move_speed * 0.85
	elif dist <= chase_dist:
		# En rango optimo: rodea lateralmente manteniendo distancia
		var perp := Vector2(-dir_to_player.y, dir_to_player.x) * strafe_sign
		var ideal_mid := (retreat_dist + chase_dist) * 0.5
		var radial := clampf((dist - ideal_mid) / 60.0, -0.4, 0.4)
		desired = (perp + dir_to_player * radial).normalized()
		speed = move_speed * 0.68

	var safe_dir := Vector2.ZERO
	if dist > chase_dist and dist < sight_range:
		speed = move_speed * 0.95
		safe_dir = steer_toward(player.global_position, true, Vector2.ZERO, delta)
	elif desired != Vector2.ZERO:
		safe_dir = _pick_safe_direction(desired)
	if safe_dir != Vector2.ZERO:
		var next_pos := global_position + safe_dir * speed * delta
		if _touches_lava(next_pos, 4.0):
			safe_dir = Vector2.ZERO
	if safe_dir != Vector2.ZERO:
		velocity = safe_dir * speed
		facing_octant = _dir_to_octant(safe_dir)
		_play_state_anim("walk", facing_octant, 1.0)
	else:
		velocity = Vector2.ZERO
		facing_octant = _dir_to_octant(dir_to_player)
		_play_state_anim("idle", facing_octant, 1.0)
		# Si queda bloqueado contra una esquina pero puede disparar, ataca de inmediato
		if cooldown <= 0.0 and dist <= attack_range:
			_shoot(dir_to_player)


func _pick_safe_direction(desired: Vector2) -> Vector2:
	var angles: Array[float] = [
		0.0,
		0.45 * strafe_sign,
		-0.45 * strafe_sign,
		0.9 * strafe_sign,
		-0.9 * strafe_sign,
		1.4 * strafe_sign,
		-1.4 * strafe_sign,
		2.0 * strafe_sign,
		-2.0 * strafe_sign,
		2.6 * strafe_sign,
		-2.6 * strafe_sign,
		PI,
	]
	for a in angles:
		var cand := desired.rotated(a).normalized()
		if _is_direction_clear(cand):
			return cand
	return Vector2.ZERO


func _is_direction_clear(dir: Vector2) -> bool:
	if _room != null:
		var probes: Array[float] = [10.0, 22.0, 34.0]
		for dist_check in probes:
			if _touches_lava(global_position + dir * dist_check, 10.0):
				return false
	if test_move(global_transform, dir * 14.0):
		return false
	return true


func _touches_lava(pos: Vector2, margin: float) -> bool:
	if _room == null:
		return false
	var foot := pos + Vector2(0.0, 6.0)
	var offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(margin, 0.0),
		Vector2(-margin, 0.0),
		Vector2(0.0, margin),
		Vector2(0.0, -margin),
	]
	for off in offsets:
		if _room.is_lava(_room.pos_to_cell(foot + off)):
			return true
	return false


func _shoot(aim_dir: Vector2) -> void:
	attacking = true
	velocity = Vector2.ZERO
	facing_octant = _dir_to_octant(aim_dir)
	_play_state_anim("attack", facing_octant, attack_speed_scale, true)

	# Espera los primeros frames de preparacion antes de soltar el dardo
	await get_tree().create_timer(0.22).timeout
	if dead or player == null or not is_inside_tree():
		return
	var fire_dir := (player.global_position - global_position).normalized()
	facing_octant = _dir_to_octant(fire_dir)
	var dart: Dart = DART_SCENE.instantiate()
	dart.direction = fire_dir
	get_parent().add_child(dart)
	dart.global_position = global_position + fire_dir * 18.0
	Game.play_sound(preload("res://assets/audio/darttiki.wav"))
	cooldown = fire_cooldown + randf_range(-0.2, 0.35)

	# Completa el resto de la animacion antes de retomar el movimiento
	await get_tree().create_timer(0.55).timeout
	if not dead and is_inside_tree():
		attacking = false


func _dir_to_octant(dir: Vector2) -> int:
	if dir.length_squared() < 0.0001:
		return facing_octant
	return posmod(int(round(dir.angle() / (PI / 4.0))), 8)


func _play_state_anim(anim_state: String, oct: int, speed_sc: float, restart: bool = false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	var anim_name: StringName = ANIM_IDLE[oct]
	var scale_mult: float = IDLE_SCALE[oct]
	var y_off: float = IDLE_YOFF[oct]
	if anim_state == "walk":
		anim_name = ANIM_WALK[oct]
		scale_mult = WALK_SCALE[oct]
		y_off = WALK_YOFF[oct]
	elif anim_state == "attack":
		anim_name = ANIM_ATTACK[oct]
		scale_mult = ATTACK_SCALE[oct]
		y_off = ATTACK_YOFF[oct]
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
	tw.tween_property(sprite, "scale", Vector2(_base_scale.x * 1.45, _base_scale.y * 0.15), 0.25)
	tw.parallel().tween_property(sprite, "modulate:a", 0.0, 0.25)
	await tw.finished
