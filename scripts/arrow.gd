class_name Arrow
extends Area2D
## Flecha del jugador: dana enemigos, activa interruptores y se detiene en paredes y bloques.

const SPEED := 440.0

var direction := Vector2.RIGHT
var life := 2.4
var _hit := false


func _ready() -> void:
	direction = direction.normalized()
	rotation = direction.angle()
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func _physics_process(delta: float) -> void:
	position += direction * SPEED * delta
	life -= delta
	if life <= 0.0:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if _hit:
		return
	if body is Enemy:
		_hit = true
		body.take_damage(1, global_position - direction * 8.0)
		queue_free()
	elif body is BreakableJar:
		_hit = true
		body.shatter()
		queue_free()
	elif body is StaticBody2D:
		_hit = true
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _hit:
		return
	if area is ArrowSwitch:
		_hit = true
		area.activate()
		queue_free()
	elif area.get_parent() is Enemy:
		var enemy := area.get_parent() as Enemy
		if not enemy.dead:
			_hit = true
			enemy.take_damage(1, global_position - direction * 8.0)
			queue_free()
	elif area.get_parent() is BreakableJar:
		var jar := area.get_parent() as BreakableJar
		if not jar.broken:
			_hit = true
			jar.shatter()
			queue_free()
