class_name Room
extends Node2D
## Construye una sala a partir de su plano ASCII (ver room_data.gd) y gestiona su logica:
## puertas, compuertas, bloques, placas, interruptores, lava, objetos y combate.

signal exit_requested(target_room: String, target_spawn: String)
signal upgrade_bench_requested

const TILE := 32
const COLS := 30
const ROWS := 16

const DOOR_SCENE := preload("res://scenes/objects/door.tscn")
const BLOCK_SCENE := preload("res://scenes/objects/block.tscn")
const PICKUP_SCENE := preload("res://scenes/objects/pickup.tscn")
const SWITCH_SCENE := preload("res://scenes/objects/arrow_switch.tscn")
const COIN_DROP_SCENE := preload("res://scenes/objects/coin_drop.tscn")
const SLIME_SCENE := preload("res://scenes/enemies/fire_slime.tscn")
const TIKI_SCENE := preload("res://scenes/enemies/tiki_shooter.tscn")
const TIKI_MELEE_SCENE := preload("res://scenes/enemies/tiki_melee.tscn")
const HOUND_SCENE := preload("res://scenes/enemies/lava_hound.tscn")
const BOSS_SCENE := preload("res://scenes/enemies/volcanic_boss.tscn")

const TEX_FLOOR_A := preload("res://assets/sprites/tiles/floor_a.png")
const TEX_FLOOR_B := preload("res://assets/sprites/tiles/floor_b.png")
const TEX_WALL_TOP := preload("res://assets/sprites/tiles/wall_top.png")
const TEX_WALL_FACE := preload("res://assets/sprites/tiles/wall_face.png")
const TEX_LAVA := preload("res://assets/sprites/tiles/lava.png")
const TEX_PLATE := preload("res://assets/sprites/tiles/pressure_plate.png")
const TEX_ELEM_PLATES := preload("res://assets/sprites/tiles/elemental_plates.png")
const TEX_HAND_TORCH := preload("res://assets/sprites/items/hand_torch.png")
const FIRE_PARTICLES_SCENE := preload("res://scenes/objects/fire_particles.tscn")
const TEX_PEDESTAL := preload("res://assets/sprites/tiles/pedestal.png")
const TEX_ALTAR := preload("res://assets/sprites/tiles/altar.png")
const LIGHT_TORCH_SOUND := preload("res://assets/audio/light_torch.wav")
const FROST_BENCH_UNLOCK_SOUND := preload("res://assets/audio/frost_bench_unlock.wav")
const BOSS_WAVE_SPAWN_SOUND := preload("res://assets/audio/boss_wave_spawn.wav")
const ELEM_INDEX := {"fire": 0, "earth": 1, "water": 2}
const ELEM_NAMES := {"fire": "Fuego", "earth": "Tierra", "water": "Agua"}

enum State { IDLE, WAITING, COMBAT, DONE }

var room_id: String = ""
var spawn_key: String = "a"
var player: Player

var data: Dictionary = {}
var grid: Array = []                 # grid[y][x] -> caracter de la casilla
var state: State = State.IDLE
var puzzle_done := false
var puzzle_solved_frame := -1
var entry_pos := Vector2.ZERO
var enemies_alive := 0

var doors: Dictionary = {}           # clave de salida ("1","2") -> Array[Door]
var gates: Array = []
var toggle_gates: Array = []         # compuertas controladas por palancas (toggle_mode)
var levers: Array = []
var blocks: Array = []
var plates: Array = []               # Vector2i
var plate_colors: Dictionary = {}    # Vector2i -> "" | "fire" | "earth" | "water"
var plates_pressed: Dictionary = {}
var seal_orbs: Dictionary = {}       # "fire"/"earth"/"water" -> Sprite2D
var totems: Array = []               # Array de RuneTotem
var totem_conduits: Array = []       # {"a": RuneTotem, "b": RuneTotem, "line": Line2D}
var totem_orbs: Array = []           # Orbes de progreso frente a la compuerta
var torch_stand: TorchStand = null
var filled_lava_cells: Array[Vector2i] = []
var dropped_torch_positions: Array[Vector2] = []
var jars: Array = []                   # Array de BreakableJar
var active_coins: Array = []           # Monedas en el suelo pendientes de recoger
var frost_crystals: Array = []         # Array de FrostCrystal ordenados (I..IV)
var frost_conduits: Array = []         # Line2D de energia helada entre cristales y mesa
var crystal_progress := 0
var frost_mirrors: Array = []          # Array de FrostMirror (puzzle optico)
var mirror_by_cell: Dictionary = {}    # Vector2i -> FrostMirror
var frost_condensers: Array = []       # Array de FrostCrystal (is_condenser = true)
var condenser_by_cell: Dictionary = {} # Vector2i -> FrostCrystal
var beam_emitter: Node2D = null
var _beam_aura: Line2D = null
var _beam_mid: Line2D = null
var _beam_core: Line2D = null
var _beam_tip_fx: CPUParticles2D = null
var _beam_tip_light: PointLight2D = null
var _beam_clock := 0.0
var upgrade_bench: UpgradeBench = null
var forge_gates_open := false
var _fire_barrier: FireBarrier = null
var boss: VolcanicBoss = null
var boss_shields: Array = []
var boss_runes: Array = []
var boss_spawn_gates: Array = []
var _boss_rune_cycle := 0
var _boss_wave := 0
var _boss_wave_alive := 0
var _boss_wave_token := 0
var _victory_player_light: PointLight2D = null
var _requires_torch := false
var switches: Array = []
var enemy_spawns: Array = []         # {"cell": Vector2i, "kind": String}
var spawns: Dictionary = {}

var entities: Node2D
var structures: Node2D
var lava_frame := 0
var _lava_timer := 0.0
var _has_lava := false
var _unlock_announced := false
var _wrong_plate_warned := false
var _is_manual := false
var plate_sprites: Dictionary = {}


func _ready() -> void:
	if room_id == "":
		room_id = "room_01"
	data = RoomData.ROOMS.get(room_id, {"name": name, "type": "free", "exits": {}})
	_is_manual = has_node("TileMapLayer")
	if _is_manual:
		_setup_manual_scene()
	else:
		structures = Node2D.new()
		structures.name = "Structures"
		add_child(structures)
		entities = Node2D.new()
		entities.name = "Entities"
		entities.y_sort_enabled = true
		add_child(entities)

		_parse_layout()
		_build_walls()

	_apply_initial_state()
	_place_player()
	Game.item_collected.connect(_on_item_collected)
	if not _is_manual:
		queue_redraw()


# --- Utilidades de rejilla ------------------------------------------------------------------
func cell_to_pos(c: Vector2i) -> Vector2:
	return Vector2(c.x * TILE + TILE / 2.0, c.y * TILE + TILE / 2.0)


