class_name Hud
extends CanvasLayer
## Interfaz: corazones, objetos, mensajes, titulo de sala, fundidos y pantalla de derrota.
## Se construye por codigo para mantener la escena simple.

# --- DEV: poner en false para ocultar/quitar los botones de teletransporte entre salas ---
const DEV_ROOM_NAV := false
signal dev_room_requested(room_id: String)
signal resume_requested
signal restart_room_requested
signal new_game_requested
signal main_menu_requested
signal quit_requested

const VIEW_W := Room.COLS * Room.TILE
const VIEW_H := Room.ROWS * Room.TILE
const HUD_MARGIN := 12
const ITEM_MARGIN := 6
const ITEM_ICON_SIZE := 44
const KEY_ICON_SIZE := 32
const KEY_GAP := 2
const ITEM_SLOT_W := ITEM_ICON_SIZE + KEY_GAP + KEY_ICON_SIZE
const ITEM_GAP := 6
const HEARTS_TEX := preload("res://assets/sprites/ui/hearts.png")
const JACOBO_HEAD_TEX := preload("res://assets/sprites/ui/jacobo_head.png")
const COIN_TEX := preload("res://assets/sprites/items/coin.png")
const SWORD_TEX := preload("res://assets/sprites/items/sword.png")
const BOW_TEX := preload("res://assets/sprites/items/bow.png")
const BUTTON_J_TEX := preload("res://assets/sprites/items/buttonj.png")
const BUTTON_K_TEX := preload("res://assets/sprites/items/buttonk.png")
const LOSE_SCREEN_TEX := preload("res://assets/ui/losescreen.png")

var hearts: HeartsRow
var lives_box: HBoxContainer
var lives_label: Label
var coins_box: HBoxContainer
var coins_label: Label
var items: ItemsRow
var fade: ColorRect
var msg_label: Label
var title_label: Label
var death_tint: ColorRect
var over_panel: Control
var over_hint_label: Label
var pause_panel: Control
var pause_resume_btn: Button
var help_button: Button
var help_panel: PanelContainer
var _msg_tween: Tween
var _title_tween: Tween
var _over_tween: Tween
var _coin_tween: Tween


class HeartsRow extends Control:
	var hp := Game.MAX_HP
	var tex: Texture2D

	func _draw() -> void:
		for i in Game.MAX_HP / 2:
			var v := clampi(hp - i * 2, 0, 2)   # 0 vacio, 1 medio, 2 lleno
			draw_texture_rect_region(tex, Rect2(i * 34, 0, 32, 32), Rect2(v * 16, 0, 16, 16))


class ItemsRow extends Control:
	func _draw() -> void:
		var y := 0.0
		if Game.has_item("sword"):
			_draw_item(SWORD_TEX, BUTTON_J_TEX, y)
			y += ITEM_ICON_SIZE + ITEM_GAP
		if Game.has_item("bow"):
			_draw_item(BOW_TEX, BUTTON_K_TEX, y)

	func _draw_item(texture: Texture2D, key: Texture2D, y: float) -> void:
		draw_texture_rect(texture, Rect2(0, y, ITEM_ICON_SIZE, ITEM_ICON_SIZE), false)
		draw_texture_rect(key, Rect2(ITEM_ICON_SIZE + KEY_GAP,
			y + (ITEM_ICON_SIZE - KEY_ICON_SIZE) * 0.5, KEY_ICON_SIZE, KEY_ICON_SIZE), false)


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

	hearts = HeartsRow.new()
	hearts.tex = HEARTS_TEX
	hearts.position = Vector2(HUD_MARGIN, HUD_MARGIN)
	hearts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hearts)

	_build_lives_and_coins()

	items = ItemsRow.new()
	items.size = Vector2(ITEM_SLOT_W, 2 * ITEM_ICON_SIZE + ITEM_GAP)
	items.position = Vector2(VIEW_W - ITEM_MARGIN - items.size.x, ITEM_MARGIN)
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
	_build_pause_menu()

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.size = Vector2(VIEW_W, VIEW_H)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)

	Game.hp_changed.connect(_on_hp_changed)
	Game.lives_changed.connect(_on_lives_changed)
	Game.coins_changed.connect(_on_coins_changed)
	Game.inventory_changed.connect(items.queue_redraw)
	Game.message_requested.connect(show_message)
	_on_hp_changed(Game.hp, Game.MAX_HP)
	_on_lives_changed(Game.lives)
	if coins_label != null:
		coins_label.text = str(Game.coins)


func _build_lives_and_coins() -> void:
	# Contador de vidas con la carita de Jacobo al lado de los corazones
	lives_box = HBoxContainer.new()
	lives_box.position = Vector2(HUD_MARGIN + (Game.MAX_HP / 2) * 34 + 12, HUD_MARGIN - 2)
	lives_box.add_theme_constant_override("separation", 4)
	lives_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lives_box)

	var head_icon := TextureRect.new()
	head_icon.texture = JACOBO_HEAD_TEX
	head_icon.custom_minimum_size = Vector2(34, 34)
	head_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	head_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	head_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lives_box.add_child(head_icon)

	lives_label = Label.new()
	lives_label.text = "×%d" % Game.lives
	lives_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lives_label.add_theme_font_size_override("font_size", 20)
	lives_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.84, 1.0))
	lives_label.add_theme_color_override("font_outline_color", Color.BLACK)
	lives_label.add_theme_constant_override("outline_size", 5)
	lives_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lives_box.add_child(lives_label)

	# Contador de monedas acumuladas
	coins_box = HBoxContainer.new()
	coins_box.position = Vector2(lives_box.position.x + 84, HUD_MARGIN + 2)
	coins_box.add_theme_constant_override("separation", 5)
	coins_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coins_box)

	var coin_atlas := AtlasTexture.new()
	coin_atlas.atlas = COIN_TEX
	coin_atlas.region = Rect2(0, 0, 16, 16)
	var coin_icon := TextureRect.new()
	coin_icon.texture = coin_atlas
	coin_icon.custom_minimum_size = Vector2(26, 26)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coins_box.add_child(coin_icon)

	coins_label = Label.new()
	coins_label.text = str(Game.coins)
	coins_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coins_label.add_theme_font_size_override("font_size", 20)
	coins_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34, 1.0))
	coins_label.add_theme_color_override("font_outline_color", Color.BLACK)
	coins_label.add_theme_constant_override("outline_size", 5)
	coins_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coins_box.add_child(coins_label)


