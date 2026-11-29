extends Node2D

# =====================================================================
#  Pawn's Promotion - prototype level (main.gd)
#  Controls: click a yellow square to move, a red square to attack,
#            Space/Enter to end your turn, R to restart.
# =====================================================================

# ---------- Display ----------
const TILE_SIZE = 64
const LIGHT = Color("#eeeed2")
const DARK = Color("#769656")
const MOVE_HIGHLIGHT = Color(1, 1, 0, 0.35)
const ATTACK_HIGHLIGHT = Color(1, 0, 0, 0.35)
const PLAYER_COLOR = Color.WHITE
const ENEMY_COLOR = Color("#c0392b")
const OUTLINE_COLOR = Color("#1a1a1a")
const PLAYER_HP_COLOR = Color("#2ecc71")
const ENEMY_HP_COLOR = Color("#e74c3c")
const ENEMY_TURN_DELAY = 0.35  # seconds before enemies act
const MAX_MESSAGES = 4

const ORTHOGONAL = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DIAGONAL = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

# ---------- Level data ----------
# '#' = tile, '.' = gap
const LAYOUT = [
	"..####..",
	".######.",
	"###..###",
	"########",
	".######.",
	"..####..",
]
const PLAYER_START = Vector2i(3, 4)
const ENEMY_STARTS = [Vector2i(2, 0), Vector2i(5, 1)]

# ---------- Stats (placeholder numbers - balance later) ----------
const PLAYER_MAX_HP = 30
const PLAYER_STRENGTH = 6
const PLAYER_DEFENSE = 2
const PLAYER_LUCK = 10        # % chance of a critical hit
const PLAYER_REGEN = 0        # HP per turn (Pawn = 0)
const CRIT_MULTIPLIER = 1.5

const ENEMY_PAWN = {"name": "Pawn", "max_hp": 12, "strength": 4, "defense": 1}

# ---------- State ----------
var player_pos: Vector2i
var player_hp: int
var enemies: Array = []       # each enemy is a Dictionary
var has_moved = false
var has_attacked = false
var turn_number = 1
var state = "player_turn"     # player_turn, enemy_turn, won, lost
var messages: Array = []


func _ready():
	position = Vector2(300, 150)
	reset_level()


func reset_level():
	player_pos = PLAYER_START
	player_hp = PLAYER_MAX_HP
	enemies.clear()
	for start in ENEMY_STARTS:
		var enemy = ENEMY_PAWN.duplicate()
		enemy["pos"] = start
		enemy["hp"] = enemy["max_hp"]
		enemies.append(enemy)
	has_moved = false
	has_attacked = false
	turn_number = 1
	state = "player_turn"
	messages.clear()
	log_message("Defeat all enemies!")
	queue_redraw()


func log_message(text: String):
	messages.append(text)
	if messages.size() > MAX_MESSAGES:
		messages.pop_front()


# ---------- Board helpers ----------

