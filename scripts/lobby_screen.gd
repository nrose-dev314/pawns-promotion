extends RefCounted

# =====================================================================
#  Pawn's Promotion - lobby_screen.gd
#  Draws the war room lobby: the kingdom map, level nodes and level info panel.
#  Key handling and moving between screens stay in main.gd.
# =====================================================================

const REGION_NAMES = {
	"stone": "The Stone Ruins", "wood": "The Wildwood", "slate": "The Armory",
	"final": "The Royal Throne", "secret": "The Obsidian Tower",
}
# Player level each level is balanced for (shown in the lobby); key = level index
const RECOMMENDED_LEVEL = {0: 1, 1: 2, 2: 3, 3: 5, 4: 6, 5: 7, 6: 9, 7: 11, 8: 12, 9: 15, -1: 20}

var game  # main.gd: the game state, shared helpers and the canvas everything is drawn on


func _init(main_game) -> void:
	game = main_game


func lobby_map_rect() -> Rect2:
	var screen = game.get_viewport_rect().size
	return Rect2(Vector2(game.PANEL_MARGIN, game.PANEL_MARGIN),
		Vector2(screen.x - game.PANEL_WIDTH - game.PANEL_MARGIN * 3, 400))


## Levels snake through 4 bands: 1-3 left to right, 4-6 back, 7-9 across, 10 at the bottom
func lobby_node_pos(index: int) -> Vector2:
	var map = lobby_map_rect()
	var band_h = map.size.y / 4
	var band = 3
	var frac = 0.5
	if index == game.SECRET_LEVEL:
		frac = 0.84
	elif index < 3:
		band = 0
		frac = [0.18, 0.5, 0.82][index]
	elif index < 6:
		band = 1
		frac = [0.82, 0.5, 0.18][index - 3]
	elif index < 9:
		band = 2
		frac = [0.18, 0.5, 0.82][index - 6]
	return map.position + Vector2(map.size.x * frac, band_h * band + band_h / 2 + 8)


func level_status_text(index: int) -> String:
	var info = game.level_infos.get(index, {})
	var level_xp_value = int(info.get("xp", 100))
	if index != game.SECRET_LEVEL and not game.is_unlocked(index):
		return "Locked: clear the previous level first"
	if game.cleared.has(index):
		return "Cleared  -  replay for %d XP" % roundi(level_xp_value * game.REPLAY_XP_MULT)
	return "Not yet cleared  -  %d XP" % level_xp_value


func enemy_summary(index: int) -> String:
	var counts = {}
	var order = []
	for e in game.level_infos.get(index, {}).get("enemies", []):
		var key = "%s Lv %d" % [game.ENEMY_TYPES[e["type"]]["name"], int(e.get("level", 1))]
		if not counts.has(key):
			counts[key] = 0
			order.append(key)
		counts[key] += 1
	var parts = []
	for key in order:
		parts.append(key if counts[key] == 1 else "%s x%d" % [key, counts[key]])
	return "Enemies: " + ", ".join(PackedStringArray(parts))