func _build_help() -> void:
	help_panel = PanelContainer.new()
	help_panel.position = Vector2(VIEW_W - 388, VIEW_H - 256)
	help_panel.size = Vector2(376, 0)
	help_panel.hide()
	add_child(help_panel)

	var controls := Label.new()
	controls.text = "Cómo jugar\n\nMoverse · WASD o flechas\nEspada · J o Espacio\nArco · K o X\nInteractuar / bloques · E\nReiniciar sala · R\nMenú de pausa · Esc"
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
	s.add_theme_font_size_override("font_size", 22)
	s.add_theme_color_override("font_outline_color", Color.BLACK)
	s.add_theme_constant_override("outline_size", 6)
	over_hint_label = s
	over_panel.add_child(s)


func _build_pause_menu() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.05, 0.02, 0.02, 0.72)
	overlay.size = Vector2(VIEW_W, VIEW_H)
	overlay.visible = false
	pause_panel = overlay
	add_child(pause_panel)

	var card := PanelContainer.new()
	card.size = Vector2(310, 340)
	card.position = Vector2((VIEW_W - 310) * 0.5, (VIEW_H - 340) * 0.5)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.14, 0.07, 0.06, 0.96)
	card_style.border_color = Color(0.91, 0.63, 0.31, 1.0)
	card_style.set_border_width_all(3)
	card_style.set_corner_radius_all(12)
	card_style.set_content_margin_all(20)
	card.add_theme_stylebox_override("panel", card_style)
	pause_panel.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.52, 1.0))
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 5)
	vbox.add_child(title)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.25, 0.11, 0.08, 1.0)
	btn_normal.border_color = Color(0.86, 0.56, 0.28, 1.0)
	btn_normal.set_border_width_all(2)
	btn_normal.set_corner_radius_all(8)
	btn_normal.set_content_margin_all(8)
	var btn_hover := btn_normal.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.45, 0.19, 0.10, 1.0)
	btn_hover.border_color = Color(1.0, 0.84, 0.45, 1.0)
	var btn_focus := btn_hover.duplicate() as StyleBoxFlat
	btn_focus.border_color = Color(1.0, 0.94, 0.72, 1.0)

	var entries: Array = [
		["Reanudar", resume_requested],
		["Reiniciar sala", restart_room_requested],
		["Nuevo juego", new_game_requested],
		["Menú principal", main_menu_requested],
		["Salir del juego", quit_requested],
	]
	for i in entries.size():
		var entry: Array = entries[i]
		var btn := Button.new()
		btn.text = String(entry[0])
		btn.custom_minimum_size = Vector2(240, 38)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 18)
		btn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.84, 1.0))
		btn.add_theme_stylebox_override("normal", btn_normal)
		btn.add_theme_stylebox_override("hover", btn_hover)
		btn.add_theme_stylebox_override("pressed", btn_hover)
		btn.add_theme_stylebox_override("focus", btn_focus)
		var sig: Signal = entry[1]
		btn.pressed.connect(func() -> void: sig.emit())
		vbox.add_child(btn)
		if i == 0:
			pause_resume_btn = btn


func show_pause(visible_flag: bool) -> void:
	pause_panel.visible = visible_flag
	help_button.visible = not visible_flag and not over_panel.visible
	if visible_flag:
		close_help()
		if pause_resume_btn != null:
			pause_resume_btn.grab_focus()


func _on_hp_changed(hp: int, _max_hp: int) -> void:
	hearts.hp = hp
	hearts.queue_redraw()


func _on_lives_changed(lives: int) -> void:
	if lives_label != null:
		lives_label.text = "×%d" % lives


func _on_coins_changed(amount: int) -> void:
	if coins_label != null:
		coins_label.text = str(amount)
	if coins_box != null:
		if _coin_tween:
			_coin_tween.kill()
		coins_box.pivot_offset = Vector2(14.0, 14.0)
		coins_box.scale = Vector2(1.24, 1.24)
		_coin_tween = create_tween()
		_coin_tween.tween_property(coins_box, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK)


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


func show_game_over(visible_flag: bool, lives_left: int = 1) -> void:
	if _over_tween:
		_over_tween.kill()
	help_button.visible = not visible_flag
	if visible_flag:
		close_help()
		if over_hint_label != null:
			if lives_left > 1:
				over_hint_label.text = "Te quedan %d vidas · Presiona ENTER para reintentar la sala" % lives_left
			elif lives_left == 1:
				over_hint_label.text = "Te queda 1 vida · Presiona ENTER para reintentar la sala"
			else:
				over_hint_label.text = "Sin vidas · ENTER para nuevo juego · ESC para menú"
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
