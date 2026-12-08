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
signal upgrade_requested(upgrade_id: String)
signal upgrade_closed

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
var upgrade_panel: Control
var upgrade_coins_label: Label
var upgrade_sword_btn: Button
var upgrade_bow_btn: Button
var upgrade_close_btn: Button
var boss_bar_box: VBoxContainer
var boss_title_label: Label
var boss_bar_fill: ColorRect
var boss_bar_bg: PanelContainer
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
			_draw_item(SWORD_TEX, BUTTON_J_TEX, y, Game.has_upgrade("frost_sword"))
			y += ITEM_ICON_SIZE + ITEM_GAP
		if Game.has_item("bow"):
			_draw_item(BOW_TEX, BUTTON_K_TEX, y, Game.has_upgrade("frost_bow"))

	func _draw_item(texture: Texture2D, key: Texture2D, y: float, frosted: bool) -> void:
		if frosted:
			var center := Vector2(ITEM_ICON_SIZE * 0.5, y + ITEM_ICON_SIZE * 0.5)
			draw_circle(center, ITEM_ICON_SIZE * 0.48, Color(0.32, 0.82, 1.0, 0.28))
			draw_arc(center, ITEM_ICON_SIZE * 0.48, 0.0, TAU, 24, Color(0.70, 0.96, 1.0, 0.78), 2.0)
		var tint := Color(0.72, 0.96, 1.0, 1.0) if frosted else Color.WHITE
		draw_texture_rect(texture, Rect2(0, y, ITEM_ICON_SIZE, ITEM_ICON_SIZE), false, tint)
		if frosted:
			var d := Vector2(8.0, y + 8.0)
			var pts := PackedVector2Array([d + Vector2(0, -5), d + Vector2(4, 0), d + Vector2(0, 5), d + Vector2(-4, 0)])
			draw_colored_polygon(pts, Color(0.78, 0.98, 1.0, 0.95))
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
	_build_boss_bar()
	_build_game_over()
	_build_pause_menu()
	_build_upgrade_menu()

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.size = Vector2(VIEW_W, VIEW_H)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)

	Game.hp_changed.connect(_on_hp_changed)
	Game.lives_changed.connect(_on_lives_changed)
	Game.coins_changed.connect(_on_coins_changed)
	Game.inventory_changed.connect(items.queue_redraw)
	Game.upgrades_changed.connect(items.queue_redraw)
	Game.upgrades_changed.connect(refresh_upgrade_menu)
	Game.boss_bar_changed.connect(_on_boss_bar_changed)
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
	help_panel.position = Vector2(VIEW_W - 388, VIEW_H - 258)
	help_panel.size = Vector2(376, 0)
	help_panel.hide()
	add_child(help_panel)

	var controls := Label.new()
	controls.text = "Cómo jugar\n\nMoverse · WASD o flechas\nEspada · J\nArco · K\nDash (esquivar) · L\nInteractuar / bloques · E\nBailar · V\nMenú de pausa · Esc"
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


func _build_boss_bar() -> void:
	boss_bar_box = VBoxContainer.new()
	boss_bar_box.position = Vector2((VIEW_W - 480.0) * 0.5, VIEW_H - 56.0)
	boss_bar_box.size = Vector2(480.0, 44.0)
	boss_bar_box.add_theme_constant_override("separation", 4)
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.visible = false
	add_child(boss_bar_box)

	boss_title_label = Label.new()
	boss_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_title_label.add_theme_font_size_override("font_size", 15)
	boss_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.54, 1.0))
	boss_title_label.add_theme_color_override("font_outline_color", Color.BLACK)
	boss_title_label.add_theme_constant_override("outline_size", 5)
	boss_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(boss_title_label)

	boss_bar_bg = PanelContainer.new()
	boss_bar_bg.custom_minimum_size = Vector2(480.0, 18.0)
	boss_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.14, 0.05, 0.06, 0.92)
	st.border_color = Color(0.94, 0.68, 0.30, 1.0)
	st.set_border_width_all(2)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(2)
	boss_bar_bg.add_theme_stylebox_override("panel", st)
	boss_bar_box.add_child(boss_bar_bg)

	var inner := Control.new()
	inner.custom_minimum_size = Vector2(472.0, 10.0)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_bg.add_child(inner)

	boss_bar_fill = ColorRect.new()
	boss_bar_fill.size = Vector2(472.0, 10.0)
	boss_bar_fill.color = Color(0.92, 0.34, 0.12, 1.0)
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(boss_bar_fill)


