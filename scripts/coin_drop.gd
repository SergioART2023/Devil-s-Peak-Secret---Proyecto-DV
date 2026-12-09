class_name CoinDrop
extends Area2D
## Moneda dorada brillante que brota de jarrones rotos, rebota en el suelo y brilla hasta ser recogida.

signal collected(coin: CoinDrop)

const SPIN_FPS := 10.0
const MAGNET_RADIUS := 36.0
const MAGNET_SPEED := 230.0
const COLLECT_DIST := 14.0

@export var value := 1

var _collected := false
var _pickup_ready := false
var _landed := false
var _hop_height := 0.0
var _clock := 0.0
var _spin_offset := 0.0
var _player: Player = null

@onready var sprite: Sprite2D = $Sprite2D
@onready var sparkles: CPUParticles2D = get_node_or_null("Sparkles")
@onready var glow: PointLight2D = get_node_or_null("GlowLight")


func _ready() -> void:
	_spin_offset = randf() * 6.0
	body_entered.connect(_on_body_entered)
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		_player = players[0] as Player


## Lanza la moneda desde el jarron en un arco parabolico con doble rebote.
func launch_from(origin: Vector2, landing: Vector2) -> void:
	global_position = origin
	_pickup_ready = false
	_landed = false
	_hop_height = 2.0

	var move_tw := create_tween()
	move_tw.tween_property(self, "global_position", landing, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var hop_tw := create_tween()
	hop_tw.tween_property(self, "_hop_height", 22.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop_tw.tween_property(self, "_hop_height", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	hop_tw.tween_property(self, "_hop_height", 8.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop_tw.tween_property(self, "_hop_height", 0.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	hop_tw.finished.connect(func() -> void:
		_landed = true
		_hop_height = 0.0
	)

	get_tree().create_timer(0.28, false).timeout.connect(func() -> void:
		if is_inside_tree() and not _collected:
			_pickup_ready = true
	)


## Coloca la moneda ya en el suelo brillando (por ejemplo al restaurar estado de sala).
func place_resting(pos: Vector2) -> void:
	global_position = pos
	_pickup_ready = true
	_landed = true
	_hop_height = 0.0


func _process(delta: float) -> void:
	if _collected:
		return
	_clock += delta
	if sprite != null:
		sprite.frame = int((_clock * SPIN_FPS) + _spin_offset) % 6
		var bob := sin(_clock * 5.0 + _spin_offset) * 2.2 if _landed else 0.0
		sprite.position.y = -_hop_height - 4.0 + bob
	if glow != null:
		glow.energy = 0.48 + sin(_clock * 6.5 + _spin_offset) * 0.16
	queue_redraw()

	if _pickup_ready:
		if _player == null or not is_instance_valid(_player):
			var players := get_tree().get_nodes_in_group("player")
			if not players.is_empty():
				_player = players[0] as Player
		if _player != null and is_instance_valid(_player) \
				and _player.state != Player.State.DEAD and _player.state != Player.State.LOCKED:
			var dist := global_position.distance_to(_player.global_position)
			if dist < COLLECT_DIST:
				_collect()
			elif dist < MAGNET_RADIUS:
				var dir := (_player.global_position - global_position).normalized()
				global_position += dir * MAGNET_SPEED * delta


func _draw() -> void:
	if _collected:
		return
	var s := clampf(1.0 - _hop_height / 36.0, 0.45, 1.0)
	draw_set_transform(Vector2(0.0, 3.0), 0.0, Vector2(s, s * 0.5))
	draw_circle(Vector2.ZERO, 6.5, Color(0.08, 0.04, 0.03, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _on_body_entered(body: Node) -> void:
	if _collected or not _pickup_ready:
		return
	if body is Player:
		var p := body as Player
		if p.state != Player.State.DEAD and p.state != Player.State.LOCKED:
			_collect()


func _collect() -> void:
	if _collected:
		return
	_collected = true
	Game.play_sound(preload("res://assets/audio/coinpickup.mp3"))
	set_deferred("monitoring", false)
	if sparkles != null:
		sparkles.emitting = false
	if glow != null:
		glow.visible = false
	Game.add_coins(value)
	collected.emit(self)
	_spawn_floating_text()
	if sprite != null:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(sprite, "scale", Vector2(1.75, 1.75), 0.14).set_trans(Tween.TRANS_BACK)
		tw.tween_property(sprite, "position:y", sprite.position.y - 10.0, 0.14)
		tw.tween_property(sprite, "modulate:a", 0.0, 0.14)
		await tw.finished
	queue_free()


func _spawn_floating_text() -> void:
	var host := get_parent()
	if host == null:
		return
	var lbl := Label.new()
	lbl.text = "+%d" % value
	lbl.z_index = 20
	lbl.position = position + Vector2(-10.0, -18.0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.36, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	host.add_child(lbl)
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 18.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.45).set_delay(0.12)
	tw.chain().tween_callback(lbl.queue_free)
