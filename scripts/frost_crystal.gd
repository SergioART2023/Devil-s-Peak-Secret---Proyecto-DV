class_name FrostCrystal
extends StaticBody2D
## Cristal de escarcha interactivo: se activa golpeandolo con espada o flecha
## siguiendo el orden numerico (I -> II -> III -> IV) para desbloquear la Mesa de Mejoras.

signal struck(crystal: FrostCrystal)

const ROMAN: Array[String] = ["", "I", "II", "III", "IV", "V"]

@export var order_index := 1
@export var is_condenser := false

var active := false
var locked := false
var _hit_cd := 0.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var order_label: Label = $OrderLabel
@onready var light: PointLight2D = get_node_or_null("CrystalLight")
@onready var burst_fx: CPUParticles2D = get_node_or_null("FrostBurst")


func _ready() -> void:
	if order_label != null:
		if is_condenser:
			order_label.visible = false
		else:
			order_label.text = ROMAN[order_index] if order_index >= 0 and order_index < ROMAN.size() else str(order_index)
	_apply_visual()


func _physics_process(delta: float) -> void:
	if _hit_cd > 0.0:
		_hit_cd = maxf(_hit_cd - delta, 0.0)


func hit() -> void:
	if is_condenser or locked or _hit_cd > 0.0:
		return
	_hit_cd = 0.22
	struck.emit(self)


func set_active(value: bool, pulse: bool = false) -> void:
	active = value
	if is_node_ready():
		_apply_visual()
		if pulse:
			if sprite != null:
				var tw := create_tween()
				tw.tween_property(sprite, "scale", Vector2(1.22, 1.22), 0.08).set_trans(Tween.TRANS_BACK)
				tw.tween_property(sprite, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE)
			if burst_fx != null and active:
				burst_fx.restart()


func flash_error() -> void:
	if sprite == null:
		return
	var orig_x := sprite.position.x
	var tw := create_tween()
	sprite.modulate = Color(1.0, 0.42, 0.32, 1.0)
	tw.tween_property(sprite, "position:x", orig_x - 3.5, 0.04)
	tw.tween_property(sprite, "position:x", orig_x + 3.5, 0.04)
	tw.tween_property(sprite, "position:x", orig_x - 2.0, 0.04)
	tw.tween_property(sprite, "position:x", orig_x, 0.04)
	tw.parallel().tween_property(sprite, "modulate", Color.WHITE, 0.22)


func _apply_visual() -> void:
	if sprite != null:
		sprite.frame = 1 if active else 0
	if light != null:
		light.visible = active
	if order_label != null:
		order_label.add_theme_color_override("font_color",
				Color(0.55, 0.96, 1.0, 1.0) if active else Color(0.76, 0.84, 0.94, 0.92))