func _on_boss_bar_changed(visible_flag: bool, title: String, subtitle: String,
		cur_hp: int, max_hp: int, phase: int) -> void:
	if boss_bar_box == null:
		return
	boss_bar_box.visible = visible_flag
	if msg_label != null:
		msg_label.position.y = (VIEW_H - 104.0) if visible_flag else (VIEW_H - 80.0)
	if not visible_flag:
		return
	if boss_title_label != null:
		boss_title_label.text = "%s  —  %s" % [title, subtitle]
	if boss_bar_fill != null:
		var ratio := clampf(float(cur_hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
		boss_bar_fill.size.x = 472.0 * ratio
		if phase == 1:
			boss_bar_fill.color = Color(0.88, 0.38, 0.14, 1.0)
		elif phase == 2:
			boss_bar_fill.color = Color(1.0, 0.56, 0.12, 1.0)
		else:
			boss_bar_fill.color = Color(1.0, 0.24, 0.16, 1.0)


# --- DEV: botones de navegacion rapida entre salas (borrar junto con DEV_ROOM_NAV) ---
func _build_dev_room_nav() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(180, VIEW_H - 29)
	row.size = Vector2(600, 26)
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
	gear_btn.tooltip_text = "Equipar espada, arco y 60 monedas (DEV)"
	gear_btn.custom_minimum_size = Vector2(56, 24)
	gear_btn.focus_mode = Control.FOCUS_NONE
	gear_btn.add_theme_font_size_override("font_size", 12)
	gear_btn.pressed.connect(func() -> void:
		Game.give_item("sword")
		Game.give_item("bow")
		Game.add_coins(60)
		Game.show_message("DEV: Espada, arco y +60 monedas.", 1.5)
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
	help_button.visible = not visible_flag and not over_panel.visible and (upgrade_panel == null or not upgrade_panel.visible)
	if visible_flag:
		close_help()
		if pause_resume_btn != null:
			pause_resume_btn.grab_focus()


func _build_upgrade_menu() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.03, 0.06, 0.11, 0.78)
	overlay.size = Vector2(VIEW_W, VIEW_H)
	overlay.visible = false
	upgrade_panel = overlay
	add_child(upgrade_panel)

	var card := PanelContainer.new()
	var card_w := 600.0
	var card_h := 356.0
	card.size = Vector2(card_w, card_h)
	card.position = Vector2((VIEW_W - card_w) * 0.5, (VIEW_H - card_h) * 0.5)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.08, 0.11, 0.17, 0.97)
	card_style.border_color = Color(0.45, 0.86, 1.0, 1.0)
	card_style.set_border_width_all(3)
	card_style.set_corner_radius_all(12)
	card_style.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", card_style)
	upgrade_panel.add_child(card)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	card.add_child(root_box)

	var title := Label.new()
	title.text = "MESA DE MEJORAS · FORJA DE HIELO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.72, 0.95, 1.0, 1.0))
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 5)
	root_box.add_child(title)

	upgrade_coins_label = Label.new()
	upgrade_coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upgrade_coins_label.add_theme_font_size_override("font_size", 16)
	upgrade_coins_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.38, 1.0))
	upgrade_coins_label.add_theme_color_override("font_outline_color", Color.BLACK)
	upgrade_coins_label.add_theme_constant_override("outline_size", 4)
	root_box.add_child(upgrade_coins_label)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 16)
	root_box.add_child(cards_row)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.12, 0.28, 0.42, 1.0)
	btn_normal.border_color = Color(0.45, 0.86, 1.0, 1.0)
	btn_normal.set_border_width_all(2)
	btn_normal.set_corner_radius_all(8)
	btn_normal.set_content_margin_all(8)
	var btn_hover := btn_normal.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.18, 0.44, 0.64, 1.0)
	btn_hover.border_color = Color(0.84, 0.98, 1.0, 1.0)
	var btn_disabled := btn_normal.duplicate() as StyleBoxFlat
	btn_disabled.bg_color = Color(0.14, 0.16, 0.22, 0.9)
	btn_disabled.border_color = Color(0.32, 0.38, 0.46, 0.85)

	upgrade_sword_btn = _make_upgrade_card(
		cards_row,
		SWORD_TEX,
		"Espada de Escarcha",
		"Imbuye la espada con hielo.\nDeja quemadura de hielo (daño continuo y ralentización).",
		"frost_sword",
		btn_normal, btn_hover, btn_disabled
	)
	upgrade_bow_btn = _make_upgrade_card(
		cards_row,
		BOW_TEX,
		"Arco de Escarcha",
		"Imbuye las flechas con cristal.\nAl impactar detonan en una explosión de hielo en área.",
		"frost_bow",
		btn_normal, btn_hover, btn_disabled
	)

	var close_box := HBoxContainer.new()
	close_box.alignment = BoxContainer.ALIGNMENT_CENTER
	root_box.add_child(close_box)

	upgrade_close_btn = Button.new()
	upgrade_close_btn.text = "Salir"
	upgrade_close_btn.custom_minimum_size = Vector2(180, 34)
	upgrade_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	upgrade_close_btn.add_theme_font_size_override("font_size", 16)
	upgrade_close_btn.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 1.0))
	var close_style := StyleBoxFlat.new()
	close_style.bg_color = Color(0.18, 0.14, 0.18, 1.0)
	close_style.border_color = Color(0.62, 0.72, 0.84, 1.0)
	close_style.set_border_width_all(2)
	close_style.set_corner_radius_all(8)
	var close_hover := close_style.duplicate() as StyleBoxFlat
	close_hover.bg_color = Color(0.28, 0.22, 0.28, 1.0)
	upgrade_close_btn.add_theme_stylebox_override("normal", close_style)
	upgrade_close_btn.add_theme_stylebox_override("hover", close_hover)
	upgrade_close_btn.add_theme_stylebox_override("pressed", close_hover)
	upgrade_close_btn.add_theme_stylebox_override("focus", close_hover)
	upgrade_close_btn.pressed.connect(func() -> void: upgrade_closed.emit())
	close_box.add_child(upgrade_close_btn)


