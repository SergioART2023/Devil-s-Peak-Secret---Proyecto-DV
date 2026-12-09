class_name VolcanicBoss
extends Enemy
## Jefe Final Volcanico: IGNIS-KAEL, EL CORAZON DEL VOLCAN (3 etapas con transformaciones):
##   Etapa 1 (Idolo de Obsidiana): solo ataques ranged variados; se daña al abrir campo de tiro con runas.
##   Etapa 2 (Invocador Magmatico): coraza ardiente; invoca 2 oleadas de enemigos por las puertas laterales.
##   Etapa 3 (Ignis-Kael Desatado): baja a la arena con ataques melee y ranged incandescentes en 8 direcciones.

signal phase_entered(phase: int)
signal shield_window_ended

const FIREBALL_SOUND := preload("res://assets/audio/fireball.wav")
const PHASE3_LEAP_SOUND := preload("res://assets/audio/boss_phase3_leap.wav")
const BOSS_NAME := "IGNIS-KAEL, EL CORAZÓN DEL VOLCÁN"
const PHASE_TITLES: Array[String] = [
	"",
	"FASE I · EL ÍDOLO DE OBSIDIANA",
	"FASE II · EL INVOCADOR MAGMÁTICO",
	"FASE III · IGNIS-KAEL DESATADO",
]
const PHASE1_HP := 12
const PHASE2_WAVES_TOTAL := 8   # Oleada 1 (4 enemigos) + Oleada 2 (4 enemigos)
const PHASE3_HP := 18

const FRAMES_P1: SpriteFrames = preload("res://autosprite_imported/Ignis-Kael/Ignis-Kael_frames.tres")
const FRAMES_P2: SpriteFrames = preload("res://autosprite_imported/Ignis-Kael_Phase2/Ignis-Kael_Phase2_frames.tres")
const FRAMES_P3: SpriteFrames = preload("res://autosprite_imported/Ignis-Kael_Phase3/Ignis-Kael_Phase3_frames.tres")

# Escalas base calibradas por altura real de sprite (~145 px Fase 1, ~150 px Fase 2, ~175 px Fase 3)
const SCALE_P1 := Vector2(0.72, 0.72)
const SCALE_P2_IDLE := Vector2(1.30, 1.30)      # iso_idle_down_right mide 115 px en celda 256
const SCALE_P2_SUMMON := Vector2(0.70, 0.70)    # raise hands Down_right mide 214 px en celda 256
const SCALE_P3 := Vector2(0.74, 0.74)

# Indices de octante para Fase 3 (0=E, 1=SE, 2=S, 3=SW, 4=W, 5=NW, 6=N, 7=NE)
const P3_IDLE: Array[StringName] = [
	&"iso_idle_right_right",
	&"iso_idle_southeast_right",
	&"iso_idle_down_right",
	&"Idle Southwest_right",
	&"Idle Left_right",
	&"Idle Northwest_right",
	&"iso_idle_up_right",
	&"iso_idle_northeast_right",
]
const P3_WALK: Array[StringName] = [
	&"iso_walk_right_right",
	&"iso_walk_southeast_right",
	&"iso_walk_down_right",
	&"Walk Southwest_right",
	&"Walk Left_right",
	&"Walk Northwest_right",
	&"iso_walk_up_right",
	&"iso_walk_northeast_right",
]
const P3_MELEE: Array[StringName] = [
	&"melee_atack Right_right",
	&"melee_atack Southeast_right",
	&"melee_atack Down_right",
	&"melee_atack Southwest_right",
	&"melee_atack Left_right",
	&"melee_atack Northwest_right",
	&"melee_atack Up_right",
	&"melee_atack Northeast_right",
]
const P3_RANGED: Array[StringName] = [
	&"ranged_atack Right_right",
	&"ranged_atack Southeast_right",
	&"ranged_atack Down_right",
	&"ranged_atack Southwest_right",
	&"ranged_atack Left_right",
	&"ranged_atack Northwest_right",
	&"ranged_atack Up_right",
	&"ranged_atack Northeast_right",
]
const P3_JUMP: Array[StringName] = [
	&"big_jump Right_right",
	&"big_jump Southeast_right",
	&"big_jump Down_right",
	&"big_jump Southwest_right",
	&"big_jump Left_right",
	&"big_jump Northwest_right",
	&"big_jump Up_right",
	&"big_jump Northeast_right",
]
const P3_DEATH: Array[StringName] = [
	&"death Right_right",
	&"death Southeast_right",
	&"death Down_right",
	&"death Southwest_right",
	&"death Left_right",
	&"death Northwest_right",
	&"death Up_right",
	&"death Northeast_right",
]