func pos_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func char_at(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= ROWS:
		return "#"
	return grid[c.y][c.x]


func is_lava(c: Vector2i) -> bool:
	return char_at(c) == "~"


func block_at(c: Vector2i) -> Block:
	for b in blocks:
		if is_instance_valid(b) and b.cell == c:
			return b
	return null


func jar_at(c: Vector2i) -> BreakableJar:
	for item in jars:
		var j := item as BreakableJar
		if j != null and is_instance_valid(j) and not j.broken and pos_to_cell(j.position) == c:
			return j
	return null


## Casilla en la que el jugador puede estar (usado al halar bloques).
func is_cell_walkable(c: Vector2i) -> bool:
	var ch := char_at(c)
	if ch in ["#", "O", "~", "g", "S"] or ch.is_valid_int():
		return false
	return block_at(c) == null and jar_at(c) == null


## Casilla bloqueada para navegacion de enemigos (muros, compuertas, bloques, runas y lava opcional).
func is_cell_blocked_for_enemy(c: Vector2i, avoid_lava: bool = true) -> bool:
	var ch := char_at(c)
	if ch in ["#", "O", "g", "S"] or ch.is_valid_int():
		return true
	if avoid_lava and ch == "~":
		return true
	if block_at(c) != null:
		return true
	for item in boss_runes:
		var r := item as BossRune
		if r != null and is_instance_valid(r) and pos_to_cell(r.position) == c:
			return true
	for item in boss_shields:
		var s := item as BossShield
		if s != null and is_instance_valid(s) and s.raised and pos_to_cell(s.position) == c:
			return true
	return false


## Casilla a la que puede moverse un bloque. La lava SI se permite (el bloque la tapa).
func can_block_enter(c: Vector2i, ignore_player: bool = false) -> bool:
	var ch := char_at(c)
	if ch in ["#", "O", "g", "S", "P", "A"] or ch.is_valid_int():
		return false
	if block_at(c) != null or jar_at(c) != null:
		return false
	if not ignore_player and player != null and pos_to_cell(player.global_position) == c:
		return false
	return true


func fill_lava(c: Vector2i, block: Block) -> void:
	grid[c.y][c.x] = "."
	if not (c in filled_lava_cells):
		filled_lava_cells.append(c)
	blocks.erase(block)
	if not _is_manual:
		queue_redraw()


# --- Construccion ---------------------------------------------------------------------------
func _setup_manual_scene() -> void:
	var solved := Game.solved_rooms.has(room_id)
	structures = get_node_or_null("Structures")
	if structures == null:
		structures = Node2D.new()
		structures.name = "Structures"
		add_child(structures)
	entities = get_node_or_null("Entities")
	if entities == null:
		entities = Node2D.new()
		entities.name = "Entities"
		entities.y_sort_enabled = true
		add_child(entities)

	# Inicializar rejilla con bordes solidos y centro transitable
	for y in ROWS:
		var row: Array = []
		for x in COLS:
			var is_border := x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1
			row.append("#" if is_border else ".")
		grid.append(row)

	# Detectar casillas de lava pintadas en el TileMapLayer (volcanoe_tiles.png cols >= 14)
	var tml := get_node_or_null("TileMapLayer") as TileMapLayer
	if tml != null and tml.tile_set != null:
		for cell in tml.get_used_cells():
			if cell.x <= 0 or cell.y <= 0 or cell.x >= COLS - 1 or cell.y >= ROWS - 1:
				continue
			var src_id := tml.get_cell_source_id(cell)
			var src := tml.tile_set.get_source(src_id) as TileSetAtlasSource
			if src != null and src.texture != null:
				var tex_path := src.texture.resource_path
				var ac := tml.get_cell_atlas_coords(cell)
				if tex_path.ends_with("lava_anim.png") or (tex_path.ends_with("volcanoe_tiles.png") and ac.x >= 14):
					grid[cell.y][cell.x] = "~"
					_has_lava = true
		var saved_lava: Array = Game.room_states.get(room_id, {}).get("filled_lava", [])
		if not saved_lava.is_empty():
			for item in saved_lava:
				var fc: Vector2i = item
				if fc.x >= 0 and fc.y >= 0 and fc.x < COLS and fc.y < ROWS:
					grid[fc.y][fc.x] = "."
					if not (fc in filled_lava_cells):
						filled_lava_cells.append(fc)
		elif solved:
			for f in data.get("fill_on_solved", []):
				var fc := Vector2i(f[0], f[1])
				if fc.x >= 0 and fc.y >= 0 and fc.x < COLS and fc.y < ROWS:
					grid[fc.y][fc.x] = "."
					if not (fc in filled_lava_cells):
						filled_lava_cells.append(fc)

	# Puntos de spawn (ignorar si quedaron en (0, 0) sin colocar)
	if has_node("Spawns"):
		for marker in $Spawns.get_children():
			if marker is Node2D and marker.position != Vector2.ZERO:
				spawns[String(marker.name)] = marker.position

	# Puertas, compuertas, palancas e interruptores
	for child in structures.get_children():
		if child is Door:
			var c := pos_to_cell(child.position)
			if child.toggle_mode != "":
				toggle_gates.append(child)
				var start_open: bool = (child.toggle_mode == "lever_off")
				child.set_open(start_open, false)
				if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
					grid[c.y][c.x] = "." if start_open else "g"
			elif child.kind == "gate":
				gates.append(child)
				var gate_open_init: bool = (Game.has_any_upgrade() or Game.cleared_rooms.has(room_id)) if data["type"] == "forge" else solved
				if not gate_open_init and c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
					grid[c.y][c.x] = "g"
			else:
				child.entered.connect(_on_door_entered)
				if not doors.has(child.exit_key):
					doors[child.exit_key] = []
				doors[child.exit_key].append(child)
				var door_key: String = str(child.exit_key) if child.exit_key != "" else "."
				var cs: CollisionShape2D = child.get_node_or_null("CollisionShape2D") as CollisionShape2D
				if cs != null and cs.shape is RectangleShape2D:
					var half: Vector2 = (cs.shape as RectangleShape2D).size * 0.5 * child.scale.abs()
					var center: Vector2 = child.position + cs.position * child.scale
					var c_min := pos_to_cell(center - half)
					var c_max := pos_to_cell(center + half)
					for cy in range(maxi(c_min.y, 0), mini(c_max.y, ROWS - 1) + 1):
						for cx in range(maxi(c_min.x, 0), mini(c_max.x, COLS - 1) + 1):
							grid[cy][cx] = door_key
				elif c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
					grid[c.y][c.x] = door_key
		elif child is FloorLever:
			levers.append(child)
			child.toggled.connect(_on_lever_toggled.bind(child))
			var lc := pos_to_cell(child.position)
			if lc.x >= 0 and lc.y >= 0 and lc.x < COLS and lc.y < ROWS and grid[lc.y][lc.x] != "#":
				grid[lc.y][lc.x] = "O"
		elif child is TorchStand:
			_requires_torch = true
			torch_stand = child as TorchStand
			var saved_room: Dictionary = Game.room_states.get(room_id, {})
			if saved_room.has("torch_has_item"):
				torch_stand.set_has_torch(bool(saved_room["torch_has_item"]))
			elif solved:
				torch_stand.set_has_torch(false)
			var tc := pos_to_cell(child.position)
			if tc.x >= 0 and tc.y >= 0 and tc.x < COLS and tc.y < ROWS and grid[tc.y][tc.x] != "#":
				grid[tc.y][tc.x] = "O"
		elif child is ArrowSwitch:
			var saved_sw: Dictionary = Game.room_states.get(room_id, {}).get("switch_states", {})
			child.active = true if solved else bool(saved_sw.get(String(child.name), false))
			switches.append(child)
		elif child is UpgradeBench:
			upgrade_bench = child as UpgradeBench
			upgrade_bench.set_unlocked(solved, false)
			upgrade_bench.interacted.connect(func(_b: UpgradeBench) -> void: upgrade_bench_requested.emit())

	# Restaurar antorchas dejadas en el suelo si se guardo estado de la sala
	var saved_torches: Array = Game.room_states.get(room_id, {}).get("dropped_torches", [])
	for tp_item in saved_torches:
		var tp: Vector2 = tp_item
		drop_torch_at(tp, false)

	# Orbes de sellos frente a la compuerta (elementales o de totems)
	if has_node("SealOrbs"):
		for orb in $SealOrbs.get_children():
			if orb is Sprite2D:
				var elem := _detect_element(String(orb.name))
				if elem != "":
					seal_orbs[elem] = orb
					_set_seal_orb(elem, solved)
				else:
					totem_orbs.append(orb)

	# Totems vinculados (puzle de engranajes / luces)
	var totems_node := entities.get_node_or_null("Totems")
	if totems_node != null:
		var saved_totems: Dictionary = Game.room_states.get(room_id, {}).get("totem_states", {})
		for child in totems_node.get_children():
			if child is RuneTotem:
				var t := child as RuneTotem
				totems.append(t)
				t.interacted.connect(_on_totem_interacted)
				if solved:
					t.set_lit(true, false)
					t.locked = true
				elif saved_totems.has(String(t.name)):
					t.set_lit(bool(saved_totems[String(t.name)]), false)
				var tc := pos_to_cell(t.position)
				if tc.x >= 0 and tc.y >= 0 and tc.x < COLS and tc.y < ROWS and grid[tc.y][tc.x] != "#":
					grid[tc.y][tc.x] = "O"
		_build_totem_conduits()
		_update_totem_visuals()

	# Placas de presion (se dibuja el sprite encima del TileMapLayer)
	if has_node("Plates"):
		for marker in $Plates.get_children():
			if marker is Node2D:
				var c := pos_to_cell(marker.position)
				if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
					plates.append(c)
					var elem := _detect_element(String(marker.name))
					plate_colors[c] = elem
					grid[c.y][c.x] = "T"
					var spr := Sprite2D.new()
					if elem != "" and ELEM_INDEX.has(elem):
						spr.texture = TEX_ELEM_PLATES
						spr.hframes = 6
						spr.frame = int(ELEM_INDEX[elem]) * 2 + (1 if solved else 0)
					else:
						spr.texture = TEX_PLATE
						spr.modulate = Color(0.75, 0.9, 0.75) if solved else Color.WHITE
					spr.position = cell_to_pos(c)
					structures.add_child(spr)
					plate_sprites[c] = spr
					if solved:
						plates_pressed[c] = true

	# Obstaculos manuales (pilares, braseros, rocas, muros): marcar en rejilla como "O"
	# (ya tienen su propio StaticBody2D; asi _build_walls no genera cajas 32x32 fantasma desfasadas)
	var obs_node := get_node_or_null("Obstacles")
	if obs_node == null:
		obs_node = entities.get_node_or_null("Obstacles")
	if obs_node != null:
		for obs in obs_node.get_children():
			if obs is StaticBody2D:
				var ocs: CollisionShape2D = obs.get_node_or_null("CollisionShape2D") as CollisionShape2D
				if ocs != null and ocs.shape is RectangleShape2D:
					var half: Vector2 = (ocs.shape as RectangleShape2D).size * 0.5 * obs.scale.abs() - Vector2(2.0, 2.0)
					var center: Vector2 = obs.position + ocs.position * obs.scale
					var c_min := pos_to_cell(center - half)
					var c_max := pos_to_cell(center + half)
					for cy in range(maxi(c_min.y, 0), mini(c_max.y, ROWS - 1) + 1):
						for cx in range(maxi(c_min.x, 0), mini(c_max.x, COLS - 1) + 1):
							if grid[cy][cx] != "#":
								grid[cy][cx] = "O"
				else:
					var c := pos_to_cell(obs.position)
					if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS and grid[c.y][c.x] != "#":
						grid[c.y][c.x] = "O"

	# Bloques y objetos en Entities (restaura posiciones guardadas o estado resuelto)
	var saved_state: Dictionary = Game.room_states.get(room_id, {})
	var saved_blocks: Dictionary = saved_state.get("block_cells", {})
	var has_saved_blocks: bool = saved_state.has("block_cells")
	var block_idx := 0
	var fill_idx := 0
	for child in entities.get_children():
		if child is Block:
			var b := child as Block
			var bname := String(b.name)
			var target_cell: Vector2i = pos_to_cell(b.position)
			var on_plate := false
			if has_saved_blocks:
				if saved_blocks.has(bname):
					target_cell = saved_blocks[bname]
					var pcol: String = plate_colors.get(target_cell, "")
					on_plate = target_cell in plates and (pcol == "" or pcol == b.rune_color)
				elif fill_idx < filled_lava_cells.size():
					b.setup(self, filled_lava_cells[fill_idx])
					b.set_sunken()
					fill_idx += 1
					block_idx += 1
					continue
			elif solved and b.rune_color != "":
				for p in plates:
					if plate_colors.get(p, "") == b.rune_color:
						target_cell = p
						on_plate = true
						break
			elif solved and block_idx < plates.size():
				target_cell = plates[block_idx]
				on_plate = true
			elif solved and fill_idx < filled_lava_cells.size():
				b.setup(self, filled_lava_cells[fill_idx])
				b.set_sunken()
				fill_idx += 1
				block_idx += 1
				continue
			b.setup(self, target_cell)
			b.set_lit(on_plate)
			blocks.append(b)
			block_idx += 1
		elif child is BreakableJar:
			_register_jar(child as BreakableJar)
		elif child is UpgradeBench:
			upgrade_bench = child as UpgradeBench
			upgrade_bench.set_unlocked(solved, false)
			upgrade_bench.interacted.connect(func(_b: UpgradeBench) -> void: upgrade_bench_requested.emit())

	# Jarrones agrupados dentro de Entities/Jars
	var jars_node := entities.get_node_or_null("Jars")
	if jars_node != null:
		for child in jars_node.get_children():
			if child is BreakableJar:
				_register_jar(child as BreakableJar)

	# Restaurar monedas que quedaron en el suelo sin recoger al salir de la sala
	var saved_coins: Array = saved_state.get("dropped_coins", [])
	for cp_item in saved_coins:
		var cp: Vector2 = cp_item
		spawn_coin(cp, cp, false)

	# Cristales de escarcha en secuencia (puzle de la Forja de Hielo)
	var crystals_node := entities.get_node_or_null("Crystals")
	if crystals_node != null:
		for child in crystals_node.get_children():
			if child is FrostCrystal:
				var fc := child as FrostCrystal
				frost_crystals.append(fc)
				fc.struck.connect(_on_crystal_struck)
		frost_crystals.sort_custom(func(a: FrostCrystal, b: FrostCrystal) -> bool: return a.order_index < b.order_index)
		if solved:
			crystal_progress = frost_crystals.size()
			for item in frost_crystals:
				var fc := item as FrostCrystal
				if fc != null:
					fc.set_active(true, false)
					fc.locked = true
		_build_frost_conduits()
		_update_frost_conduits()

	# Puzzle optico: emisor de escarcha, espejos rotables y cristales condensadores
	beam_emitter = structures.get_node_or_null("BeamEmitter") as Node2D
	var mirrors_node := entities.get_node_or_null("Mirrors")
	if mirrors_node != null:
		var saved_mirrors: Dictionary = saved_state.get("mirror_modes", {})
		for child in mirrors_node.get_children():
			if child is FrostMirror:
				var fm := child as FrostMirror
				frost_mirrors.append(fm)
				mirror_by_cell[pos_to_cell(fm.position)] = fm
				fm.rotated.connect(_on_mirror_rotated)
				if solved:
					fm.set_mode(fm.solved_mode, false)
					fm.locked = true
				elif saved_mirrors.has(String(fm.name)):
					fm.set_mode(int(saved_mirrors[String(fm.name)]), false)
	var condensers_node := entities.get_node_or_null("Condensers")
	if condensers_node != null:
		for child in condensers_node.get_children():
			if child is FrostCrystal:
				var cond := child as FrostCrystal
				frost_condensers.append(cond)
				condenser_by_cell[pos_to_cell(cond.position)] = cond

	# Elementos de sala de jefe final (Ignis-Kael, escudos de obsidiana y runas de sello)
	var shields_node := structures.get_node_or_null("Shields")
	if shields_node != null:
		for child in shields_node.get_children():
			if child is BossShield:
				var bs := child as BossShield
				boss_shields.append(bs)
				if Game.cleared_rooms.has(room_id) or Game.boss_phase_checkpoint >= 3:
					bs.set_raised(false, false)
	var runes_node := entities.get_node_or_null("Runes")
	if runes_node != null:
		for child in runes_node.get_children():
			if child is BossRune:
				var br := child as BossRune
				boss_runes.append(br)
				br.activated.connect(_on_boss_rune_activated)
	var gates_node := structures.get_node_or_null("SpawnGates")
	if gates_node != null:
		for child in gates_node.get_children():
			if child is BossSpawnGate:
				boss_spawn_gates.append(child as BossSpawnGate)
	var boss_node := entities.get_node_or_null("VolcanicBoss") as VolcanicBoss
	if boss_node != null:
		if Game.cleared_rooms.has(room_id):
			boss_node.queue_free()
		else:
			boss = boss_node
			boss.phase_entered.connect(_on_boss_phase_entered)
			boss.shield_window_ended.connect(_on_boss_shield_window_ended)
			boss.died.connect(_on_boss_died)

	# Puntos de aparicion de enemigos para salas manuales de combate
	if not Game.cleared_rooms.has(room_id) and has_node("EnemySpawns"):
		for marker in $EnemySpawns.get_children():
			if marker is Node2D:
				var mname := String(marker.name).to_lower()
				var kind := "m"
				if mname.begins_with("tiki"):
					kind = "k"
				elif mname.contains("hound"):
					kind = "h"
				enemy_spawns.append({"cell": pos_to_cell(marker.position), "kind": kind})

	_build_walls()
	if beam_emitter != null:
		_build_frost_beam_nodes()
		_update_frost_beam(false)


func _parse_layout() -> void:
	var solved := Game.solved_rooms.has(room_id)
	var cleared := Game.cleared_rooms.has(room_id)
	var fill_cells: Array = []
	for f in data.get("fill_on_solved", []):
		fill_cells.append(Vector2i(f[0], f[1]))
	var layout: Array = data["layout"]
	var pickups := {"W": "sword", "R": "bow", "E": "emerald", "H": "heart"}

	for y in ROWS:
		var row: Array = []
		var line: String = layout[y]
		for x in COLS:
			var ch: String = line[x]
			var cell := Vector2i(x, y)
			var store := ch
			match ch:
				"a", "b", "c", "d":
					spawns[ch] = cell_to_pos(cell)
					store = "."
				"B":
					store = "."
					if not solved:
						_spawn_block(cell)
				"T":
					if solved:
						store = "."
					else:
						plates.append(cell)
				"S":
					_spawn_switch(cell, solved)
				"g":
					_spawn_door(cell, "gate", "")
					if solved:
						store = "."
				"~":
					if solved and cell in fill_cells:
						store = "."
					else:
						_has_lava = true
				"m", "k":
					store = "."
					if not cleared:
						enemy_spawns.append({"cell": cell, "kind": ch})
				"W", "R", "E", "H":
					store = "A" if ch == "E" else ("." if ch == "H" else "P")
					_spawn_pickup(cell, pickups[ch])
				_:
					if ch.is_valid_int():
						_spawn_door(cell, "door", ch)
			row.append(store)
		grid.append(row)


func _spawn_door(cell: Vector2i, kind: String, key: String) -> void:
	var d: Door = DOOR_SCENE.instantiate()
	d.kind = kind
	d.exit_key = key
	d.position = cell_to_pos(cell)
	structures.add_child(d)
	if kind == "gate":
		gates.append(d)
	else:
		d.entered.connect(_on_door_entered)
		if not doors.has(key):
			doors[key] = []
		doors[key].append(d)


func _spawn_block(cell: Vector2i) -> void:
	var b: Block = BLOCK_SCENE.instantiate()
	b.setup(self, cell)
	entities.add_child(b)
	blocks.append(b)


func _spawn_switch(cell: Vector2i, solved: bool) -> void:
	var s: ArrowSwitch = SWITCH_SCENE.instantiate()
	s.position = cell_to_pos(cell)
	s.active = solved
	structures.add_child(s)
	switches.append(s)


func _spawn_pickup(cell: Vector2i, item: String) -> void:
	var key := "%s:%d,%d" % [room_id, cell.x, cell.y]
	if Game.taken_items.has(key):
		return
	var p: Pickup = PICKUP_SCENE.instantiate()
	p.item_id = item
	p.key = key
	p.position = cell_to_pos(cell)
	entities.add_child(p)


## Fusiona las casillas de pared en pocos rectangulos (evita que el jugador se "enganche").
func _build_walls() -> void:
	var body := StaticBody2D.new()
	body.name = "Walls"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var visited: Array = []
	for y in ROWS:
		visited.append([])
		for x in COLS:
			visited[y].append(false)
	for y in ROWS:
		for x in COLS:
			if grid[y][x] != "#" or visited[y][x]:
				continue
			var w := 1
			while x + w < COLS and grid[y][x + w] == "#" and not visited[y][x + w]:
				w += 1
			var h := 1
			var can_grow := true
			while can_grow and y + h < ROWS:
				for i in w:
					if grid[y + h][x + i] != "#" or visited[y + h][x + i]:
						can_grow = false
						break
				if can_grow:
					h += 1
			for j in h:
				for i in w:
					visited[y + j][x + i] = true
			var shape := RectangleShape2D.new()
			shape.size = Vector2(w * TILE, h * TILE)
			var cs := CollisionShape2D.new()
			cs.shape = shape
			cs.position = Vector2(x * TILE + w * TILE / 2.0, y * TILE + h * TILE / 2.0)
			body.add_child(cs)


func _apply_initial_state() -> void:
	puzzle_done = Game.solved_rooms.has(room_id)
	for key in doors:
		for d in doors[key]:
			d.set_open(true, false)
	if data["type"] == "forge":
		forge_gates_open = Game.has_any_upgrade() or Game.cleared_rooms.has(room_id)
		for g in gates:
			g.set_open(forge_gates_open, false)
		if Game.cleared_rooms.has(room_id):
			state = State.DONE
		else:
			for d in doors.get("2", []):
				d.set_open(false, false)
			state = State.WAITING if forge_gates_open else State.IDLE
		return
	for g in gates:
		g.set_open(puzzle_done, false)
	match data["type"]:
		"puzzle":
			_update_locks(false)
		"combat":
			if Game.cleared_rooms.has(room_id):
				state = State.DONE
			else:
				state = State.WAITING
				# Bloquea la salida de avance desde el inicio para no pasar sin pelear
				for d in doors.get("2", []):
					d.set_open(false, false)
		"boss":
			if Game.cleared_rooms.has(room_id):
				state = State.DONE
				_apply_boss_blackout(false)
			else:
				state = State.WAITING
				for d in doors.get("2", []):
					d.set_open(false, false)
		_:
			state = State.DONE


func _place_player() -> void:
	if player == null:
		return
	var pos: Vector2 = spawns.get(spawn_key, spawns.get("a", Vector2(COLS * TILE / 2.0, ROWS * TILE / 2.0)))
	entry_pos = pos
	player.room = self
	player.global_position = pos
	player.last_safe_pos = pos
	entities.add_child(player)
	if boss != null:
		boss.setup(player)
	var should_spawn_enemies: bool = (data["type"] != "boss") and (state == State.WAITING or (data["type"] == "forge" and state == State.IDLE and not Game.cleared_rooms.has(room_id)))
	if should_spawn_enemies:
		_spawn_enemies()
	if not puzzle_done and not Game.cleared_rooms.has(room_id) and data.has("hint") and data["hint"] != "":
		get_tree().create_timer(1.2).timeout.connect(func():
			if is_inside_tree():
				Game.show_message(data["hint"])
		)


func save_room_state() -> void:
	var st: Dictionary = {}
	if not filled_lava_cells.is_empty():
		st["filled_lava"] = filled_lava_cells.duplicate()
	if not blocks.is_empty() or not filled_lava_cells.is_empty():
		var bc: Dictionary = {}
		for item in blocks:
			var b := item as Block
			if b != null and is_instance_valid(b):
				bc[String(b.name)] = b.cell
		st["block_cells"] = bc
	if not totems.is_empty():
		var ts: Dictionary = {}
		for item in totems:
			var t := item as RuneTotem
			if t != null and is_instance_valid(t):
				ts[String(t.name)] = t.is_lit
		st["totem_states"] = ts
	if not switches.is_empty():
		var sw: Dictionary = {}
		for item in switches:
			var s := item as ArrowSwitch
			if s != null and is_instance_valid(s):
				sw[String(s.name)] = s.active
		st["switch_states"] = sw
	if not frost_mirrors.is_empty():
		var mm: Dictionary = {}
		for item in frost_mirrors:
			var fm := item as FrostMirror
			if fm != null and is_instance_valid(fm):
				mm[String(fm.name)] = fm.mode
		st["mirror_modes"] = mm
	if torch_stand != null and is_instance_valid(torch_stand):
		var stand_has_torch: bool = torch_stand.has_torch or (player != null and player.has_torch)
		st["torch_has_item"] = stand_has_torch
	if not dropped_torch_positions.is_empty():
		st["dropped_torches"] = dropped_torch_positions.duplicate()
	var coin_positions: Array[Vector2] = []
	for item in active_coins:
		var cd := item as CoinDrop
		if cd != null and is_instance_valid(cd):
			coin_positions.append(cd.global_position)
	if not coin_positions.is_empty():
		st["dropped_coins"] = coin_positions
	if st.is_empty():
		Game.room_states.erase(room_id)
	else:
		Game.room_states[room_id] = st


func _register_jar(jar: BreakableJar) -> void:
	jar.room = self
	jar.jar_key = "%s:%s" % [room_id, String(jar.name)]
	jars.append(jar)
	if Game.broken_jars.has(jar.jar_key):
		jar.set_broken_instant()


func spawn_coin(origin: Vector2, landing: Vector2, launch: bool = true) -> CoinDrop:
	var coin: CoinDrop = COIN_DROP_SCENE.instantiate()
	coin.collected.connect(_on_coin_collected)
	entities.add_child(coin)
	active_coins.append(coin)
	if launch:
		coin.launch_from(origin, landing)
	else:
		coin.place_resting(landing)
	return coin


func _on_coin_collected(coin: CoinDrop) -> void:
	active_coins.erase(coin)


# --- Puzzles y puertas ---------------------------------------------------------------------
func _update_locks(announce: bool) -> void:
	if data["type"] != "puzzle":
		return
	var req: String = data.get("requires_item", "")
	var unlocked := puzzle_done and (req == "" or Game.has_item(req))
	var any_locked := false
	for key in data.get("locked_exits", []):
		any_locked = true
		for d in doors.get(key, []):
			d.set_open(unlocked, announce)
	if announce and any_locked and unlocked and not _unlock_announced:
		_unlock_announced = true
		Game.show_message("La puerta se abrió.")


func _on_item_collected(_item_id: String) -> void:
	_update_locks(true)


func _solve_puzzle() -> void:
	puzzle_done = true
	puzzle_solved_frame = Engine.get_physics_frames()
	Game.solved_rooms[room_id] = true
	for g in gates:
		g.set_open(true)
		var c := pos_to_cell(g.position)
		if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
			grid[c.y][c.x] = "."   # la casilla de la compuerta pasa a ser transitable
	Game.show_message("¡Se abrió una compuerta!")
	_update_locks(true)


func _unsolve_puzzle() -> void:
	puzzle_done = false
	_unlock_announced = false
	Game.solved_rooms.erase(room_id)
	for g in gates:
		g.set_open(false)
		var c := pos_to_cell(g.position)
		if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
			grid[c.y][c.x] = "g"
	Game.show_message("La compuerta se cerró.")
	_update_locks(true)


func _on_door_entered(exit_key: String) -> void:
	if state == State.COMBAT:
		return
	var ex: Dictionary = data["exits"].get(exit_key, {})
	if ex.is_empty():
		return
	exit_requested.emit(ex["room"], ex["spawn"])


# --- Combate -------------------------------------------------------------------------------
func _spawn_enemies() -> void:
	enemies_alive = enemy_spawns.size()
	for s in enemy_spawns:
		var scene: PackedScene = SLIME_SCENE
		if s["kind"] == "k":
			scene = TIKI_SCENE
		elif s["kind"] == "h":
			scene = HOUND_SCENE
		var e: Enemy = scene.instantiate()
		e.position = cell_to_pos(s["cell"])
		e.setup(player)
		e.died.connect(_on_enemy_died)
		entities.add_child(e)
	if enemies_alive == 0:
		_clear_room()


func _start_combat() -> void:
	if state != State.WAITING:
		return
	state = State.COMBAT
	for key in doors:
		for d in doors[key]:
			d.set_open(false)
	if data["type"] == "boss":
		if boss != null and is_instance_valid(boss):
			var start_phase := clampi(Game.boss_phase_checkpoint, 1, 3)
			boss.start_fight(start_phase)
			if start_phase == 1:
				Game.show_message("¡IGNIS-KAEL DESPIERTA! Activa las runas doradas para derribar sus escudos.", 3.8)
			elif start_phase == 2:
				Game.show_message("¡Retomando FASE II: EL INVOCADOR MAGMÁTICO! ¡Derrota las oleadas!", 3.6)
			else:
				Game.show_message("¡Retomando FASE III: IGNIS-KAEL DESATADO! ¡Acaba con el Coloso!", 3.6)
		else:
			_clear_room()
		return
	if data["type"] == "forge":
		_spawn_fire_barrier()
	if enemies_alive <= 0:
		_clear_room()
	else:
		var msg := "¡Una barrera de fuego cierra el paso! ¡Derrota a los Sabuesos de Lava!" if data["type"] == "forge" else "¡Derrota a todos los enemigos!"
		Game.show_message(msg, 3.6)


func _spawn_fire_barrier() -> void:
	if _fire_barrier != null and is_instance_valid(_fire_barrier):
		return
	_fire_barrier = FireBarrier.new()
	_fire_barrier.position = Vector2(15.0 * TILE + TILE * 0.5, 8.0 * TILE + TILE * 0.5)
	structures.add_child(_fire_barrier)
	for gy in [7, 8, 9]:
		grid[gy][15] = "g"


func on_upgrade_forged(upgrade_label: String) -> void:
	if data["type"] != "forge":
		Game.show_message("¡%s forjada con poder de hielo!" % upgrade_label, 3.0)
		return
	var just_opened := not forge_gates_open
	forge_gates_open = true
	for g in gates:
		g.set_open(true, true)
		var c := pos_to_cell(g.position)
		if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
			grid[c.y][c.x] = "."
	if state == State.IDLE and not Game.cleared_rooms.has(room_id):
		state = State.WAITING
	if just_opened and not Game.cleared_rooms.has(room_id):
		Game.show_message("¡%s forjada! Las compuertas se abren: cruza para enfrentar a los Sabuesos de Lava." % upgrade_label, 4.0)
	else:
		Game.show_message("¡%s forjada con poder de hielo!" % upgrade_label, 3.0)


func _on_enemy_died(_enemy: Enemy) -> void:
	enemies_alive -= 1
	if enemies_alive <= 0 and state in [State.IDLE, State.WAITING, State.COMBAT]:
		_clear_room()


func _clear_room() -> void:
	state = State.DONE
	Game.cleared_rooms[room_id] = true
	if _fire_barrier != null and is_instance_valid(_fire_barrier):
		_fire_barrier.extinguish()
		_fire_barrier = null
		for gy in [7, 8, 9]:
			grid[gy][15] = "."
	for key in doors:
		for d in doors[key]:
			d.set_open(true)
	var msg := "¡Sabuesos derrotados! La barrera de fuego se apaga y puedes volver o avanzar." if data["type"] == "forge" else "Sala despejada."
	Game.show_message(msg, 3.6)


# --- Bucle ---------------------------------------------------------------------------------
func _physics_process(_delta: float) -> void:
	if state == State.WAITING and player != null:
		if data["type"] == "forge":
			if player.global_position.x > 16.25 * TILE:
				_start_combat()
		elif player.global_position.distance_to(entry_pos) > TILE * 2.0:
			_start_combat()
	if plates.size() > 0 or (not puzzle_done and switches.size() > 0):
		_check_puzzle()


# --- Puzle de cristales de escarcha (Room 06) ----------------------------------------------
func _build_frost_conduits() -> void:
	if frost_crystals.is_empty():
		return
	var holder := get_node_or_null("FloorDecor") as Node2D
	if holder == null:
		holder = Node2D.new()
		holder.name = "FrostConduits"
		holder.z_index = -2
		add_child(holder)
	var points_nodes: Array[Node2D] = []
	for item in frost_crystals:
		var fc := item as FrostCrystal
		if fc != null:
			points_nodes.append(fc)
	if upgrade_bench != null:
		points_nodes.append(upgrade_bench)
	for i in range(points_nodes.size() - 1):
		var a := points_nodes[i]
		var b := points_nodes[i + 1]
		var groove := Line2D.new()
		groove.width = 8.0
		groove.default_color = Color(0.10, 0.14, 0.22, 0.80)
		groove.begin_cap_mode = Line2D.LINE_CAP_ROUND
		groove.end_cap_mode = Line2D.LINE_CAP_ROUND
		groove.points = PackedVector2Array([a.position, b.position])
		holder.add_child(groove)

		var glow := Line2D.new()
		glow.width = 3.5
		glow.default_color = Color(0.24, 0.42, 0.62, 0.72)
		glow.begin_cap_mode = Line2D.LINE_CAP_ROUND
		glow.end_cap_mode = Line2D.LINE_CAP_ROUND
		glow.points = PackedVector2Array([a.position, b.position])
		holder.add_child(glow)
		frost_conduits.append(glow)


func _update_frost_conduits() -> void:
	for i in frost_conduits.size():
		var line := frost_conduits[i] as Line2D
		if line == null:
			continue
		var lit := crystal_progress > i and (i < frost_crystals.size() - 1 or crystal_progress >= frost_crystals.size())
		if i < crystal_progress:
			line.default_color = Color(0.45, 0.92, 1.0, 0.96) if (i < crystal_progress - 1 or crystal_progress >= frost_crystals.size()) else Color(0.32, 0.72, 0.94, 0.78)
		else:
			line.default_color = Color(0.20, 0.30, 0.44, 0.65)
		if lit:
			line.width = 4.0
		else:
			line.width = 3.0


func _on_crystal_struck(crystal: FrostCrystal) -> void:
	if puzzle_done or crystal.locked:
		return
	if crystal.order_index == crystal_progress + 1:
		crystal.set_active(true, true)
		crystal_progress += 1
		_update_frost_conduits()
		if crystal_progress >= frost_crystals.size():
			puzzle_done = true
			Game.solved_rooms[room_id] = true
			for item in frost_crystals:
				var fc := item as FrostCrystal
				if fc != null:
					fc.locked = true
			if upgrade_bench != null:
				upgrade_bench.set_unlocked(true, true)
			Game.show_message("¡Sello de escarcha resuelto! La Mesa de Mejoras está lista (pulsa E).", 4.0)
		else:
			Game.show_message("Cristal %d/%d activado." % [crystal_progress, frost_crystals.size()], 1.4)
	elif not crystal.active:
		crystal_progress = 0
		for item in frost_crystals:
			var fc := item as FrostCrystal
			if fc != null:
				fc.set_active(false, false)
				fc.flash_error()
		_update_frost_conduits()
		Game.show_message("¡Orden incorrecto! Activa los cristales del I al IV.", 2.6)


func _check_puzzle() -> void:
	var all_ok := true
	var changed := false
	var active_count := 0
	for p in plates:
		var req_elem: String = plate_colors.get(p, "")
		var b := block_at(p)
		var has_block := b != null and not b.busy
		var pressed := has_block and (req_elem == "" or b.rune_color == req_elem)
		if has_block and not pressed and not _wrong_plate_warned:
			_wrong_plate_warned = true
			Game.show_message("Cada bloque elemental debe ir en la placa de su mismo color y símbolo.")
		if pressed:
			active_count += 1
		if plates_pressed.get(p, false) != pressed:
			plates_pressed[p] = pressed
			if plate_sprites.has(p) and is_instance_valid(plate_sprites[p]):
				var pspr: Sprite2D = plate_sprites[p]
				if req_elem != "" and ELEM_INDEX.has(req_elem):
					pspr.frame = int(ELEM_INDEX[req_elem]) * 2 + (1 if pressed else 0)
					_set_seal_orb(req_elem, pressed)
					if pressed and active_count < plates.size():
						var ename: String = ELEM_NAMES.get(req_elem, req_elem)
						Game.show_message("¡Sello de %s activado!" % ename, 2.0)
				else:
					pspr.modulate = Color(0.75, 0.9, 0.75) if pressed else Color.WHITE
			changed = true
		if not pressed:
			all_ok = false
	for item in blocks:
		var b := item as Block
		if b != null and is_instance_valid(b):
			var pcol: String = plate_colors.get(b.cell, "")
			var on_valid_plate: bool = not b.busy and b.cell in plates and (pcol == "" or pcol == b.rune_color)
			b.set_lit(on_valid_plate)
	for s in switches:
		if not s.active:
			all_ok = false
	if changed:
		queue_redraw()
	if all_ok and not puzzle_done:
		_solve_puzzle()
	elif not all_ok and puzzle_done:
		_unsolve_puzzle()


func _detect_element(node_name: String) -> String:
	var low := node_name.to_lower()
	if low.contains("fire") or low.contains("fuego"):
		return "fire"
	if low.contains("earth") or low.contains("tierra"):
		return "earth"
	if low.contains("water") or low.contains("agua"):
		return "water"
	return ""


func _set_seal_orb(elem: String, lit: bool) -> void:
	if not seal_orbs.has(elem):
		return
	var orb: Sprite2D = seal_orbs[elem]
	if not is_instance_valid(orb):
		return
	orb.frame = (int(ELEM_INDEX[elem]) + 1) if lit else 0
	var ol := orb.get_node_or_null("PointLight2D") as PointLight2D
	if ol != null:
		ol.visible = lit


func _on_lever_toggled(is_on: bool, lever: FloorLever) -> void:
	# Evitar atrapar a Jacobo o a un bloque dentro de una compuerta que va a subir
	for item in toggle_gates:
		var g := item as Door
		if g == null:
			continue
		var will_open: bool = is_on if g.toggle_mode == "lever_on" else not is_on
		if not will_open:
			var gc := pos_to_cell(g.position)
			if block_at(gc) != null or (player != null and pos_to_cell(player.global_position) == gc):
				lever.set_state(not is_on)
				Game.show_message("¡Despeja la reja antes de accionar la palanca!", 2.0)
				return
	for item in toggle_gates:
		var g := item as Door
		if g == null:
			continue
		var will_open: bool = is_on if g.toggle_mode == "lever_on" else not is_on
		g.set_open(will_open)
		var gc := pos_to_cell(g.position)
		if gc.x >= 0 and gc.y >= 0 and gc.x < COLS and gc.y < ROWS:
			grid[gc.y][gc.x] = "." if will_open else "g"
	if is_on:
		Game.show_message("Palanca activada: cámara oeste abierta, paso sureste cerrado.", 2.4)
	else:
		Game.show_message("Palanca desactivada: paso sureste abierto, cámara oeste cerrada.", 2.4)


func _build_totem_conduits() -> void:
	if totems.is_empty():
		return
	var holder := get_node_or_null("FloorDecor") as Node2D
	if holder == null:
		holder = Node2D.new()
		holder.name = "TotemConduits"
		holder.z_index = -2
		add_child(holder)
	var seen: Dictionary = {}
	for item in totems:
		var a := item as RuneTotem
		if a == null:
			continue
		for np in a.linked_totems:
			var b := a.get_node_or_null(np) as RuneTotem
			if b == null or b == a:
				continue
			var id_a := a.get_instance_id()
			var id_b := b.get_instance_id()
			var pair_key := "%d_%d" % [mini(id_a, id_b), maxi(id_a, id_b)]
			if seen.has(pair_key):
				continue
			seen[pair_key] = true

			# Surco de piedra tallada en el suelo
			var groove := Line2D.new()
			groove.width = 10.0
			groove.default_color = Color(0.14, 0.09, 0.08, 0.85)
			groove.begin_cap_mode = Line2D.LINE_CAP_ROUND
			groove.end_cap_mode = Line2D.LINE_CAP_ROUND
			groove.points = PackedVector2Array([a.position, b.position])
			holder.add_child(groove)

			# Linea de energia rúnica interior
			var glow := Line2D.new()
			glow.width = 4.0
			glow.default_color = Color(0.32, 0.21, 0.18, 0.8)
			glow.begin_cap_mode = Line2D.LINE_CAP_ROUND
			glow.end_cap_mode = Line2D.LINE_CAP_ROUND
			glow.points = PackedVector2Array([a.position, b.position])
			holder.add_child(glow)

			totem_conduits.append({"a": a, "b": b, "line": glow})


func _on_totem_interacted(totem: RuneTotem) -> void:
	if puzzle_done or totem.locked:
		return
	if _requires_torch and player != null and not player.has_torch:
		Game.show_message("Necesitas la antorcha encendida para activar los tótems.", 2.4)
		return
	var affected: Array[RuneTotem] = [totem]
	for np in totem.linked_totems:
		var other := totem.get_node_or_null(np) as RuneTotem
		if other != null and not (other in affected):
			affected.append(other)
	var any_lit := false
	for t in affected:
		var next_lit := not t.is_lit
		t.set_lit(next_lit, true)
		if next_lit:
			any_lit = true
	if any_lit:
		Game.play_sound(LIGHT_TORCH_SOUND, false, 0.0, 0.05, 0.12)

	# Pulso brillante en los canales conectados al totem pulsado
	for c_dict in totem_conduits:
		var ta := c_dict["a"] as RuneTotem
		var tb := c_dict["b"] as RuneTotem
		var line := c_dict["line"] as Line2D
		if line != null and (ta == totem or tb == totem):
			line.default_color = Color(1.0, 0.94, 0.58, 1.0)
			line.width = 6.5
			var tw := create_tween().set_parallel(true)
			tw.tween_property(line, "width", 4.0, 0.28).set_trans(Tween.TRANS_SINE)
			tw.tween_property(line, "default_color", _conduit_target_color(ta, tb), 0.28)

	_update_totem_visuals(totem)

	var all_lit := true
	for item in totems:
		var t := item as RuneTotem
		if t != null and not t.is_lit:
			all_lit = false
			break
	if all_lit:
		for item in totems:
			var t := item as RuneTotem
			if t != null:
				t.locked = true
		_solve_puzzle()
		if _requires_torch and player != null and player.has_torch:
			player.set_torch(false)
			drop_torch_at(player.global_position + Vector2(player.facing) * 14.0, false)
			Game.show_message("¡Todos los tótems arden! Jacobo suelta la antorcha y la reja se abre.", 3.2)


func drop_torch_at(world_pos: Vector2, announce: bool = true) -> void:
	if not (world_pos in dropped_torch_positions):
		dropped_torch_positions.append(world_pos)
	var holder := Node2D.new()
	holder.global_position = world_pos
	holder.z_index = -1
	var spr := Sprite2D.new()
	spr.texture = TEX_HAND_TORCH
	spr.scale = Vector2(0.85, 0.85)
	spr.rotation_degrees = 62.0
	holder.add_child(spr)
	var fx := FIRE_PARTICLES_SCENE.instantiate() as CPUParticles2D
	if fx != null:
		fx.position = Vector2(7.0, -4.0)
		fx.amount = 6
		fx.emission_rect_extents = Vector2(2, 1)
		fx.scale_amount_max = 1.8
		holder.add_child(fx)
	var light := PointLight2D.new()
	light.position = Vector2(7.0, -4.0)
	light.color = Color(1.0, 0.58, 0.2, 1.0)
	light.energy = 1.2
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	light.texture = tex
	light.texture_scale = 1.5
	holder.add_child(light)
	structures.add_child(holder)
	if announce:
		Game.show_message("Soltaste la antorcha.", 1.8)


func _conduit_target_color(a: RuneTotem, b: RuneTotem) -> Color:
	if a.is_lit and b.is_lit:
		return Color(1.0, 0.56, 0.16, 0.95)
	if a.is_lit or b.is_lit:
		return Color(0.62, 0.34, 0.18, 0.72)
	return Color(0.28, 0.19, 0.17, 0.75)


func _update_totem_visuals(skip_pulse_for: RuneTotem = null) -> void:
	for c_dict in totem_conduits:
		var ta := c_dict["a"] as RuneTotem
		var tb := c_dict["b"] as RuneTotem
		var line := c_dict["line"] as Line2D
		if line != null and ta != skip_pulse_for and tb != skip_pulse_for:
			line.default_color = _conduit_target_color(ta, tb)
	var lit_count := 0
	for item in totems:
		var t := item as RuneTotem
		if t != null and t.is_lit:
			lit_count += 1
	for i in totem_orbs.size():
		var orb := totem_orbs[i] as Sprite2D
		if orb == null or not is_instance_valid(orb):
			continue
		var on := i < lit_count
		orb.frame = 1 if on else 0
		var ol := orb.get_node_or_null("PointLight2D") as PointLight2D
		if ol != null:
			ol.visible = on


# --- Puzzle optico de Rayo de Escarcha y Espejos (Room 06) ---------------------------------
func _build_frost_beam_nodes() -> void:
	_beam_aura = Line2D.new()
	_beam_aura.z_index = 6
	_beam_aura.width = 12.0
	_beam_aura.default_color = Color(0.24, 0.78, 1.0, 0.34)
	_beam_aura.joint_mode = Line2D.LINE_JOINT_ROUND
	_beam_aura.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_beam_aura.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_beam_aura)

	_beam_mid = Line2D.new()
	_beam_mid.z_index = 7
	_beam_mid.width = 5.4
	_beam_mid.default_color = Color(0.46, 0.92, 1.0, 0.90)
	_beam_mid.joint_mode = Line2D.LINE_JOINT_ROUND
	_beam_mid.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_beam_mid.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_beam_mid)

	_beam_core = Line2D.new()
	_beam_core.z_index = 8
	_beam_core.width = 2.2
	_beam_core.default_color = Color(0.95, 0.99, 1.0, 1.0)
	_beam_core.joint_mode = Line2D.LINE_JOINT_ROUND
	_beam_core.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_beam_core.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_beam_core)

	_beam_tip_fx = CPUParticles2D.new()
	_beam_tip_fx.z_index = 9
	_beam_tip_fx.amount = 10
	_beam_tip_fx.lifetime = 0.36
	_beam_tip_fx.spread = 180.0
	_beam_tip_fx.gravity = Vector2.ZERO
	_beam_tip_fx.initial_velocity_min = 18.0
	_beam_tip_fx.initial_velocity_max = 52.0
	_beam_tip_fx.scale_amount_min = 1.6
	_beam_tip_fx.scale_amount_max = 3.0
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.95, 1.0, 1.0, 1.0), Color(0.4, 0.88, 1.0, 0.85), Color(0.2, 0.6, 1.0, 0.0)])
	_beam_tip_fx.color_ramp = grad
	add_child(_beam_tip_fx)

	_beam_tip_light = PointLight2D.new()
	_beam_tip_light.color = Color(0.45, 0.9, 1.0, 1.0)
	_beam_tip_light.energy = 1.35
	var lgrad := Gradient.new()
	lgrad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ltex := GradientTexture2D.new()
	ltex.gradient = lgrad
	ltex.width = 96
	ltex.height = 96
	ltex.fill = GradientTexture2D.FILL_RADIAL
	ltex.fill_from = Vector2(0.5, 0.5)
	ltex.fill_to = Vector2(0.5, 0.0)
	_beam_tip_light.texture = ltex
	_beam_tip_light.texture_scale = 1.2
	add_child(_beam_tip_light)


