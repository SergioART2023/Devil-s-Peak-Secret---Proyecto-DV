class_name LavaHound
extends Enemy
## Sabueso volcanico de elite: mas vida, inmune a la lava, persigue en manada
## y ejecuta ataques de mordisco ardiente en 8 direcciones que bajan 1 corazon completo (2 HP).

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

# Escala y desplazamiento vertical calibrados (Walk usa lienzo 512x512 vs Idle/Attack 256x256)
# para mantener cuerpo y patas alineados sin saltos en las 8 direcciones.
const IDLE_SCALE: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
const IDLE_YOFF: Array[float] = [3.0, -24.0, -23.0, -24.0, 3.0, -19.0, -15.0, -19.0]
const WALK_SCALE: Array[float] = [1.004, 0.919, 1.045, 0.911, 1.001, 0.911, 1.021, 0.914]
const WALK_YOFF: Array[float] = [-57.3, -69.6, -89.1, -90.0, -57.1, -80.0, -84.5, -77.3]
const ATTACK_SCALE: Array[float] = [0.95, 0.911, 0.904, 0.906, 0.951, 0.915, 0.958, 0.919]
const ATTACK_YOFF: Array[float] = [7.8, -19.9, -19.3, -19.6, 7.7, -22.3, -23.8, -22.7]

const SEPARATION_RADIUS := 72.0
const SEPARATION_WEIGHT := 1.45
const HOUND_ATTACK_SOUND := preload("res://assets/audio/lava_hound_attack.wav")
const HOUND_DEATH_SOUND := preload("res://assets/audio/lava_hound_death.wav")

@export var move_speed := 88.0
@export var sight_range := 1200.0
@export var bite_trigger_dist := 64.0
@export var bite_reach := 58.0
@export var bite_damage := 2       # 2 puntos = 1 corazon completo
@export var bite_cooldown := 1.15
@export var lunge_speed := 185.0
@export var attack_speed_scale := 1.65

var attacking := false
var _lunging := false
var _lunge_dir := Vector2.ZERO
var _cd := 0.45
var _facing_octant := 4            # 4 = Oeste (mirando hacia el jugador que entra desde la izq.)
var _wander_dir := Vector2.ZERO
var _wander_time := 0.0
var _base_scale := Vector2(0.34, 0.34)

@onready var anim_sprite: AnimatedSprite2D = $Sprite2D


func _ready() -> void:
	immune_to_lava = true
	contact_damage = 0
	super._ready()
	if anim_sprite != null:
		_base_scale = anim_sprite.scale
	_play_state_anim("idle", _facing_octant, 1.0)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not dead and _room != null and String(_room.data.get("type", "")) == "forge":
		var min_east_x := 16.0 * float(Room.TILE) + 20.0
		if global_position.x < min_east_x:
			global_position.x = min_east_x
			if velocity.x < 0.0:
				velocity.x = 0.0


func _ai(delta: float) -> void:
	if _lunging:
		velocity = _lunge_dir * lunge_speed
		return
	if attacking:
		velocity = Vector2.ZERO
		return

	_cd = maxf(_cd - delta, 0.0)

	# En la sala de la Forja esperan en la mitad este hasta que el jugador cruce a pelear
	var is_forge := _room != null and String(_room.data.get("type", "")) == "forge"
	var waiting_for_player := is_forge and _room.state in [Room.State.IDLE, Room.State.WAITING]
	if waiting_for_player or player == null or player.state == Player.State.DEAD or player.state == Player.State.LOCKED:
		_wander_idle(delta)
		return

	var to_player := player.global_position - global_position
	var dist := to_player.length()
	var dir_to_player := to_player / maxf(dist, 0.001)

	if dist <= bite_trigger_dist and _cd <= 0.0:
		_start_bite(dir_to_player)
		return

	if dist < sight_range:
		var sep := _separation_force() * SEPARATION_WEIGHT
		var move_dir := steer_toward(player.global_position, false, sep, delta)
		velocity = move_dir * move_speed
		_facing_octant = _dir_to_octant(move_dir)
		_play_state_anim("walk", _facing_octant, 1.15)
	else:
		_wander_idle(delta)


func _wander_idle(delta: float) -> void:
	_wander_time -= delta
	if _wander_time <= 0.0:
		_wander_time = randf_range(1.2, 2.4)
		_wander_dir = Vector2.from_angle(randf() * TAU) if randf() > 0.55 else Vector2.ZERO
	var sep := _separation_force() * SEPARATION_WEIGHT
	var steer := _wander_dir + sep
	if steer.length_squared() > 0.04:
		var d := steer.normalized()
		velocity = d * (move_speed * 0.32)
		_facing_octant = _dir_to_octant(d)
		_play_state_anim("walk", _facing_octant, 0.75)
	else:
		velocity = Vector2.ZERO
		if player != null and is_instance_valid(player):
			_facing_octant = _dir_to_octant(player.global_position - global_position)
		_play_state_anim("idle", _facing_octant, 1.0)


