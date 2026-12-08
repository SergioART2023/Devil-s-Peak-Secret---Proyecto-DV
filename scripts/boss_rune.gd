class_name BossRune
extends StaticBody2D
## Obelisco de runa de sello en la arena del jefe: cuando brilla en dorado (estado 1),
## golpearlo con espada, flecha o E lo activa (estado 2) para derribar los escudos del jefe.

signal activated(rune: BossRune)

# 0 = apagada, 1 = objetivo activo (golpeame!), 2 = activada/cargada
var rune_state := 0
var _player_near := false
var _hit_cd := 0.0
var _clock := 0.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var interact_area: Area2D = $InteractArea
@onready var prompt_label: Label = $PromptLabel
@onready var light: PointLight2D = get_node_or_null("RuneLight")
@onready var burst_fx: CPUParticles2D = get_node_or_null("BurstParticles")


func _ready() -> void:
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)
	if prompt_label != null:
		prompt_label.visible = false
	_apply_visual()


func _physics_process(delta: float) -> void:
	_clock += delta
	if _hit_cd > 0.0:
		_hit_cd = maxf(_hit_cd - delta, 0.0)
	if prompt_label != null:
		prompt_label.visible = _player_near and rune_state == 1
	if rune_state == 1 and _player_near and Input.is_action_just_pressed("grab"):
		hit()
	if light != null and rune_state == 1:
		light.energy = 1.25 + sin(_clock * 8.0) * 0.35


func set_rune_state(value: int, pulse: bool = false) -> void:
	rune_state = value
	if is_node_ready():
		_apply_visual()
		if pulse and sprite != null:
			var tw := create_tween()
			tw.tween_property(sprite, "scale", Vector2(1.24, 1.24), 0.08).set_trans(Tween.TRANS_BACK)
			tw.tween_property(sprite, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_SINE)
		if pulse and burst_fx != null and rune_state == 2:
			burst_fx.restart()


func hit() -> void:
	if rune_state != 1 or _hit_cd > 0.0:
		return
	_hit_cd = 0.25
	set_rune_state(2, true)
	activated.emit(self)


func _apply_visual() -> void:
	if sprite != null:
		sprite.frame = clampi(rune_state, 0, 2)
	if light != null:
		light.visible = rune_state > 0
		light.color = Color(1.0, 0.65, 0.16, 1.0) if rune_state == 1 else Color(0.42, 0.90, 1.0, 1.0)
		light.energy = 1.35
	if prompt_label != null and rune_state != 1:
		prompt_label.visible = false


func _on_body_entered(body: Node) -> void:
	if body is Player:
		_player_near = true


func _on_body_exited(body: Node) -> void:
	if body is Player:
		_player_near = false
		if prompt_label != null:
			prompt_label.visible = false
