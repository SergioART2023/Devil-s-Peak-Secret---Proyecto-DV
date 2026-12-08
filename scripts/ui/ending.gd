extends Control
## Pantalla final. Dos variantes segun Game.ending_kind:
##  - "hidden": final alternativo (Jacob no toma la esmeralda). Reproduce assets/video/final_oculto.ogv
##    con opcion de saltar manteniendo ESPACIO y al terminar muestra los creditos del videojuego.
##  - "demo": cierre epico tras derrotar a Ignis-Kael y cruzar la puerta iluminada.

const VIDEO_PATH := "res://assets/video/final_oculto.ogv"

var _can_exit: bool = false
var _prompt_label: Label = null
var _pulse_time: float = 0.0
var _motes: Array[Dictionary] = []
var _cutscene: CutsceneOverlay = null


func _ready() -> void:
	Game.boss_bar_changed.emit(false, "", "", 0, 1, 1)

	var bg := ColorRect.new()
	bg.color = Color(0.028, 0.022, 0.038, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	if Game.ending_kind == "hidden" and ResourceLoader.exists(VIDEO_PATH):
		_cutscene = CutsceneOverlay.new()
		_cutscene.video_path = VIDEO_PATH
		_cutscene.aspect_ratio = 864.0 / 496.0
		_cutscene.cutscene_finished.connect(_on_alt_video_finished)
		add_child(_cutscene)
		return
	_show_credits()


func _on_alt_video_finished() -> void:
	if _cutscene != null and is_instance_valid(_cutscene):
		_cutscene.queue_free()
		_cutscene = null
	_show_credits()


func _show_credits() -> void:
	_pulse_time = 0.0
	if Game.ending_kind == "hidden":
		_build_alt_ending_credits()
		return
	_build_epic_boss_ending()


func _add_ambient_motes(min_x: float, max_x: float, count: int, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for i in range(count):
		var dot := ColorRect.new()
		var sz: float = rng.randf_range(2.0, 4.2)
		dot.size = Vector2(sz, sz)
		dot.position = Vector2(rng.randf_range(min_x, max_x), rng.randf_range(0.0, 512.0))
		dot.color = Color(1.0, rng.randf_range(0.75, 0.94), rng.randf_range(0.35, 0.65), rng.randf_range(0.18, 0.55))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dot)
		_motes.append({
			"node": dot,
			"speed": rng.randf_range(12.0, 26.0),
			"sway": rng.randf_range(6.0, 16.0),
			"phase": rng.randf_range(0.0, TAU),
			"base_x": dot.position.x,
		})


func _build_alt_ending_credits() -> void:
	_add_ambient_motes(120.0, 840.0, 24, 404)

	var root_box := VBoxContainer.new()
	root_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_box.offset_left = 72.0
	root_box.offset_right = -72.0
	root_box.offset_top = 24.0
	root_box.offset_bottom = -20.0
	root_box.alignment = BoxContainer.ALIGNMENT_CENTER
	root_box.add_theme_constant_override("separation", 6)
	add_child(root_box)

	var overline := _make_label(
		"—  FINAL ALTERNATIVO  —",
		13,
		Color(0.95, 0.72, 0.35, 0.88)
	)
	overline.modulate.a = 0.0
	root_box.add_child(overline)

	var title := _make_label(
		"DEVIL'S PEAK SECRET",
		32,
		Color(1.0, 0.86, 0.45, 1.0)
	)
	title.add_theme_color_override("font_shadow_color", Color(0.55, 0.16, 0.04, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.modulate.a = 0.0
	root_box.add_child(title)

	var subtitle := _make_label(
		"Jacobo renunció a la esmeralda y dejó atrás el secreto del volcán.",
		15,
		Color(0.88, 0.86, 0.82, 0.92)
	)
	subtitle.modulate.a = 0.0
	root_box.add_child(subtitle)

	var divider_wrap := CenterContainer.new()
	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(300.0, 2.0)
	divider.color = Color(1.0, 0.78, 0.34, 0.65)
	divider_wrap.add_child(divider)
	divider_wrap.modulate.a = 0.0
	root_box.add_child(divider_wrap)

	var sp1 := Control.new()
	sp1.custom_minimum_size = Vector2(0.0, 8.0)
	root_box.add_child(sp1)

	var sec_devs := _make_credit_block(
		"DESARROLLADO POR",
		"Jonathan Aristizabal Vargas  ·  Sergio Rodriguez Trujillo\nUniversidad del Valle"
	)
	root_box.add_child(sec_devs)

	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0.0, 4.0)
	root_box.add_child(sp2)

	var sec_anim := _make_credit_block(
		"ANIMACIONES Y SPRITES",
		"AutoSprite"
	)
	root_box.add_child(sec_anim)

	var sp3 := Control.new()
	sp3.custom_minimum_size = Vector2(0.0, 4.0)
	root_box.add_child(sp3)

	var sec_world := _make_credit_block(
		"INSPIRACIÓN Y ASSETS DEL MUNDO VOLCÁNICO",
		"Schwarnhild (Itch.io)"
	)
	root_box.add_child(sec_world)

	var sp4 := Control.new()
	sp4.custom_minimum_size = Vector2(0.0, 14.0)
	root_box.add_child(sp4)

	_prompt_label = _make_label(
		"Presiona ENTER para volver al menú",
		15,
		Color(0.95, 0.84, 0.54, 1.0)
	)
	_prompt_label.modulate.a = 0.0
	root_box.add_child(_prompt_label)

	var tw := create_tween()
	tw.tween_property(overline, "modulate:a", 1.0, 0.55)
	tw.parallel().tween_property(title, "modulate:a", 1.0, 0.75)
	tw.parallel().tween_property(subtitle, "modulate:a", 1.0, 0.85)
	tw.parallel().tween_property(divider_wrap, "modulate:a", 1.0, 0.75)
	tw.tween_property(sec_devs, "modulate:a", 1.0, 0.65)
	tw.tween_property(sec_anim, "modulate:a", 1.0, 0.60)
	tw.tween_property(sec_world, "modulate:a", 1.0, 0.60)
	tw.tween_property(_prompt_label, "modulate:a", 1.0, 0.55)

	var unlock_tw := create_tween()
	unlock_tw.tween_interval(0.75)
	unlock_tw.tween_callback(func() -> void: _can_exit = true)


func _make_credit_block(heading: String, body: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.modulate.a = 0.0
	var h := _make_label(heading, 12, Color(0.96, 0.74, 0.36, 0.92))
	var b := _make_label(body, 17, Color(0.94, 0.93, 0.90, 0.98))
	box.add_child(h)
	box.add_child(b)
	return box


func _build_epic_boss_ending() -> void:
	# Haz de luz vertical dorado (eco de la puerta iluminada de room_07)
	var beam_outer := Polygon2D.new()
	beam_outer.polygon = PackedVector2Array([
		Vector2(375.0, 0.0),
		Vector2(585.0, 0.0),
		Vector2(760.0, 512.0),
		Vector2(200.0, 512.0),
	])
	beam_outer.color = Color(1.0, 0.78, 0.34, 0.065)
	add_child(beam_outer)

	var beam_inner := Polygon2D.new()
	beam_inner.polygon = PackedVector2Array([
		Vector2(430.0, 0.0),
		Vector2(530.0, 0.0),
		Vector2(635.0, 512.0),
		Vector2(325.0, 512.0),
	])
	beam_inner.color = Color(1.0, 0.90, 0.58, 0.075)
	add_child(beam_inner)

	_add_ambient_motes(240.0, 720.0, 26, 777)

	# Contenedor principal centrado
	var root_box := VBoxContainer.new()
	root_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_box.offset_left = 72.0
	root_box.offset_right = -72.0
	root_box.offset_top = 28.0
	root_box.offset_bottom = -22.0
	root_box.alignment = BoxContainer.ALIGNMENT_CENTER
	root_box.add_theme_constant_override("separation", 9)
	add_child(root_box)

	var overline := _make_label(
		"—  SANTUARIO CONQUISTADO  —",
		13,
		Color(0.95, 0.72, 0.35, 0.85)
	)
	overline.modulate.a = 0.0
	root_box.add_child(overline)

	var title := _make_label(
		"LA CAÍDA DE IGNIS-KAEL",
		34,
		Color(1.0, 0.86, 0.45, 1.0)
	)
	title.add_theme_color_override("font_shadow_color", Color(0.55, 0.16, 0.04, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.modulate.a = 0.0
	root_box.add_child(title)

	var divider_wrap := CenterContainer.new()
	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(280.0, 2.0)
	divider.color = Color(1.0, 0.78, 0.34, 0.65)
	divider_wrap.add_child(divider)
	divider_wrap.modulate.a = 0.0
	root_box.add_child(divider_wrap)

	var story := _make_label(
		"El corazón del volcán ha callado, pero el abismo tras la puerta apenas despierta.\n"
		+ "Guiado por el único haz de luz y con el poder de la escarcha en sus manos,\n"
		+ "Jacobo se adentra en los secretos más profundos de Devil's Peak.",
		17,
		Color(0.94, 0.92, 0.88, 0.96)
	)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.modulate.a = 0.0
	root_box.add_child(story)

	var spacer1 := Control.new()
	spacer1.custom_minimum_size = Vector2(0.0, 8.0)
	root_box.add_child(spacer1)

	var climax := _make_label(
		"LA HISTORIA CONTINUARÁ...",
		26,
		Color(1.0, 0.93, 0.64, 1.0)
	)
	climax.add_theme_color_override("font_shadow_color", Color(0.70, 0.30, 0.05, 0.75))
	climax.add_theme_constant_override("shadow_offset_x", 0)
	climax.add_theme_constant_override("shadow_offset_y", 2)
	climax.modulate.a = 0.0
	root_box.add_child(climax)

	var promise := _make_label(
		"Nos veremos en una próxima entrega de otro nivel.",
		19,
		Color(0.66, 0.92, 1.0, 0.98)
	)
	promise.modulate.a = 0.0
	root_box.add_child(promise)

	var spacer2 := Control.new()
	spacer2.custom_minimum_size = Vector2(0.0, 14.0)
	root_box.add_child(spacer2)

	var credits := _make_label(
		"DEVIL'S PEAK SECRET · Jonathan Aristizabal Vargas · Sergio Rodriguez Trujillo · Universidad del Valle\n"
		+ "Animaciones: AutoSprite  ·  Inspiración y assets volcánicos: Schwarnhild (Itch.io)",
		13,
		Color(0.70, 0.67, 0.74, 0.92)
	)
	credits.modulate.a = 0.0
	root_box.add_child(credits)

	var spacer3 := Control.new()
	spacer3.custom_minimum_size = Vector2(0.0, 8.0)
	root_box.add_child(spacer3)

	_prompt_label = _make_label(
		"Presiona ENTER para volver al menú",
		15,
		Color(0.95, 0.84, 0.54, 1.0)
	)
	_prompt_label.modulate.a = 0.0
	root_box.add_child(_prompt_label)

	# Entrada cinematografica escalonada
	var tw := create_tween()
	tw.tween_property(overline, "modulate:a", 1.0, 0.65)
	tw.parallel().tween_property(title, "modulate:a", 1.0, 0.85)
	tw.parallel().tween_property(divider_wrap, "modulate:a", 1.0, 0.85)
	tw.tween_property(story, "modulate:a", 1.0, 0.90)
	tw.tween_property(climax, "modulate:a", 1.0, 0.85)
	tw.parallel().tween_property(promise, "modulate:a", 1.0, 1.00)
	tw.tween_property(credits, "modulate:a", 1.0, 0.65)
	tw.tween_property(_prompt_label, "modulate:a", 1.0, 0.55)

	# Permite salir tras breve pausa inicial para no saltarse la pantalla por accidente
	var unlock_tw := create_tween()
	unlock_tw.tween_interval(0.75)
	unlock_tw.tween_callback(func() -> void: _can_exit = true)


func _make_label(txt: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _process(delta: float) -> void:
	_pulse_time += delta
	for m in _motes:
		var node: ColorRect = m["node"]
		var spd: float = m["speed"]
		var sway: float = m["sway"]
		var ph: float = m["phase"]
		var bx: float = m["base_x"]
		node.position.y -= spd * delta
		node.position.x = bx + sin(_pulse_time * 1.4 + ph) * sway
		if node.position.y < -8.0:
			node.position.y = 520.0
	if _prompt_label != null and _can_exit and _pulse_time > 3.5:
		_prompt_label.modulate.a = 0.55 + 0.45 * absf(sin(_pulse_time * 2.2))


func _unhandled_input(event: InputEvent) -> void:
	if _can_exit and event.is_action_pressed("ui_accept"):
		Game.change_scene(Game.SCENE_MENU)