var phase := 1
var phase_max_hp := PHASE1_HP
var vulnerable := false
var transforming := false
var active_fight := false

var _anim_clock := 0.0
var _attack_cd := 1.8
var _attack_step := 0
var _vuln_timer := 0.0
var _vuln_dmg_taken := 0
var _busy_attack := false
var _anim_locked := false
var _hurt_timer := 0.0
var _facing_octant := 2
var _slam_telegraph := false
var _slam_pos := Vector2.ZERO
var _slam_radius := 62.0
var _slam_progress := 0.0
var _claw_telegraph := false
var _claw_progress := 0.0
var _base_scale := SCALE_P1
var _shield_warn_cd := 0.0
var _walk_sound := AudioStreamPlayer.new()

@onready var anim_sprite: AnimatedSprite2D = $Sprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var boss_light: PointLight2D = get_node_or_null("BossLight")
@onready var aura_fx: CPUParticles2D = get_node_or_null("AuraParticles")


func _ready() -> void:
	immune_to_lava = true
	contact_damage = 0
	max_hp = PHASE1_HP
	super._ready()
	var walk_stream: AudioStreamWAV = preload("res://assets/audio/bosswalking.wav")
	walk_stream.loop_end = roundi(walk_stream.get_length() * walk_stream.mix_rate)
	walk_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_walk_sound.stream = walk_stream
	_walk_sound.volume_db = -10.0
	add_child(_walk_sound)
	if body_shape != null:
		body_shape.set_deferred("disabled", true)
	var cp_phase := clampi(Game.boss_phase_checkpoint, 1, 3)
	_apply_phase_appearance(cp_phase)
	if cp_phase == 3:
		global_position = Vector2(480.0, 250.0)


func _apply_phase_appearance(target_phase: int) -> void:
	phase = clampi(target_phase, 1, 3)
	_anim_locked = false
	_hurt_timer = 0.0
	if phase == 1:
		_base_scale = SCALE_P1
		if anim_sprite != null:
			anim_sprite.sprite_frames = FRAMES_P1
			anim_sprite.modulate = _base_modulate()
		if boss_light != null:
			boss_light.color = Color(1.0, 0.48, 0.16, 1.0)
			boss_light.energy = 1.65
		if aura_fx != null:
			aura_fx.amount = 18
		_play_p1_anim(&"iso_idle_down_right", 1.0, Vector2(0.0, -12.0), 0.85, true)
	elif phase == 2:
		_base_scale = SCALE_P2_IDLE
		if anim_sprite != null:
			anim_sprite.sprite_frames = FRAMES_P2
			anim_sprite.modulate = _base_modulate()
		if boss_light != null:
			boss_light.color = Color(1.0, 0.52, 0.14, 1.0)
			boss_light.energy = 2.1
		if aura_fx != null:
			aura_fx.amount = 28
		_play_p2_anim(&"iso_idle_down_right", SCALE_P2_IDLE, Vector2(0.0, -8.0), 0.90, true)
	else:
		_base_scale = SCALE_P3
		if anim_sprite != null:
			anim_sprite.sprite_frames = FRAMES_P3
			anim_sprite.modulate = _base_modulate()
		if boss_light != null:
			boss_light.color = Color(1.0, 0.28, 0.10, 1.0)
			boss_light.energy = 2.55
		if aura_fx != null:
			aura_fx.amount = 34
		_play_p3_anim("idle", _facing_octant, 0.95, false)


func _base_modulate() -> Color:
	if chill_time > 0.0 or frostburn_time > 0.0:
		return FROST_TINT
	return Color.WHITE


