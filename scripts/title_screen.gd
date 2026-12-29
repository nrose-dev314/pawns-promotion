extends RefCounted

# =====================================================================
#  Pawn's Promotion - title_screen.gd
#  Draws the title screen: the promotion arch, save slot cards and achievements.
#  Key handling and starting a game stay in main.gd.
# =====================================================================

const ChessRules = preload("res://scripts/chess_rules.gd")
const PieceShapes = preload("res://scripts/piece_shapes.gd")

const ARCH_TOP = 64
const ARCH_END = Vector2(952, 176)     # centered on the blue banner
# The promotion arch: Pawn to Queen along a golden arc, each rank larger and more golden.
# Pieces light up one by one when the title opens, then the Queen's glow pulses.
# (Character portraits will replace these icons later.)
const ARCH_START = Vector2(200, 176)   # centered on the red banner
const ARCH_REVEAL_DELAY = 0.32         # seconds between pieces lighting up

var game  # main.gd: the game state, shared helpers and the canvas everything is drawn on


func _init(main_game) -> void:
	game = main_game


func arch_point(t: float) -> Vector2:
	var center_x = (ARCH_START.x + ARCH_END.x) / 2
	var radius_x = (ARCH_END.x - ARCH_START.x) / 2
	var angle = PI * (1.0 - t)
	return Vector2(center_x + cos(angle) * radius_x, ARCH_START.y - sin(angle) * (ARCH_START.y - ARCH_TOP))


## Points spaced evenly by distance along the arch (not by angle)
func arch_even_points(count: int) -> Array:
	var samples = 300
	var pts = []
	var lengths = [0.0]
	for k in samples + 1:
		pts.append(arch_point(float(k) / samples))
		if k > 0:
			lengths.append(lengths[k - 1] + pts[k].distance_to(pts[k - 1]))
	var result = []
	var idx = 0
	for i in count:
		var target = lengths[samples] * i / (count - 1)
		while idx < samples and lengths[idx] < target:
			idx += 1
		result.append(pts[idx])
	return result


## The background art stretches to fill the window, so the arch stretches with it.
## Otherwise the pieces drift off the banners when the window isn't 16:9.
func background_stretch() -> Vector2:
	var base = Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	return game.get_viewport_rect().size / base


func draw_promotion_arch(offset: Vector2) -> void:
	var stretch = background_stretch()
	var path = PackedVector2Array()
	for k in 61:
		path.append(offset + arch_point(k / 60.0) * stretch)
	game.draw_polyline(path, Color(game.GOLD, 0.8), 3.0, true)

	var points = arch_even_points(ChessRules.RANKS.size())
	for i in ChessRules.RANKS.size():
		var t = float(i) / (ChessRules.RANKS.size() - 1)
		var reveal = clampf((game.title_time - i * ARCH_REVEAL_DELAY) / 0.3, 0.0, 1.0)
		if reveal <= 0.0:
			continue
		var center = offset + points[i] * stretch
		var size = (56.0 + t * 50.0) * (0.85 + 0.15 * reveal)
		var glow = (0.15 + t * 0.45) * reveal
		if i == ChessRules.RANKS.size() - 1 and game.title_time > ChessRules.RANKS.size() * ARCH_REVEAL_DELAY:
			glow *= 0.8 + 0.2 * sin(game.title_time * 2.5)  # the Queen's glow pulses
		game.draw_soft_glow(center, size * 0.75, game.GOLD, glow)
		var tint = Color(0.93, 0.93, 0.94).lerp(game.GOLD, t)
		tint.a = reveal
		var tex = game.art("icons/chess_" + ChessRules.RANKS[i])
		var rect = Rect2(center - Vector2(size, size) / 2, Vector2(size, size))
		if tex != null:
			game.draw_texture_rect(tex, Rect2(rect.position + Vector2(4, 5), rect.size), false, Color(0, 0, 0, 0.6 * reveal))
			game.draw_texture_rect(tex, rect, false, tint)
		else:
			game.draw_piece(ChessRules.RANKS[i], center, tint, game.OUTLINE_COLOR)
		# Placeholder for the crowned Final Form: a gold crown over the Queen once earned
		if i == ChessRules.RANKS.size() - 1 and game.any_slot_has("crown_earned"):
			game.draw_icon("crown_b", center + Vector2(0, -size * 0.75), size * 0.45, game.GOLD)