func _on_mirror_rotated(_mirror: FrostMirror) -> void:
	_update_frost_beam(true)


func _update_frost_beam(allow_solve: bool) -> void:
	if beam_emitter == null or _beam_core == null:
		return
	var cur_cell := pos_to_cell(beam_emitter.position)
	var dir := Vector2i(0, 1)
	var pts := PackedVector2Array()
	pts.append(beam_emitter.position + Vector2(0.0, 10.0))

	var hit_mirrors: Array[FrostMirror] = []
	var hit_condensers: Array[FrostCrystal] = []
	var hit_bench := false
	var bench_cell := pos_to_cell(upgrade_bench.position) if upgrade_bench != null else Vector2i(-99, -99)
	var visited: Dictionary = {}

	for _step in 160:
		cur_cell += dir
		if cur_cell.x <= 0 or cur_cell.y <= 0 or cur_cell.x >= COLS - 1 or cur_cell.y >= ROWS - 1:
			pts.append(cell_to_pos(cur_cell) - Vector2(dir) * (TILE * 0.45))
			break
		if cur_cell == bench_cell and upgrade_bench != null:
			pts.append(upgrade_bench.position + Vector2(0.0, -4.0))
			hit_bench = true
			break
		var ch := char_at(cur_cell)
		if ch == "#" or ch == "O" or ch == "g":
			pts.append(cell_to_pos(cur_cell) - Vector2(dir) * (TILE * 0.45))
			break
		if condenser_by_cell.has(cur_cell):
			var cond := condenser_by_cell[cur_cell] as FrostCrystal
			if cond != null and not (cond in hit_condensers):
				hit_condensers.append(cond)
		if mirror_by_cell.has(cur_cell):
			var fm := mirror_by_cell[cur_cell] as FrostMirror
			if fm != null:
				pts.append(fm.position)
				if not (fm in hit_mirrors):
					hit_mirrors.append(fm)
				var vkey := "%d,%d,%d,%d" % [cur_cell.x, cur_cell.y, dir.x, dir.y]
				if visited.has(vkey):
					break
				visited[vkey] = true
				dir = fm.reflect(dir)

	_beam_aura.points = pts
	_beam_mid.points = pts
	_beam_core.points = pts
	var tip := pts[pts.size() - 1]
	if _beam_tip_fx != null:
		_beam_tip_fx.position = tip
	if _beam_tip_light != null:
		_beam_tip_light.position = tip

	for item in frost_mirrors:
		var fm := item as FrostMirror
		if fm != null:
			fm.set_beam_hit(fm in hit_mirrors)

	for item in frost_condensers:
		var cond := item as FrostCrystal
		if cond != null:
			var now_lit := cond in hit_condensers
			var turned_on := now_lit and not cond.active
			cond.set_active(now_lit, turned_on and allow_solve)

	var total_cond := frost_condensers.size()
	var charged_count := hit_condensers.size()
	if hit_bench and charged_count >= total_cond and total_cond > 0:
		if allow_solve and not puzzle_done:
			puzzle_done = true
			Game.solved_rooms[room_id] = true
			for item in frost_mirrors:
				var fm := item as FrostMirror
				if fm != null:
					fm.locked = true
			if upgrade_bench != null:
				upgrade_bench.set_unlocked(true, true)
			Game.play_sound(FROST_BENCH_UNLOCK_SOUND, false, 0.5)
			Game.show_message("¡Rayo de escarcha cargado (%d/%d)! La Mesa de Mejoras está lista (pulsa E)." % [charged_count, total_cond], 4.2)
	elif hit_bench and charged_count < total_cond and allow_solve and not puzzle_done:
		Game.show_message("¡Energía insuficiente (%d/%d)! Haz pasar el rayo por ambos Cristales Condensadores." % [charged_count, total_cond], 3.4)