## Draws the whole war room lobby.
func draw_lobby(font: Font) -> void:
	var screen = game.get_viewport_rect().size
	# Background: castle hall (placeholder: dark stone wall)
	if not game.draw_art_fullscreen("lobby_bg"):
		game.draw_rect(Rect2(Vector2.ZERO, screen), Color("#1d1713"))
		for row in range(0, int(screen.y / 28) + 1):
			var offset = 0 if row % 2 == 0 else 28
			for col in range(-1, int(screen.x / 56) + 1):
				game.draw_rect(Rect2(Vector2(col * 56 + offset, row * 28), Vector2(56, 28)),
					Color(1, 1, 1, 0.035), false, 1.0)

	# The war map
	var map = lobby_map_rect()
	var map_tex = game.art("lobby_map")
	if map_tex != null:
		game.draw_texture_rect(map_tex, map, false)
	else:
		game.draw_panel(map.grow(14), "panel_brown", 16.0, Color("#3a2c1e"))
		var band_h = map.size.y / 4
		var bands = ["stone", "wood", "slate", "final"]
		for b in 4:
			var band = Rect2(map.position + Vector2(0, band_h * b), Vector2(map.size.x, band_h - 4))
			var theme = game.BOARD_THEMES[bands[b]]
			game.draw_rect(band, Color(theme["dark"], 0.85))
			# Faint chessboard pattern across each region
			var sq = 20.0
			for yy in int(band.size.y / sq) + 1:
				for xx in int(band.size.x / sq) + 1:
					if (xx + yy) % 2 == 0:
						var cell = Rect2(band.position + Vector2(xx * sq, yy * sq), Vector2(sq, sq))
						cell = cell.intersection(band)
						if cell.has_area():
							game.draw_rect(cell, Color(theme["light"], 0.12))
			game.draw_string(font, band.position + Vector2(10, 20), REGION_NAMES[bands[b]],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.75))

	# Path between levels
	for i in range(1, game.level_count):
		game.draw_dashed_line(lobby_node_pos(i - 1), lobby_node_pos(i), Color(game.GOLD, 0.55), 3.0, 10.0)

	# Level markers
	for i in game.level_count:
		var pos = lobby_node_pos(i)
		var radius = 28.0 if i == game.FINAL_LEVEL else 22.0
		var unlocked = game.is_unlocked(i)
		var fill = Color("#4a4a4a")
		if game.cleared.has(i):
			fill = game.PLAYER_HP_COLOR
		elif unlocked:
			fill = Color("#e8dfc8")
		var hover = unlocked and pos.distance_to(game.mouse_pos) <= radius + 4
		if i == game.lobby_selected:
			# Selected: bigger, with a pulsing gold glow and a double ring
			var pulse = 0.5 + 0.5 * sin(game.ui_time * 3.0)
			radius += 4.0 + 2.0 * pulse
			game.draw_soft_glow(pos, radius + 22, game.GOLD, 0.35 + 0.25 * pulse)
			game.draw_circle(pos, radius + 9, game.GOLD.lightened(0.2 * pulse))
			game.draw_circle(pos, radius + 5, game.OUTLINE_COLOR)
			game.draw_circle(pos, radius + 3, game.GOLD)
		elif hover:
			game.draw_circle(pos, radius + 6, Color(game.GOLD, 0.6))
		game.draw_circle(pos, radius + 2, game.OUTLINE_COLOR)
		if hover and i != game.lobby_selected:
			fill = fill.lightened(0.15)
		game.draw_circle(pos, radius, fill)
		# Shine on the top-left of every unlocked marker
		if unlocked:
			game.draw_circle(pos + Vector2(-radius * 0.35, -radius * 0.4), radius * 0.28, Color(1, 1, 1, 0.25))
		if unlocked or game.art("icons/lock_closed") == null:
			var num_size = 24 if i == game.lobby_selected else 20
			game.draw_string(font, pos + Vector2(-radius, num_size * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER,
				radius * 2, num_size, game.OUTLINE_COLOR if unlocked else Color(1, 1, 1, 0.4))
			if game.cleared.has(i):  # small gold check badge on cleared levels
				var badge = pos + Vector2(radius * 0.75, -radius * 0.75)
				game.draw_circle(badge, 9, game.OUTLINE_COLOR)
				game.draw_circle(badge, 7.5, game.GOLD)
				game.draw_polyline(PackedVector2Array([badge + Vector2(-4, 0), badge + Vector2(-1, 3), badge + Vector2(4, -3)]),
					game.OUTLINE_COLOR, 2.0)
		else:
			game.draw_icon("lock_closed", pos, radius * 1.3, Color(1, 1, 1, 0.55))
		game.buttons.append({"rect": Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2),
			"action": ("select:%d" if unlocked else "locked:%d") % i})

	# The secret tower: sealed with a keyhole until it's unlocked
	if game.level_infos.has(game.SECRET_LEVEL):
		var pos = lobby_node_pos(game.SECRET_LEVEL)
		if game.secret_unlocked:
			if game.lobby_selected == game.SECRET_LEVEL:
				game.draw_circle(pos, 31, game.GOLD)
			game.draw_circle(pos, 25, Color("#141216"))
			game.draw_arc(pos, 25, 0, TAU, 40, game.GOLD, 2.0)
			game.draw_set_transform(pos + Vector2(0, 2), 0.0, Vector2(0.55, 0.55))
			game.draw_piece("queen", Vector2.ZERO, Color("#1a1a1a"), game.GOLD)
			game.draw_set_transform(Vector2.ZERO, 0.0)
			game.buttons.append({"rect": Rect2(pos - Vector2(25, 25), Vector2(50, 50)),
				"action": "select:%d" % game.SECRET_LEVEL})
		else:
			# Sealed: a dark disc with a faintly glowing keyhole, breathing violet light
			var pulse = 0.5 + 0.5 * sin(game.ui_time * 1.3)
			game.draw_circle(pos, 24 + 3 * pulse, Color(0.45, 0.25, 0.7, 0.10 + 0.08 * pulse))
			game.draw_circle(pos, 21, Color(0.06, 0.05, 0.08, 0.75))
			game.draw_arc(pos, 21, 0, TAU, 32, Color(0.6, 0.45, 0.85, 0.35 + 0.2 * pulse), 1.5)
			game.draw_keyhole(pos + Vector2(0, -1), 1.15, Color(0.75, 0.6, 1.0, 0.45 + 0.3 * pulse))
			game.buttons.append({"rect": Rect2(pos - Vector2(22, 22), Vector2(44, 44)),
				"action": "locked:%d" % game.SECRET_LEVEL})

	# Your piece stands on the next level to beat, like a game token
	var token_level = game.first_unfinished_level()
	var bob = sin(game.ui_time * 2.2) * 4.0  # the token gently bobs up and down
	game.draw_set_transform(lobby_node_pos(token_level) + Vector2(0, -44 + bob), 0.0, Vector2(0.7, 0.7))
	game.draw_piece(game.player_rank(), Vector2.ZERO, game.PLAYER_COLOR, game.player_outline())
	game.draw_set_transform(Vector2.ZERO, 0.0)

	# Info about the selected level
	var info_rect = Rect2(Vector2(map.position.x - 8, map.end.y + 22), Vector2(map.size.x + 16, 104))
	game.draw_panel(info_rect, "panel_brown")
	var info = game.level_infos.get(game.lobby_selected, {})
	var heading = "Level %d: %s" % [game.lobby_selected + 1, info.get("name", "")]
	if game.lobby_selected == game.SECRET_LEVEL:
		heading = "SECRET: %s" % info.get("name", "")
	var tx = info_rect.position.x + 22
	game.draw_string(font, Vector2(tx, info_rect.position.y + 38), heading,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, game.GOLD)
	# Recommended level, right side: green once you're there, orange while you're below it
	var rec = int(RECOMMENDED_LEVEL.get(game.lobby_selected, 0))
	if rec > 0:
		var rec_color = game.PLAYER_HP_COLOR if game.char_level >= rec else Color("#ff9f6b")
		game.draw_string(font, Vector2(info_rect.position.x, info_rect.position.y + 38),
			"Suggested Lv. %d+" % rec, HORIZONTAL_ALIGNMENT_RIGHT, info_rect.size.x - 22, 16, rec_color)
	game.draw_string(font, Vector2(tx, info_rect.position.y + 64), enemy_summary(game.lobby_selected),
		HORIZONTAL_ALIGNMENT_LEFT, info_rect.size.x - 44, 15, Color(1, 1, 1, 0.9))
	game.draw_string(font, Vector2(tx, info_rect.position.y + 86), level_status_text(game.lobby_selected),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.65))

	# Buttons
	var by = info_rect.end.y + 12
	var bx = info_rect.position.x
	var columns = 4 if game.crown_earned else 3  # Special Credits joins the row once the crown is won
	var bw = (info_rect.size.x - 16 * (columns - 1)) / columns
	var can_play = game.lobby_selected == game.SECRET_LEVEL or game.is_unlocked(game.lobby_selected)
	if can_play:
		game.add_button(font, Rect2(Vector2(bx, by), Vector2(bw, 48)), "Play", "play", true, 22)
	game.add_button(font, Rect2(Vector2(bx + bw + 16, by), Vector2(bw, 48)), "How to Play", "help")
	game.add_button(font, Rect2(Vector2(bx + (bw + 16) * 2, by), Vector2(bw, 48)), "Title Screen", "title")
	if game.crown_earned:
		game.add_button(font, Rect2(Vector2(bx + (bw + 16) * 3, by), Vector2(bw, 48)), "Special Credits", "credits")
	game.draw_string(font, Vector2(info_rect.position.x, by + 74),
		"Enter = play   Arrows or 1-0 = pick a level   V = moves   M = sound on/off   H = help   Esc = title",
		HORIZONTAL_ALIGNMENT_CENTER, info_rect.size.x, 13, Color(1, 1, 1, 0.6))

	game.draw_character_panel(font)

	# Unlock messages: shown one at a time, click OK to dismiss
	if not game.lobby_notices.is_empty():
		game.buttons.clear()
		game.draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, 0.6))
		# The message wraps onto as many lines as it needs, and the box grows to fit
		var text_w = 612.0
		var text_lines = ceili(font.get_string_size(game.lobby_notices[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x / (text_w - 40))
		var box_h = 130.0 + 28.0 * text_lines
		var box = Rect2(Vector2(screen.x / 2 - 330, screen.y / 2 - box_h / 2), Vector2(660, box_h))
		game.draw_panel(box, "panel_beige", 16.0)
		var notice_color = Color("#3a2610") if game.art("ui/panel_beige") != null else Color.WHITE
		game.draw_multiline_string(font, box.position + Vector2(24, 56), game.lobby_notices[0],
			HORIZONTAL_ALIGNMENT_CENTER, text_w, 20, -1, notice_color)
		game.add_button(font, Rect2(Vector2(box.position.x + box.size.x / 2 - 80, box.end.y - 66), Vector2(160, 44)),
			"OK", "dismiss_notice", true)
