class_name RuneTotem
extends StaticBody2D
## Totem volcanico interactivo: al pulsar E cerca se enciende/apaga junto con sus totems vinculados.

signal interacted(totem: RuneTotem)

@export var is_lit := false
@export var linked_totems: Array[NodePath] = []

var locked := false
var _player_near := false

@onready var sprite: Sprite2D = $Sprite2D
@onready var interact_area: Area2D = $InteractArea
@onready var prompt_label: Label = $PromptLabel
@onready var light: PointLight2D = get_node_or_null("TotemLight")
@onready var fire_fx: CPUParticles2D = get_node_or_null("FireParticles")


func _ready() -> void:
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)
	if prompt_label != null:
		prompt_label.visible = false
	_apply_visual()


func _physics_process(_delta: float) -> void:
	if locked:
		if prompt_label != null and prompt_label.visible:
			prompt_label.visible = false
		return
	if _player_near and Input.is_action_just_pressed("grab"):
		interacted.emit(self)


func set_lit(value: bool, pulse: bool = false) -> void:
	is_lit = value
	if is_node_ready():
		_apply_visual()
		if pulse and sprite != null:
			var tw := create_tween()
			tw.tween_property(sprite, "scale", Vector2(1.16, 1.16), 0.08).set_trans(Tween.TRANS_BACK)
			tw.tween_property(sprite, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_SINE)


func _apply_visual() -> void:
	if sprite != null:
		sprite.frame = 1 if is_lit else 0
	if light != null:
		light.visible = is_lit
	if fire_fx != null:
		fire_fx.emitting = is_lit


func _on_body_entered(body: Node) -> void:
	if body is Player:
		_player_near = true
		if prompt_label != null and not locked:
			prompt_label.visible = true


func _on_body_exited(body: Node) -> void:
	if body is Player:
		_player_near = false
		if prompt_label != null:
			prompt_label.visible = false