# --- Jefe Final (Room 07): Runas, Oleadas, Apagon y Haz de Luz -----------------------------
func _on_boss_phase_entered(new_phase: int) -> void:
	if new_phase == 1:
		_boss_rune_cycle = 0
		_activate_boss_rune_pair()
	elif new_phase == 2:
		for item in boss_runes:
			var r := item as BossRune
			if r != null:
				r.set_rune_state(0, false)
		for item in boss_shields:
			var s := item as BossShield
			if s != null:
				s.set_raised(true, true)
		_spawn_boss_heart(Vector2(480.0, 340.0))
		get_tree().create_timer(0.85, false).timeout.connect(func() -> void:
			if is_inside_tree() and boss != null and not boss.dead and boss.phase == 2:
				_spawn_boss_wave(1)
		)
	elif new_phase == 3:
		_boss_wave_token += 1
		for item in boss_spawn_gates:
			var g := item as BossSpawnGate
			if g != null:
				g.close_gate(true)
		for item in boss_runes:
			var r := item as BossRune
			if r != null:
				r.set_rune_state(0, false)
		for item in boss_shields:
			var s := item as BossShield
			if s != null:
				s.set_raised(false, true)
		_spawn_boss_heart(Vector2(480.0, 420.0))


func _activate_boss_rune_pair() -> void:
	if boss_runes.size() < 4:
		return
	for item in boss_shields:
		var s := item as BossShield
		if s != null:
			s.set_raised(true, true)
	var pairs: Array = [[0, 3], [1, 2], [0, 1], [2, 3]]
	var pair: Array = pairs[_boss_rune_cycle % pairs.size()]
	var a_idx: int = int(pair[0])
	var b_idx: int = int(pair[1])
	for i in boss_runes.size():
		var r := boss_runes[i] as BossRune
		if r != null:
			var is_target := (i == a_idx or i == b_idx)
			r.set_rune_state(1 if is_target else 0, is_target)


