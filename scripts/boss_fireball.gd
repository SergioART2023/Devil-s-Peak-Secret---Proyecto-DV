class_name BossFireball
extends Area2D
## Bola de magma lanzada por Ignis-Kael: atraviesa sus propios escudos,
## dana a Jacobo al impacto (esquivable con dash L) y se destruye en muros exteriores.

var direction := Vector2.DOWN
var speed := 195.0
var damage := 1
var life := 4.5
var _hit := false
var _clock := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 3   # capa 1 (muros) + capa 2 (Player / Hurtbox)
	z_index = 10
	direction = direction.normalized()

	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 8.0
	shape.shape = circ
	add_child(shape)

	var fx := CPUParticles2D.new()
	fx.amount = 8
	fx.lifetime = 0.25
	fx.direction = -direction
	fx.spread = 35.0
	fx.gravity = Vector2(0, 0)
	fx.initial_velocity_min = 12.0
	fx.initial_velocity_max = 32.0
	fx.scale_amount_min = 1.8
	fx.scale_amount_max = 3.4
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.94, 0.55, 1.0), Color(1.0, 0.42, 0.08, 0.9), Color(0.55, 0.10, 0.04, 0.0)])
	fx.color_ramp = grad
	add_child(fx)

	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func _physics_process(delta: float) -> void:
	_clock += delta
	position += direction * speed * delta
	life -= delta
	queue_redraw()
	if life <= 0.0:
		queue_free()


func _draw() -> void:
	var pulse := 1.0 + sin(_clock * 18.0) * 0.14
	draw_circle(Vector2.ZERO, 10.5 * pulse, Color(0.95, 0.28, 0.06, 0.42))
	draw_circle(Vector2.ZERO, 7.2 * pulse, Color(1.0, 0.52, 0.10, 0.95))
	draw_circle(Vector2.ZERO, 4.0 * pulse, Color(1.0, 0.94, 0.62, 1.0))


func _on_body_entered(body: Node) -> void:
	if _hit:
		return
	if body is Player:
		var p := body as Player
		if p.state == Player.State.DASH:
			return
		_hit = true
		p.take_damage(damage, global_position)
		queue_free()
	elif body is StaticBody2D and not (body is BossShield) and not (body is BossRune):
		_hit = true
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _hit:
		return
	if area.get_parent() is Player:
		var p := area.get_parent() as Player
		if p.state == Player.State.DASH:
			return
		_hit = true
		p.take_damage(damage, global_position)
		queue_free()
