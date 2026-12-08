class_name Enemy
extends CharacterBody2D
## Clase base de enemigos: vida, dano por contacto, retroceso, efectos de hielo y muerte.
## Los enemigos concretos sobreescriben _ai(delta).

signal died(enemy: Enemy)

const FROST_TINT := Color(0.58, 0.88, 1.0, 1.0)
const FROST_SPEED_MULT := 0.62

@export var max_hp := 2
@export var contact_damage := 1
@export var immune_to_lava := false

var hp := 2
var player: Player
var knock := Vector2.ZERO
var knock_time := 0.0
var dead := false
var frostburn_time := 0.0
var frostburn_tick := 0.0
var chill_time := 0.0
var _room: Room
var _lava_cd := 0.0
var _frost_fx: CPUParticles2D = null
var _mod_tween: Tween = null
var _nav_path: Array[Vector2i] = []
var _nav_timer: float = 0.0
var _avoid_sign: float = 1.0
var _stuck_timer: float = 0.0
var _last_nav_pos: Vector2 = Vector2.ZERO

@onready var sprite: Node2D = $Sprite2D


func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	_room = _find_room()
	_avoid_sign = 1.0 if (get_instance_id() % 2 == 0) else -1.0
	_last_nav_pos = global_position


func setup(p: Player) -> void:
	player = p


func _physics_process(delta: float) -> void:
	if dead:
		return
	_lava_cd = maxf(_lava_cd - delta, 0.0)
	_process_frost(delta)
	if dead:
		return
	if knock_time > 0.0:
		knock_time -= delta
		velocity = knock
	else:
		_ai(delta)
		if chill_time > 0.0 or frostburn_time > 0.0:
			velocity *= FROST_SPEED_MULT
	move_and_slide()
	_check_lava()
	_contact_check()


func _process_frost(delta: float) -> void:
	var was_frosted := chill_time > 0.0 or frostburn_time > 0.0
	if chill_time > 0.0:
		chill_time = maxf(chill_time - delta, 0.0)
	if frostburn_time > 0.0:
		frostburn_time = maxf(frostburn_time - delta, 0.0)
		frostburn_tick -= delta
		if frostburn_tick <= 0.0:
			frostburn_tick = 1.0
			_take_frostburn_tick()
			if dead:
				return
	var is_frosted := chill_time > 0.0 or frostburn_time > 0.0
	if was_frosted and not is_frosted:
		if _frost_fx != null:
			_frost_fx.emitting = false
		if sprite != null:
			if _mod_tween != null:
				_mod_tween.kill()
			sprite.modulate = Color.WHITE


func apply_frostburn(duration: float = 3.2) -> void:
	if dead:
		return
	if frostburn_time <= 0.0:
		frostburn_tick = 0.95
	frostburn_time = maxf(frostburn_time, duration)
	chill_time = maxf(chill_time, duration)
	_ensure_frost_fx()
	if sprite != null and _mod_tween == null:
		sprite.modulate = FROST_TINT


func apply_chill(duration: float = 2.6) -> void:
	if dead:
		return
	chill_time = maxf(chill_time, duration)
	_ensure_frost_fx()
	if sprite != null and _mod_tween == null:
		sprite.modulate = FROST_TINT


func _ensure_frost_fx() -> void:
	if _frost_fx == null:
		_frost_fx = CPUParticles2D.new()
		_frost_fx.amount = 8
		_frost_fx.lifetime = 0.55
		_frost_fx.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		_frost_fx.emission_sphere_radius = 16.0
		_frost_fx.direction = Vector2(0.0, -1.0)
		_frost_fx.spread = 50.0
		_frost_fx.gravity = Vector2(0.0, -18.0)
		_frost_fx.initial_velocity_min = 10.0
		_frost_fx.initial_velocity_max = 26.0
		_frost_fx.scale_amount_min = 1.8
		_frost_fx.scale_amount_max = 3.2
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.88, 0.98, 1.0, 1.0), Color(0.32, 0.82, 1.0, 0.85), Color(0.2, 0.65, 1.0, 0.0)])
		_frost_fx.color_ramp = grad
		add_child(_frost_fx)
	_frost_fx.emitting = true


func _take_frostburn_tick() -> void:
	if dead:
		return
	hp -= 1
	queue_redraw()
	_spawn_frost_pop()
	if sprite != null:
		if _mod_tween != null:
			_mod_tween.kill()
		sprite.modulate = Color(0.82, 0.98, 1.0, 1.0)
		_mod_tween = create_tween()
		_mod_tween.tween_property(sprite, "modulate", _base_modulate(), 0.22)
	if hp <= 0:
		_die()


func _spawn_frost_pop() -> void:
	var host := get_parent()
	if host == null:
		return
	var lbl := Label.new()
	lbl.text = "-1"
	lbl.z_index = 20
	lbl.position = position + Vector2(randf_range(-8.0, 8.0), -26.0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.58, 0.94, 1.0, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.14, 0.28, 1.0))
	lbl.add_theme_constant_override("outline_size", 4)
	host.add_child(lbl)
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 16.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.42).set_delay(0.1)
	tw.chain().tween_callback(lbl.queue_free)


func _base_modulate() -> Color:
	return FROST_TINT if (chill_time > 0.0 or frostburn_time > 0.0) else Color.WHITE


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


