extends Node2D
## Escena principal de juego: carga salas, mueve al jugador entre ellas y gestiona
## la secuencia de la caida, la derrota y el final.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const TAKE_GEM_VIDEO_PATH := "res://assets/video/take_gem.ogv"
const QUAKE_AND_BREAK_SOUND := preload("res://assets/audio/quake_and_break.wav")

@onready var room_holder: Node2D = $RoomHolder
@onready var hud: Hud = $HUD

var room: Room
var player: Player
var current_room_id := ""
var current_spawn := "a"
var transitioning := false
var game_over := false
var is_paused := false
var is_upgrade_open := false
var _pending_forge_label := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	room_holder.process_mode = Node.PROCESS_MODE_PAUSABLE
	player = PLAYER_SCENE.instantiate()
	player.died.connect(_on_player_died)
	Game.item_collected.connect(_on_item_collected)
	hud.dev_room_requested.connect(_on_dev_room_requested)
	hud.resume_requested.connect(func() -> void: _set_paused(false))
	hud.restart_room_requested.connect(_on_restart_room_requested)
	hud.new_game_requested.connect(_on_new_game_requested)
	hud.main_menu_requested.connect(_on_main_menu_requested)
	hud.quit_requested.connect(func() -> void: get_tree().quit())
	hud.upgrade_requested.connect(_on_upgrade_requested)
	hud.upgrade_closed.connect(func() -> void: _set_upgrade_open(false))
	hud.set_fade(1.0)
	_load_room(Game.start_room, Game.start_spawn, false)
	hud.fade_in(0.6)


func _set_paused(value: bool) -> void:
	if is_paused == value:
		return
	is_paused = value
	get_tree().paused = is_paused or is_upgrade_open
	hud.show_pause(is_paused)


func _set_upgrade_open(value: bool) -> void:
	if is_upgrade_open == value:
		return
	is_upgrade_open = value
	get_tree().paused = is_paused or is_upgrade_open
	hud.show_upgrade_menu(is_upgrade_open)
	if not is_upgrade_open and _pending_forge_label != "":
		var lbl := _pending_forge_label
		_pending_forge_label = ""
		if room != null and is_instance_valid(room):
			room.on_upgrade_forged(lbl)


func _on_upgrade_requested(upgrade_id: String) -> void:
	if Game.has_upgrade(upgrade_id):
		return
	var req_item := "sword" if upgrade_id == "frost_sword" else "bow"
	if not Game.has_item(req_item):
		return
	var first_upgrade := not Game.has_any_upgrade()
	if not Game.spend_coins(Game.UPGRADE_COST):
		return
	Game.grant_upgrade(upgrade_id)
	Game.play_sound(preload("res://assets/audio/weapon upgrade.wav"), true)
	var label := "Espada de Escarcha" if upgrade_id == "frost_sword" else "Arco de Escarcha"
	hud.refresh_upgrade_menu()
	if first_upgrade:
		_pending_forge_label = label
		Game.show_message("¡%s forjada! Pulsa Salir para continuar." % label, 3.0)
	else:
		Game.show_message("¡%s forjada con poder de hielo!" % label, 3.0)


func _on_restart_room_requested() -> void:
	_set_paused(false)
	if not Game.solved_rooms.has(current_room_id):
		Game.room_states.erase(current_room_id)
	_load_room(current_room_id, current_spawn, false)


func _on_new_game_requested() -> void:
	_set_paused(false)
	Game.reset_run()
	Game.change_scene(Game.SCENE_GAME)


func _on_main_menu_requested() -> void:
	_set_paused(false)
	Game.change_scene(Game.SCENE_MENU)


func _on_dev_room_requested(id: String) -> void:
	if transitioning:
		return
	_set_upgrade_open(false)
	_set_paused(false)
	game_over = false
	hud.show_game_over(false)
	_load_room(id, "a", true)