func start_fight(initial_phase: int = 1) -> void:
	if active_fight or dead:
		return
	active_fight = true
	Game.play_music(Game.BOSS_MUSIC)
	Game.play_sound(preload("res://assets/audio/laughterboss.mp3"))
	phase = clampi(initial_phase, 1, 3)
	Game.boss_phase_checkpoint = maxi(Game.boss_phase_checkpoint, phase)
	_apply_phase_appearance(phase)
	if phase == 1:
		phase_max_hp = PHASE1_HP
		hp = PHASE1_HP
		vulnerable = false
		_attack_cd = 1.6
	elif phase == 2:
		phase_max_hp = PHASE2_WAVES_TOTAL
		hp = PHASE2_WAVES_TOTAL
		vulnerable = false
		_attack_cd = 1.6
	else:
		phase_max_hp = PHASE3_HP
		hp = PHASE3_HP
		global_position = Vector2(480.0, 250.0)
		vulnerable = true
		_attack_cd = 1.35
	_emit_bar()
	phase_entered.emit(phase)


func open_vulnerability(duration: float = 7.5) -> void:
	if phase != 1 or dead or transforming:
		return
	vulnerable = true
	_vuln_timer = duration
	_vuln_dmg_taken = 0
	queue_redraw()


func play_summon_animation() -> void:
	if dead or transforming or phase != 2 or anim_sprite == null:
		return
	_run_phase2_summon_anim()


func _run_phase2_summon_anim() -> void:
	_anim_locked = true
	_play_p2_anim(&"raise hands Down_right", SCALE_P2_SUMMON, Vector2(0.0, -17.0), 1.0, false, true)
	await get_tree().create_timer(0.32, false).timeout
	if not dead and is_inside_tree() and phase == 2:
		_spawn_burst(global_position + Vector2(0.0, -40.0), Color(1.0, 0.74, 0.22), 26)
	await get_tree().create_timer(1.05, false).timeout
	_anim_locked = false
	if not dead and is_inside_tree() and phase == 2 and not transforming:
		_play_p2_anim(&"iso_idle_down_right", SCALE_P2_IDLE, Vector2(0.0, -8.0), 0.90, true)


func _play_p2_anim(anim_name: StringName, exact_scale: Vector2, off: Vector2,
		speed_sc: float, loop_flag: bool, restart: bool = false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	if not anim_sprite.sprite_frames.has_animation(anim_name):
		return
	anim_sprite.sprite_frames.set_animation_loop(anim_name, loop_flag)
	anim_sprite.scale = exact_scale
	anim_sprite.offset = off
	anim_sprite.speed_scale = speed_sc
	if restart:
		anim_sprite.stop()
		anim_sprite.frame = 0
		anim_sprite.play(anim_name)
	elif anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)


func on_wave_enemy_killed() -> void:
	if phase != 2 or dead or transforming:
		return
	hp = maxi(hp - 1, 0)
	_flash_hit()
	_emit_bar()
	if hp <= 0:
		_transform_to_phase_3()


func take_damage(amount: int, _from_pos: Vector2, _knock_mult: float = 1.0) -> void:
	if dead or transforming or not active_fight:
		return
	if not vulnerable:
		if _shield_warn_cd <= 0.0:
			_shield_warn_cd = 2.0
			if phase == 1:
				Game.show_message("¡Su escudo de obsidiana bloquea el daño! Activa las runas doradas para abrir campo de tiro.", 2.6)
			elif phase == 2:
				Game.show_message("¡Derrota las oleadas de enemigos para romper su ritual!", 2.4)
		return
	hp = maxi(hp - amount, 0)
	_flash_hit()
	_emit_bar()
	if phase == 1:
		_vuln_dmg_taken += amount
		if not _busy_attack and hp > 0:
			_hurt_timer = 0.42
			_play_p1_anim(&"Hurt Down_right", 1.24, Vector2(0.0, -9.5), 1.85, false, true)
		if hp <= 0:
			_transform_to_phase_2()
			return
		if _vuln_dmg_taken >= 6:
			_close_vulnerability()
	elif phase == 3 and hp <= 0:
		_die()


func apply_frostburn(duration: float = 3.2) -> void:
	if dead or transforming or not active_fight or not vulnerable:
		return
	super.apply_frostburn(duration)


func apply_chill(duration: float = 2.6) -> void:
	if dead or transforming or not active_fight or not vulnerable:
		return
	super.apply_chill(duration)