## Draws the whole title screen.
func draw_title_screen(font: Font) -> void:
	var screen = game.get_viewport_rect().size
	var top_left = -game.position
	var cx = screen.x / 2
	if not game.draw_art_fullscreen("title_bg"):
		game.draw_rect(Rect2(top_left, screen), Color("#1e1e1e"))

	draw_promotion_arch(top_left)

	# Title sized to fit between the two banners without touching them
	var title_size = 64
	while title_size > 40 and font.get_string_size("PAWN'S PROMOTION", HORIZONTAL_ALIGNMENT_LEFT, -1,
			title_size).x > 560:
		title_size -= 2
	game.draw_text(font, top_left + Vector2(0, 290), "PAWN'S PROMOTION", title_size, game.GOLD,
		HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	game.draw_text(font, top_left + Vector2(0, 330), "A chess tactics RPG", 22, Color(1, 1, 1, 0.9),
		HORIZONTAL_ALIGNMENT_CENTER, screen.x)

	draw_achievements(font, top_left, screen)

	# Save slots: click one to continue it, or start a new game in an empty one
	var card_w = 196.0
	var gap = 12.0
	var x0 = cx - (card_w * game.SAVE_SLOTS + gap * (game.SAVE_SLOTS - 1)) / 2
	for n in range(1, game.SAVE_SLOTS + 1):
		draw_slot_card(font, Rect2(top_left + Vector2(x0 + (n - 1) * (card_w + gap), 396), Vector2(card_w, 122)), n)
	var y = 532.0
	game.add_button(font, Rect2(top_left + Vector2(cx - 150, y), Vector2(144, 40)), "How to Play", "help", false, 16)
	game.add_button(font, Rect2(top_left + Vector2(cx + 6, y), Vector2(144, 40)),
		"Special Credits" if game.any_slot_has("crown_earned") else "Credits", "credits", false, 16)
	game.draw_text(font, top_left + Vector2(0, screen.y - 18), "Created by " + game.CREATOR_NAME, 14,
		Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, screen.x)


## One save slot on the title screen: level, rank, progress and badges, plus a Delete button
func draw_slot_card(font: Font, rect: Rect2, n: int) -> void:
	var data: Dictionary = game.slot_info.get(n, {})
	var empty = data.is_empty()
	var deleting = game.confirm_delete_slot == n
	var del_rect = Rect2(rect.end - Vector2(66, 30), Vector2(58, 22))
	if not empty:
		game.buttons.append({"rect": del_rect, "action": "delete:%d" % n})  # checked before the card
	game.buttons.append({"rect": rect, "action": "slot:%d" % n})
	var hover = rect.has_point(game.mouse_pos) and not del_rect.has_point(game.mouse_pos)
	game.draw_panel(rect, "panel_brown", 12.0, Color(0, 0, 0, 0.15 if hover else 0.35))
	if hover or n == game.current_slot and not empty:
		game.draw_rect(rect.grow(-2), Color(game.GOLD, 0.9 if hover else 0.45), false, 2.0)
	var x = rect.position.x + 14
	var w = rect.size.x - 28
	game.draw_text(font, Vector2(x, rect.position.y + 26), "SLOT %d" % n, 15, Color(1, 1, 1, 0.7))
	if empty:
		game.draw_text(font, Vector2(x, rect.position.y + 66), "Empty", 20, Color(1, 1, 1, 0.55),
			HORIZONTAL_ALIGNMENT_CENTER, w)
		game.draw_text(font, Vector2(x, rect.position.y + 94), "Click to start a new game", 13, game.GOLD,
			HORIZONTAL_ALIGNMENT_CENTER, w)
		return
	if deleting:
		game.draw_rect(rect.grow(-4), Color(0.5, 0.05, 0.05, 0.55))
		game.draw_multiline_string(font, Vector2(x, rect.position.y + 52), "Click Delete again to erase this save",
			HORIZONTAL_ALIGNMENT_CENTER, w, 15, 3, Color("#ffb0a8"))
	else:
		var level = int(data.get("char_level", 1))
		var rank = "pawn"
		for r in ChessRules.RANKS:
			if level >= ChessRules.RANK_LEVELS[r]:
				rank = r
		var cleared_count = 0
		for c in data.get("cleared", []):
			if int(c) >= 0:
				cleared_count += 1
		game.draw_text(font, Vector2(x, rect.position.y + 56), "Lv %d %s" % [level, rank.capitalize()], 20, Color.WHITE)
		game.draw_text(font, Vector2(x, rect.position.y + 78), "%d of %d levels cleared" % [cleared_count, game.level_count],
			13, Color(1, 1, 1, 0.75))
		# Badges: a gold star for the Flawless badge, otherwise a gold key while the run is still
		# flawless (gray once it's broken), and a crown for the Dark Queen
		var by = rect.position.y + 101
		if bool(data.get("secret_unlocked", false)):
			game.draw_colored_polygon(PieceShapes.star_points(Vector2(x + 9, by), 9, 4), game.GOLD)
		else:
			var flawless = int(data.get("defeats", 0)) == 0
			game.draw_key(Vector2(x + 14, by), 0.9, game.GOLD if flawless else Color(0.6, 0.6, 0.6, 0.5))
		if bool(data.get("crown_earned", false)):
			game.draw_icon("crown_a", Vector2(x + 44, by - 1), 22)
	var del_hover = del_rect.has_point(game.mouse_pos)
	game.draw_rect(del_rect, Color(0.55, 0.1, 0.08, 0.95 if del_hover or deleting else 0.6))
	game.draw_string(font, del_rect.position + Vector2(0, 16), "Delete", HORIZONTAL_ALIGNMENT_CENTER, del_rect.size.x,
		13, Color.WHITE)


## Achievements row on the title screen (under the subtitle): gold stars once earned, faint ones until then.
## The Dark Queen stays a mystery ("???") until her tower has appeared.
func draw_achievements(font: Font, top_left: Vector2, screen: Vector2) -> void:
	var items = [
		["Flawless Run", game.any_slot_has("secret_unlocked")],
		["Defeated the King", game.any_slot_has("king")],
		["Defeated the Dark Queen" if game.any_slot_has("secret_unlocked") else "???", game.any_slot_has("crown_earned")],
	]
	var size = 16
	var star_r = 9.0
	var gap = 26.0
	var widths = []
	var total = 0.0
	for item in items:
		var w = star_r * 2 + 8 + font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		widths.append(w)
		total += w
	total += gap * (items.size() - 1)
	var y = 364.0  # between the subtitle and the menu buttons
	var x = top_left.x + (screen.x - total) / 2
	var bar = Rect2(Vector2(x - 20, top_left.y + y - 18), Vector2(total + 40, 34))
	game.draw_rect(bar, Color(0, 0, 0, 0.45))
	game.draw_rect(bar, Color(game.GOLD, 0.25), false, 1.0)
	for i in items.size():
		var earned: bool = items[i][1]
		var center = Vector2(x + star_r, top_left.y + y - 1)
		var star = PieceShapes.star_points(center, star_r, star_r * 0.45)
		if earned:
			var pulse = 0.5 + 0.5 * sin(game.ui_time * 2.5 + i)
			game.draw_circle(center, star_r + 4, Color(game.GOLD, 0.12 + 0.12 * pulse))  # soft glow
			game.draw_colored_polygon(star, game.GOLD)
			star.append(star[0])
			game.draw_polyline(star, Color("#7a5c12"), 1.5)
		else:
			star.append(star[0])
			game.draw_polyline(star, Color(1, 1, 1, 0.35), 1.5)
		game.draw_text(font, Vector2(x + star_r * 2 + 8, top_left.y + y + 5), items[i][0], size,
			game.GOLD if earned else Color(1, 1, 1, 0.45), HORIZONTAL_ALIGNMENT_LEFT)
		x += widths[i] + gap