func is_tile(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= LAYOUT.size():
		return false
	if cell.x < 0 or cell.x >= LAYOUT[cell.y].length():
		return false
	return LAYOUT[cell.y][cell.x] == "#"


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


# ---------- Combat ----------

func calc_damage(strength: int, defense: int) -> int:
	return maxi(1, strength - defense)


# Player Pawn can attack any of the 8 squares around it
func in_player_attack_range(cell: Vector2i) -> bool:
	var d = cell - player_pos
	return maxi(absi(d.x), absi(d.y)) == 1


# Enemy Pawns attack diagonally only
func enemy_can_attack(pos: Vector2i) -> bool:
	return DIAGONAL.has(player_pos - pos)


func player_attack(index: int):
	var enemy = enemies[index]
	var damage = calc_damage(PLAYER_STRENGTH, enemy["defense"])
	var crit = randf() * 100.0 < PLAYER_LUCK
	if crit:
		damage = roundi(damage * CRIT_MULTIPLIER)
	enemy["hp"] -= damage
	has_attacked = true

	var text = "You hit %s for %d" % [enemy["name"], damage]
	if crit:
		text += " (CRITICAL!)"
	log_message(text)

	if enemy["hp"] <= 0:
		log_message("%s defeated!" % enemy["name"])
		enemies.remove_at(index)
		if enemies.is_empty():
			state = "won"


# ---------- Turns ----------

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
	if PLAYER_REGEN > 0 and player_hp < PLAYER_MAX_HP:
		var healed = mini(PLAYER_REGEN, PLAYER_MAX_HP - player_hp)
		player_hp += healed
		log_message("You regenerate %d HP" % healed)
	state = "player_turn"
	queue_redraw()


# Each enemy: 1) face the player, 2) move toward a square it can
# attack from, 3) attack if possible.
func run_enemy_turn():
	for enemy in enemies:
		# 1) Facing: enemies always turn toward the player, so there
		#    is nothing to track here.

		# 2) Move (only if it can't already attack)
		if not enemy_can_attack(enemy["pos"]):
			var step = find_next_step(enemy["pos"], attack_squares())
			if step == enemy["pos"]:
				# No attack square reachable - just head toward the player
				step = find_next_step(enemy["pos"], [player_pos])
			if can_move_to(step):
				enemy["pos"] = step

		# 3) Attack
		if enemy_can_attack(enemy["pos"]):
			var damage = calc_damage(enemy["strength"], PLAYER_DEFENSE)
			player_hp -= damage
			log_message("%s hits you for %d" % [enemy["name"], damage])
			if player_hp <= 0:
				player_hp = 0
				state = "lost"
				return


# Squares an enemy Pawn could attack the player from (diagonal to the player)
func attack_squares() -> Array:
	var squares = []
	for d in DIAGONAL:
		var cell = player_pos + d
		if is_tile(cell):
			squares.append(cell)
	return squares


# Breadth-first search: returns the first step on the shortest path from
# start to the nearest goal, or start if no goal can be reached.
# Enemies move like the protagonist Pawn: one square, no diagonals.
func find_next_step(start: Vector2i, goals: Array) -> Vector2i:
	if goals.has(start):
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
		for dir in ORTHOGONAL:
			var next = current + dir
			if came_from.has(next):
				continue
			# Walk through empty tiles; the player's square only counts
			# when it is the goal itself.
			if can_move_to(next) or (next == player_pos and goals.has(next)):
				came_from[next] = current
				queue.append(next)
	if not found:
		return start
	# Walk back from the goal until we find the step right after start
	var step = goal_reached
	while came_from[step] != start:
		step = came_from[step]
	return step


# ---------- Drawing ----------

func draw_pawn(center: Vector2, fill: Color, outline: Color):
	_draw_pawn_shape(center, 1.12, outline)  # slightly bigger = outline
	_draw_pawn_shape(center, 1.0, fill)


func _draw_pawn_shape(c: Vector2, size_mult: float, color: Color):
	var k = TILE_SIZE / 64.0 * size_mult
	# Head
	draw_circle(c + Vector2(0, -12) * k, 9 * k, color)
	# Body
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-6, -4) * k,
		c + Vector2(6, -4) * k,
		c + Vector2(13, 16) * k,
		c + Vector2(-13, 16) * k,
	]), color)
	# Base
	draw_rect(Rect2(c + Vector2(-18, 16) * k, Vector2(36, 7) * k), color)


func draw_hp_bar(cell: Vector2i, hp: int, max_hp: int, color: Color):
	var r = cell_rect(cell)
	var width = r.size.x - 12
	var back = Rect2(r.position + Vector2(6, TILE_SIZE - 6), Vector2(width, 4))
	draw_rect(back, Color(0, 0, 0, 0.6))
	var ratio = clampf(float(hp) / max_hp, 0.0, 1.0)
	draw_rect(Rect2(back.position, Vector2(width * ratio, 4)), color)


