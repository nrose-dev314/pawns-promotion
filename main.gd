extends Node2D

# =====================================================================
#  Pawn's Promotion - main.gd
#  Controls: click yellow = move, click red = attack,
#            Space/Enter = end turn, R = restart level.
#  End screens: N = next level, R = replay, 1-9 = pick an unlocked level.
#  Debug builds only: U = instant level up (for testing promotions).
# =====================================================================

# ---------- Display ----------
const TILE_SIZE = 64
const BOARD_TOP = 150
const LIGHT = Color("#eeeed2")
const DARK = Color("#769656")
const MOVE_HIGHLIGHT = Color(1, 1, 0, 0.35)
const ATTACK_HIGHLIGHT = Color(1, 0, 0, 0.35)
const PLAYER_COLOR = Color.WHITE
const ENEMY_COLOR = Color("#c0392b")
const OUTLINE_COLOR = Color("#1a1a1a")
const PLAYER_HP_COLOR = Color("#2ecc71")
const ENEMY_HP_COLOR = Color("#e74c3c")
const GOLD = Color("#f1c40f")
const ENEMY_TURN_DELAY = 0.35  # seconds before enemies act
const MAX_MESSAGES = 5

# ---------- Directions ----------
const ORTHOGONAL = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DIAGONAL = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const KNIGHT_OFFSETS = [
	Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2),
	Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2),
]

# ---------- Player progression (placeholder numbers - balance later) ----------
const MAX_LEVEL = 20
const BASE_HP = 30
const HP_PER_LEVEL = 4
const BASE_STRENGTH = 6
const STRENGTH_PER_LEVEL = 1
const BASE_DEFENSE = 2          # +1 every 2 levels
const BASE_LUCK = 10            # % chance of a critical hit
const LUCK_PER_LEVEL = 1
const XP_STEP = 50              # XP needed for next level = XP_STEP * current level
const REPLAY_XP_MULT = 0.5
const CRIT_MULTIPLIER = 1.5

const RANKS = ["pawn", "knight", "bishop", "rook", "queen"]
const RANK_LEVELS = {"pawn": 1, "knight": 4, "bishop": 8, "rook": 12, "queen": 15}
const RANK_REGEN = {"pawn": 0, "knight": 5, "bishop": 10, "rook": 15, "queen": 20}

# ---------- Enemy types (placeholder numbers) ----------
const ENEMY_TYPES = {
	"pawn":   {"name": "Pawn",   "max_hp": 12, "strength": 4,  "defense": 1},
	"knight": {"name": "Knight", "max_hp": 18, "strength": 6,  "defense": 2},
	"bishop": {"name": "Bishop", "max_hp": 22, "strength": 7,  "defense": 3},
	"rook":   {"name": "Rook",   "max_hp": 28, "strength": 8,  "defense": 4},
	"queen":  {"name": "Queen",  "max_hp": 40, "strength": 10, "defense": 5},
}

# ---------- Piece shapes (drawn on a 64px tile, centered on 0,0) ----------
const BASE = ["rect", Vector2(-18, 16), Vector2(36, 7)]
const PIECE_SHAPES = {
	"pawn": [
		["circle", Vector2(0, -12), 9.0],
		["poly", [Vector2(-6, -4), Vector2(6, -4), Vector2(13, 16), Vector2(-13, 16)]],
		BASE,
	],
	"knight": [
		["poly", [Vector2(-12, 16), Vector2(-8, 2), Vector2(-16, -2), Vector2(-16, -8),
				Vector2(-6, -18), Vector2(-2, -24), Vector2(2, -18), Vector2(10, -12),
				Vector2(13, 0), Vector2(12, 16)]],
		["detail", Vector2(-7, -11), 2.2],
		BASE,
	],
	"bishop": [
		["circle", Vector2(0, -24), 3.5],
		["circle", Vector2(0, -10), 10.0],
		["poly", [Vector2(-7, -2), Vector2(7, -2), Vector2(13, 16), Vector2(-13, 16)]],
		BASE,
	],
	"rook": [
		["poly", [Vector2(-15, -22), Vector2(-9, -22), Vector2(-9, -17), Vector2(-3, -17),
				Vector2(-3, -22), Vector2(3, -22), Vector2(3, -17), Vector2(9, -17),
				Vector2(9, -22), Vector2(15, -22), Vector2(15, -8), Vector2(-15, -8)]],
		["poly", [Vector2(-10, -8), Vector2(10, -8), Vector2(13, 16), Vector2(-13, 16)]],
		BASE,
	],
	"queen": [
		["poly", [Vector2(-16, -20), Vector2(-8, -10), Vector2(0, -24), Vector2(8, -10),
				Vector2(16, -20), Vector2(12, -2), Vector2(-12, -2)]],
		["circle", Vector2(-16, -20), 3.0],
		["circle", Vector2(0, -24), 3.0],
		["circle", Vector2(16, -20), 3.0],
		["poly", [Vector2(-11, -2), Vector2(11, -2), Vector2(14, 16), Vector2(-14, 16)]],
		BASE,
	],
}

