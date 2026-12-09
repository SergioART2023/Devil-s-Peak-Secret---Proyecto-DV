class_name BreakableJar
extends StaticBody2D
## Jarron volcanico rompible: se destruye solo con espada o flecha,
## reproduce animacion de estallido en 6 frames y suelta monedas brillantes recolectables.

signal shattered(jar: BreakableJar)

const COIN_SCENE := preload("res://scenes/objects/coin_drop.tscn")
const FRAME_TIMES: Array[float] = [0.055, 0.065, 0.075, 0.08]

@export var coin_count := 2

var broken := false
var jar_key := ""
var room: Room = null

@onready var sprite: Sprite2D = $Sprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var hurt_shape: CollisionShape2D = get_node_or_null("Hurtbox/CollisionShape2D")
@onready var shard_fx: CPUParticles2D = $ShardParticles


func _ready() -> void:
	add_to_group("jar")
	if jar_key == "":
		var rname := str(owner.name) if owner != null else "room"
		jar_key = "%s:%s" % [rname, String(name)]
	if broken:
		_apply_broken_state()


func set_broken_instant() -> void:
	broken = true
	if is_node_ready():
		_apply_broken_state()


func _apply_broken_state() -> void:
	z_index = -1
	if sprite != null:
		sprite.frame = 5
		sprite.scale = Vector2.ONE
	if body_shape != null:
		body_shape.set_deferred("disabled", true)
	if hurt_shape != null:
		hurt_shape.set_deferred("disabled", true)


func shatter() -> void:
	if broken:
		return
	broken = true
	Game.broken_jars[jar_key] = true
	Game.play_sound(preload("res://assets/audio/jarbreak.wav"))
	if body_shape != null:
		body_shape.set_deferred("disabled", true)
	if hurt_shape != null:
		hurt_shape.set_deferred("disabled", true)

	shattered.emit(self)

	# Frame 1: destello de impacto + grietas + leve compresion
	if sprite != null:
		sprite.frame = 1
		sprite.scale = Vector2(1.16, 0.88)
	await get_tree().create_timer(FRAME_TIMES[0], false).timeout
	if not is_inside_tree():
		return

	# Frame 2: estallido + particulas de ceramica + brotan las monedas
	if sprite != null:
		sprite.frame = 2
		sprite.scale = Vector2(1.08, 1.08)
	if shard_fx != null:
		shard_fx.restart()
	_spawn_coins()
	await get_tree().create_timer(FRAME_TIMES[1], false).timeout
	if not is_inside_tree():
		return

	# Frame 3: fragmentos volando hacia afuera
	if sprite != null:
		sprite.frame = 3
		sprite.scale = Vector2.ONE
	await get_tree().create_timer(FRAME_TIMES[2], false).timeout
	if not is_inside_tree():
		return

	# Frame 4: restos cayendo al suelo
	if sprite != null:
		sprite.frame = 4
	await get_tree().create_timer(FRAME_TIMES[3], false).timeout
	if not is_inside_tree():
		return

	# Frame 5: pedazos de barro reposando en el suelo
	z_index = -1
	if sprite != null:
		sprite.frame = 5


func _spawn_coins() -> void:
	if coin_count <= 0:
		return
	var host := get_parent()
	if host == null:
		return
	var base_angle := randf() * TAU
	for i in coin_count:
		var angle := base_angle + (TAU / float(maxi(coin_count, 1))) * float(i) + randf_range(-0.35, 0.35)
		var dist := randf_range(16.0, 28.0) if coin_count > 1 else randf_range(6.0, 14.0)
		var target := _pick_safe_landing(global_position + Vector2.from_angle(angle) * dist)
		if room != null:
			room.spawn_coin(global_position, target, true)
		else:
			var coin: CoinDrop = COIN_SCENE.instantiate()
			host.add_child(coin)
			coin.launch_from(global_position, target)


func _pick_safe_landing(desired: Vector2) -> Vector2:
	if room == null:
		return desired
	if _is_safe_coin_pos(desired):
		return desired
	for step in 8:
		var ang := float(step) * (TAU / 8.0)
		var cand := global_position + Vector2.from_angle(ang) * 18.0
		if _is_safe_coin_pos(cand):
			return cand
	return global_position


func _is_safe_coin_pos(pos: Vector2) -> bool:
	var c := room.pos_to_cell(pos)
	if c.x <= 0 or c.y <= 0 or c.x >= Room.COLS - 1 or c.y >= Room.ROWS - 1:
		return false
	return room.is_cell_walkable(c)
