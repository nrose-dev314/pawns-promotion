extends RefCounted

# =====================================================================
#  Pawn's Promotion - moves_card.gd
#  The Moves & Attacks card (V key): mini boards showing how the player
#  and each enemy type moves and attacks.
# =====================================================================

const ChessRules = preload("res://scripts/chess_rules.gd")

const ATTACK_RED = Color(0.85, 0.2, 0.15)
const MOVE_GREEN = Color("#2ecc71")
const MINI_RADIUS = 3            # the mini board shows 3 squares in every direction
const ENEMY_CARD_ORDER = ["pawn", "knight", "bishop", "rook", "queen", "king"]

var game  # main.gd: the game state, shared helpers and the canvas everything is drawn on


func _init(main_game) -> void:
	game = main_game


## e.g. "Move: 1 square straight" or "Move: up to 2 straight, or 1 diagonal"
func move_text(type: String) -> String:
	var rules = ChessRules.move_rules(type)
	if rules.size() == 1 and rules[0][1] == 1:
		return "Move: 1 square straight"
	var parts = []
	for rule in rules:
		var way = "straight" if rule[0] == ChessRules.ORTHOGONAL else "diagonal"
		parts.append(("up to %d %s" if rule[1] > 1 else "%d %s") % [rule[1], way])
	return "Move: " + ", or ".join(parts)


## One line per thing the player's attack can do at this rank
func player_attack_texts(rank: String) -> Array:
	var texts = ["Attack any touching square (one enemy)"]
	if ChessRules.RANKS.find(rank) >= ChessRules.RANKS.find("knight"):
		texts.append("Attack any square in the Knight's L shape: 2 straight, or the L's corner (one enemy)")
	for rule in ChessRules.line_attacks_for(rank):
		var way = "straight line" if rule[0] == ChessRules.ORTHOGONAL else "diagonal line"
		var reach = "every enemy in that line" if rule[1] >= 99 else "up to %d enemies in a row" % rule[1]
		texts.append("Attack along any %s, any distance: hits %s" % [way, reach])
	if game.RANK_REGEN[rank] > 0:
		var amount = game.regen_at(game.char_level) if rank == game.player_rank() else game.RANK_REGEN[rank]
		var more = " (+2 more every level)" if rank == "queen" and game.char_level < game.MAX_LEVEL else ""
		texts.append("Regen: +%d HP at the start of each turn%s" % [amount, more])
	return texts


func enemy_attack_texts(key: String) -> Array:
	var piece = game.ENEMY_TYPES[key].get("piece", key)
	var texts = []
	match piece:
		"pawn": texts.append("Attacks diagonal touching squares")
		"knight": texts.append("Attacks anywhere in its L shape")
		"bishop": texts.append("Attacks the first piece on a diagonal, any range")
		"rook": texts.append("Attacks the first piece in a straight line, any range")
		"queen": texts.append("Attacks the first piece on any line, any range")
		"king": texts.append("Attacks all 8 touching squares")
	if game.ENEMY_TYPES[key].has("summon_every"):
		texts.append("Summons a Pawn every %d turns" % game.ENEMY_TYPES[key]["summon_every"])
	return texts


## Enemy squares for the mini board: [single-square offsets, line directions]
func enemy_attack_shape(piece: String) -> Array:
	match piece:
		"pawn": return [ChessRules.DIAGONAL, []]
		"knight": return [ChessRules.KNIGHT_OFFSETS, []]
		"bishop": return [[], ChessRules.DIAGONAL]
		"rook": return [[], ChessRules.ORTHOGONAL]
		"queen": return [[], ChessRules.DIAGONAL + ChessRules.ORTHOGONAL]
		"king": return [ChessRules.DIAGONAL + ChessRules.ORTHOGONAL, []]
	return [[], []]


## Enemy types to explain: the ones on this board (or in the level picked in the lobby)
func enemy_keys_to_show() -> Array:
	var keys = []
	if game.state == "lobby":
		for e in game.level_infos.get(game.lobby_selected, {}).get("enemies", []):
			if not keys.has(e["type"]):
				keys.append(e["type"])
	else:
		for e in game.enemies:
			for key in game.ENEMY_TYPES:
				if game.ENEMY_TYPES[key]["name"] == e["name"] and not keys.has(key):
					keys.append(key)
	for key in keys.duplicate():
		if game.ENEMY_TYPES[key].has("summon_every") and not keys.has("pawn"):
			keys.append("pawn")  # the King's summoned Pawns
	return keys