func _take_frostburn_tick() -> void:
	if dead or transforming or not active_fight or not vulnerable:
		return
	hp = maxi(hp - 1, 0)
	_spawn_frost_pop()
	_flash_frost()
	_emit_bar()
	if phase == 1:
		_vuln_dmg_taken += 1
		if hp <= 0:
			_transform_to_phase_2()
			return
		if _vuln_dmg_taken >= 6:
			_close_vulnerability()
	elif phase == 3 and hp <= 0:
		_die()


func _close_vulnerability() -> void:
	if not vulnerable or phase != 1:
		return
	vulnerable = false
	_vuln_timer = 0.0
	shield_window_ended.emit()
	queue_redraw()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var walking := phase == 3 and active_fight and not dead and not transforming \
			and not _busy_attack and not is_zero_approx(velocity.length_squared()) \
			and not is_zero_approx(get_position_delta().length_squared())
	if walking and not _walk_sound.playing:
		_walk_sound.play()
	elif not walking and _walk_sound.playing:
		_walk_sound.stop()


func _ai(delta: float) -> void:
	_anim_clock += delta
	_shield_warn_cd = maxf(_shield_warn_cd - delta, 0.0)
	if _hurt_timer > 0.0:
		_hurt_timer = maxf(_hurt_timer - delta, 0.0)
		if _hurt_timer <= 0.0 and phase == 1 and not _busy_attack and not transforming:
			_play_p1_anim(&"iso_idle_down_right", 1.0, Vector2(0.0, -12.0), 0.85, true)
	queue_redraw()

	if not active_fight or transforming or dead:
		velocity = Vector2.ZERO
		return
	if player == null or player.state == Player.State.DEAD or player.state == Player.State.LOCKED:
		velocity = Vector2.ZERO
		if phase == 3 and not _busy_attack:
			_play_p3_anim("idle", _facing_octant, 0.9, false)
		return

	match phase:
		1:
			velocity = Vector2.ZERO
			if vulnerable:
				_vuln_timer -= delta
				if _vuln_timer <= 0.0:
					_close_vulnerability()
			_attack_cd -= delta
			if _attack_cd <= 0.0 and not _busy_attack:
				_do_phase1_ranged()
		2:
			velocity = Vector2.ZERO
		3:
			_process_phase3(delta)


func _do_phase1_ranged() -> void:
	_busy_attack = true
	_hurt_timer = 0.0
	var kind := _attack_step % 3
	_attack_step += 1
	var base_cd := 2.4 if vulnerable else 1.85
	match kind:
		0:
			# Abanico de 5 bolas de magma (atack2: carga pecho y empuja ambas palmas)
			_play_p1_anim(&"atack2 Down_right", 1.24, Vector2(0.0, -11.0), 1.55, false, true)
			await get_tree().create_timer(0.42, false).timeout
			if not dead and not transforming and phase == 1 and is_inside_tree():
				_fire_fan(5, deg_to_rad(68.0), 185.0)
			await get_tree().create_timer(0.38, false).timeout
			_attack_cd = base_cd
		1:
			# Lluvia de 3 meteoros volcanicos (atack1: punos al cielo y golpe sismico)
			_play_p1_anim(&"atack1 Down_right", 1.235, Vector2(0.0, -11.0), 1.45, false, true)
			await get_tree().create_timer(0.50, false).timeout
			if not dead and not transforming and phase == 1 and is_inside_tree():
				Game.play_sound(preload("res://assets/audio/rockfall.wav"))
				_spawn_meteor_barrage(3)
			await get_tree().create_timer(0.42, false).timeout
			_attack_cd = base_cd + 0.65
		_:
			# Rafaga dirigida de 3 disparos rapidos hacia Jacobo (atack2)
			_play_p1_anim(&"atack2 Down_right", 1.24, Vector2(0.0, -11.0), 1.35, false, true)
			await get_tree().create_timer(0.38, false).timeout
			for i in 3:
				if dead or transforming or phase != 1 or not is_inside_tree():
					break
				if player != null and is_instance_valid(player):
					var dir := (player.global_position - global_position).normalized()
					Game.play_sound(FIREBALL_SOUND)
					_spawn_fireball(dir, 235.0)
				await get_tree().create_timer(0.24, false).timeout
			_attack_cd = base_cd + 0.2
	_busy_attack = false
	if not dead and not transforming and phase == 1 and is_inside_tree():
		_play_p1_anim(&"iso_idle_down_right", 1.0, Vector2(0.0, -12.0), 0.85, true)