func _make_upgrade_card(parent: Node, tex: Texture2D, title_text: String, desc_text: String,
		upgrade_id: String, btn_normal: StyleBoxFlat, btn_hover: StyleBoxFlat, btn_disabled: StyleBoxFlat) -> Button:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(266, 206)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.16, 0.24, 0.95)
	st.border_color = Color(0.32, 0.62, 0.84, 0.9)
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", st)
	parent.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)

	var icon_row := HBoxContainer.new()
	icon_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(icon_row)

	var icon := TextureRect.new()
	icon.texture = tex
	icon.modulate = Color(0.72, 0.96, 1.0, 1.0)
	icon.custom_minimum_size = Vector2(46, 46)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_row.add_child(icon)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.84, 0.97, 1.0, 1.0))
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 4)
	box.add_child(title)

	var desc := Label.new()
	desc.text = desc_text
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.custom_minimum_size = Vector2(234, 58)
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.82, 0.88, 0.95, 1.0))
	box.add_child(desc)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(220, 36)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.58, 0.66, 0.74, 1.0))
	btn.add_theme_stylebox_override("normal", btn_normal)
	btn.add_theme_stylebox_override("hover", btn_hover)
	btn.add_theme_stylebox_override("pressed", btn_hover)
	btn.add_theme_stylebox_override("focus", btn_hover)
	btn.add_theme_stylebox_override("disabled", btn_disabled)
	btn.pressed.connect(func() -> void: upgrade_requested.emit(upgrade_id))
	box.add_child(btn)
	return btn


func show_upgrade_menu(visible_flag: bool) -> void:
	if upgrade_panel == null:
		return
	upgrade_panel.visible = visible_flag
	help_button.visible = not visible_flag and not over_panel.visible and not pause_panel.visible
	if visible_flag:
		close_help()
		refresh_upgrade_menu()
		if upgrade_sword_btn != null and not upgrade_sword_btn.disabled:
			upgrade_sword_btn.grab_focus()
		elif upgrade_bow_btn != null and not upgrade_bow_btn.disabled:
			upgrade_bow_btn.grab_focus()
		elif upgrade_close_btn != null:
			upgrade_close_btn.grab_focus()


func refresh_upgrade_menu() -> void:
	if upgrade_coins_label != null:
		upgrade_coins_label.text = "Monedas disponibles: %d  (Costo por mejora: %d)" % [Game.coins, Game.UPGRADE_COST]
	_update_upgrade_button(upgrade_sword_btn, "sword", "frost_sword")
	_update_upgrade_button(upgrade_bow_btn, "bow", "frost_bow")
	if upgrade_panel != null and upgrade_panel.visible:
		if upgrade_sword_btn != null and not upgrade_sword_btn.disabled:
			upgrade_sword_btn.grab_focus()
		elif upgrade_bow_btn != null and not upgrade_bow_btn.disabled:
			upgrade_bow_btn.grab_focus()
		elif upgrade_close_btn != null:
			upgrade_close_btn.grab_focus()


func _update_upgrade_button(btn: Button, item_id: String, upgrade_id: String) -> void:
	if btn == null:
		return
	if Game.has_upgrade(upgrade_id):
		btn.text = "✓ Mejorada con Hielo"
		btn.disabled = true
	elif not Game.has_item(item_id):
		btn.text = "Requiere el arma"
		btn.disabled = true
	elif Game.coins < Game.UPGRADE_COST:
		btn.text = "Faltan monedas (%d)" % Game.UPGRADE_COST
		btn.disabled = true
	else:
		btn.text = "Mejorar (%d monedas)" % Game.UPGRADE_COST
		btn.disabled = false


func _on_hp_changed(hp: int, _max_hp: int) -> void:
	hearts.hp = hp
	hearts.queue_redraw()


func _on_lives_changed(lives: int) -> void:
	if lives_label != null:
		lives_label.text = "×%d" % lives


func _on_coins_changed(amount: int) -> void:
	if coins_label != null:
		coins_label.text = str(amount)
	if upgrade_panel != null and upgrade_panel.visible:
		refresh_upgrade_menu()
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