## A small board with the piece in the middle: green outlines = moves, red = attacks.
## lines: [direction, label] pairs; the label ("x2", "all", "") is drawn at the line's end.
func draw_mini_board(origin: Vector2, cs: float, piece: String, fill: Color, outline: Color,
		moves: Array, singles: Array, lines: Array, new_cells: Array = []):
	var n = MINI_RADIUS * 2 + 1
	for gy in n:
		for gx in n:
			var r = Rect2(origin + Vector2(gx, gy) * cs, Vector2(cs, cs))
			game.draw_rect(r, Color("#e6e4dc") if (gx + gy) % 2 == 0 else Color("#a19d92"))
	var center = Vector2i(MINI_RADIUS, MINI_RADIUS)
	var cell_rect_at = func(off: Vector2i) -> Rect2:
		return Rect2(origin + Vector2(center + off) * cs, Vector2(cs, cs))
	for off in singles:
		if absi(off.x) <= MINI_RADIUS and absi(off.y) <= MINI_RADIUS:
			game.draw_rect(cell_rect_at.call(off), Color(ATTACK_RED, 0.5))
	for line in lines:
		var dir: Vector2i = line[0]
		for k in range(1, MINI_RADIUS + 1):
			var pulse = 0.5 + 0.5 * sin(game.ui_time * 5.0 - k * 1.2)  # a streak running outward
			game.draw_rect(cell_rect_at.call(dir * k), Color(ATTACK_RED, 0.3 + 0.35 * pulse))
		var end_r: Rect2 = cell_rect_at.call(dir * MINI_RADIUS)
		var tip = end_r.get_center() + Vector2(dir) * cs * 0.32
		var side = Vector2(-dir.y, dir.x).normalized() * cs * 0.16
		var back = tip - Vector2(dir).normalized() * cs * 0.24
		game.draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), Color(0.45, 0.05, 0.05))
		if line[1] != "":
			var font = ThemeDB.fallback_font
			game.draw_circle(end_r.get_center(), cs * 0.3, Color(0.15, 0.05, 0.05, 0.85))
			game.draw_string(font, end_r.get_center() + Vector2(-cs * 0.4, cs * 0.14), line[1],
				HORIZONTAL_ALIGNMENT_CENTER, cs * 0.8, int(cs * 0.36), Color.WHITE)
	for off in moves:
		game.draw_rect(cell_rect_at.call(off).grow(-3), MOVE_GREEN, false, 3.0)
	# Squares gained with this promotion: a pulsing gold border
	var glow = 0.55 + 0.45 * sin(game.ui_time * 4.0)
	for off in new_cells:
		if absi(off.x) <= MINI_RADIUS and absi(off.y) <= MINI_RADIUS:
			game.draw_rect(cell_rect_at.call(off).grow(-1), Color(game.GOLD, glow), false, 3.0)
	var piece_scale = cs / 64.0 * 0.95
	if not moves.is_empty():  # a faded copy hops between the squares it can move to
		var hop: Vector2i = moves[int(game.ui_time / 0.8) % moves.size()]
		game.draw_set_transform(cell_rect_at.call(hop).get_center(), 0.0, Vector2(piece_scale, piece_scale))
		game.draw_piece(piece, Vector2.ZERO, Color(fill, 0.4), Color(outline, 0.4))
	game.draw_set_transform(cell_rect_at.call(Vector2i.ZERO).get_center(), 0.0, Vector2(piece_scale, piece_scale))
	game.draw_piece(piece, Vector2.ZERO, fill, outline)
	game.draw_set_transform(Vector2.ZERO, 0.0)