func _process_phase3(delta: float) -> void:
	if _busy_attack:
		velocity = Vector2.ZERO
		return
	var to_player := player.global_position - global_position
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	_facing_octant = _dir_to_octant(dir)
	if dist > 84.0:
		velocity = dir * 68.0
		_play_p3_anim("walk", _facing_octant, 1.05, false)
	else:
		velocity = Vector2.ZERO
		_play_p3_anim("idle", _facing_octant, 0.95, false)
	# Mantener al coloso dentro de la arena firme (lejos de la lava norte)
	global_position.x = clampf(global_position.x, 120.0, 840.0)
	global_position.y = clampf(global_position.y, 195.0, 420.0)

	_attack_cd -= delta
	if _attack_cd <= 0.0:
		if dist < 116.0 and _attack_step % 2 == 0:
			_attack_step += 1
			_do_phase3_claw_slam()
		else:
			var pick := _attack_step % 3
			_attack_step += 1
			match pick:
				0:
					_do_phase3_leap_slam()
				1:
					_do_phase3_ranged(true)
				_:
					_do_phase3_ranged(false)


func _do_phase3_ranged(is_fan: bool) -> void:
	_busy_attack = true
	velocity = Vector2.ZERO
	if player != null and is_instance_valid(player):
		_facing_octant = _dir_to_octant(player.global_position - global_position)
	_play_p3_anim("ranged", _facing_octant, 1.45, true)
	await get_tree().create_timer(0.42, false).timeout
	if dead or transforming or not is_inside_tree():
		_busy_attack = false
		return
	if is_fan:
		_fire_fan(5, deg_to_rad(72.0), 210.0)
	else:
		_fire_ring(8, 175.0)
	await get_tree().create_timer(0.45, false).timeout
	_attack_cd = 1.65 if is_fan else 1.85
	_busy_attack = false
	if not dead and is_inside_tree() and phase == 3:
		_play_p3_anim("idle", _facing_octant, 0.95, false)


func _do_phase3_claw_slam() -> void:
	_busy_attack = true
	velocity = Vector2.ZERO
	if player != null and is_instance_valid(player):
		_facing_octant = _dir_to_octant(player.global_position - global_position)
	_play_p3_anim("melee", _facing_octant, 1.35, true)
	_claw_telegraph = true
	_claw_progress = 0.0
	var tw := create_tween()
	tw.tween_property(self, "_claw_progress", 1.0, 0.62)
	await tw.finished
	_claw_telegraph = false
	if dead or not is_inside_tree():
		_busy_attack = false
		return
	_spawn_burst(global_position, Color(1.0, 0.55, 0.14), 20)
	if player != null and is_instance_valid(player) \
			and player.state != Player.State.DEAD and player.state != Player.State.LOCKED:
		if player.global_position.distance_to(global_position) <= 92.0:
			player.take_damage(2, global_position)   # 1 corazon completo
	await get_tree().create_timer(0.28, false).timeout
	_attack_cd = 1.65
	_busy_attack = false
	if not dead and is_inside_tree() and phase == 3:
		_play_p3_anim("idle", _facing_octant, 0.95, false)


