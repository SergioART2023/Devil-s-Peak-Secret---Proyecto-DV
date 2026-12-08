class_name FireBarrier
extends StaticBody2D
## Barrera temporal de fuego que sella el paso entre la Mesa de Mejoras y la arena
## durante el combate contra los Sabuesos de Lava; se apaga al derrotarlos.

const FIRE_PARTICLES_SCENE := preload("res://scenes/objects/fire_particles.tscn")

var _clock := 0.0
var _intensity := 0.0
var _extinguishing := false
var _emitters: Array[CPUParticles2D] = []
var _light: PointLight2D = null
var _shape: CollisionShape2D = null


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	z_index = 5

	_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(28.0, 96.0)
	_shape.shape = rect
	add_child(_shape)

	for oy in [-30.0, 0.0, 30.0]:
		var fx := FIRE_PARTICLES_SCENE.instantiate() as CPUParticles2D
		if fx != null:
			fx.position = Vector2(0.0, oy)
			fx.amount = 14
			fx.emission_rect_extents = Vector2(10.0, 12.0)
			fx.scale_amount_max = 3.2
			fx.emitting = true
			add_child(fx)
			_emitters.append(fx)

	_light = PointLight2D.new()
	_light.color = Color(1.0, 0.45, 0.12, 1.0)
	_light.energy = 0.0
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 160
	tex.height = 160
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	_light.texture = tex
	_light.texture_scale = 2.1
	add_child(_light)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "_intensity", 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_light, "energy", 1.85, 0.24)


func extinguish() -> void:
	if _extinguishing:
		return
	_extinguishing = true
	if _shape != null:
		_shape.set_deferred("disabled", true)
	for fx in _emitters:
		if is_instance_valid(fx):
			fx.emitting = false
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "_intensity", 0.0, 0.36).set_trans(Tween.TRANS_SINE)
	if _light != null:
		tw.tween_property(_light, "energy", 0.0, 0.36)
	tw.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	_clock += delta
	if _light != null and not _extinguishing and _intensity > 0.9:
		_light.energy = 1.75 + sin(_clock * 14.0) * 0.22
	queue_redraw()


func _draw() -> void:
	if _intensity <= 0.01:
		return
	var a := _intensity
	var half_h := 48.0
	# Resplandor de calor base
	draw_rect(Rect2(-15.0, -half_h, 30.0, 96.0), Color(0.95, 0.24, 0.04, 0.38 * a))
	# Lenguas de fuego animadas apiladas a lo largo del arco
	for i in 7:
		var y_base := -40.0 + float(i) * 13.5
		var sway := sin(_clock * 11.0 + float(i) * 1.4) * 3.5
		var h_out := 17.0 + sin(_clock * 15.0 + float(i) * 2.1) * 3.5
		var pts_outer := PackedVector2Array([
			Vector2(-11.0, y_base + 7.0),
			Vector2(11.0, y_base + 7.0),
			Vector2(sway + 5.0, y_base - h_out * 0.45),
			Vector2(sway, y_base - h_out),
			Vector2(sway - 5.0, y_base - h_out * 0.45),
		])
		draw_colored_polygon(pts_outer, Color(1.0, 0.42, 0.06, 0.85 * a))

		var pts_inner := PackedVector2Array([
			Vector2(-6.0, y_base + 5.0),
			Vector2(6.0, y_base + 5.0),
			Vector2(sway * 0.6, y_base - h_out * 0.72),
		])
		draw_colored_polygon(pts_inner, Color(1.0, 0.86, 0.32, 0.92 * a))
	# Nucleo incandescente vertical
	draw_rect(Rect2(-3.0, -half_h + 4.0, 6.0, 88.0), Color(1.0, 0.94, 0.62, 0.55 * a))