func _load_room(id: String, spawn: String, save_previous: bool = true) -> void:
	_pending_forge_label = ""
	_set_upgrade_open(false)
	Game.boss_bar_changed.emit(false, "", "", 0, 1, 1)
	if room != null:
		if save_previous:
			room.save_room_state()
		if player.get_parent() != null:
			player.get_parent().remove_child(player)
		room_holder.remove_child(room)
		room.queue_free()
	Game.play_music(Game.GAME_MUSIC)
	current_room_id = id
	current_spawn = spawn
	var scene_path := "res://scenes/rooms/%s.tscn" % id
	if id == "temple" and ResourceLoader.exists("res://scenes/rooms/room_00.tscn"):
		scene_path = "res://scenes/rooms/room_00.tscn"
	if ResourceLoader.exists(scene_path):
		var packed: PackedScene = load(scene_path)
		room = packed.instantiate()
	else:
		room = Room.new()
	room.room_id = id
	room.spawn_key = spawn
	room.player = player
	room.exit_requested.connect(_on_exit_requested)
	room.upgrade_bench_requested.connect(func() -> void:
		if not transitioning and not game_over and not is_paused:
			_set_upgrade_open(true)
	)
	room_holder.add_child(room)
	player.reset_for_room()
	hud.close_help()
	var title: String = RoomData.ROOMS[id]["name"] if id in ["temple", "room_05", "room_06", "room_07"] else ""
	hud.show_room_title(title)


func _on_exit_requested(target: String, spawn: String) -> void:
	if transitioning or game_over:
		return
	transitioning = true
	player.state = Player.State.LOCKED
	await hud.fade_out(0.25)
	if target == "@ending":
		Game.ending_kind = "hidden"
		Game.change_scene(Game.SCENE_ENDING)
		return
	if target == "@demo_end":
		Game.ending_kind = "demo"
		Game.change_scene(Game.SCENE_ENDING)
		return
	_load_room(target, spawn)
	player.state = Player.State.LOCKED
	await hud.fade_in(0.25)
	player.state = Player.State.NORMAL
	transitioning = false


func _on_item_collected(item_id: String) -> void:
	if item_id == "emerald" and current_room_id == "temple":
		_fall_sequence()


## Jacob toma la esmeralda: el templo tiembla, reproduce la cinematica y cae al cuarto oscuro.
func _fall_sequence() -> void:
	transitioning = true
	player.state = Player.State.LOCKED
	Game.play_music(null)
	Game.play_sound(QUAKE_AND_BREAK_SOUND, false, 1.5)
	var tw := create_tween()
	for i in 26:
		var amp: float = lerpf(4.5, 8.5, float(i) / 25.0)
		tw.tween_property(room_holder, "position",
				Vector2(randf_range(-amp, amp), randf_range(-amp, amp)), 0.05)
	tw.tween_property(room_holder, "position", Vector2.ZERO, 0.05)
	await tw.finished
	await hud.fade_out(1.25)
	if ResourceLoader.exists(TAKE_GEM_VIDEO_PATH):
		var overlay := CutsceneOverlay.new()
		overlay.video_path = TAKE_GEM_VIDEO_PATH
		overlay.aspect_ratio = 864.0 / 496.0
		add_child(overlay)
		await overlay.cutscene_finished
		if is_instance_valid(overlay):
			overlay.queue_free()
	_load_room("room_01", "a")
	player.state = Player.State.LOCKED
	await get_tree().create_timer(0.55).timeout
	Game.show_message("Jacob despierta en un cuarto oscuro...", 3.0)
	await hud.fade_in(0.9)
	player.state = Player.State.NORMAL
	transitioning = false


func _on_player_died() -> void:
	transitioning = true
	var remaining := Game.lose_life()
	hud.show_game_over(true, remaining)
	await get_tree().create_timer(0.95).timeout
	if player.state == Player.State.DEAD:
		game_over = true
	transitioning = false


func _unhandled_input(event: InputEvent) -> void:
	if game_over:
		if event.is_action_pressed("ui_accept"):
			game_over = false
			hud.show_game_over(false)
			if Game.lives > 0:
				Game.hp = Game.MAX_HP
				Game.hp_changed.emit(Game.hp, Game.MAX_HP)
				_load_room(current_room_id, current_spawn, false)
			else:
				Game.reset_run()
				Game.change_scene(Game.SCENE_GAME)
		elif Game.lives <= 0 and event.is_action_pressed("pause"):
			game_over = false
			hud.show_game_over(false)
			Game.change_scene(Game.SCENE_MENU)
	elif is_upgrade_open:
		return   # solo se cierra desde el boton Salir del menu de mejoras
	elif event.is_action_pressed("pause") and not transitioning:
		_set_paused(not is_paused)