func _on_boss_rune_activated(_rune: BossRune) -> void:
	if boss == null or boss.dead or boss.phase != 1:
		return
	for item in boss_runes:
		var r := item as BossRune
		if r != null and r.rune_state == 1:
			Game.show_message("¡Una runa activada! Golpea la otra runa dorada.", 1.8)
			return
	# Ambas runas activas fueron golpeadas: bajan los escudos y se abre campo de tiro
	for item in boss_shields:
		var s := item as BossShield
		if s != null:
			s.set_raised(false, true)
	boss.open_vulnerability(7.5)
	Game.show_message("¡Campo de tiro abierto! ¡Dispara al Coloso con el arco!", 3.2)


func _on_boss_shield_window_ended() -> void:
	if boss == null or boss.dead or boss.phase != 1:
		return
	_boss_rune_cycle += 1
	_activate_boss_rune_pair()
	Game.show_message("¡Ignis-Kael levanta sus escudos! Activa las nuevas runas doradas.", 2.8)


func _spawn_boss_wave(wave_num: int) -> void:
	_boss_wave = wave_num
	_boss_wave_token += 1
	var token := _boss_wave_token
	if boss != null and is_instance_valid(boss) and not boss.dead:
		boss.play_summon_animation()
	Game.play_sound(BOSS_WAVE_SPAWN_SOUND, false, 1.0, 0.03, 0.3)
	# Indices de puertas laterales: 0=NW, 1=NE, 2=SW, 3=SE
	var specs: Array = []
	if wave_num == 1:
		Game.show_message("¡OLEADA 1! ¡Las puertas laterales se abren: Slimes de Lava y Tiki Melee!", 3.2)
		specs = [
			[SLIME_SCENE, 0],
			[TIKI_MELEE_SCENE, 3],
			[SLIME_SCENE, 1],
			[TIKI_MELEE_SCENE, 2],
		]
	else:
		Game.show_message("¡OLEADA 2! ¡Llegan los refuerzos por las puertas: Guardia Tiki y Sabueso de Lava!", 3.4)
		specs = [
			[TIKI_MELEE_SCENE, 1],
			[TIKI_MELEE_SCENE, 2],
			[TIKI_SCENE, 0],
			[HOUND_SCENE, 3],
		]
	_boss_wave_alive = specs.size()
	_run_boss_wave_sequence(specs, token)