# ---------- Progress (kept between levels) ----------
var char_level = 1
var xp = 0                     # XP toward the next level
var cleared = {}               # level index -> true
var level_count = 0

# ---------- Current level ----------
var current_level = 0
var level_name = ""
var level_xp = 0
var layout: Array = []
var board_width = 0
var player_start = Vector2i.ZERO
var enemy_setup: Array = []

# ---------- Battle state ----------
var player_pos = Vector2i.ZERO
var player_hp = 0
var enemies: Array = []        # each enemy is a Dictionary
var has_moved = false
var has_attacked = false
var turn_number = 1
var state = "player_turn"      # player_turn, enemy_turn, won, lost
var messages: Array = []
var reward_lines: Array = []   # shown on the victory screen


func _ready():
	while FileAccess.file_exists(level_path(level_count)):
		level_count += 1
	if level_count == 0:
		push_error("No level files found. Expected res://levels/level_01.json")
		return
	load_level(0)


# =====================================================================
#  Levels
# =====================================================================

func level_path(index: int) -> String:
	return "res://levels/level_%02d.json" % (index + 1)


func to_cell(value) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))


func load_level(index: int):
	var file = FileAccess.open(level_path(index), FileAccess.READ)
	if file == null:
		push_error("Could not open " + level_path(index))
		return
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Invalid JSON in " + level_path(index))
		return

	current_level = index
	level_name = data.get("name", "Level %d" % (index + 1))
	level_xp = int(data.get("xp", 100))
	layout = data["layout"]
	player_start = to_cell(data["player_start"])
	enemy_setup = data["enemies"]

	board_width = 0
	for row in layout:
		board_width = maxi(board_width, row.length())

	# Center the board horizontally
	var screen = get_viewport_rect().size
	position = Vector2(roundf((screen.x - board_width * TILE_SIZE) / 2.0), BOARD_TOP)
	reset_level()


func reset_level():
	player_pos = player_start
	player_hp = max_hp()  # HP refills every level
	enemies.clear()
	for setup in enemy_setup:
		var type = setup["type"]
		var enemy = ENEMY_TYPES[type].duplicate()
		enemy["type"] = type
		enemy["pos"] = to_cell(setup["pos"])
		enemy["hp"] = enemy["max_hp"]
		enemies.append(enemy)
	has_moved = false
	has_attacked = false
	turn_number = 1
	state = "player_turn"
	messages.clear()
	reward_lines.clear()
	log_message("Level %d: %s" % [current_level + 1, level_name])
	queue_redraw()


func is_unlocked(index: int) -> bool:
	return index == 0 or cleared.has(index - 1)


func log_message(text: String):
	messages.append(text)
	while messages.size() > MAX_MESSAGES:
		messages.pop_front()


# =====================================================================
#  Player stats and progression
# =====================================================================

func max_hp() -> int:
	return BASE_HP + (char_level - 1) * HP_PER_LEVEL

func strength() -> int:
	return BASE_STRENGTH + (char_level - 1) * STRENGTH_PER_LEVEL

func defense() -> int:
	return BASE_DEFENSE + floori((char_level - 1) / 2.0)

func luck() -> int:
	return BASE_LUCK + (char_level - 1) * LUCK_PER_LEVEL

func xp_to_next() -> int:
	return XP_STEP * char_level


func player_rank() -> String:
	var result = "pawn"
	for r in RANKS:
		if char_level >= RANK_LEVELS[r]:
			result = r
	return result


func rank_at_least(r: String) -> bool:
	return RANKS.find(player_rank()) >= RANKS.find(r)


