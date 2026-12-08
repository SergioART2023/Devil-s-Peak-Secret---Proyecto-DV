class_name UpgradeBench
extends StaticBody2D
## Mesa de Mejoras de la Forja de Hielo: permanece sellada hasta resolver el puzle
## de cristales; una vez desbloqueada permite abrir la interfaz de mejoras con E.

signal interacted(bench: UpgradeBench)

var unlocked := false
var _player_near := false

@onready var sprite: Sprite2D = $Sprite2D
@onready var interact_area: Area2D = $InteractArea
@onready var prompt_label: Label = $PromptLabel
@onready var light: PointLight2D = get_node_or_null("ForgeLight")
@onready var motes: CPUParticles2D = get_node_or_null("FrostMotes")


func _ready() -> void:
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)
	if prompt_label != null:
		prompt_label.visible = false
	_apply_visual()


func _physics_process(_delta: float) -> void:
	if not _player_near:
		return
	if prompt_label != null:
		prompt_label.visible = true
		prompt_label.text = "[E] Mesa de Mejoras" if unlocked else "Sellada (Rayo de Escarcha)"
	if Input.is_action_just_pressed("grab"):
		if unlocked:
			interacted.emit(self)
		else:
			Game.show_message("La mesa está sellada. Guía el rayo por ambos cristales hasta la mesa.", 3.0)


func set_unlocked(value: bool, pulse: bool = false) -> void:
	unlocked = value
	if is_node_ready():
		_apply_visual()
		if pulse and sprite != null:
			var tw := create_tween()
			tw.tween_property(sprite, "scale", Vector2(1.18, 1.18), 0.12).set_trans(Tween.TRANS_BACK)
			tw.tween_property(sprite, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_SINE)


func _apply_visual() -> void:
	if sprite != null:
		sprite.frame = 1 if unlocked else 0
	if light != null:
		light.visible = unlocked
	if motes != null:
		motes.emitting = unlocked


func _on_body_entered(body: Node) -> void:
	if body is Player:
		_player_near = true


func _on_body_exited(body: Node) -> void:
	if body is Player:
		_player_near = false
		if prompt_label != null:
			prompt_label.visible = false