## Draws the Moves & Attacks card on top of the current screen.
func draw_moves(font: Font) -> void:
	var screen = game.get_viewport_rect().size
	var top_left = -game.position
	game.draw_rect(Rect2(top_left, screen), Color(0, 0, 0, 0.75))
	var panel = Rect2(top_left + Vector2(screen.x / 2 - 480, 24), Vector2(960, 600))
	game.draw_panel(panel, "panel_brown", 16.0, Color("#262626"))
	var promoted = game.promo_from != ""
	var title = "PROMOTED TO %s!" % game.player_rank().to_upper() if promoted else "MOVES & ATTACKS"
	game.draw_text(font, panel.position + Vector2(0, 56), title, 32, game.GOLD, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x)
	if promoted:
		game.draw_text(font, panel.position + Vector2(0, 88), "Here's what your new rank can do",
			17, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, panel.size.x)
	else:
		var cx = panel.position.x + panel.size.x / 2
		game.add_button(font, Rect2(Vector2(cx - 150, panel.position.y + 72), Vector2(140, 34)), "You",
			"moves_tab:you", game.moves_tab == "you", 16)
		game.add_button(font, Rect2(Vector2(cx + 10, panel.position.y + 72), Vector2(140, 34)), "Enemies",
			"moves_tab:enemies", game.moves_tab == "enemies", 16)

	var body = Rect2(panel.position + Vector2(40, 124), panel.size - Vector2(80, 170))
	if game.moves_tab == "you" or promoted:
		draw_player_card(font, body)
	else:
		draw_enemy_cards(font, body)

	var hint = "Click anywhere or press any key to continue" if promoted else \
		"Tab switches pages  -  click anywhere or press V to close"
	game.draw_string(font, Vector2(panel.position.x, panel.end.y - 22), hint, HORIZONTAL_ALIGNMENT_CENTER,
		panel.size.x, 14, Color(1, 1, 1, 0.55))


func draw_player_card(font: Font, body: Rect2) -> void:
	var rank = game.player_rank()
	var cs = 40.0
	var lines = []
	for rule in ChessRules.line_attacks_for(rank):
		for dir in rule[0]:
			lines.append([dir, "all" if rule[1] >= 99 else "x%d" % rule[1]])
	var singles = ChessRules.single_offsets_for(rank)
	var new_cells = []
	if game.promo_from != "":  # everything this rank can reach that the last one couldn't
		var old_cells = ChessRules.single_offsets_for(game.promo_from) + ChessRules.move_offsets(game.promo_from)
		for rule in ChessRules.line_attacks_for(game.promo_from):
			for dir in rule[0]:
				for k in range(1, MINI_RADIUS + 1):
					old_cells.append(dir * k)
		var cells = singles + ChessRules.move_offsets(rank)
		for rule in ChessRules.line_attacks_for(rank):
			for dir in rule[0]:
				for k in range(1, MINI_RADIUS + 1):
					cells.append(dir * k)
		for c in cells:
			if not old_cells.has(c) and not new_cells.has(c):
				new_cells.append(c)
	draw_mini_board(body.position + Vector2(0, 20), cs, rank, game.PLAYER_COLOR, game.player_outline(),
		ChessRules.move_offsets(rank), singles, lines, new_cells)

	# Text beside the board; what improved since the last rank gets a gold NEW tag
	var x = body.position.x + cs * (MINI_RADIUS * 2 + 1) + 40
	var width = body.end.x - x
	var y = body.position.y + 44
	game.draw_text(font, Vector2(x, y), rank.to_upper(), 30, game.GOLD)
	y += 22
	var old_rank = game.promo_from if game.promo_from != "" else ""
	var old_texts = []
	var old_move = ""
	if old_rank != "":
		old_texts = player_attack_texts(old_rank)
		old_move = move_text(old_rank)
	var rows = [move_text(rank)]
	rows.append_array(player_attack_texts(rank))
	for i in rows.size():
		var text: String = rows[i]
		var is_new = old_rank != "" and (text != old_move if i == 0 else not old_texts.has(text))
		y += 34
		var tx = x + 56  # room for the NEW tag, so every row lines up
		if is_new:
			var tag = Rect2(Vector2(x, y - 17), Vector2(46, 22))
			game.draw_rect(tag, game.GOLD)
			game.draw_string(font, tag.position + Vector2(0, 16), "NEW", HORIZONTAL_ALIGNMENT_CENTER, 46, 14,
				Color("#3a2a05"))
		var text_w = width - (tx - x)
		game.draw_multiline_string(font, Vector2(tx, y), text, HORIZONTAL_ALIGNMENT_LEFT, text_w, 17, 3,
			game.GOLD.lightened(0.4) if is_new else Color.WHITE)
		var wraps = game.wrapped_lines(font, text, text_w, 17)
		y += 22 * (wraps - 1)
	# Legend under the mini board
	draw_moves_legend(font, Vector2(body.position.x, body.position.y + 20 + cs * (MINI_RADIUS * 2 + 1) + 22),
		cs * (MINI_RADIUS * 2 + 1), rank)