func _run_boss_wave_sequence(specs: Array, token: int) -> void:
	# Todos los enemigos de la oleada salen simultaneamente por las 4 puertas laterales
	for i in specs.size():
		var spec: Array = specs[i]
		var sc := spec[0] as PackedScene
		var gate_idx: int = int(spec[1])
		_emerge_enemy_from_gate(sc, gate_idx, token)


func _emerge_enemy_from_gate(sc: PackedScene, gate_idx: int, token: int) -> void:
	var gate: BossSpawnGate = null
	if gate_idx >= 0 and gate_idx < boss_spawn_gates.size():
		gate = boss_spawn_gates[gate_idx] as BossSpawnGate

	if gate != null:
		gate.open_gate()
		# Aviso visual claro antes de que el enemigo cruce el umbral
		await get_tree().create_timer(0.65, false).timeout
		if not is_inside_tree() or token != _boss_wave_token or boss == null \
				or not is_instance_valid(boss) or boss.dead or boss.phase != 2 \
				or player == null or player.state == Player.State.DEAD:
			if is_instance_valid(gate):
				gate.close_gate(false)
			return

	var start_pos := gate.get_spawn_pos() if gate != null else Vector2(120.0, 272.0)
	var walk_pos := gate.get_walkout_pos() if gate != null else Vector2(200.0, 272.0)
	_spawn_summon_burst(start_pos)

	var e: Enemy = sc.instantiate()
	e.position = start_pos
	e.setup(player)
	e.died.connect(_on_boss_wave_enemy_died)
	e.modulate.a = 0.25
	entities.add_child(e)

	# Paso de salida desde la puerta hacia la arena antes de activar su IA
	e.set_physics_process(false)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(e, "position", walk_pos, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(e, "modulate:a", 1.0, 0.28)
	await tw.finished
	if is_instance_valid(e) and not e.dead:
		e.set_physics_process(true)

	if gate != null and is_instance_valid(gate):
		await get_tree().create_timer(0.35, false).timeout
		if is_instance_valid(gate):
			gate.close_gate(true)


func _on_boss_wave_enemy_died(_enemy: Enemy) -> void:
	_boss_wave_alive -= 1
	if boss != null and is_instance_valid(boss) and not boss.dead:
		boss.on_wave_enemy_killed()
	if _boss_wave_alive <= 0 and _boss_wave == 1 and boss != null and not boss.dead and boss.phase == 2:
		get_tree().create_timer(0.95, false).timeout.connect(func() -> void:
			if is_inside_tree() and boss != null and not boss.dead and boss.phase == 2:
				_spawn_boss_wave(2)
		)


func _spawn_summon_burst(pos: Vector2) -> void:
	var fx := CPUParticles2D.new()
	fx.global_position = pos
	fx.z_index = 14
	fx.one_shot = true
	fx.explosiveness = 0.92
	fx.amount = 16
	fx.lifetime = 0.45
	fx.spread = 180.0
	fx.gravity = Vector2(0, -15)
	fx.initial_velocity_min = 35.0
	fx.initial_velocity_max = 95.0
	fx.scale_amount_min = 2.0
	fx.scale_amount_max = 4.0
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.94, 0.58, 1.0), Color(1.0, 0.44, 0.1, 0.9), Color(0.5, 0.1, 0.04, 0.0)])
	fx.color_ramp = grad
	add_child(fx)
	fx.emitting = true
	get_tree().create_timer(0.55, false).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


