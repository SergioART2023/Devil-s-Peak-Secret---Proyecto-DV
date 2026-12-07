class_name Hud
extends CanvasLayer
## Interfaz: corazones, objetos, mensajes, titulo de sala, fundidos y pantalla de derrota.
## Se construye por codigo para mantener la escena simple.

# --- DEV: poner en false para ocultar/quitar los botones de teletransporte entre salas ---
const DEV_ROOM_NAV := false
signal dev_room_requested(room_id: String)

const VIEW_W := Room.COLS * Room.TILE
const VIEW_H := Room.ROWS * Room.TILE
const HUD_MARGIN := 12
const ITEM_ICON_SIZE := 64
const KEY_ICON_SIZE := 32
const KEY_GAP := 4
const ITEM_SLOT_W := ITEM_ICON_SIZE + KEY_GAP + KEY_ICON_SIZE
const ITEM_GAP := 8
const HEARTS_TEX := preload("res://assets/sprites/ui/hearts.png")
const SWORD_TEX := preload("res://assets/sprites/items/sword.png")
const BOW_TEX := preload("res://assets/sprites/items/bow.png")
const BUTTON_J_TEX := preload("res://assets/sprites/items/buttonj.png")
const BUTTON_K_TEX := preload("res://assets/sprites/items/buttonk.png")
const LOSE_SCREEN_TEX := preload("res://assets/ui/losescreen.png")

var hearts: HeartsRow
var items: ItemsRow
var fade: ColorRect
var msg_label: Label
var title_label: Label
var death_tint: ColorRect
var over_panel: Control
var help_button: Button
var help_panel: PanelContainer
var _msg_tween: Tween
var _title_tween: Tween
var _over_tween: Tween


class HeartsRow extends Control:
	var hp := Game.MAX_HP
	var tex: Texture2D

	func _draw() -> void:
		for i in Game.MAX_HP / 2:
			var v := clampi(hp - i * 2, 0, 2)   # 0 vacio, 1 medio, 2 lleno
			draw_texture_rect_region(tex, Rect2(i * 34, 0, 32, 32), Rect2(v * 16, 0, 16, 16))


class ItemsRow extends Control:
	func _draw() -> void:
		if Game.has_item("sword"):
			_draw_item(SWORD_TEX, BUTTON_J_TEX, 0)
		if Game.has_item("bow"):
			_draw_item(BOW_TEX, BUTTON_K_TEX, ITEM_SLOT_W + ITEM_GAP)

	func _draw_item(texture: Texture2D, key: Texture2D, x: float) -> void:
		draw_texture_rect(texture, Rect2(x, 0, ITEM_ICON_SIZE, ITEM_ICON_SIZE), false)
		draw_texture_rect(key, Rect2(x + ITEM_ICON_SIZE + KEY_GAP,
			ITEM_ICON_SIZE - KEY_ICON_SIZE, KEY_ICON_SIZE, KEY_ICON_SIZE), false)


func _ready() -> void:
	layer = 10

	hearts = HeartsRow.new()
	hearts.tex = HEARTS_TEX
	hearts.position = Vector2(HUD_MARGIN, HUD_MARGIN)
	hearts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hearts)

	items = ItemsRow.new()
	items.size = Vector2(2 * ITEM_SLOT_W + ITEM_GAP, ITEM_ICON_SIZE)
	items.position = Vector2(VIEW_W - HUD_MARGIN - items.size.x, HUD_MARGIN)
	items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(items)

	if DEV_ROOM_NAV:
		_build_dev_room_nav()

	msg_label = _make_label(Vector2(0, VIEW_H - 80), 20)
	msg_label.modulate.a = 0.0
	title_label = _make_label(Vector2(0, 200), 36)
	title_label.modulate.a = 0.0

	_build_help()
	_build_game_over()

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.size = Vector2(VIEW_W, VIEW_H)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)

	Game.hp_changed.connect(_on_hp_changed)
	Game.inventory_changed.connect(items.queue_redraw)
	Game.message_requested.connect(show_message)
	_on_hp_changed(Game.hp, Game.MAX_HP)


func _build_help() -> void:
	help_panel = PanelContainer.new()
	help_panel.position = Vector2(VIEW_W - 388, VIEW_H - 256)
	help_panel.size = Vector2(376, 0)
	help_panel.hide()
	add_child(help_panel)

	var controls := Label.new()
	controls.text = "Cómo jugar\n\nMoverse · WASD o flechas\nEspada · J o Espacio\nArco · K o X\nEmpujar o halar bloques · Mantén E\nReiniciar sala · R\nVolver al menú · Esc"
	controls.add_theme_font_size_override("font_size", 18)
	help_panel.add_child(controls)

	help_button = Button.new()
	help_button.text = "?"
	help_button.tooltip_text = "Cómo jugar"
	help_button.position = Vector2(VIEW_W - 56, VIEW_H - 56)
	help_button.size = Vector2(44, 44)
	help_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	help_button.add_theme_font_size_override("font_size", 25)
	var circle := StyleBoxFlat.new()
	circle.bg_color = Color(0.23, 0.10, 0.07)
	circle.border_color = Color(0.91, 0.63, 0.31)
	circle.set_border_width_all(2)
	circle.set_corner_radius_all(22)
	help_button.add_theme_stylebox_override("normal", circle)
	var highlighted := circle.duplicate() as StyleBoxFlat
	highlighted.bg_color = Color(0.40, 0.16, 0.08)
	help_button.add_theme_stylebox_override("hover", highlighted)
	help_button.add_theme_stylebox_override("pressed", highlighted)
	var focus := circle.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = Color.WHITE
	help_button.add_theme_stylebox_override("focus", focus)
	help_button.pressed.connect(func() -> void: help_panel.visible = not help_panel.visible)
	add_child(help_button)