# Adds XP, handles level ups and promotions. Returns lines describing what happened.
func gain_xp(amount: int) -> Array:
	var lines = []
	var old_level = char_level
	var old_rank = player_rank()
	xp += amount
	while char_level < MAX_LEVEL and xp >= xp_to_next():
		xp -= xp_to_next()
		char_level += 1
	if char_level >= MAX_LEVEL:
		xp = 0
	if char_level > old_level:
		lines.append("LEVEL UP! Now level %d" % char_level)
	if player_rank() != old_rank:
		lines.append("PROMOTED TO %s!" % player_rank().to_upper())
	return lines


func win_level():
	state = "won"
	var first_clear = not cleared.has(current_level)
	var reward = level_xp if first_clear else roundi(level_xp * REPLAY_XP_MULT)
	cleared[current_level] = true
	reward_lines.clear()
	reward_lines.append("+%d XP %s" % [reward, "(first clear)" if first_clear else "(replay, 50%)"])
	reward_lines.append_array(gain_xp(reward))


func debug_level_up():
	if char_level >= MAX_LEVEL:
		return
	for line in gain_xp(xp_to_next() - xp):
		log_message("[debug] " + line)
	player_hp = max_hp()
	queue_redraw()


# =====================================================================
#  Board helpers
# =====================================================================

func in_bounds(cell: Vector2i) -> bool:
	return cell.y >= 0 and cell.y < layout.size() and cell.x >= 0 and cell.x < board_width


