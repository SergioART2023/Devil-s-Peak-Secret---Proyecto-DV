class_name TorchStand
extends StaticBody2D
## Soporte con antorcha encendida: Jacobo la recoge con E y puede devolverla tras resolver el puzle.

signal torch_taken
signal torch_returned

@export var has_torch := true

var _player_near: Player = null

@onready var sprite: Sprite2D = $Sprite2D
@onready var interact_area: Area2D = $InteractArea
@onready var prompt_label: Label = $PromptLabel
@onready var light: PointLight2D = get_node_or_null("StandLight")
@onready var fire_fx: CPUParticles2D = get_node_or_null("FireParticles")


func _ready() -> void:
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)
	if prompt_label != null:
		prompt_label.visible = false
	_apply_visual()


func _physics_process(_delta: float) -> void:
	if _player_near == null or not is_instance_valid(_player_near):
		return
	var can_take := has_torch and not _player_near.has_torch and not _is_room_solved()
	if prompt_label != null:
		prompt_label.visible = can_take
		if can_take:
			prompt_label.text = "[E] Antorcha"
	if can_take and Input.is_action_just_pressed("grab"):
		set_has_torch(false)
		_player_near.set_torch(true)
		torch_taken.emit()
		Game.show_message("¡Tomaste la antorcha! Enciende los 5 tótems con E.")


func set_has_torch(value: bool) -> void:
	has_torch = value
	if is_node_ready():
		_apply_visual()


func _apply_visual() -> void:
	if sprite != null:
		sprite.frame = 0 if has_torch else 1
	if light != null:
		light.visible = has_torch
	if fire_fx != null:
		fire_fx.emitting = has_torch


func _is_room_solved() -> bool:
	var n: Node = get_parent()
	while n != null:
		if n is Room:
			return n.puzzle_done
		n = n.get_parent()
	return false


func _on_body_entered(body: Node) -> void:
	if body is Player:
		_player_near = body as Player
		_player_near.near_torch_stand = true


func _on_body_exited(body: Node) -> void:
	if body == _player_near:
		_player_near.near_torch_stand = false
		_player_near = null
		if prompt_label != null:
			prompt_label.visible = false