func _draw():
	var font = ThemeDB.fallback_font

	# Board
	for y in LAYOUT.size():
		for x in LAYOUT[y].length():
			if LAYOUT[y][x] == "#":
				var color = LIGHT if (x + y) % 2 == 0 else DARK
				draw_rect(cell_rect(Vector2i(x, y)), color)

	# Highlights (player's turn only)
	if state == "player_turn":
		if not has_moved:
			for dir in ORTHOGONAL:
				var target = player_pos + dir
				if can_move_to(target):
					draw_rect(cell_rect(target), MOVE_HIGHLIGHT)
		if not has_attacked:
			for enemy in enemies:
				if in_player_attack_range(enemy["pos"]):
					draw_rect(cell_rect(enemy["pos"]), ATTACK_HIGHLIGHT)

	# Player
	draw_pawn(cell_center(player_pos), PLAYER_COLOR, OUTLINE_COLOR)
	draw_hp_bar(player_pos, player_hp, PLAYER_MAX_HP, PLAYER_HP_COLOR)

	# Enemies
	for enemy in enemies:
		draw_pawn(cell_center(enemy["pos"]), ENEMY_COLOR, OUTLINE_COLOR)
		draw_hp_bar(enemy["pos"], enemy["hp"], enemy["max_hp"], ENEMY_HP_COLOR)

	# Status line above the board
	var status = "Turn %d    HP %d/%d    Move: %s    Attack: %s" % [
		turn_number, player_hp, PLAYER_MAX_HP,
		"used" if has_moved else "ready",
		"used" if has_attacked else "ready",
	]
	if state == "enemy_turn":
		status = "Turn %d    HP %d/%d    Enemy turn..." % [turn_number, player_hp, PLAYER_MAX_HP]
	draw_string(font, Vector2(0, -50), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	draw_string(font, Vector2(0, -22),
		"Click yellow to move, red to attack.  Space = end turn.  R = restart",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.7))

	# Message log below the board
	var log_y = LAYOUT.size() * TILE_SIZE + 30
	for i in messages.size():
		draw_string(font, Vector2(0, log_y + i * 22), messages[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)

	# Win / lose overlay
	if state == "won" or state == "lost":
		var screen = get_viewport_rect().size
		var top_left = -position
		draw_rect(Rect2(top_left, screen), Color(0, 0, 0, 0.65))
		var title = "VICTORY!" if state == "won" else "DEFEATED"
		var title_color = Color("#f1c40f") if state == "won" else ENEMY_HP_COLOR
		draw_string(font, top_left + Vector2(0, screen.y / 2 - 10), title,
			HORIZONTAL_ALIGNMENT_CENTER, screen.x, 56, title_color)
		draw_string(font, top_left + Vector2(0, screen.y / 2 + 35), "Press R to restart",
			HORIZONTAL_ALIGNMENT_CENTER, screen.x, 22, Color.WHITE)


# ---------- Input ----------

func _unhandled_input(event):
	# Restart (not while enemies are mid-turn)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		if state != "enemy_turn":
			reset_level()
		return

	if state != "player_turn":
		return

	if event.is_action_pressed("ui_accept"):
		end_player_turn()
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		handle_click(cell_from_position(to_local(event.position)))


func handle_click(cell: Vector2i):
	var index = enemy_index_at(cell)
	if index != -1:
		# Clicked an enemy: attack it if possible
		if not has_attacked and in_player_attack_range(cell):
			player_attack(index)
	elif not has_moved:
		# Clicked an empty square: move there if it's one step straight
		var d = cell - player_pos
		if absi(d.x) + absi(d.y) == 1 and can_move_to(cell):
			player_pos = cell
			has_moved = true
	queue_redraw()

	# Both actions used: end the turn automatically
	if state == "player_turn" and has_moved and has_attacked:
		end_player_turn()
