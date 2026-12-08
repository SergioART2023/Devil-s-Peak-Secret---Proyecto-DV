class_name Arrow
extends Area2D
## Flecha del jugador: dana enemigos, activa interruptores y cristales, rompe jarrones
## y, si el arco tiene mejora de hielo, detona en una explosion de escarcha en area.

const SPEED := 440.0
const FROST_BLAST_RADIUS := 72.0

var direction := Vector2.RIGHT
var life := 2.4
var is_frost := false
var _hit := false


class FrostRingFx extends Node2D:
	var radius := 8.0
	var max_radius := 72.0
	var alpha := 1.0

	func _ready() -> void:
		z_index = 14
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "radius", max_radius, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "alpha", 0.0, 0.32).set_trans(Tween.TRANS_SINE)
		tw.chain().tween_callback(queue_free)

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius * 0.82, Color(0.45, 0.88, 1.0, alpha * 0.28))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(0.86, 0.98, 1.0, alpha * 0.95), 4.0)
		draw_arc(Vector2.ZERO, radius * 0.62, 0.0, TAU, 24, Color(0.42, 0.86, 1.0, alpha * 0.72), 2.5)


func _ready() -> void:
	direction = direction.normalized()
	rotation = direction.angle()
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	if is_frost:
		_setup_frost_visuals()


func _setup_frost_visuals() -> void:
	var spr := get_node_or_null("Sprite2D") as Sprite2D
	if spr != null:
		spr.modulate = Color(0.56, 0.95, 1.0, 1.0)
	var trail := CPUParticles2D.new()
	trail.amount = 10
	trail.lifetime = 0.25
	trail.direction = Vector2(-1.0, 0.0)
	trail.spread = 35.0
	trail.gravity = Vector2.ZERO
	trail.initial_velocity_min = 12.0
	trail.initial_velocity_max = 35.0
	trail.scale_amount_min = 1.6
	trail.scale_amount_max = 3.0
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.92, 0.99, 1.0, 1.0), Color(0.38, 0.88, 1.0, 0.85), Color(0.2, 0.65, 1.0, 0.0)])
	trail.color_ramp = grad
	add_child(trail)


func _physics_process(delta: float) -> void:
	position += direction * SPEED * delta
	life -= delta
	if life <= 0.0:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if _hit:
		return
	if body is Enemy:
		_hit = true
		body.take_damage(1, global_position - direction * 8.0)
		if is_frost:
			_explode_frost()
		queue_free()
	elif body is BreakableJar:
		_hit = true
		body.shatter()
		if is_frost:
			_explode_frost()
		queue_free()
	elif body is FrostCrystal:
		if body.is_condenser:
			return
		_hit = true
		body.hit()
		if is_frost:
			_explode_frost()
		queue_free()
	elif body is FrostMirror:
		_hit = true
		body.toggle()
		if is_frost:
			_explode_frost()
		queue_free()
	elif body is BossRune:
		_hit = true
		body.hit()
		if is_frost:
			_explode_frost()
		queue_free()
	elif body is StaticBody2D:
		_hit = true
		if is_frost:
			_explode_frost()
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _hit:
		return
	if area is ArrowSwitch:
		_hit = true
		area.activate()
		if is_frost:
			_explode_frost()
		queue_free()
	elif area.get_parent() is Enemy:
		var enemy := area.get_parent() as Enemy
		if not enemy.dead:
			_hit = true
			enemy.take_damage(1, global_position - direction * 8.0)
			if is_frost:
				_explode_frost()
			queue_free()
	elif area.get_parent() is BreakableJar:
		var jar := area.get_parent() as BreakableJar
		if not jar.broken:
			_hit = true
			jar.shatter()
			if is_frost:
				_explode_frost()
			queue_free()
	elif area.get_parent() is FrostCrystal:
		var crystal := area.get_parent() as FrostCrystal
		if crystal.is_condenser:
			return
		_hit = true
		crystal.hit()
		if is_frost:
			_explode_frost()
		queue_free()
	elif area.get_parent() is FrostMirror:
		var mirror := area.get_parent() as FrostMirror
		_hit = true
		mirror.toggle()
		if is_frost:
			_explode_frost()
		queue_free()
	elif area.get_parent() is BossRune:
		var rune := area.get_parent() as BossRune
		_hit = true
		rune.hit()
		if is_frost:
			_explode_frost()
		queue_free()


func _explode_frost() -> void:
	var host := get_parent()
	if host == null:
		return
	var blast_pos := global_position

	# Onda expansiva de escarcha
	var ring := FrostRingFx.new()
	ring.global_position = blast_pos
	ring.max_radius = FROST_BLAST_RADIUS
	host.add_child(ring)

	# Estallido de cristales de hielo
	var fx := CPUParticles2D.new()
	fx.global_position = blast_pos
	fx.z_index = 15
	fx.one_shot = true
	fx.explosiveness = 0.94
	fx.amount = 22
	fx.lifetime = 0.44
	fx.spread = 180.0
	fx.gravity = Vector2(0.0, 40.0)
	fx.initial_velocity_min = 55.0
	fx.initial_velocity_max = 155.0
	fx.scale_amount_min = 2.2
	fx.scale_amount_max = 4.4
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.96, 1.0, 1.0, 1.0), Color(0.45, 0.90, 1.0, 0.95), Color(0.18, 0.56, 0.98, 0.0)])
	fx.color_ramp = grad
	host.add_child(fx)
	fx.emitting = true

	# Destello luminoso de escarcha
	var light := PointLight2D.new()
	light.global_position = blast_pos
	light.color = Color(0.48, 0.90, 1.0, 1.0)
	light.energy = 2.2
	var lgrad := Gradient.new()
	lgrad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ltex := GradientTexture2D.new()
	ltex.gradient = lgrad
	ltex.width = 128
	ltex.height = 128
	ltex.fill = GradientTexture2D.FILL_RADIAL
	ltex.fill_from = Vector2(0.5, 0.5)
	ltex.fill_to = Vector2(0.5, 0.0)
	light.texture = ltex
	light.texture_scale = 1.6
	host.add_child(light)
	var ltw := light.create_tween()
	ltw.tween_property(light, "energy", 0.0, 0.34)
	ltw.tween_callback(light.queue_free)

	get_tree().create_timer(0.55, false).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)

	# Dano y congelacion en area a todos los enemigos en el radio
	for node in get_tree().get_nodes_in_group("enemy"):
		var e := node as Enemy
		if e != null and is_instance_valid(e) and not e.dead:
			if e.global_position.distance_to(blast_pos) <= FROST_BLAST_RADIUS:
				e.apply_chill(2.8)
				e.take_damage(1, blast_pos, 0.6)
	for node in get_tree().get_nodes_in_group("jar"):
		var j := node as BreakableJar
		if j != null and is_instance_valid(j) and not j.broken:
			if j.global_position.distance_to(blast_pos) <= FROST_BLAST_RADIUS * 0.75:
				j.shatter()