func _spawn_boss_heart(pos: Vector2) -> void:
	var hkey := "%s:phase_heart_%d_%d" % [room_id, int(pos.x), int(pos.y)]
	Game.taken_items.erase(hkey)
	var p: Pickup = PICKUP_SCENE.instantiate()
	p.item_id = "heart"
	p.key = hkey
	p.position = pos
	entities.add_child(p)


func _on_boss_died(_enemy: Enemy) -> void:
	state = State.DONE
	Game.cleared_rooms[room_id] = true
	Game.boss_phase_checkpoint = 1
	_boss_wave_token += 1
	for item in boss_spawn_gates:
		var g := item as BossSpawnGate
		if g != null:
			g.close_gate(false)
	for item in boss_shields:
		var s := item as BossShield
		if s != null:
			s.set_raised(false, true)
	for item in boss_runes:
		var r := item as BossRune
		if r != null:
			r.set_rune_state(0, false)
	for key in doors:
		for d in doors[key]:
			d.set_open(true, true)
	_apply_boss_blackout(true)
	Game.show_message("Ignis-Kael ha caído. El santuario queda en calma y un haz dorado ilumina el camino hacia la puerta.", 5.0)


func _apply_boss_blackout(animate: bool) -> void:
	# 1) Atenuar suavemente la iluminacion: luces tenues en antorchas/braseros y lava, sin oscurecer en exceso
	var lighting := get_node_or_null("Lighting")
	if lighting != null:
		for child in lighting.get_children():
			if child is PointLight2D:
				var pl := child as PointLight2D
				var lname := String(pl.name)
				var target_energy: float = 0.0
				var target_col: Color = pl.color
				if lname.begins_with("Light_Lava"):
					target_energy = 0.85
					target_col = Color(1.0, 0.38, 0.10, 1.0)
				elif lname.begins_with("Light_Torch") or lname.begins_with("Light_Brazier"):
					target_energy = 0.65
					target_col = Color(1.0, 0.56, 0.24, 1.0)
				if animate:
					var tw := create_tween().set_parallel(true)
					tw.tween_property(pl, "energy", target_energy, 1.35).set_trans(Tween.TRANS_SINE)
					tw.tween_property(pl, "color", target_col, 1.35).set_trans(Tween.TRANS_SINE)
				else:
					pl.energy = target_energy
					pl.color = target_col
			elif child is CanvasModulate:
				var cm := child as CanvasModulate
				var calm_col := Color(0.16, 0.13, 0.16, 1.0)
				if animate:
					var tw := create_tween()
					tw.tween_property(cm, "color", calm_col, 1.45).set_trans(Tween.TRANS_SINE)
				else:
					cm.color = calm_col

	# 2) Crear un haz de luz dorado que guia desde el centro hacia la puerta este de la mazmorra
	if has_node("VictoryBeam"):
		return
	var beam_root := Node2D.new()
	beam_root.name = "VictoryBeam"
	beam_root.z_index = 9
	add_child(beam_root)

	# Cono volumetrico de luz dorada sobre el camino hacia la puerta (x = 460 -> 952, y = 272)
	var cone_outer := Polygon2D.new()
	cone_outer.polygon = PackedVector2Array([
		Vector2(450.0, 232.0), Vector2(954.0, 206.0), Vector2(954.0, 338.0), Vector2(450.0, 312.0)
	])
	cone_outer.color = Color(1.0, 0.88, 0.46, 0.0 if animate else 0.16)
	beam_root.add_child(cone_outer)

	var cone_inner := Polygon2D.new()
	cone_inner.polygon = PackedVector2Array([
		Vector2(475.0, 252.0), Vector2(954.0, 238.0), Vector2(954.0, 306.0), Vector2(475.0, 292.0)
	])
	cone_inner.color = Color(1.0, 0.96, 0.72, 0.0 if animate else 0.24)
	beam_root.add_child(cone_inner)

	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 160
	tex.height = 160
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)

	var light_xs: Array[float] = [480.0, 630.0, 780.0, 918.0]
	var beam_lights: Array[PointLight2D] = []
	for lx in light_xs:
		var bl := PointLight2D.new()
		bl.position = Vector2(lx, 272.0)
		bl.color = Color(1.0, 0.90, 0.55, 1.0)
		bl.energy = 0.0 if animate else (2.2 if lx > 850.0 else 1.55)
		bl.texture = tex
		bl.texture_scale = 2.0 if lx > 850.0 else 1.55
		beam_root.add_child(bl)
		beam_lights.append(bl)

	# Particulas doradas flotando dentro del haz
	var motes := CPUParticles2D.new()
	motes.position = Vector2(720.0, 272.0)
	motes.amount = 24
	motes.lifetime = 2.2
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(220.0, 32.0)
	motes.direction = Vector2(1.0, -0.15)
	motes.spread = 20.0
	motes.gravity = Vector2(0, -6)
	motes.initial_velocity_min = 8.0
	motes.initial_velocity_max = 22.0
	motes.scale_amount_min = 1.6
	motes.scale_amount_max = 3.2
	var mgrad := Gradient.new()
	mgrad.colors = PackedColorArray([Color(1.0, 0.98, 0.80, 0.0), Color(1.0, 0.92, 0.56, 0.9), Color(1.0, 0.84, 0.36, 0.0)])
	motes.color_ramp = mgrad
	beam_root.add_child(motes)

	# Luz tenue alrededor de Jacobo para que no se pierda en la oscuridad fuera del haz
	_victory_player_light = PointLight2D.new()
	_victory_player_light.color = Color(0.95, 0.88, 0.72, 1.0)
	_victory_player_light.energy = 0.0 if animate else 0.75
	_victory_player_light.texture = tex
	_victory_player_light.texture_scale = 1.15
	if player != null:
		_victory_player_light.position = player.global_position
	beam_root.add_child(_victory_player_light)

	if animate:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(cone_outer, "color:a", 0.16, 1.4).set_delay(1.45)
		tw.tween_property(cone_inner, "color:a", 0.24, 1.4).set_delay(1.45)
		for i in beam_lights.size():
			var target_e := 2.2 if i == beam_lights.size() - 1 else 1.55
			tw.tween_property(beam_lights[i], "energy", target_e, 1.4).set_delay(1.45)
		tw.tween_property(_victory_player_light, "energy", 0.75, 1.2).set_delay(1.35)