## Navegacion inteligente hacia un objetivo: combina linea directa, BFS en la rejilla de la sala
## y rodeo dinamico con test_move para no atascarse con rocas, runas, muros ni lava.
func steer_toward(target_pos: Vector2, avoid_lava: bool = true, sep_vec: Vector2 = Vector2.ZERO, delta: float = 0.016) -> Vector2:
	# Detector de atasco: si apenas avanzo en 0.25 s, invierte lado de rodeo y recalcula ruta
	if global_position.distance_to(_last_nav_pos) < 2.5:
		_stuck_timer += delta
		if _stuck_timer >= 0.26:
			_avoid_sign = -_avoid_sign
			_nav_timer = 0.0
			_stuck_timer = 0.0
	else:
		_stuck_timer = 0.0
		_last_nav_pos = global_position

	var waypoint := target_pos
	var direct_to_target := target_pos - global_position
	var direct_dist := direct_to_target.length()
	var direct_dir := direct_to_target / maxf(direct_dist, 0.001)

	if _room != null and direct_dist > 26.0:
		var line_clear := _is_nav_line_clear(target_pos, avoid_lava) and not test_move(global_transform, direct_dir * 16.0)
		if line_clear:
			_nav_path.clear()
			waypoint = target_pos
		else:
			_nav_timer -= delta
			if _nav_timer <= 0.0 or _nav_path.is_empty():
				_nav_timer = 0.22
				_nav_path = _compute_grid_path(_room.pos_to_cell(global_position), _room.pos_to_cell(target_pos), avoid_lava)
			while not _nav_path.is_empty() and global_position.distance_to(_room.cell_to_pos(_nav_path[0])) < 18.0:
				_nav_path.remove_at(0)
			if not _nav_path.is_empty():
				waypoint = _room.cell_to_pos(_nav_path[0])

	var to_wp := waypoint - global_position
	if to_wp.length_squared() < 1.0:
		return Vector2.ZERO
	var base_dir := to_wp.normalized()
	var combined := base_dir + sep_vec * 0.75
	var desired := combined.normalized() if combined.length_squared() > 0.01 else base_dir

	var s := _avoid_sign
	var angles: Array[float] = [
		0.0,
		0.42 * s, -0.42 * s,
		0.85 * s, -0.85 * s,
		1.30 * s, -1.30 * s,
		1.85 * s, -1.85 * s,
		2.40 * s, -2.40 * s,
		PI,
	]
	for a in angles:
		var cand := desired.rotated(a).normalized()
		if _is_step_clear(cand, avoid_lava):
			return cand
	return base_dir


func _is_step_clear(dir: Vector2, avoid_lava: bool) -> bool:
	if avoid_lava and _room != null:
		var probes: Array[float] = [10.0, 22.0]
		for d_check in probes:
			var probe: Vector2 = global_position + dir * d_check + Vector2(0.0, 6.0)
			if _room.is_lava(_room.pos_to_cell(probe)):
				return false
	if test_move(global_transform, dir * 13.0):
		return false
	return true


func _is_nav_line_clear(target_pos: Vector2, avoid_lava: bool) -> bool:
	if _room == null:
		return true
	var diff := target_pos - global_position
	var dist := diff.length()
	if dist <= 16.0:
		return true
	var dir := diff / dist
	var step := 18.0
	var d := step
	while d < dist - 14.0:
		var pt := global_position + dir * d
		if _room.is_cell_blocked_for_enemy(_room.pos_to_cell(pt), avoid_lava):
			return false
		d += step
	return true


func _compute_grid_path(start: Vector2i, goal: Vector2i, avoid_lava: bool) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if _room == null or start == goal:
		return result
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	var came_from: Dictionary = {}
	came_from[start] = start

	var dirs: Array[Vector2i] = [
		Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP,
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]
	var found := false
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal:
			found = true
			break
		for d in dirs:
			var nxt := cur + d
			if nxt.x < 0 or nxt.y < 0 or nxt.x >= Room.COLS or nxt.y >= Room.ROWS:
				continue
			if came_from.has(nxt):
				continue
			if nxt != goal and _room.is_cell_blocked_for_enemy(nxt, avoid_lava):
				continue
			# Evitar cortar esquinas en diagonal sobre muros/obstaculos/lava
			if d.x != 0 and d.y != 0:
				var c1 := Vector2i(cur.x + d.x, cur.y)
				var c2 := Vector2i(cur.x, cur.y + d.y)
				if _room.is_cell_blocked_for_enemy(c1, avoid_lava) or _room.is_cell_blocked_for_enemy(c2, avoid_lava):
					continue
			came_from[nxt] = cur
			queue.append(nxt)

	if not found:
		return result
	var step_cell: Vector2i = goal
	while step_cell != start:
		result.append(step_cell)
		step_cell = came_from[step_cell]
	result.reverse()
	return result


func _contact_check() -> void:
	if contact_damage > 0 and player != null and player.state != Player.State.DEAD \
			and player.state != Player.State.LOCKED \
			and global_position.distance_to(player.global_position) < 22.0:
		player.take_damage(contact_damage, global_position)


func take_damage(amount: int, from_pos: Vector2, knock_mult: float = 1.0) -> void:
	if dead:
		return
	hp -= amount
	queue_redraw()
	if knock_mult > 0.0:
		knock = (global_position - from_pos).normalized() * (260.0 * knock_mult)
		knock_time = 0.18 * clampf(knock_mult, 0.4, 1.0)
	if sprite != null:
		if _mod_tween != null:
			_mod_tween.kill()
		sprite.modulate = Color(1.0, 0.35, 0.35)
		_mod_tween = create_tween()
		_mod_tween.tween_property(sprite, "modulate", _base_modulate(), 0.2)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	if _frost_fx != null:
		_frost_fx.emitting = false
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
