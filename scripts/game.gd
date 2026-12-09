extends Node
## Estado global de la partida (autoload "Game").
## Guarda vida, inventario y el progreso de las salas; tambien registra las acciones de entrada.

signal hp_changed(hp: int, max_hp: int)
signal lives_changed(lives: int)
signal coins_changed(coins: int)
signal inventory_changed
signal upgrades_changed
signal message_requested(text: String, seconds: float)
signal item_collected(item_id: String)
signal boss_bar_changed(visible_flag: bool, title: String, subtitle: String, cur_hp: int, max_hp: int, phase: int)

const MAX_HP := 6         # 3 corazones (cada corazon = 2 puntos)
const INITIAL_LIVES := 3  # vidas iniciales de Jacobo
const UPGRADE_COST := 30  # costo en monedas de cada mejora de hielo
const SCENE_MENU := "res://scenes/ui/main_menu.tscn"
const SCENE_INTRO := "res://scenes/ui/intro_cutscene.tscn"
const SCENE_GAME := "res://scenes/game.tscn"
const SCENE_ENDING := "res://scenes/ui/ending.tscn"

const GAME_MUSIC := preload("res://assets/audio/gamemusic.wav")
const BOSS_MUSIC := preload("res://assets/audio/bossfight.wav")

var _music := AudioStreamPlayer.new()
var _sound_last_ms: Dictionary = {}

var hp: int = MAX_HP
var lives: int = INITIAL_LIVES
var coins: int = 0
var inventory: Dictionary = {"sword": false, "bow": false, "emerald": false}
var upgrades: Dictionary = {"frost_sword": false, "frost_bow": false}
var cleared_rooms: Dictionary = {}   # salas de combate ya superadas
var solved_rooms: Dictionary = {}    # salas de puzzle ya resueltas
var taken_items: Dictionary = {}     # objetos ya recogidos ("sala:col,fila")
var broken_jars: Dictionary = {}     # jarrones ya rotos ("sala:nombre")
var room_states: Dictionary = {}     # estado persistente detallado por sala (bloques, lava tapada, totems, antorcha...)
var boss_phase_checkpoint: int = 1   # fase alcanzada del jefe final (se mantiene al morir y reintentar)
var start_room: String = "temple"
var start_spawn: String = "a"
var ending_kind: String = "hidden"   # "hidden" (final oculto) | "demo" (fin de la primera entrega)
var debug_room: String = ""          # se llena con:  godot --path . -- --room=room_03


func _ready() -> void:
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	_music.volume_db = -12.0
	add_child(_music)
	_setup_input()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--room="):
			debug_room = arg.get_slice("=", 1)


func reset_run() -> void:
	hp = MAX_HP
	lives = INITIAL_LIVES
	coins = 0
	inventory = {"sword": false, "bow": false, "emerald": false}
	upgrades = {"frost_sword": false, "frost_bow": false}
	cleared_rooms.clear()
	solved_rooms.clear()
	taken_items.clear()
	broken_jars.clear()
	room_states.clear()
	boss_phase_checkpoint = 1
	start_room = "temple"
	start_spawn = "a"
	if debug_room != "" and RoomData.ROOMS.has(debug_room):
		# Atajo para probar una sala concreta con el equipo que tendria el jugador ahi.
		start_room = debug_room
		var idx: int = RoomData.ORDER.find(debug_room)
		inventory["sword"] = idx >= 2
		inventory["bow"] = idx >= 4
		if idx >= 6:
			coins = 60
	hp_changed.emit(hp, MAX_HP)
	lives_changed.emit(lives)
	coins_changed.emit(coins)
	inventory_changed.emit()
	upgrades_changed.emit()


func has_upgrade(id: String) -> bool:
	return bool(upgrades.get(id, false))


func has_any_upgrade() -> bool:
	return has_upgrade("frost_sword") or has_upgrade("frost_bow")


func grant_upgrade(id: String) -> void:
	upgrades[id] = true
	upgrades_changed.emit()


func lose_life() -> int:
	lives = maxi(lives - 1, 0)
	lives_changed.emit(lives)
	return lives


func add_life(amount: int = 1) -> void:
	lives += amount
	lives_changed.emit(lives)


func add_coins(amount: int = 1) -> void:
	coins += amount
	coins_changed.emit(coins)


func spend_coins(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	coins_changed.emit(coins)
	return true


func has_item(id: String) -> bool:
	return inventory.get(id, false)


func give_item(id: String) -> void:
	inventory[id] = true
	inventory_changed.emit()
	item_collected.emit(id)


func damage(amount: int) -> void:
	hp = maxi(hp - amount, 0)
	hp_changed.emit(hp, MAX_HP)


func heal(amount: int) -> void:
	hp = mini(hp + amount, MAX_HP)
	hp_changed.emit(hp, MAX_HP)


func show_message(text: String, seconds: float = 3.0) -> void:
	message_requested.emit(text, seconds)


func play_sound(
	stream: AudioStream,
	play_while_paused: bool = false,
	volume_offset_db: float = 0.0,
	pitch_jitter: float = 0.0,
	min_gap_sec: float = 0.0
) -> void:
	if stream == null:
		return
	if min_gap_sec > 0.0:
		var now_ms: int = Time.get_ticks_msec()
		var key: int = stream.get_instance_id()
		var last_ms: int = int(_sound_last_ms.get(key, -1000000))
		if now_ms - last_ms < int(min_gap_sec * 1000.0):
			return
		_sound_last_ms[key] = now_ms
	var sound := AudioStreamPlayer.new()
	if play_while_paused:
		sound.process_mode = Node.PROCESS_MODE_ALWAYS
	sound.stream = stream
	sound.volume_db = -6.0 + volume_offset_db
	if pitch_jitter > 0.0:
		sound.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	sound.finished.connect(sound.queue_free)
	add_child(sound)
	sound.play()


func play_music(track: AudioStreamWAV) -> void:
	if track == null:
		_music.stop()
		_music.stream = null
		return
	if _music.stream == track and _music.playing:
		return
	track.loop_end = roundi(track.get_length() * track.mix_rate)
	track.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_music.stream = track
	_music.play()


func change_scene(path: String) -> void:
	play_music(null)
	get_tree().paused = false
	get_tree().change_scene_to_file(path)


# --- Entrada -------------------------------------------------------------------------------
func _setup_input() -> void:
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("move_up", [KEY_W, KEY_UP])
	_add_action("move_down", [KEY_S, KEY_DOWN])
	_add_action("attack", [KEY_J])                 # espada
	_add_action("bow", [KEY_K])                    # arco
	_add_action("dash", [KEY_L])                   # dash en 8 direcciones
	_add_action("dance", [KEY_V])                  # baile de Jacobo
	_add_action("grab", [KEY_E, KEY_SHIFT])        # agarrar bloques (empujar / halar)
	_add_action("pause", [KEY_ESCAPE])


func _add_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