func _do_phase3_leap_slam() -> void:
	_busy_attack = true
	velocity = Vector2.ZERO
	var target := player.global_position if player != null else global_position
	target.x = clampf(target.x, 130.0, 830.0)
	target.y = clampf(target.y, 200.0, 418.0)
	_facing_octant = _dir_to_octant(target - global_position)
	_slam_pos = target
	_slam_radius = 62.0
	_slam_telegraph = true
	_slam_progress = 0.0

	# Paso 1: carga telegrafiada en el suelo (0.60 s) reproduciendo inicio del salto
	_play_p3_anim("jump", _facing_octant, 0.72, true)
	var tw_windup := create_tween().set_parallel(true)
	tw_windup.tween_property(self, "_slam_progress", 0.52, 0.60).set_trans(Tween.TRANS_SINE)
	if anim_sprite != null:
		tw_windup.tween_property(anim_sprite, "modulate", Color(1.2, 0.86, 0.52, 1.0), 0.30)
	await tw_windup.finished
	if dead or not is_inside_tree():
		_slam_telegraph = false
		_busy_attack = false
		return
	if anim_sprite != null:
		anim_sprite.modulate = _base_modulate()
		anim_sprite.speed_scale = 1.45

	# Paso 2: salto alto en arco (0.65 s) hacia la zona ya fijada (1.25 s totales para esquivar)
	var tw_tel := create_tween()
	tw_tel.tween_property(self, "_slam_progress", 1.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var tw_jump := create_tween().set_parallel(true)
	tw_jump.tween_property(self, "global_position", target, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if anim_sprite != null:
		var hop := create_tween()
		hop.tween_property(anim_sprite, "position:y", -76.0, 0.31).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(anim_sprite, "position:y", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw_tel.finished
	_slam_telegraph = false
	if dead or not is_inside_tree():
		_busy_attack = false
		return

	Game.play_sound(preload("res://assets/audio/smashstomp.mp3"))
	_spawn_burst(global_position, Color(1.0, 0.38, 0.10), 26)
	if player != null and is_instance_valid(player) \
			and player.state != Player.State.DEAD and player.state != Player.State.LOCKED:
		if player.global_position.distance_to(global_position) <= _slam_radius - 4.0:
			player.take_damage(2, global_position)   # 1 corazon completo
	await get_tree().create_timer(0.25, false).timeout
	_attack_cd = 1.95
	_busy_attack = false
	if not dead and is_inside_tree() and phase == 3:
		_play_p3_anim("idle", _facing_octant, 0.95, false)


func _transform_to_phase_2() -> void:
	transforming = true
	vulnerable = false
	Game.boss_phase_checkpoint = maxi(Game.boss_phase_checkpoint, 2)
	frostburn_time = 0.0
	chill_time = 0.0
	_clear_boss_projectiles()
	Game.show_message("¡La coraza de obsidiana se resquebraja! ¡FASE II: EL INVOCADOR MAGMÁTICO!", 3.8)
	await _play_transform_fx(2)
	phase = 2
	phase_max_hp = PHASE2_WAVES_TOTAL
	hp = PHASE2_WAVES_TOTAL
	_apply_phase_appearance(2)
	_emit_bar()
	transforming = false
	phase_entered.emit(2)


func _transform_to_phase_3() -> void:
	transforming = true
	vulnerable = false
	Game.boss_phase_checkpoint = 3
	frostburn_time = 0.0
	chill_time = 0.0
	_clear_boss_projectiles()
	Game.show_message("¡IGNIS-KAEL SE DESATA! ¡El Coloso desciende a la arena!", 4.0)
	await _play_transform_fx(3)
	phase = 3
	phase_max_hp = PHASE3_HP
	hp = PHASE3_HP
	_facing_octant = 2
	_apply_phase_appearance(3)
	_emit_bar()
	phase_entered.emit(3)

	# Salto dramatico desde la caldera norte al centro de la arena con animacion big_jump
	_play_p3_anim("jump", 2, 1.35, true)
	Game.play_sound(PHASE3_LEAP_SOUND, false, 1.5)
	var land_pos := Vector2(480.0, 250.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "global_position", land_pos, 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if anim_sprite != null:
		var hop := create_tween()
		hop.tween_property(anim_sprite, "position:y", -74.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(anim_sprite, "position:y", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_inside_tree():
		return
	_spawn_burst(global_position, Color(1.0, 0.72, 0.20), 32)
	_play_p3_anim("idle", 2, 0.95, false)
	vulnerable = true
	_attack_cd = 1.25
	transforming = false


func _play_transform_fx(new_phase: int) -> void:
	if anim_sprite == null:
		return
	var orig := anim_sprite.position
	for i in 8:
		anim_sprite.position = orig + Vector2(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0))
		anim_sprite.modulate = Color(1.0, 0.92, 0.72, 1.0) if i % 2 == 0 else Color(1.0, 0.35, 0.12, 1.0)
		await get_tree().create_timer(0.08, false).timeout
		if not is_inside_tree():
			return
	anim_sprite.position = orig
	anim_sprite.modulate = Color.WHITE
	_spawn_burst(global_position, Color(1.0, 0.65, 0.18) if new_phase == 2 else Color(1.0, 0.92, 0.45), 28)
	var cur_scale := anim_sprite.scale
	var tw := create_tween()
	tw.tween_property(anim_sprite, "scale", cur_scale * 1.14, 0.16).set_trans(Tween.TRANS_BACK)
	tw.tween_property(anim_sprite, "scale", cur_scale, 0.24).set_trans(Tween.TRANS_SINE)
	await tw.finished


func _play_p1_anim(anim_name: StringName, scale_mult: float, off: Vector2,
		speed_sc: float, loop_flag: bool, restart: bool = false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	if not anim_sprite.sprite_frames.has_animation(anim_name):
		return
	anim_sprite.sprite_frames.set_animation_loop(anim_name, loop_flag)
	anim_sprite.scale = _base_scale * scale_mult
	anim_sprite.offset = off
	anim_sprite.speed_scale = speed_sc
	if restart:
		anim_sprite.stop()
		anim_sprite.frame = 0
		anim_sprite.play(anim_name)
	elif anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)


func _play_p3_anim(kind: String, oct: int, speed_sc: float, restart: bool = false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	var anim_name: StringName = P3_IDLE[oct]
	var scale_mult := 1.0
	var off := Vector2(0.0, -16.0)
	var loop_flag := true
	match kind:
		"walk":
			anim_name = P3_WALK[oct]
		"melee":
			anim_name = P3_MELEE[oct]
			loop_flag = false
		"ranged":
			anim_name = P3_RANGED[oct]
			loop_flag = false
		"jump":
			anim_name = P3_JUMP[oct]
			scale_mult = 1.05
			loop_flag = false
		"death":
			anim_name = P3_DEATH[oct]
			scale_mult = 1.04
			loop_flag = false
	if not anim_sprite.sprite_frames.has_animation(anim_name):
		return
	anim_sprite.sprite_frames.set_animation_loop(anim_name, loop_flag)
	anim_sprite.scale = _base_scale * scale_mult
	anim_sprite.offset = off
	anim_sprite.speed_scale = speed_sc
	if restart:
		anim_sprite.stop()
		anim_sprite.frame = 0
		anim_sprite.play(anim_name)
	elif anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)


func _dir_to_octant(dir: Vector2) -> int:
	if dir.length_squared() < 0.0001:
		return _facing_octant
	return posmod(int(round(dir.angle() / (PI / 4.0))), 8)


func _fire_fan(count: int, total_angle: float, spd: float) -> void:
	Game.play_sound(FIREBALL_SOUND)
	var base_dir := (player.global_position - global_position).normalized() if player != null else Vector2.DOWN
	for i in count:
		var frac := (float(i) / float(maxi(count - 1, 1))) - 0.5
		_spawn_fireball(base_dir.rotated(frac * total_angle), spd)


func _fire_ring(count: int, spd: float) -> void:
	Game.play_sound(FIREBALL_SOUND)
	var off := randf() * TAU
	for i in count:
		_spawn_fireball(Vector2.from_angle(off + float(i) * (TAU / float(count))), spd)


func _spawn_fireball(dir: Vector2, spd: float) -> void:
	var host := get_parent()
	if host == null:
		return
	var fb := BossFireball.new()
	fb.direction = dir
	fb.speed = spd
	fb.global_position = global_position + Vector2(0.0, 26.0) + dir * 24.0
	host.add_child(fb)


func _spawn_meteor_barrage(count: int) -> void:
	var host := get_parent()
	if host == null:
		return
	for i in count:
		var pos := Vector2(randf_range(120.0, 840.0), randf_range(220.0, 440.0))
		if i == 0 and player != null and is_instance_valid(player):
			pos = player.global_position + Vector2(randf_range(-18.0, 18.0), randf_range(-18.0, 18.0))
			pos.x = clampf(pos.x, 96.0, 864.0)
			pos.y = clampf(pos.y, 200.0, 456.0)
		var m := BossMeteor.new()
		m.global_position = pos
		host.add_child(m)


func _clear_boss_projectiles() -> void:
	var host := get_parent()
	if host == null:
		return
	for child in host.get_children():
		if child is BossFireball or child is BossMeteor:
			child.queue_free()


func _spawn_burst(pos: Vector2, col: Color, amount: int) -> void:
	var host := get_parent()
	if host == null:
		return
	var fx := CPUParticles2D.new()
	fx.global_position = pos
	fx.z_index = 16
	fx.one_shot = true
	fx.explosiveness = 0.94
	fx.amount = amount
	fx.lifetime = 0.55
	fx.spread = 180.0
	fx.gravity = Vector2(0, 40)
	fx.initial_velocity_min = 55.0
	fx.initial_velocity_max = 175.0
	fx.scale_amount_min = 2.5
	fx.scale_amount_max = 5.0
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.98, 0.80, 1.0), col, Color(col.r, col.g, col.b, 0.0)])
	fx.color_ramp = grad
	host.add_child(fx)
	fx.emitting = true
	get_tree().create_timer(0.65, false).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


func _flash_hit() -> void:
	if anim_sprite == null:
		return
	if _mod_tween != null:
		_mod_tween.kill()
	anim_sprite.modulate = Color(1.0, 0.45, 0.45, 1.0)
	_mod_tween = create_tween()
	_mod_tween.tween_property(anim_sprite, "modulate", _base_modulate(), 0.2)


func _flash_frost() -> void:
	if anim_sprite == null:
		return
	if _mod_tween != null:
		_mod_tween.kill()
	anim_sprite.modulate = Color(0.84, 0.98, 1.0, 1.0)
	_mod_tween = create_tween()
	_mod_tween.tween_property(anim_sprite, "modulate", _base_modulate(), 0.22)


func _emit_bar() -> void:
	Game.boss_bar_changed.emit(true, BOSS_NAME, PHASE_TITLES[phase], hp, phase_max_hp, phase)


func _draw() -> void:
	if dead:
		return
	# Aura protectora cuando es invulnerable (Fase 1 escudo / Fase 2 ritual)
	if active_fight and not vulnerable and not transforming:
		var pulse := 1.0 + sin(_anim_clock * 6.0) * 0.06
		var col := Color(1.0, 0.45, 0.14, 0.45) if phase == 1 else Color(1.0, 0.72, 0.18, 0.52)
		draw_arc(Vector2(0.0, 0.0), 78.0 * pulse, 0.0, TAU, 36, col, 4.0)
	elif active_fight and phase == 1 and vulnerable:
		var pulse := 1.0 + sin(_anim_clock * 10.0) * 0.05
		draw_arc(Vector2(0.0, 0.0), 80.0 * pulse, 0.0, TAU, 36, Color(0.45, 0.92, 1.0, 0.72), 3.0)

	# Telegrafia del zarpazo melee en Fase 3
	if _claw_telegraph:
		draw_circle(Vector2.ZERO, 96.0 * _claw_progress, Color(1.0, 0.25, 0.08, 0.24))
		draw_arc(Vector2.ZERO, 96.0, 0.0, TAU, 36, Color(1.0, 0.65, 0.18, 0.95), 3.5)

	# Telegrafia del salto aplastante en Fase 3 (en coordenadas locales hacia _slam_pos)
	if _slam_telegraph:
		var local_target := _slam_pos - global_position
		draw_circle(local_target, _slam_radius * _slam_progress, Color(1.0, 0.22, 0.08, 0.28))
		draw_arc(local_target, _slam_radius, 0.0, TAU, 32, Color(1.0, 0.72, 0.2, 0.95), 3.5)


func _death_animation() -> void:
	_walk_sound.stop()
	Game.play_music(Game.GAME_MUSIC)
	_clear_boss_projectiles()
	Game.boss_bar_changed.emit(false, "", "", 0, 1, 3)
	if aura_fx != null:
		aura_fx.emitting = false
	if anim_sprite != null and phase == 3:
		anim_sprite.position = Vector2.ZERO
		anim_sprite.modulate = Color.WHITE
		_play_p3_anim("death", _facing_octant, 0.85, true)
	for i in 5:
		if not is_inside_tree():
			return
		var off := Vector2(randf_range(-56.0, 56.0), randf_range(-48.0, 48.0))
		_spawn_burst(global_position + off, Color(1.0, 0.62, 0.16), 20)
		await get_tree().create_timer(0.28, false).timeout
	_spawn_burst(global_position, Color(1.0, 0.95, 0.65), 38)
	if anim_sprite != null:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(anim_sprite, "modulate:a", 0.0, 0.65)
		if boss_light != null:
			tw.tween_property(boss_light, "energy", 0.0, 0.65)
		await tw.finished