func _process(delta: float) -> void:
	if _victory_player_light != null and is_instance_valid(_victory_player_light) and player != null and is_instance_valid(player):
		_victory_player_light.position = player.global_position
	if _beam_aura != null and _beam_mid != null:
		_beam_clock += delta
		_beam_aura.width = 11.5 + sin(_beam_clock * 9.0) * 1.8
		_beam_mid.width = 5.2 + sin(_beam_clock * 13.0) * 0.6
	if _has_lava:
		_lava_timer += delta
		if _lava_timer >= 0.5:
			_lava_timer = 0.0
			lava_frame = 1 - lava_frame
			queue_redraw()


func _draw() -> void:
	if _is_manual:
		return
	var tile_size := Vector2(TILE, TILE)
	var altars: Array[Vector2] = []
	for y in ROWS:
		for x in COLS:
			var ch: String = grid[y][x]
			var pos := Vector2(x * TILE, y * TILE)
			var dest := Rect2(pos, tile_size)
			if ch == "#":
				var below := char_at(Vector2i(x, y + 1))
				draw_texture_rect(TEX_WALL_FACE if below != "#" else TEX_WALL_TOP, dest, false)
			elif ch == "~":
				draw_texture_rect_region(TEX_LAVA, dest, Rect2(lava_frame * 16, 0, 16, 16))
			else:
				draw_texture_rect(TEX_FLOOR_B if (x * 7 + y * 13) % 5 == 0 else TEX_FLOOR_A, dest, false)
				match ch:
					"P":
						draw_texture_rect(TEX_PEDESTAL, dest, false)
					"A":
						altars.append(pos)
					"T":
						draw_texture_rect(TEX_PLATE, dest, false)
	for pos in altars:
		var altar_rect := Rect2(pos - Vector2(TILE * 0.5, TILE * 0.5), Vector2(TILE * 2, TILE * 2))
		draw_texture_rect(TEX_ALTAR, altar_rect, false)
