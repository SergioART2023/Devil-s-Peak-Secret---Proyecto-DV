class_name BossSpawnGate
extends Node2D
## Puerta lateral de aparicion de enemigos en la Fase 2 del jefe final.
## Se ilumina con aviso naranja, abre sus compuertas metalicas para dejar salir
## un enemigo hacia la arena y vuelve a cerrarse.

@export var exit_dir: Vector2 = Vector2.RIGHT
@export var spawn_dist: float = 34.0
@export var walkout_dist: float = 98.0

var is_open: bool = false
var _light_tween: Tween = null

@onready var sprite: AnimatedSprite2D = $Sprite2D
@onready var light: PointLight2D = get_node_or_null("GateLight")
@onready var warn_fx: CPUParticles2D = get_node_or_null("WarnParticles")


func _ready() -> void:
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"open"):
		sprite.sprite_frames.set_animation_loop(&"open", false)
		sprite.stop()
		sprite.animation = &"open"
		sprite.frame = 0
	if light != null:
		light.energy = 0.0
	if warn_fx != null:
		warn_fx.emitting = false


func get_spawn_pos() -> Vector2:
	return global_position + exit_dir.normalized() * spawn_dist


func get_walkout_pos() -> Vector2:
	return global_position + exit_dir.normalized() * walkout_dist


func open_gate() -> void:
	is_open = true
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"open"):
		sprite.speed_scale = 2.6
		sprite.play(&"open")
	if light != null:
		if _light_tween != null:
			_light_tween.kill()
		_light_tween = create_tween()
		_light_tween.tween_property(light, "energy", 2.1, 0.35).set_trans(Tween.TRANS_SINE)
	if warn_fx != null:
		warn_fx.restart()


func close_gate(animate: bool = true) -> void:
	is_open = false
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"open"):
		if animate:
			sprite.speed_scale = 2.4
			sprite.play_backwards(&"open")
		else:
			sprite.stop()
			sprite.animation = &"open"
			sprite.frame = 0
	if light != null:
		if _light_tween != null:
			_light_tween.kill()
		if animate:
			_light_tween = create_tween()
			_light_tween.tween_property(light, "energy", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
		else:
			light.energy = 0.0
	if warn_fx != null:
		warn_fx.emitting = false
