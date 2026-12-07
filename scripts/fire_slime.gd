class_name FireSlime
extends Enemy
## Blob de lava (sin ojos): deambula y, si ve al jugador, se acerca para atacar.
## Hoja fire_slime.png: 12 columnas x 2 filas de 128x128. Fila 0 = idle, fila 1 = muerte.

const SPEED := 68.0
const SIGHT := 240.0
const SEPARATION_RADIUS := 40.0
const SEPARATION_WEIGHT := 1.45
const COLUMNS := 12
const IDLE_FPS := 6.0
const MOVE_FPS := 10.0
const DEATH_FPS := 12.0

var wander_dir := Vector2.ZERO
var wander_time := 0.0
var anim_time := 0.0

@onready var sheet_sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	immune_to_lava = true
	super._ready()


func _ai(delta: float) -> void:
	var sep := _separation_force() * SEPARATION_WEIGHT
	var chasing := player != null and player.state != Player.State.DEAD and player.state != Player.State.LOCKED \
			and global_position.distance_to(player.global_position) < SIGHT
	if chasing:
		var to_player := (player.global_position - global_position).normalized()
		var steer := to_player + sep
		velocity = (steer.normalized() if steer.length_squared() > 0.001 else to_player) * SPEED
	else:
		wander_time -= delta
		if wander_time <= 0.0:
			wander_time = randf_range(0.8, 1.8)
			wander_dir = Vector2.from_angle(randf() * TAU) if randf() > 0.35 else Vector2.ZERO
		var steer := wander_dir + sep
		if steer.length_squared() > 0.01:
			velocity = steer.normalized() * (SPEED * 0.5)
		else:
			velocity = Vector2.ZERO
	anim_time += delta * (MOVE_FPS if velocity != Vector2.ZERO else IDLE_FPS)
	sheet_sprite.frame = int(anim_time) % COLUMNS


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


func _death_animation() -> void:
	for i in COLUMNS:
		sheet_sprite.frame = COLUMNS + i      # fila 1 de la hoja
		await get_tree().create_timer(1.0 / DEATH_FPS).timeout
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 0.0, 0.4)
	await tw.finished
