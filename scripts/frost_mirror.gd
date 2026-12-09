class_name FrostMirror
extends StaticBody2D
## Espejo de cristal de escarcha: gira entre '/' (mode 0) y '\' (mode 1)
## al golpearlo con espada, dispararle una flecha o pulsar E cerca.

signal rotated(mirror: FrostMirror)

const MIRROR_ROTATE_SOUND := preload("res://assets/audio/mirror_rotate.wav")

@export_range(0, 1) var mode := 0          # 0 = '/', 1 = '\'
@export_range(0, 1) var solved_mode := 0   # orientacion final cuando la sala ya esta resuelta

var locked := false
var _rot_cd := 0.0
var _player_near := false

@onready var sprite: Sprite2D = $Sprite2D
@onready var interact_area: Area2D = $InteractArea
@onready var prompt_label: Label = $PromptLabel
@onready var mirror_light: PointLight2D = get_node_or_null("MirrorLight")
@onready var glint_fx: CPUParticles2D = get_node_or_null("GlintParticles")


func _ready() -> void:
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)
	if prompt_label != null:
		prompt_label.visible = false
	_apply_visual()


func _physics_process(delta: float) -> void:
	if _rot_cd > 0.0:
		_rot_cd = maxf(_rot_cd - delta, 0.0)
	if prompt_label != null:
		prompt_label.visible = _player_near and not locked
	if not locked and _player_near and Input.is_action_just_pressed("grab"):
		toggle()


func reflect(dir: Vector2i) -> Vector2i:
	if mode == 0:
		return Vector2i(-dir.y, -dir.x)
	return Vector2i(dir.y, dir.x)


func toggle() -> void:
	if locked or _rot_cd > 0.0:
		return
	_rot_cd = 0.20
	set_mode(1 - mode, true)
	Game.play_sound(MIRROR_ROTATE_SOUND, false, -0.5, 0.06, 0.08)
	rotated.emit(self)


func set_mode(value: int, pulse: bool = false) -> void:
	mode = value % 2
	if is_node_ready():
		_apply_visual()
		if pulse:
			if sprite != null:
				var tw := create_tween()
				tw.tween_property(sprite, "scale", Vector2(1.22, 1.22), 0.07).set_trans(Tween.TRANS_BACK)
				tw.tween_property(sprite, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_SINE)
			if glint_fx != null:
				glint_fx.restart()


func set_beam_hit(lit: bool) -> void:
	if mirror_light != null:
		mirror_light.visible = lit


func _apply_visual() -> void:
	if sprite != null:
		sprite.frame = mode


func _on_body_entered(body: Node) -> void:
	if body is Player:
		_player_near = true


func _on_body_exited(body: Node) -> void:
	if body is Player:
		_player_near = false
		if prompt_label != null:
			prompt_label.visible = false
