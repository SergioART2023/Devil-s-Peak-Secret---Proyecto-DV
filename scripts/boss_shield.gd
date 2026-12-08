class_name BossShield
extends StaticBody2D
## Barrera de obsidiana de la Fase 1 de Ignis-Kael: bloquea las flechas del jugador
## hasta que se activen las Runas de Sello, momento en que se hunde y abre campo de tiro.

var raised := true

@onready var sprite: Sprite2D = $Sprite2D
@onready var shape: CollisionShape2D = $CollisionShape2D
@onready var glow: PointLight2D = get_node_or_null("ShieldLight")


func _ready() -> void:
	_apply(false)


func set_raised(value: bool, animate: bool = true) -> void:
	raised = value
	if is_node_ready():
		_apply(animate)


func _apply(animate: bool) -> void:
	if shape != null:
		shape.set_deferred("disabled", not raised)
	if glow != null:
		glow.visible = raised
	if sprite != null:
		sprite.frame = 0 if raised else 1
		z_index = 0 if raised else -1
		if animate:
			var tw := create_tween()
			sprite.scale = Vector2(1.18, 0.72) if raised else Vector2(0.85, 1.15)
			tw.tween_property(sprite, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK)
