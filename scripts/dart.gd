class_name Dart
extends Area2D
## Dardo de cerbatana lanzado por los enemigos tiki.

const SPEED := 190.0

var direction := Vector2.LEFT
var life := 3.0
var _hit := false


func _ready() -> void:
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
	if body is Player:
		_hit = true
		body.take_damage(1, global_position - direction * 8.0)
		queue_free()
	elif body is StaticBody2D:
		_hit = true
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _hit:
		return
	if area.name == "Hurtbox" and area.get_parent() is Player:
		var p := area.get_parent() as Player
		_hit = true
		p.take_damage(1, global_position - direction * 8.0)
		queue_free()