func draw_moves_legend(font: Font, pos: Vector2, width: float, rank: String) -> void:
	var x = pos.x
	var y = pos.y
	var sw = 16.0  # swatch size
	var items = [["move", "Move"], ["attack", "Attack"]]
	if game.promo_from != "":
		items.append(["new", "New"])
	for item in items:
		var r = Rect2(Vector2(x, y - 12), Vector2(sw, sw))
		match item[0]:
			"move": game.draw_rect(r.grow(-1), MOVE_GREEN, false, 2.5)
			"attack": game.draw_rect(r, Color(ATTACK_RED, 0.6))
			"new": game.draw_rect(r.grow(-1), game.GOLD, false, 2.5)
		game.draw_string(font, Vector2(x + sw + 6, y + 1), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		x += sw + 12 + font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 18
	# One badge line per kind of line attack this rank has
	var badges = []
	for rule in ChessRules.line_attacks_for(rank):
		var label = "all" if rule[1] >= 99 else "x%d" % rule[1]
		if not badges.has(label):
			badges.append(label)
	for label in badges:
		y += 30
		var c = Vector2(pos.x + 11, y - 4)
		game.draw_circle(c, 12, Color(0.15, 0.05, 0.05, 0.9))
		game.draw_string(font, c + Vector2(-12, 5), label, HORIZONTAL_ALIGNMENT_CENTER, 24, 12, Color.WHITE)
		var text = "Hits every enemy in the line" if label == "all" else \
			"Hits up to %s enemies in a line" % label.substr(1)
		game.draw_multiline_string(font, Vector2(pos.x + 30, y), text + "; the ones behind the first take half damage.",
			HORIZONTAL_ALIGNMENT_LEFT, width - 30, 13, 2, Color(1, 1, 1, 0.8))
		y += 10


func draw_enemy_cards(font: Font, body: Rect2) -> void:
	var here = enemy_keys_to_show()  # types on this board (or in the selected level)
	if here.has("dark_queen") and not here.has("queen"):
		here.append("queen")  # she uses the Queen's card
	var keys = ENEMY_CARD_ORDER
	# Cards stop 14px short of the body so the tip line below has room
	var card_size = Vector2((body.size.x - 40) / 3, (body.size.y - 16 - 14) / 2)
	var cs = 17.0
	for i in keys.size():
		var key: String = keys[i]
		var info = game.ENEMY_TYPES[key]
		var piece = info.get("piece", key)
		var card = Rect2(body.position + Vector2((i % 3) * (card_size.x + 20), (i / 3) * (card_size.y + 16)), card_size)
		game.draw_rect(card, Color(0, 0, 0, 0.3))
		if here.has(key):  # gold border: you'll face this one here
			game.draw_rect(card, game.GOLD, false, 2.0)
			game.draw_string(font, Vector2(card.position.x, card.end.y - 8),
				"ON THIS BOARD" if game.state != "lobby" else "IN UPCOMING LEVEL",
				HORIZONTAL_ALIGNMENT_CENTER, card.size.x, 12, game.GOLD)
		var shape = enemy_attack_shape(piece)
		var lines = []
		for dir in shape[1]:
			lines.append([dir, ""])
		draw_mini_board(card.position + Vector2(10, 10), cs, piece, info.get("color", game.ENEMY_COLOR),
			info.get("outline", game.OUTLINE_COLOR), ChessRules.move_offsets(piece), shape[0], lines)
		var x = card.position.x + cs * (MINI_RADIUS * 2 + 1) + 18
		var width = card.end.x - x - 8
		var y = card.position.y + 28
		game.draw_text(font, Vector2(x, y), info["name"].to_upper(), 18, Color("#ff8a7a"))
		var rows = [move_text(piece)]
		rows.append_array(enemy_attack_texts(key))
		for text in rows:
			y += 8
			game.draw_multiline_string(font, Vector2(x, y + 13), text, HORIZONTAL_ALIGNMENT_LEFT, width, 13, 4, Color.WHITE)
			# Measure the wrapped text so the next row starts below it
			y += font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, 13).y + 2
	var note = "Tip: enemies block each other's lines. Keep one between you and a Bishop, Rook or Queen."
	if game.secret_unlocked:  # one line only: the line below this one is the controls hint
		note = "Tip: enemies block each other's lines. Keep one between you and a Bishop, Rook, Queen or Dark Queen."
	game.draw_string(font, Vector2(body.position.x, body.end.y + 8), note,
		HORIZONTAL_ALIGNMENT_CENTER, body.size.x, 14, Color(1, 1, 1, 0.65))