func _start_bite(aim_dir: Vector2) -> void:
	attacking = true
	_lunging = false
	velocity = Vector2.ZERO
	_lunge_dir = aim_dir.normalized()
	_facing_octant = _dir_to_octant(_lunge_dir)
	_play_state_anim("attack", _facing_octant, attack_speed_scale, true)
	Game.play_sound(HOUND_ATTACK_SOUND, false, 0.0, 0.08, 0.15)

	# 1) Anticipacion: agacha el cuerpo y abre las fauces ardientes
	await get_tree().create_timer(0.25, false).timeout
	if dead or not is_inside_tree():
		attacking = false
		_lunging = false
		return

	# Recalcula direccion justo antes de lanzarse
	if player != null and is_instance_valid(player):
		var d := player.global_position - global_position
		if d.length_squared() > 1.0:
			_lunge_dir = d.normalized()
			_facing_octant = _dir_to_octant(_lunge_dir)

	# 2) Embestida y mordisco ardiente (1 corazon completo = 2 puntos)
	_lunging = true
	_spawn_bite_sparks()
	await get_tree().create_timer(0.11, false).timeout
	if not dead and is_inside_tree():
		_apply_bite_hit()
	await get_tree().create_timer(0.08, false).timeout
	_lunging = false
	velocity = Vector2.ZERO

	# 3) Recuperacion de la animacion
	await get_tree().create_timer(0.34, false).timeout
	if not dead and is_inside_tree():
		_cd = bite_cooldown + randf_range(-0.15, 0.2)
		attacking = false


func _apply_bite_hit() -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.state == Player.State.DEAD or player.state == Player.State.LOCKED:
		return
	var bite_center := global_position + _lunge_dir * 20.0
	if player.global_position.distance_to(bite_center) <= bite_reach \
			or player.global_position.distance_to(global_position) <= 36.0:
		player.take_damage(bite_damage, global_position)


func _spawn_bite_sparks() -> void:
	var host := get_parent()
	if host == null:
		return
	var fx := CPUParticles2D.new()
	fx.global_position = global_position + _lunge_dir * 22.0
	fx.z_index = 12
	fx.one_shot = true
	fx.explosiveness = 0.92
	fx.amount = 10
	fx.lifetime = 0.28
	fx.direction = _lunge_dir
	fx.spread = 75.0
	fx.gravity = Vector2.ZERO
	fx.initial_velocity_min = 40.0
	fx.initial_velocity_max = 95.0
	fx.scale_amount_min = 2.0
	fx.scale_amount_max = 3.5
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.95, 0.65, 1.0), Color(1.0, 0.45, 0.1, 0.95), Color(0.6, 0.12, 0.04, 0.0)])
	fx.color_ramp = grad
	host.add_child(fx)
	fx.emitting = true
	get_tree().create_timer(0.38, false).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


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


func _draw() -> void:
	if dead or hp >= max_hp or hp <= 0:
		return
	var bar_w := 46.0
	var bar_h := 5.0
	var pos := Vector2(-bar_w * 0.5, -44.0)
	var border_col := Color(0.55, 0.92, 1.0, 0.95) if (frostburn_time > 0.0 or chill_time > 0.0) else Color(0.14, 0.06, 0.05, 0.95)
	draw_rect(Rect2(pos - Vector2(1.0, 1.0), Vector2(bar_w + 2.0, bar_h + 2.0)), border_col)
	draw_rect(Rect2(pos, Vector2(bar_w, bar_h)), Color(0.22, 0.08, 0.06, 0.9))
	var fill_w := bar_w * clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	draw_rect(Rect2(pos, Vector2(fill_w, bar_h)), Color(0.96, 0.36, 0.14, 1.0))


func _death_animation() -> void:
	Game.play_sound(HOUND_DEATH_SOUND, false, 0.0, 0.06)
	if anim_sprite != null:
		anim_sprite.stop()
	var tw := create_tween()
	tw.tween_property(sprite, "scale", Vector2(_base_scale.x * 1.45, _base_scale.y * 0.15), 0.32)
	tw.parallel().tween_property(sprite, "modulate:a", 0.0, 0.32)
	await tw.finished
