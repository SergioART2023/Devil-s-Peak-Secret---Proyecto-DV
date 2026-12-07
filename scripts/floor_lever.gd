class_name FloorLever
extends StaticBody2D
## Palanca de suelo interactiva: al pulsar E cerca, alterna compuertas vinculadas.

signal toggled(is_on: bool)

@export var is_on := false

var _player_near := false

@onready var sprite: Sprite2D = $Sprite2D
@onready var interact_area: Area2D = $InteractArea
@onready var prompt_label: Label = $PromptLabel
@onready var light: PointLight2D = get_node_or_null("LeverLight")


func _ready() -> void:
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)
	if prompt_label != null:
		prompt_label.visible = false
	_apply_visual()


func _physics_process(_delta: float) -> void:
	if _player_near and Input.is_action_just_pressed("grab"):
		flip()


func flip() -> void:
	is_on = not is_on
	_apply_visual()
	toggled.emit(is_on)


func set_state(value: bool) -> void:
	is_on = value
	_apply_visual()


func _apply_visual() -> void:
	if sprite != null:
		sprite.frame = 1 if is_on else 0
	if light != null:
		light.color = Color(0.35, 0.85, 1.0, 1.0) if is_on else Color(1.0, 0.68, 0.25, 1.0)


func _on_body_entered(body: Node) -> void:
	if body is Player:
		_player_near = true
		if prompt_label != null:
			prompt_label.visible = true


func _on_body_exited(body: Node) -> void:
	if body is Player:
		_player_near = false
		if prompt_label != null:
			prompt_label.visible = false
