class_name BossMeteor
extends Node2D
## Meteoro volcanico telegrafiado en el suelo: muestra un circulo de aviso durante 1.50 s,
## cae un proyectil en llamas y detona en un radio de 32 px.

const TELEGRAPH_TIME := 1.50
const BLAST_RADIUS := 32.0

var damage := 1
var _elapsed := 0.0
var _exploded := false
var _fade := 1.0


func _ready() -> void:
	z_index = 9


func _process(delta: float) -> void:
	_elapsed += delta
	if not _exploded and _elapsed >= TELEGRAPH_TIME:
		_detonate()
	elif _exploded:
		_fade = maxf(_fade - delta * 3.2, 0.0)
		if _fade <= 0.0:
			queue_free()
	queue_redraw()


func _detonate() -> void:
	_exploded = true
	var fx := CPUParticles2D.new()
	fx.z_index = 14
	fx.one_shot = true
	fx.explosiveness = 0.95
	fx.amount = 18
	fx.lifetime = 0.42
	fx.spread = 180.0
	fx.gravity = Vector2(0, 60)
	fx.initial_velocity_min = 45.0
	fx.initial_velocity_max = 125.0
	fx.scale_amount_min = 2.2
	fx.scale_amount_max = 4.4
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.96, 0.68, 1.0), Color(1.0, 0.42, 0.08, 0.95), Color(0.45, 0.08, 0.04, 0.0)])
	fx.color_ramp = grad
	add_child(fx)
	fx.emitting = true

	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		var p := players[0] as Player
		if p != null and is_instance_valid(p) and p.state != Player.State.DEAD \
				and p.state != Player.State.LOCKED and p.state != Player.State.DASH:
			if p.global_position.distance_to(global_position) <= BLAST_RADIUS:
				p.take_damage(damage, global_position)


func _draw() -> void:
	if not _exploded:
		var t := clampf(_elapsed / TELEGRAPH_TIME, 0.0, 1.0)
		draw_circle(Vector2.ZERO, BLAST_RADIUS * t, Color(1.0, 0.28, 0.08, 0.20 + 0.28 * t))
		draw_arc(Vector2.ZERO, BLAST_RADIUS, 0.0, TAU, 28, Color(1.0, 0.62, 0.18, 0.92), 2.5)
		# Bola en caida acercandose desde arriba con aceleracion clara
		var fall_y := lerpf(-240.0, 0.0, pow(t, 2.1))
		draw_circle(Vector2(0.0, fall_y), 11.5, Color(1.0, 0.46, 0.10, 0.95))
		draw_circle(Vector2(0.0, fall_y), 6.2, Color(1.0, 0.96, 0.68, 1.0))
	else:
		draw_circle(Vector2.ZERO, BLAST_RADIUS * (1.15 - _fade * 0.2), Color(1.0, 0.58, 0.18, _fade * 0.65))
		draw_arc(Vector2.ZERO, BLAST_RADIUS * (1.35 - _fade * 0.35), 0.0, TAU, 28, Color(1.0, 0.9, 0.48, _fade), 3.5)