func is_tile(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= layout.size():
		return false
	if cell.x < 0 or cell.x >= layout[cell.y].length():
		return false
	return layout[cell.y][cell.x] == "#"


func enemy_index_at(cell: Vector2i) -> int:
	for i in enemies.size():
		if enemies[i]["pos"] == cell:
			return i
	return -1


func can_move_to(cell: Vector2i) -> bool:
	return is_tile(cell) and cell != player_pos and enemy_index_at(cell) == -1


func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(cell.x * TILE_SIZE, cell.y * TILE_SIZE, TILE_SIZE, TILE_SIZE)


func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * TILE_SIZE + Vector2(TILE_SIZE, TILE_SIZE) / 2


func cell_from_position(local: Vector2) -> Vector2i:
	return Vector2i(floori(local.x / TILE_SIZE), floori(local.y / TILE_SIZE))


# True if diff = dir * k for some k >= 1 (diff lies along that direction)
func is_on_ray(diff: Vector2i, dir: Vector2i) -> bool:
	if diff == Vector2i.ZERO:
		return false
	var k = maxi(absi(diff.x), absi(diff.y))
	return dir * k == diff


# =====================================================================
#  Movement (shared by the player and enemies)
# =====================================================================

# Each rule is [directions, max squares]
func move_rules(type: String) -> Array:
	match type:
		"bishop":
			return [[ORTHOGONAL, 1], [DIAGONAL, 1]]
		"rook":
			return [[ORTHOGONAL, 2], [DIAGONAL, 1]]
		"queen":
			return [[ORTHOGONAL, 2], [DIAGONAL, 2]]
	return [[ORTHOGONAL, 1]]  # pawn and knight


# Every square a piece of this type can move to from `from`.
# Pieces can't move through gaps, enemies or the player.
func move_targets(from: Vector2i, type: String) -> Array:
	var targets = []
	for rule in move_rules(type):
		for dir in rule[0]:
			for step in range(1, rule[1] + 1):
				var cell = from + dir * step
				if not can_move_to(cell):
					break
				targets.append(cell)
	return targets


# =====================================================================
#  Player attacks
# =====================================================================

# Single-target attacks: Pawn hits any adjacent square, Knight adds the L-jump
func player_single_offsets() -> Array:
	var offsets = []
	offsets.append_array(ORTHOGONAL)
	offsets.append_array(DIAGONAL)
	if rank_at_least("knight"):
		offsets.append_array(KNIGHT_OFFSETS)
	return offsets


# Ranged line attacks: each entry is [directions, max targets]
func player_line_attacks() -> Array:
	match player_rank():
		"bishop":
			return [[DIAGONAL, 2]]
		"rook":
			return [[DIAGONAL, 2], [ORTHOGONAL, 3]]
		"queen":
			return [[DIAGONAL, 99], [ORTHOGONAL, 99]]
	return []


# Which attack (if any) hits the enemy on this square
func attack_for(cell: Vector2i) -> Dictionary:
	var diff = cell - player_pos
	for rule in player_line_attacks():
		for dir in rule[0]:
			if is_on_ray(diff, dir):
				return {"kind": "line", "dir": dir, "cap": rule[1]}
	if player_single_offsets().has(diff):
		return {"kind": "single"}
	return {}


# Enemy indices along a line, nearest first. Passes over gaps, stops at the board edge.
func enemies_on_line(from: Vector2i, dir: Vector2i) -> Array:
	var result = []
	var cell = from + dir
	while in_bounds(cell):
		var i = enemy_index_at(cell)
		if i != -1:
			result.append(i)
		cell += dir
	return result


func calc_damage(attack_strength: int, target_defense: int) -> int:
	return maxi(1, attack_strength - target_defense)


func player_attack(cell: Vector2i):
	var attack = attack_for(cell)
	if attack.is_empty():
		return

	var targets = []
	if attack["kind"] == "line":
		targets = enemies_on_line(player_pos, attack["dir"]).slice(0, attack["cap"])
	else:
		targets = [enemy_index_at(cell)]

	var crit = randf() * 100.0 < luck()
	var defeated = []
	for n in targets.size():
		var enemy = enemies[targets[n]]
		var damage = calc_damage(strength(), enemy["defense"])
		if crit:
			damage = roundi(damage * CRIT_MULTIPLIER)
		if n > 0:
			damage = maxi(1, roundi(damage / 2.0))  # pierced targets take half
		enemy["hp"] -= damage
		var text = "You hit %s for %d" % [enemy["name"], damage]
		if crit and n == 0:
			text += " (CRITICAL!)"
		log_message(text)
		if enemy["hp"] <= 0:
			defeated.append(targets[n])
	has_attacked = true

	# Remove defeated enemies, highest index first so the others don't shift
	defeated.sort()
	defeated.reverse()
	for index in defeated:
		log_message("%s defeated!" % enemies[index]["name"])
		enemies.remove_at(index)
	if enemies.is_empty():
		win_level()


# =====================================================================
#  Enemy attacks and AI
# =====================================================================

# Can an enemy of this type standing on `pos` attack the player?
func can_attack_from(pos: Vector2i, type: String) -> bool:
	var diff = player_pos - pos
	match type:
		"pawn":
			return DIAGONAL.has(diff)
		"knight":
			return KNIGHT_OFFSETS.has(diff)
		"bishop":
			return line_clear_to_player(pos, DIAGONAL)
		"rook":
			return line_clear_to_player(pos, ORTHOGONAL)
		"queen":
			return line_clear_to_player(pos, DIAGONAL) or line_clear_to_player(pos, ORTHOGONAL)
	return false


# True if the player is the first piece along one of these directions.
# Lines pass over gaps but are blocked by other enemies.
func line_clear_to_player(pos: Vector2i, dirs: Array) -> bool:
	var diff = player_pos - pos
	for dir in dirs:
		if is_on_ray(diff, dir):
			var cell = pos + dir
			while cell != player_pos:
				if enemy_index_at(cell) != -1:
					return false
				cell += dir
			return true
	return false


# Empty squares an enemy of this type could attack the player from
func attack_positions(type: String) -> Array:
	var result = []
	for y in layout.size():
		for x in layout[y].length():
			var cell = Vector2i(x, y)
			if can_move_to(cell) and can_attack_from(cell, type):
				result.append(cell)
	return result


# Empty squares around the player (fallback goal if no attack square is reachable)
func squares_near_player() -> Array:
	var result = []
	for dir in ORTHOGONAL + DIAGONAL:
		var cell = player_pos + dir
		if can_move_to(cell):
			result.append(cell)
	return result


# Breadth-first search using this piece type's moves. Returns the first move
# on the shortest path to the nearest goal, or start if none is reachable.
func find_next_step(start: Vector2i, type: String, goals: Array) -> Vector2i:
	if goals.is_empty() or goals.has(start):
		return start
	var queue = [start]
	var came_from = {start: start}
	var found = false
	var goal_reached = start
	while queue.size() > 0:
		var current = queue.pop_front()
		if goals.has(current):
			found = true
			goal_reached = current
			break
		for next in move_targets(current, type):
			if came_from.has(next):
				continue
			came_from[next] = current
			queue.append(next)
	if not found:
		return start
	var step = goal_reached
	while came_from[step] != start:
		step = came_from[step]
	return step


# Each enemy: 1) face the player, 2) move toward a square it can attack from,
# 3) attack if possible.
func run_enemy_turn():
	for enemy in enemies:
		# 1) Facing: enemies always turn toward the player (nothing to track).

		# 2) Move (only if it can't already attack)
		if not can_attack_from(enemy["pos"], enemy["type"]):
			var step = find_next_step(enemy["pos"], enemy["type"], attack_positions(enemy["type"]))
			if step == enemy["pos"]:
				step = find_next_step(enemy["pos"], enemy["type"], squares_near_player())
			if step != enemy["pos"] and can_move_to(step):
				enemy["pos"] = step

		# 3) Attack (single target, no critical hits)
		if can_attack_from(enemy["pos"], enemy["type"]):
			var damage = calc_damage(enemy["strength"], defense())
			player_hp -= damage
			log_message("%s hits you for %d" % [enemy["name"], damage])
			if player_hp <= 0:
				player_hp = 0
				state = "lost"
				return


# =====================================================================
#  Turns
# =====================================================================

func end_player_turn():
	if state != "player_turn":
		return
	state = "enemy_turn"
	queue_redraw()
	await get_tree().create_timer(ENEMY_TURN_DELAY).timeout
	run_enemy_turn()
	if state == "lost":
		queue_redraw()
		return
	start_player_turn()


func start_player_turn():
	turn_number += 1
	has_moved = false
	has_attacked = false
	var regen = RANK_REGEN[player_rank()]
	if regen > 0 and player_hp < max_hp():
		var healed = mini(regen, max_hp() - player_hp)
		player_hp += healed
		log_message("You regenerate %d HP" % healed)
	state = "player_turn"
	queue_redraw()


# =====================================================================
#  Drawing
# =====================================================================

func draw_piece(type: String, center: Vector2, fill: Color, outline: Color):
	_draw_piece_shape(type, center, 1.12, outline, outline)  # slightly bigger = outline
	_draw_piece_shape(type, center, 1.0, fill, outline)


func _draw_piece_shape(type: String, c: Vector2, size_mult: float, color: Color, detail_color: Color):
	var k = TILE_SIZE / 64.0 * size_mult
	for part in PIECE_SHAPES[type]:
		match part[0]:
			"circle":
				draw_circle(c + part[1] * k, part[2] * k, color)
			"rect":
				draw_rect(Rect2(c + part[1] * k, part[2] * k), color)
			"poly":
				var points = PackedVector2Array()
				for p in part[1]:
					points.append(c + p * k)
				draw_colored_polygon(points, color)
			"detail":
				draw_circle(c + part[1] * k, part[2] * k, detail_color)


func draw_hp_bar(cell: Vector2i, hp: int, max_value: int, color: Color):
	var r = cell_rect(cell)
	var width = r.size.x - 12
	var back = Rect2(r.position + Vector2(6, TILE_SIZE - 6), Vector2(width, 4))
	draw_rect(back, Color(0, 0, 0, 0.6))
	var ratio = clampf(float(hp) / max_value, 0.0, 1.0)
	draw_rect(Rect2(back.position, Vector2(width * ratio, 4)), color)


func _draw():
	var font = ThemeDB.fallback_font

	# Board
	for y in layout.size():
		for x in layout[y].length():
			if layout[y][x] == "#":
				var color = LIGHT if (x + y) % 2 == 0 else DARK
				draw_rect(cell_rect(Vector2i(x, y)), color)

	# Highlights (player's turn only)
	if state == "player_turn":
		if not has_moved:
			for cell in move_targets(player_pos, player_rank()):
				draw_rect(cell_rect(cell), MOVE_HIGHLIGHT)
		if not has_attacked:
			for enemy in enemies:
				if not attack_for(enemy["pos"]).is_empty():
					draw_rect(cell_rect(enemy["pos"]), ATTACK_HIGHLIGHT)

	# Player
	draw_piece(player_rank(), cell_center(player_pos), PLAYER_COLOR, OUTLINE_COLOR)
	draw_hp_bar(player_pos, player_hp, max_hp(), PLAYER_HP_COLOR)

	# Enemies
	for enemy in enemies:
		draw_piece(enemy["type"], cell_center(enemy["pos"]), ENEMY_COLOR, OUTLINE_COLOR)
		draw_hp_bar(enemy["pos"], enemy["hp"], enemy["max_hp"], ENEMY_HP_COLOR)

	# Status lines above the board
	var xp_text = "MAX" if char_level >= MAX_LEVEL else "%d/%d" % [xp, xp_to_next()]
	var line1 = "Level %d: %s        Lv %d %s    HP %d/%d    XP %s" % [
		current_level + 1, level_name, char_level, player_rank().capitalize(),
		player_hp, max_hp(), xp_text,
	]
	var line2 = "Turn %d    Move: %s    Attack: %s    STR %d  DEF %d  LUCK %d%%" % [
		turn_number,
		"used" if has_moved else "ready",
		"used" if has_attacked else "ready",
		strength(), defense(), luck(),
	]
	if state == "enemy_turn":
		line2 = "Turn %d    Enemy turn..." % turn_number
	var help = "Click yellow = move, red = attack.  Space = end turn.  R = restart"
	if OS.is_debug_build():
		help += "  (U = debug level up)"
	draw_string(font, Vector2(0, -78), line1, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)
	draw_string(font, Vector2(0, -50), line2, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
	draw_string(font, Vector2(0, -22), help, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.65))

	# Message log below the board
	var log_y = layout.size() * TILE_SIZE + 26
	for i in messages.size():
		draw_string(font, Vector2(0, log_y + i * 20), messages[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)

	# Victory / defeat overlay
	if state == "won" or state == "lost":
		var screen = get_viewport_rect().size
		var top_left = -position
		var mid_y = screen.y / 2
		draw_rect(Rect2(top_left, screen), Color(0, 0, 0, 0.7))

		var title = "VICTORY!" if state == "won" else "DEFEATED"
		var title_color = GOLD if state == "won" else ENEMY_HP_COLOR
		draw_string(font, top_left + Vector2(0, mid_y - 70), title,
			HORIZONTAL_ALIGNMENT_CENTER, screen.x, 56, title_color)

		var text_y = mid_y - 25
		if state == "won":
			for line in reward_lines:
				var line_color = GOLD if line.begins_with("PROMOTED") else Color.WHITE
				draw_string(font, top_left + Vector2(0, text_y), line,
					HORIZONTAL_ALIGNMENT_CENTER, screen.x, 24, line_color)
				text_y += 32

		var controls = "R = retry"
		if state == "won":
			controls = "R = replay"
			if current_level + 1 < level_count:
				controls = "N = next level    " + controls
			else:
				controls = "All levels cleared!    " + controls
		controls += "    1-%d = pick an unlocked level" % mini(level_count, 9)
		draw_string(font, top_left + Vector2(0, text_y + 20), controls,
			HORIZONTAL_ALIGNMENT_CENTER, screen.x, 20, Color(1, 1, 1, 0.8))


# =====================================================================
#  Input
# =====================================================================

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if handle_key(event.keycode):
			return

	if state != "player_turn":
		return

	if event.is_action_pressed("ui_accept"):
		end_player_turn()
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		handle_click(cell_from_position(to_local(event.position)))


# Returns true if the key was used
func handle_key(key: Key) -> bool:
	if state == "enemy_turn":
		return false

	if key == KEY_R:
		reset_level()
		return true

	if state == "won" and key == KEY_N:
		if current_level + 1 < level_count:
			load_level(current_level + 1)
		return true

	if (state == "won" or state == "lost") and key >= KEY_1 and key <= KEY_9:
		var index = key - KEY_1
		if index < level_count and is_unlocked(index):
			load_level(index)
		return true

	if key == KEY_U and state == "player_turn" and OS.is_debug_build():
		debug_level_up()
		return true

	return false


func handle_click(cell: Vector2i):
	if enemy_index_at(cell) != -1:
		if not has_attacked:
			player_attack(cell)
	elif not has_moved and move_targets(player_pos, player_rank()).has(cell):
		player_pos = cell
		has_moved = true
	queue_redraw()

	# Both actions used: end the turn automatically
	if state == "player_turn" and has_moved and has_attacked:
		end_player_turn()