func close_help() -> void:
	help_panel.hide()


# --- DEV: botones de navegacion rapida entre salas (borrar junto con DEV_ROOM_NAV) ---
func _build_dev_room_nav() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(250, VIEW_H - 29)
	row.size = Vector2(460, 26)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	add_child(row)

	for i in RoomData.ORDER.size():
		var rid: String = RoomData.ORDER[i]
		var btn := Button.new()
		btn.text = "R%d" % i
		btn.tooltip_text = "%s (%s)" % [rid, RoomData.ROOMS[rid]["name"]]
		btn.custom_minimum_size = Vector2(44, 24)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func() -> void: dev_room_requested.emit(rid))
		row.add_child(btn)

	var gear_btn := Button.new()
	gear_btn.text = "+Gear"
	gear_btn.tooltip_text = "Equipar espada y arco (DEV)"
	gear_btn.custom_minimum_size = Vector2(56, 24)
	gear_btn.focus_mode = Control.FOCUS_NONE
	gear_btn.add_theme_font_size_override("font_size", 12)
	gear_btn.pressed.connect(func() -> void:
		Game.give_item("sword")
		Game.give_item("bow")
		Game.show_message("DEV: Espada y arco equipados.", 1.5)
	)
	row.add_child(gear_btn)


func _make_label(pos: Vector2, font_size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = Vector2(VIEW_W, 48)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l


func _build_game_over() -> void:
	death_tint = ColorRect.new()
	death_tint.color = Color(0.55, 0.04, 0.04, 0.0)
	death_tint.size = Vector2(VIEW_W, VIEW_H)
	death_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_tint.visible = false
	add_child(death_tint)

	var background := ColorRect.new()
	background.color = Color(0.16, 0.02, 0.02, 1.0)
	background.size = Vector2(VIEW_W, VIEW_H)
	over_panel = background
	over_panel.visible = false
	add_child(over_panel)

	var artwork := TextureRect.new()
	artwork.texture = LOSE_SCREEN_TEX
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.size = Vector2(VIEW_W, VIEW_H)
	over_panel.add_child(artwork)

	var s := Label.new()
	s.text = "Presiona ENTER para reintentar la sala"
	s.position = Vector2(0, VIEW_H - 48)
	s.size = Vector2(VIEW_W, 40)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_font_size_override("font_size", 24)
	s.add_theme_color_override("font_outline_color", Color.BLACK)
	s.add_theme_constant_override("outline_size", 6)
	over_panel.add_child(s)


func _on_hp_changed(hp: int, _max_hp: int) -> void:
	hearts.hp = hp
	hearts.queue_redraw()


func show_message(text: String, seconds: float = 3.0) -> void:
	if _msg_tween:
		_msg_tween.kill()
	msg_label.text = text
	msg_label.modulate.a = 1.0
	_msg_tween = create_tween()
	_msg_tween.tween_interval(seconds)
	_msg_tween.tween_property(msg_label, "modulate:a", 0.0, 0.5)


func show_room_title(text: String) -> void:
	if _title_tween:
		_title_tween.kill()
	title_label.text = text
	title_label.modulate.a = 0.0
	if text.is_empty():
		return
	_title_tween = create_tween()
	_title_tween.tween_property(title_label, "modulate:a", 1.0, 0.4)
	_title_tween.tween_interval(1.4)
	_title_tween.tween_property(title_label, "modulate:a", 0.0, 0.6)


func show_game_over(visible_flag: bool) -> void:
	if _over_tween:
		_over_tween.kill()
	help_button.visible = not visible_flag
	if visible_flag:
		close_help()
		death_tint.color = Color(0.58, 0.05, 0.05, 0.0)
		death_tint.visible = true
		over_panel.modulate = Color(1.0, 0.28, 0.24, 0.0)
		over_panel.visible = true
		_over_tween = create_tween()
		# Mientras Jacobo se convierte en huesos, la escena se tine suavemente de rojo
		_over_tween.tween_property(death_tint, "color:a", 0.5, 0.9).set_trans(Tween.TRANS_SINE)
		# Luego la pantalla de muerte entra lentamente desde un tono rojizo hasta su color final
		_over_tween.tween_property(over_panel, "modulate", Color(1.0, 0.45, 0.40, 1.0), 1.35).set_trans(Tween.TRANS_SINE)
		_over_tween.tween_property(over_panel, "modulate", Color(1.0, 0.92, 0.90, 1.0), 0.9).set_trans(Tween.TRANS_SINE)
	else:
		death_tint.visible = false
		death_tint.color.a = 0.0
		over_panel.visible = false
		over_panel.modulate = Color.WHITE


func set_fade(alpha: float) -> void:
	fade.color.a = alpha


func fade_out(seconds: float = 0.3) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, seconds)
	await tw.finished


func fade_in(seconds: float = 0.3) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, seconds)
	await tw.finished
