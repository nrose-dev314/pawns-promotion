extends Node2D

# =====================================================================
#  Pawn's Promotion - main.gd
#  Controls: click yellow = move, click red = attack,
#            Space/Enter = end turn, R = restart level.
#  End screens: N = next level, R = replay, 1-9 = pick an unlocked level.
#  T = toggle outlines, Esc = back to the lobby.
#  Menus are clickable. Title: C = continue, N = new game, K = credits.
#  Lobby (war room): click a level, then Play. Arrows/number keys + Enter also work.
#  Art: Kenney asset packs (kenney.nl, CC0). Images in res://art/ replace the
#  placeholder drawings; if one is missing the placeholder is used instead
#  (title_bg.png, lobby_bg.png, lobby_map.png, bg_stone.png, bg_wood.png,
#  bg_slate.png, bg_final.png, bg_secret.png).
#  Secret boss unlocks by clearing the last level without ever being defeated.
#  Progress autosaves after every victory (user://save.json).
#  Debug builds only: U = instant level up, Delete = erase save.
# =====================================================================

# ---------- Display ----------
const TILE_SIZE = 64
const BOARD_TOP = 150
# Board themes ("light"/"dark" squares, "bg" = window background).
# A level can pick one with "theme" in its JSON file; otherwise it's chosen by stage.
const BOARD_THEMES = {
	"stone": {"light": Color("#e6e4dc"), "dark": Color("#a19d92"), "bg": Color("#4d4d4d")},
	"wood":  {"light": Color("#f0d9b5"), "dark": Color("#b58863"), "bg": Color("#3e3329")},
	"slate": {"light": Color("#dee3e6"), "dark": Color("#8ca2ad"), "bg": Color("#2f3a40")},
	"final": {"light": Color("#ece6f2"), "dark": Color("#6b5b95"), "bg": Color("#221b2e")},   # Royal throne
	"secret": {"light": Color("#c9a74f"), "dark": Color("#2e2a33"), "bg": Color("#141216")},  # Obsidian and gold (extra boss)
}
const MOVE_HIGHLIGHT = Color(1, 1, 0, 0.35)
const ATTACK_HIGHLIGHT = Color(1, 0, 0, 0.35)
const PLAYER_COLOR = Color.WHITE
const ENEMY_COLOR = Color("#c0392b")
const OUTLINE_COLOR = Color("#1a1a1a")
const PLAYER_HP_COLOR = Color("#2ecc71")
const ENEMY_HP_COLOR = Color("#e74c3c")
const GOLD = Color("#f1c40f")
const XP_COLOR = Color("#5dade2")
const CREATOR_NAME = "Nathan Rose"   # shown in the credits and on the title screen
const CREDITS_SPEED = 45.0            # pixels per second the credits scroll
const PANEL_WIDTH = 300           # character panel on the right side of the screen
const PANEL_MARGIN = 20
const ENEMY_TURN_DELAY = 0.35  # seconds before enemies act
const MAX_MESSAGES = 5
const MAX_ENEMIES = 5
const SAVE_PATH = "user://save.json"
const DANGER_COLOR = Color(0.9, 0.1, 0.1, 0.45)   # where enemies can attack
const REACH_COLOR = Color(0.1, 0.75, 0.2, 0.5)    # where you can attack
const POPUP_TIME = 0.9         # seconds a damage number stays on screen
const SHAKE_TIME = 0.35        # seconds an enemy shakes after a critical hit
const SHAKE_STRENGTH = 7.0     # pixels side to side (up/down is half this)
const SLICE_CHANCE = 0.2       # normal kills: 20% slice in half, 80% fall over
const DEATH_TIME = {"fall": 0.75, "slice": 0.85, "crumble": 1.0}
const CRUMBLE_DELAY = 0.18     # crit kills shake briefly before crumbling
const GRAVITY = 700.0

# ---------- Directions ----------
const ORTHOGONAL = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DIAGONAL = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
# Knights hit anywhere within the L: 1 or 2 squares straight, or the L's end square
const KNIGHT_OFFSETS = [
	Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, -1), Vector2i(0, -2),
	Vector2i(1, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(-2, 0),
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
# Each type has its own level-1 stats ("hp", "str", "def") and growth per level
# ("hp+", "str+", "def+"). A level 1 Rook is stronger than a level 3 Pawn.
# Levels are set per enemy in the level files: { "type": "rook", "level": 2, ... }
const ENEMY_TYPES = {
	"pawn":   {"name": "Pawn",   "hp": 12, "str": 5,  "def": 1, "hp+": 3,  "str+": 1.5, "def+": 0.5},
	"knight": {"name": "Knight", "hp": 20, "str": 8,  "def": 2, "hp+": 4,  "str+": 1.5, "def+": 0.5},
	"bishop": {"name": "Bishop", "hp": 26, "str": 10, "def": 3, "hp+": 5,  "str+": 2.0, "def+": 0.5},
	"rook":   {"name": "Rook",   "hp": 34, "str": 12, "def": 4, "hp+": 6,  "str+": 2.0, "def+": 1.0},
	"queen":  {"name": "Queen",  "hp": 46, "str": 14, "def": 5, "hp+": 8,  "str+": 2.5, "def+": 1.0},
	# Final boss: moves 1 square any direction, hits all 8 squares around it,
	# and summons a Pawn every few turns
	"king":   {"name": "King",   "hp": 70, "str": 16, "def": 7, "hp+": 10, "str+": 2.5, "def+": 1.0,
			"summon_every": 3},
	# Secret boss: moves and attacks like a Queen, drawn black with a gold outline
	"black_queen": {"name": "Black Queen", "piece": "queen",
			"hp": 90, "str": 16, "def": 6, "hp+": 12, "str+": 2.0, "def+": 0.5,
			"color": Color("#1a1a1a"), "outline": Color("#f1c40f")},
}
const SECRET_LEVEL = -1        # level index used for the secret boss
const FINAL_LEVEL = 9          # level 10: clearing it flawlessly earns the badge
const SECRET_PATH = "res://levels/secret.json"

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
		["circle", Vector2(0, -24), 2.5],
		["poly", [Vector2(0, -23), Vector2(6, -17), Vector2(8, -11), Vector2(7, -6),
				Vector2(-7, -6), Vector2(-8, -11), Vector2(-6, -17)]],
		["rect", Vector2(-9, -6), Vector2(18, 4)],
		["poly", [Vector2(-6, -2), Vector2(6, -2), Vector2(13, 16), Vector2(-13, 16)]],
		["slit", Vector2(-1, -18), Vector2(4, -11), 2.0],
		BASE,
	],
	"rook": [
		["poly", [Vector2(-15, -22), Vector2(-9, -22), Vector2(-9, -17), Vector2(-3, -17),
				Vector2(-3, -22), Vector2(3, -22), Vector2(3, -17), Vector2(9, -17),
				Vector2(9, -22), Vector2(15, -22), Vector2(15, -8), Vector2(-15, -8)]],
		["poly", [Vector2(-10, -8), Vector2(10, -8), Vector2(13, 16), Vector2(-13, 16)]],
		BASE,
	],
	"king": [
		["rect", Vector2(-2.5, -28), Vector2(5, 12)],
		["rect", Vector2(-7, -24), Vector2(14, 4.5)],
		["poly", [Vector2(-13, -14), Vector2(-6, -17), Vector2(0, -15), Vector2(6, -17),
				Vector2(13, -14), Vector2(9, -3), Vector2(-9, -3)]],
		["rect", Vector2(-10, -3), Vector2(20, 4)],
		["poly", [Vector2(-7, 1), Vector2(7, 1), Vector2(13, 16), Vector2(-13, 16)]],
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
var defeats = 0                # times defeated this run (secret unlock needs 0)
var secret_unlocked = false
var level_count = 0

# ---------- Current level ----------
var current_level = 0
var level_name = ""
var level_xp = 0
var layout: Array = []
var board_width = 0
var board_light = Color.WHITE
var board_dark = Color.GRAY
var player_start = Vector2i.ZERO
var enemy_setup: Array = []

# ---------- Battle state ----------
var player_pos = Vector2i.ZERO
var player_hp = 0
var enemies: Array = []        # each enemy is a Dictionary
var has_moved = false
var has_attacked = false
var turn_number = 1
var state = "title"            # title, player_turn, enemy_turn, won, lost
var messages: Array = []
var reward_lines: Array = []   # shown on the victory screen
var popups: Array = []         # floating damage numbers
var checkmate = false          # beat the final level (King)
var confetti: Array = []
var secret_victory = false     # just beat the Black Queen
var embers: Array = []         # rising gold embers on the secret victory screen
var splats: Array = []         # gold paint splash behind the secret victory title
var crown_earned = false       # Gold Crown reward for beating the Black Queen
var credits_scroll = 0.0
var title_time = 0.0           # seconds since the title screen opened (for the arch animation)
var ui_time = 0.0              # always counts up; drives pulsing glows in the lobby and panel
var deaths: Array = []         # death animations in progress
var show_danger = true
var show_help = false
var has_save = false
var fight_started = false      # player has acted in this level (leaving now = defeat)
var pending_confirm = ""       # "restart" or "menu" while waiting for a second key press
var last_fight_abandoned = false
var confirm_new_game = false
var buttons: Array = []        # clickable buttons, rebuilt every time the screen is drawn
var mouse_pos = Vector2.ZERO   # mouse position (local), for button hover effects
var lobby_selected = 0         # level picked on the lobby map
var lobby_notices: Array = []  # unlock messages shown the next time the lobby opens
var level_infos = {}           # level index -> its JSON data (for the lobby)
var current_theme = "stone"
var art_cache = {}


func _ready():
	while FileAccess.file_exists(level_path(level_count)):
		level_count += 1
	if level_count == 0:
		push_error("No level files found. Expected res://levels/level_01.json")
		return
	for i in level_count:
		level_infos[i] = read_level_file(i)
	if FileAccess.file_exists(SECRET_PATH):
		level_infos[SECRET_LEVEL] = read_level_file(SECRET_LEVEL)
	var cursor = art("ui/cursorSword_gold")
	if cursor != null:
		Input.set_custom_mouse_cursor(cursor, Input.CURSOR_ARROW, Vector2(2, 2))
	has_save = load_progress()
	state = "title"
	queue_redraw()


# =====================================================================
#  Art slots: drop images into res://art/ and they replace the placeholders
# =====================================================================

func art(name: String) -> Texture2D:
	if not art_cache.has(name):
		var path = "res://art/%s.png" % name
		art_cache[name] = load(path) if ResourceLoader.exists(path) else null
	return art_cache[name]


# Draws an image over the whole window; returns false if there is no image
func draw_art_fullscreen(name: String) -> bool:
	var tex = art(name)
	if tex == null:
		return false
	draw_texture_rect(tex, Rect2(-position, get_viewport_rect().size), false)
	return true


var style_cache = {}


# A 9-slice panel from res://art/ui (stretches to any size without blurring the corners)
func ui_style(name: String, margin: float) -> StyleBoxTexture:
	if not style_cache.has(name):
		var tex = art("ui/" + name)
		var sb: StyleBoxTexture = null
		if tex != null:
			sb = StyleBoxTexture.new()
			sb.texture = tex
			sb.texture_margin_left = margin
			sb.texture_margin_right = margin
			sb.texture_margin_top = margin
			sb.texture_margin_bottom = margin
		style_cache[name] = sb
	return style_cache[name]


# Draws a Kenney panel, or a plain box if the image is missing
func draw_panel(rect: Rect2, name: String, margin: float = 16.0, fallback: Color = Color("#2a2320")):
	var sb = ui_style(name, margin)
	if sb != null:
		draw_style_box(sb, rect)
		if name == "panel_brown":
			# Darker inner area so light text stays readable on the wood frame
			draw_rect(rect.grow(-10), Color(0.1, 0.07, 0.05, 0.6))
	else:
		draw_rect(rect, fallback)
		draw_rect(rect, Color(GOLD, 0.6), false, 2.0)


# Text with a dark outline so it reads well over any background
func draw_text(font: Font, pos: Vector2, text: String, size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1):
	draw_string_outline(font, pos, text, align, width, size, maxi(3, size / 5),
		Color(0, 0, 0, 0.85 * color.a))
	draw_string(font, pos, text, align, width, size, color)


func draw_icon(name: String, center: Vector2, size: float, color: Color = Color.WHITE):
	var tex = art("icons/" + name)
	if tex != null:
		draw_texture_rect(tex, Rect2(center - Vector2(size, size) / 2, Vector2(size, size)), false, color)


# =====================================================================
#  Buttons (clickable, with hover highlight)
# =====================================================================

func add_button(font: Font, rect: Rect2, label: String, action: String, primary: bool = false,
		font_size: int = 18):
	buttons.append({"rect": rect, "action": action})
	var hover = rect.has_point(mouse_pos)
	var skin = "buttonLong_beige" if primary else "buttonLong_brown"
	if hover:
		skin += "_pressed"
	var sb = ui_style(skin, 12.0)
	if sb != null:
		var face = rect
		if hover:
			face = Rect2(rect.position + Vector2(0, 3), rect.size - Vector2(0, 3))  # pressed look
		draw_style_box(sb, face)
		var label_color = Color("#3a2610") if primary else Color("#f6e7c1")
		var base_y = face.position.y + face.size.y / 2 + font_size * 0.34 - 2
		draw_string(font, Vector2(face.position.x, base_y), label,
			HORIZONTAL_ALIGNMENT_CENTER, face.size.x, font_size, label_color)
		return
	var fill = Color("#3b322b")
	var border = Color(GOLD, 0.55)
	var text_color = Color("#f3e2b0")
	if primary:
		fill = GOLD.lightened(0.15) if hover else GOLD
		border = Color("#7a5c12")
		text_color = Color("#2a1d08")
	elif hover:
		fill = Color("#52463c")
		border = GOLD
	draw_rect(rect, fill)
	draw_rect(rect, border, false, 2.0)
	var baseline = rect.position.y + rect.size.y / 2 + font_size * 0.36
	draw_string(font, Vector2(rect.position.x, baseline), label,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, text_color)


# A row of buttons centered horizontally at y. Each entry: [label, action, primary]
func add_button_row(font: Font, y: float, entries: Array, width: float = 190.0):
	var screen = get_viewport_rect().size
	var gap = 16.0
	var total = entries.size() * width + (entries.size() - 1) * gap
	var x = -position.x + (screen.x - total) / 2
	for entry in entries:
		add_button(font, Rect2(Vector2(x, y), Vector2(width, 44)), entry[0], entry[1], entry[2])
		x += width + gap


func do_action(action: String):
	if action.begins_with("select:"):
		lobby_selected = int(action.substr(7))
	else:
		match action:
			"continue":
				continue_game()
			"new_game":
				if has_save and not confirm_new_game:
					confirm_new_game = true  # ask before erasing a save
				else:
					new_game()
			"help":
				show_help = true
			"credits":
				show_credits()
			"title":
				go_to_title()
			"lobby":
				go_to_lobby()
			"play":
				if lobby_selected == SECRET_LEVEL or is_unlocked(lobby_selected):
					load_level(lobby_selected)
			"next":
				load_level(current_level + 1)
			"replay":
				reset_level()
			"dismiss_notice":
				lobby_notices.pop_front()
	queue_redraw()


# =====================================================================
#  Lobby: the castle war room with a map of the kingdom
# =====================================================================

const REGION_NAMES = {
	"stone": "The Stone Ruins", "wood": "The Wildwood", "slate": "The Armory",
	"final": "The Royal Throne", "secret": "The Obsidian Tower",
}


func go_to_lobby():
	state = "lobby"
	position = Vector2.ZERO
	player_hp = max_hp()
	popups.clear()
	deaths.clear()
	confetti.clear()
	embers.clear()
	pending_confirm = ""
	confirm_new_game = false
	RenderingServer.set_default_clear_color(Color("#16110e"))
	if lobby_selected != SECRET_LEVEL or not secret_unlocked:
		lobby_selected = first_unfinished_level()
	queue_redraw()


func lobby_map_rect() -> Rect2:
	var screen = get_viewport_rect().size
	return Rect2(Vector2(PANEL_MARGIN, PANEL_MARGIN),
		Vector2(screen.x - PANEL_WIDTH - PANEL_MARGIN * 3, 400))


# Levels snake through 4 bands: 1-3 left to right, 4-6 back, 7-9 across, 10 at the bottom
func lobby_node_pos(index: int) -> Vector2:
	var map = lobby_map_rect()
	var band_h = map.size.y / 4
	var band = 3
	var frac = 0.5
	if index == SECRET_LEVEL:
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
	var info = level_infos.get(index, {})
	var level_xp_value = int(info.get("xp", 100))
	if index != SECRET_LEVEL and not is_unlocked(index):
		return "Locked: clear the previous level first"
	if cleared.has(index):
		return "Cleared  -  replay for %d XP" % roundi(level_xp_value * REPLAY_XP_MULT)
	return "Not yet cleared  -  %d XP" % level_xp_value


func enemy_summary(index: int) -> String:
	var counts = {}
	var order = []
	for e in level_infos.get(index, {}).get("enemies", []):
		var key = "%s Lv %d" % [ENEMY_TYPES[e["type"]]["name"], int(e.get("level", 1))]
		if not counts.has(key):
			counts[key] = 0
			order.append(key)
		counts[key] += 1
	var parts = []
	for key in order:
		parts.append(key if counts[key] == 1 else "%s x%d" % [key, counts[key]])
	return "Enemies: " + ", ".join(PackedStringArray(parts))


func draw_lobby(font: Font):
	var screen = get_viewport_rect().size
	# Background: castle hall (placeholder: dark stone wall)
	if not draw_art_fullscreen("lobby_bg"):
		draw_rect(Rect2(Vector2.ZERO, screen), Color("#1d1713"))
		for row in range(0, int(screen.y / 28) + 1):
			var offset = 0 if row % 2 == 0 else 28
			for col in range(-1, int(screen.x / 56) + 1):
				draw_rect(Rect2(Vector2(col * 56 + offset, row * 28), Vector2(56, 28)),
					Color(1, 1, 1, 0.035), false, 1.0)

	# The war map
	var map = lobby_map_rect()
	var map_tex = art("lobby_map")
	if map_tex != null:
		draw_texture_rect(map_tex, map, false)
	else:
		draw_panel(map.grow(14), "panel_brown", 16.0, Color("#3a2c1e"))
		var band_h = map.size.y / 4
		var bands = ["stone", "wood", "slate", "final"]
		for b in 4:
			var band = Rect2(map.position + Vector2(0, band_h * b), Vector2(map.size.x, band_h - 4))
			var theme = BOARD_THEMES[bands[b]]
			draw_rect(band, Color(theme["dark"], 0.85))
			# Faint chessboard pattern across each region
			var sq = 20.0
			for yy in int(band.size.y / sq) + 1:
				for xx in int(band.size.x / sq) + 1:
					if (xx + yy) % 2 == 0:
						var cell = Rect2(band.position + Vector2(xx * sq, yy * sq), Vector2(sq, sq))
						cell = cell.intersection(band)
						if cell.has_area():
							draw_rect(cell, Color(theme["light"], 0.12))
			draw_string(font, band.position + Vector2(10, 20), REGION_NAMES[bands[b]],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.75))

	# Path between levels
	for i in range(1, level_count):
		draw_dashed_line(lobby_node_pos(i - 1), lobby_node_pos(i), Color(GOLD, 0.55), 3.0, 10.0)

	# Level markers
	for i in level_count:
		var pos = lobby_node_pos(i)
		var radius = 28.0 if i == FINAL_LEVEL else 22.0
		var unlocked = is_unlocked(i)
		var fill = Color("#4a4a4a")
		if cleared.has(i):
			fill = PLAYER_HP_COLOR
		elif unlocked:
			fill = Color("#e8dfc8")
		var hover = unlocked and pos.distance_to(mouse_pos) <= radius + 4
		if i == lobby_selected:
			# Selected: bigger, with a pulsing gold glow and a double ring
			var pulse = 0.5 + 0.5 * sin(ui_time * 3.0)
			radius += 4.0 + 2.0 * pulse
			draw_soft_glow(pos, radius + 22, GOLD, 0.35 + 0.25 * pulse)
			draw_circle(pos, radius + 9, GOLD.lightened(0.2 * pulse))
			draw_circle(pos, radius + 5, OUTLINE_COLOR)
			draw_circle(pos, radius + 3, GOLD)
		elif hover:
			draw_circle(pos, radius + 6, Color(GOLD, 0.6))
		draw_circle(pos, radius + 2, OUTLINE_COLOR)
		if hover and i != lobby_selected:
			fill = fill.lightened(0.15)
		draw_circle(pos, radius, fill)
		# Shine on the top-left of every unlocked marker
		if unlocked:
			draw_circle(pos + Vector2(-radius * 0.35, -radius * 0.4), radius * 0.28, Color(1, 1, 1, 0.25))
		if unlocked or art("icons/lock_closed") == null:
			var num_size = 24 if i == lobby_selected else 20
			draw_string(font, pos + Vector2(-radius, num_size * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER,
				radius * 2, num_size, OUTLINE_COLOR if unlocked else Color(1, 1, 1, 0.4))
			if cleared.has(i):  # small gold check badge on cleared levels
				var badge = pos + Vector2(radius * 0.75, -radius * 0.75)
				draw_circle(badge, 9, OUTLINE_COLOR)
				draw_circle(badge, 7.5, GOLD)
				draw_polyline(PackedVector2Array([badge + Vector2(-4, 0), badge + Vector2(-1, 3), badge + Vector2(4, -3)]),
					OUTLINE_COLOR, 2.0)
		else:
			draw_icon("lock_closed", pos, radius * 1.3, Color(1, 1, 1, 0.55))
		if unlocked:
			buttons.append({"rect": Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2),
				"action": "select:%d" % i})

	# The secret tower: a faint "?" until it's unlocked
	if level_infos.has(SECRET_LEVEL):
		var pos = lobby_node_pos(SECRET_LEVEL)
		if secret_unlocked:
			if lobby_selected == SECRET_LEVEL:
				draw_circle(pos, 31, GOLD)
			draw_circle(pos, 25, Color("#141216"))
			draw_arc(pos, 25, 0, TAU, 40, GOLD, 2.0)
			draw_set_transform(pos + Vector2(0, 2), 0.0, Vector2(0.55, 0.55))
			draw_piece("queen", Vector2.ZERO, Color("#1a1a1a"), GOLD)
			draw_set_transform(Vector2.ZERO, 0.0)
			buttons.append({"rect": Rect2(pos - Vector2(25, 25), Vector2(50, 50)),
				"action": "select:%d" % SECRET_LEVEL})
		else:
			draw_arc(pos, 20, 0, TAU, 32, Color(1, 1, 1, 0.18), 1.5)
			draw_string(font, pos + Vector2(-20, 8), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 22,
				Color(1, 1, 1, 0.2))

	# Your piece stands on the next level to beat, like a game token
	var token_level = first_unfinished_level()
	var bob = sin(ui_time * 2.2) * 4.0  # the token gently bobs up and down
	draw_set_transform(lobby_node_pos(token_level) + Vector2(0, -44 + bob), 0.0, Vector2(0.7, 0.7))
	draw_piece(player_rank(), Vector2.ZERO, PLAYER_COLOR, player_outline())
	draw_set_transform(Vector2.ZERO, 0.0)

	# Info about the selected level
	var info_rect = Rect2(Vector2(map.position.x - 8, map.end.y + 22), Vector2(map.size.x + 16, 104))
	draw_panel(info_rect, "panel_brown")
	var info = level_infos.get(lobby_selected, {})
	var heading = "Level %d: %s" % [lobby_selected + 1, info.get("name", "")]
	if lobby_selected == SECRET_LEVEL:
		heading = "SECRET: %s" % info.get("name", "")
	var tx = info_rect.position.x + 22
	draw_string(font, Vector2(tx, info_rect.position.y + 38), heading,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GOLD)
	draw_string(font, Vector2(tx, info_rect.position.y + 64), enemy_summary(lobby_selected),
		HORIZONTAL_ALIGNMENT_LEFT, info_rect.size.x - 44, 15, Color(1, 1, 1, 0.9))
	draw_string(font, Vector2(tx, info_rect.position.y + 86), level_status_text(lobby_selected),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.65))

	# Buttons
	var by = info_rect.end.y + 12
	var bx = info_rect.position.x
	var bw = (info_rect.size.x - 32) / 3
	var can_play = lobby_selected == SECRET_LEVEL or is_unlocked(lobby_selected)
	if can_play:
		add_button(font, Rect2(Vector2(bx, by), Vector2(bw, 48)), "Play", "play", true, 22)
	add_button(font, Rect2(Vector2(bx + bw + 16, by), Vector2(bw, 48)), "How to Play", "help")
	add_button(font, Rect2(Vector2(bx + (bw + 16) * 2, by), Vector2(bw, 48)), "Title Screen", "title")

	draw_character_panel(font)

	# Unlock messages: shown one at a time, click OK to dismiss
	if not lobby_notices.is_empty():
		buttons.clear()
		draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, 0.6))
		var box = Rect2(Vector2(screen.x / 2 - 330, screen.y / 2 - 90), Vector2(660, 180))
		draw_panel(box, "panel_beige", 16.0)
		var notice_color = Color("#3a2610") if art("ui/panel_beige") != null else Color.WHITE
		draw_string(font, box.position + Vector2(24, 70), lobby_notices[0],
			HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 48, 20, notice_color)
		add_button(font, Rect2(box.position + Vector2(box.size.x / 2 - 80, 110), Vector2(160, 44)),
			"OK", "dismiss_notice", true)


func handle_lobby_key(key: Key) -> bool:
	if not lobby_notices.is_empty():
		if key == KEY_ENTER or key == KEY_SPACE or key == KEY_ESCAPE:
			do_action("dismiss_notice")
		return true
	match key:
		KEY_ENTER, KEY_SPACE:
			do_action("play")
		KEY_ESCAPE:
			go_to_title()
		KEY_RIGHT, KEY_DOWN:
			lobby_step(1)
		KEY_LEFT, KEY_UP:
			lobby_step(-1)
		_:
			if (key >= KEY_1 and key <= KEY_9) or key == KEY_0:
				var index = 9 if key == KEY_0 else key - KEY_1  # 0 = level 10
				if index < level_count and is_unlocked(index):
					lobby_selected = index
			else:
				return false
	queue_redraw()
	return true


# Move the map selection to the next/previous unlocked level (secret tower last)
func lobby_step(direction: int):
	var order = []
	for i in level_count:
		if is_unlocked(i):
			order.append(i)
	if secret_unlocked and level_infos.has(SECRET_LEVEL):
		order.append(SECRET_LEVEL)
	var at = order.find(lobby_selected)
	if at == -1:
		lobby_selected = order[0]
	else:
		lobby_selected = order[clampi(at + direction, 0, order.size() - 1)]


# =====================================================================
#  Title screen
# =====================================================================

func continue_game():
	load_progress()
	if last_fight_abandoned:
		lobby_notices.append("Your last battle was left unfinished and counted as a defeat.")
		last_fight_abandoned = false
	go_to_lobby()


func new_game():
	show_help = true  # show How to Play at the start of every new game
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	has_save = false
	char_level = 1
	xp = 0
	cleared.clear()
	defeats = 0
	secret_unlocked = false
	crown_earned = false
	fight_started = false
	lobby_notices.clear()
	go_to_lobby()


func go_to_title():
	title_time = 0.0
	has_save = FileAccess.file_exists(SAVE_PATH)
	confirm_new_game = false
	popups.clear()
	deaths.clear()
	state = "title"
	queue_redraw()


func handle_title_key(key: Key) -> bool:
	if key == KEY_K:
		show_credits()
		return true
	var start_key = key == KEY_ENTER or key == KEY_SPACE
	if has_save and (key == KEY_C or start_key):
		continue_game()
		return true
	if key == KEY_N or (not has_save and start_key):
		do_action("new_game")
		return true
	return false


# =====================================================================
#  Saving (autosave after every victory)
# =====================================================================

func save_progress():
	var data = {
		"char_level": char_level, "xp": xp, "cleared": cleared.keys(),
		"defeats": defeats, "secret_unlocked": secret_unlocked, "crown_earned": crown_earned,
		"fight_in_progress": fight_started and not in_secret(),
	}
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write save file")
		return
	file.store_string(JSON.stringify(data))
	has_save = true


func load_progress() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return false
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return false
	char_level = clampi(int(data.get("char_level", 1)), 1, MAX_LEVEL)
	xp = maxi(0, int(data.get("xp", 0)))
	cleared.clear()
	for index in data.get("cleared", []):
		cleared[int(index)] = true
	defeats = int(data.get("defeats", 0))
	secret_unlocked = bool(data.get("secret_unlocked", false))
	crown_earned = bool(data.get("crown_earned", false))
	if not cleared.has(FINAL_LEVEL):
		secret_unlocked = false  # fixes saves that unlocked it early (before level 10 existed)
	if data.get("fight_in_progress", false):
		# The game was closed in the middle of a fight: that counts as a defeat
		defeats += 1
		fight_started = false
		last_fight_abandoned = true
		save_progress()
	return true


# Flawless run still in progress (no defeats yet, badge not earned yet)
func is_flawless() -> bool:
	return defeats == 0 and not secret_unlocked


# The Flawless badge is earned by clearing the last level without a defeat.
# Once earned it stays, even if the player is defeated later.
func has_flawless_badge() -> bool:
	return secret_unlocked


# Called on the player's first move or attack in a level
func mark_fight_started():
	if fight_started or in_secret():
		return
	fight_started = true
	save_progress()


# Leaving a fight early (restart or menu) counts as a defeat
func abandon_fight():
	if fight_started and not in_secret():
		defeats += 1
	fight_started = false
	save_progress()


# Restarting or leaving mid-fight on a flawless run needs a second key press
func needs_confirm() -> bool:
	return state == "player_turn" and fight_started and is_flawless() and not in_secret()


# The first level not yet cleared (or the last level if all are cleared)
func first_unfinished_level() -> int:
	for i in level_count:
		if not cleared.has(i):
			return i
	return level_count - 1


# =====================================================================
#  Levels
# =====================================================================

func level_path(index: int) -> String:
	if index == SECRET_LEVEL:
		return SECRET_PATH
	return "res://levels/level_%02d.json" % (index + 1)


func in_secret() -> bool:
	return current_level == SECRET_LEVEL


func regular_cleared_count() -> int:
	var count = 0
	for index in cleared.keys():
		if index >= 0:
			count += 1
	return count


func to_cell(value) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))


func read_level_file(index: int) -> Dictionary:
	var file = FileAccess.open(level_path(index), FileAccess.READ)
	if file == null:
		push_error("Could not open " + level_path(index))
		return {}
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Invalid JSON in " + level_path(index))
		return {}
	return data


func load_level(index: int):
	var data = read_level_file(index)
	if data.is_empty():
		return

	current_level = index
	level_name = data.get("name", "Level %d" % (index + 1))
	level_xp = int(data.get("xp", 100))
	current_theme = data.get("theme", default_theme(index))
	var theme = BOARD_THEMES[current_theme]
	board_light = theme["light"]
	board_dark = theme["dark"]
	RenderingServer.set_default_clear_color(theme["bg"])
	layout = data["layout"]
	player_start = to_cell(data["player_start"])
	enemy_setup = data["enemies"]

	board_width = 0
	for row in layout:
		board_width = maxi(board_width, row.length())

	# Center the board horizontally
	var screen = get_viewport_rect().size
	var play_width = screen.x - PANEL_WIDTH - PANEL_MARGIN * 2
	position = Vector2(roundf((play_width - board_width * TILE_SIZE) / 2.0) + PANEL_MARGIN, BOARD_TOP)
	reset_level()


func reset_level():
	player_pos = player_start
	player_hp = max_hp()  # HP refills every level
	enemies.clear()
	for setup in enemy_setup:
		var type = setup["type"]
		var enemy = make_enemy(type, int(setup.get("level", 1)))
		if setup.has("summon_level"):
			enemy["summon_level"] = int(setup["summon_level"])
		enemy["pos"] = to_cell(setup["pos"])
		enemies.append(enemy)
	has_moved = false
	has_attacked = false
	turn_number = 1
	state = "player_turn"
	messages.clear()
	reward_lines.clear()
	popups.clear()
	fight_started = false
	pending_confirm = ""
	deaths.clear()
	checkmate = false
	confetti.clear()
	secret_victory = false
	embers.clear()
	splats.clear()
	if in_secret():
		log_message("SECRET BATTLE: %s" % level_name)
	else:
		log_message("Level %d: %s" % [current_level + 1, level_name])
	queue_redraw()


# Stages: levels 1-3 stone, 4-6 wood, 7-9 slate, 10+ final
func default_theme(index: int) -> String:
	if index < 3:
		return "stone"
	if index < 6:
		return "wood"
	if index < 9:
		return "slate"
	return "final"


# Creates an enemy of this type at the given level
func make_enemy(type: String, level: int) -> Dictionary:
	var stats = ENEMY_TYPES[type]
	var enemy = stats.duplicate()
	enemy["type"] = stats.get("piece", type)  # how it moves, attacks and looks
	enemy["level"] = level
	var steps = level - 1
	enemy["max_hp"] = roundi(stats["hp"] + stats["hp+"] * steps)
	enemy["strength"] = roundi(stats["str"] + stats["str+"] * steps)
	enemy["defense"] = roundi(stats["def"] + stats["def+"] * steps)
	enemy["hp"] = enemy["max_hp"]
	return enemy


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
	fight_started = false
	var first_clear = not cleared.has(current_level)
	var reward = level_xp if first_clear else roundi(level_xp * REPLAY_XP_MULT)
	cleared[current_level] = true
	reward_lines.clear()
	reward_lines.append("+%d XP %s" % [reward, "(first clear)" if first_clear else "(replay, 50%)"])
	reward_lines.append_array(gain_xp(reward))

	if current_level == FINAL_LEVEL:
		checkmate = true
		reward_lines.insert(0, "You defeated the King and claimed the throne!")
		start_confetti()

	if in_secret():
		secret_victory = true
		if not crown_earned:
			crown_earned = true
			reward_lines.append("REWARD: the Gold Crown! Your Queen now wears gold.")
			lobby_notices.append("GOLD CROWN EARNED: your Queen now wears gold. Long may she reign!")
		start_embers()
		make_splats()
	elif current_level == FINAL_LEVEL and defeats == 0 and not secret_unlocked:
		secret_unlocked = true
		reward_lines.append("FLAWLESS BADGE EARNED: you cleared every level without being defeated!")
		reward_lines.append("SECRET UNLOCKED")
		reward_lines.append("A dark tower has appeared on the war map...")
		lobby_notices.append("FLAWLESS BADGE EARNED: you cleared every level without being defeated!")
		lobby_notices.append("A dark tower has appeared at the edge of the map. The Black Queen awaits...")

	save_progress()
	reward_lines.append("Progress saved")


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
		"bishop", "king":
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
		if crit:
			enemy["shake"] = SHAKE_TIME
			add_popup(enemy["pos"], "-%d!" % damage, GOLD)
		else:
			add_popup(enemy["pos"], "-%d" % damage, Color.WHITE)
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
		var enemy = enemies[index]
		log_message("%s defeated!" % enemy["name"])
		start_death(enemy, crit)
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
		"king":
			return DIAGONAL.has(diff) or ORTHOGONAL.has(diff)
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


# Squares an enemy of this type standing on `pos` could attack.
# `ignore` is the enemy's real square, so it doesn't block its own lines.
func attacked_cells(pos: Vector2i, type: String, ignore: Vector2i) -> Array:
	var cells = []
	match type:
		"pawn":
			for d in DIAGONAL:
				cells.append(pos + d)
		"knight":
			for d in KNIGHT_OFFSETS:
				cells.append(pos + d)
		"bishop":
			cells = ray_cells(pos, DIAGONAL, ignore)
		"rook":
			cells = ray_cells(pos, ORTHOGONAL, ignore)
		"queen":
			cells = ray_cells(pos, DIAGONAL, ignore)
			cells.append_array(ray_cells(pos, ORTHOGONAL, ignore))
		"king":
			for d in ORTHOGONAL + DIAGONAL:
				cells.append(pos + d)
	var result = []
	for cell in cells:
		if is_tile(cell):
			result.append(cell)
	return result


# Squares along each direction until blocked by an enemy (lines pass over gaps)
func ray_cells(pos: Vector2i, dirs: Array, ignore: Vector2i) -> Array:
	var cells = []
	for dir in dirs:
		var cell = pos + dir
		while in_bounds(cell):
			cells.append(cell)
			if cell != ignore and enemy_index_at(cell) != -1:
				break
			cell += dir
	return cells


# Red outlines: squares enemies can attack from where they stand right now
func danger_cells() -> Array:
	var danger = {}
	for enemy in enemies:
		for cell in attacked_cells(enemy["pos"], enemy["type"], enemy["pos"]):
			danger[cell] = true
	return danger.keys()


# Green outlines: squares the player can attack from where they stand
func player_reach_cells() -> Array:
	var reach = {}
	for offset in player_single_offsets():
		reach[player_pos + offset] = true
	for rule in player_line_attacks():
		for dir in rule[0]:
			var cell = player_pos + dir
			while in_bounds(cell):  # lines pierce enemies and pass over gaps
				reach[cell] = true
				cell += dir
	var result = []
	for cell in reach.keys():
		if is_tile(cell):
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
			add_popup(player_pos, "-%d" % damage, ENEMY_HP_COLOR)
			log_message("%s hits you for %d" % [enemy["name"], damage])
			if player_hp <= 0:
				player_hp = 0
				state = "lost"
				fight_started = false
				if not in_secret():
					defeats += 1
					save_progress()
				return

	run_summons()


# Bosses with "summon_every" call in a Pawn next to them every few turns
func run_summons():
	var summoners = []
	for enemy in enemies:
		if enemy.has("summon_every") and turn_number % int(enemy["summon_every"]) == 0:
			summoners.append(enemy)
	for boss in summoners:
		if enemies.size() >= MAX_ENEMIES:
			return
		for dir in ORTHOGONAL + DIAGONAL:
			var cell = boss["pos"] + dir
			if can_move_to(cell):
				var pawn = make_enemy("pawn", int(boss.get("summon_level", boss["level"])))
				pawn["pos"] = cell
				enemies.append(pawn)
				add_popup(cell, "+Pawn", GOLD)
				log_message("The %s summons a Pawn!" % boss["name"])
				break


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
		add_popup(player_pos, "+%d" % healed, PLAYER_HP_COLOR)
		log_message("You regenerate %d HP" % healed)
	state = "player_turn"
	queue_redraw()


# =====================================================================
#  Floating damage numbers
# =====================================================================

func add_popup(cell: Vector2i, text: String, color: Color):
	# Stack numbers that land on the same square at the same moment
	var stacked = 0
	for p in popups:
		if p["cell"] == cell and p["age"] < 0.05:
			stacked += 1
	popups.append({"cell": cell, "text": text, "color": color, "age": 0.0, "offset": stacked * 18})


func _process(delta):
	var animating = false

	if not popups.is_empty():
		for p in popups:
			p["age"] += delta
		popups = popups.filter(func(p): return p["age"] < POPUP_TIME)
		animating = true

	for enemy in enemies + deaths:
		if enemy.get("shake", 0.0) > 0.0:
			enemy["shake"] = maxf(0.0, enemy["shake"] - delta)
			animating = true

	if checkmate and state == "won" and not confetti.is_empty():
		update_confetti(delta)
		animating = true

	if secret_victory and state == "won":
		update_embers(delta)
		animating = true

	if state == "credits":
		credits_scroll += CREDITS_SPEED * delta
		animating = true

	if state == "title":
		title_time += delta
		animating = true

	ui_time += delta
	if state == "lobby" or (state == "player_turn" and (is_flawless() or has_flawless_badge())):
		animating = true  # keeps the pulsing glows moving

	if not deaths.is_empty():
		for death in deaths:
			death["age"] += delta
		deaths = deaths.filter(func(d): return d["age"] < DEATH_TIME[d["kind"]])
		animating = true

	if animating:
		queue_redraw()


# Gold embers drifting upward on the secret victory screen
func start_embers():
	embers.clear()
	var screen = get_viewport_rect().size
	for i in 70:
		embers.append({
			"pos": Vector2(randf() * screen.x, randf_range(0, screen.y)),
			"speed": randf_range(25, 70),
			"wobble": randf() * TAU,
			"size": randf_range(1.5, 3.5),
			"color": GOLD if i % 3 else Color("#ff9f43"),
		})


func update_embers(delta: float):
	var screen_h = get_viewport_rect().size.y
	for e in embers:
		e["wobble"] += delta * 2.0
		e["pos"] += Vector2(sin(e["wobble"]) * 12.0, -e["speed"]) * delta
		if e["pos"].y < -10:
			e["pos"] = Vector2(e["pos"].x, screen_h + 10)  # loop back to the bottom


func draw_embers():
	var screen_h = get_viewport_rect().size.y
	for e in embers:
		var color: Color = e["color"]
		color.a = clampf(e["pos"].y / screen_h, 0.0, 1.0)  # fade as they rise
		draw_circle(-position + e["pos"], e["size"], color)


# A graffiti-style gold paint splash behind the secret victory title
func make_splats():
	splats.clear()
	var screen = get_viewport_rect().size
	var center = Vector2(screen.x / 2, screen.y / 2 - 90)
	# Main splash: a lumpy, spiky blob
	var blob = PackedVector2Array()
	var points = 48
	for i in points:
		var a = TAU * i / points
		var r = 1.0 + randf_range(-0.08, 0.18)
		if randf() < 0.2:
			r += randf_range(0.2, 0.45)  # occasional spike
		blob.append(center + Vector2(cos(a) * 330 * r, sin(a) * 75 * r))
	splats.append({"kind": "poly", "points": blob})
	# Drips running down from the bottom edge
	for i in 7:
		var x = center.x + randf_range(-260, 260)
		var length = randf_range(30, 90)
		splats.append({"kind": "drip", "x": x, "top": center.y + 50, "length": length,
			"width": randf_range(5, 10)})
	# Flecks of paint around the splash
	for i in 18:
		var a = randf() * TAU
		var dist = randf_range(1.15, 1.6)
		splats.append({"kind": "dot", "pos": center + Vector2(cos(a) * 330 * dist, sin(a) * 85 * dist),
			"size": randf_range(3, 9)})


func draw_splats():
	draw_set_transform(-position, 0.0)
	var paint = Color("#c9a227")
	for sp in splats:
		match sp["kind"]:
			"poly":
				draw_colored_polygon(sp["points"], paint)
			"drip":
				var rect = Rect2(Vector2(sp["x"] - sp["width"] / 2, sp["top"]), Vector2(sp["width"], sp["length"]))
				draw_rect(rect, paint)
				draw_circle(Vector2(sp["x"], sp["top"] + sp["length"]), sp["width"] * 0.7, paint)
			"dot":
				draw_circle(sp["pos"], sp["size"], paint)
	draw_set_transform(Vector2.ZERO, 0.0)


# Gold, white and purple confetti for the Checkmate screen
func start_confetti():
	confetti.clear()
	var screen = get_viewport_rect().size
	var colors = [GOLD, Color.WHITE, Color("#9b7fd4"), Color("#f7dc6f")]
	for i in 90:
		confetti.append({
			"pos": Vector2(randf() * screen.x, randf_range(-screen.y, 0)),
			"speed": randf_range(70, 160),
			"drift": randf_range(-30, 30),
			"angle": randf() * TAU,
			"spin": randf_range(-5, 5),
			"color": colors[i % colors.size()],
			"size": Vector2(randf_range(5, 9), randf_range(9, 14)),
		})


func update_confetti(delta: float):
	var screen_h = get_viewport_rect().size.y
	for c in confetti:
		c["pos"] += Vector2(c["drift"], c["speed"]) * delta
		c["angle"] += c["spin"] * delta
		if c["pos"].y > screen_h + 20:
			c["pos"] = Vector2(c["pos"].x, -20)  # loop back to the top


func draw_confetti():
	for c in confetti:
		draw_set_transform(-position + c["pos"], c["angle"])
		draw_rect(Rect2(-c["size"] / 2, c["size"]), c["color"])
	draw_set_transform(Vector2.ZERO, 0.0)


# Side-to-side shake with a smaller up-and-down bounce, fading out over time
func shake_offset(enemy: Dictionary) -> Vector2:
	var remaining = enemy.get("shake", 0.0)
	if remaining <= 0.0:
		return Vector2.ZERO
	var strength = SHAKE_STRENGTH * (remaining / SHAKE_TIME)
	var t = SHAKE_TIME - remaining
	return Vector2(sin(t * 70.0) * strength, cos(t * 55.0) * strength * 0.5)


# =====================================================================
#  Death animations
#    crumble - killed by a critical hit: shakes, then breaks into falling chunks
#    slice   - 20% of normal kills: cut diagonally, top half slides off
#    fall    - 80% of normal kills: tips over and fades
# =====================================================================

func start_death(enemy: Dictionary, crit: bool):
	var death = enemy  # reuse the enemy's data (type, pos, shake)
	death["age"] = 0.0
	if crit:
		death["kind"] = "crumble"
		death["chunks"] = make_chunks(enemy["type"])
	elif randf() < SLICE_CHANCE:
		death["kind"] = "slice"
		death["cut"] = Vector2(1, -0.45).normalized()  # direction of the cut line
	else:
		death["kind"] = "fall"
		death["dir"] = 1.0 if randf() < 0.5 else -1.0  # fall left or right
	deaths.append(death)


# The piece's outline as polygons (circles and rectangles converted), centered on 0,0
func piece_polygons(type: String, size_mult: float) -> Array:
	var k = TILE_SIZE / 64.0 * size_mult
	var polys = []
	for part in PIECE_SHAPES[type]:
		match part[0]:
			"circle":
				polys.append(circle_polygon(part[1] * k, part[2] * k))
			"rect":
				var p: Vector2 = part[1] * k
				var sz: Vector2 = part[2] * k
				polys.append(PackedVector2Array([p, p + Vector2(sz.x, 0), p + sz, p + Vector2(0, sz.y)]))
			"poly":
				var pts = PackedVector2Array()
				for v in part[1]:
					pts.append(v * k)
				polys.append(pts)
	return polys


func circle_polygon(c: Vector2, r: float, segments: int = 16) -> PackedVector2Array:
	var pts = PackedVector2Array()
	for i in segments:
		var a = TAU * i / segments
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


# Keeps only the parts of the polygons inside `clip`
func clip_to(polys: Array, clip: PackedVector2Array) -> Array:
	var result = []
	for poly in polys:
		for piece in Geometry2D.intersect_polygons(poly, clip):
			if polygon_area(piece) > 1.0:  # skip tiny slivers that can't be drawn
				result.append(piece)
	return result


func polygon_area(poly: PackedVector2Array) -> float:
	var area = 0.0
	for i in poly.size():
		var a = poly[i]
		var b = poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	return absf(area) / 2.0


# A big rectangle covering one side of a line through `point` along `dir`
func half_plane(point: Vector2, dir: Vector2, side: float) -> PackedVector2Array:
	var normal = Vector2(dir.y, -dir.x) * side
	return PackedVector2Array([
		point - dir * 200, point + dir * 200,
		point + dir * 200 + normal * 200, point - dir * 200 + normal * 200,
	])


# Breaks the piece into small square chunks, each with its own velocity and spin
func make_chunks(type: String) -> Array:
	var chunks = []
	var polys = piece_polygons(type, 1.0)
	var size = 9.0 * TILE_SIZE / 64.0
	var y = -28.0 * TILE_SIZE / 64.0
	while y < 26.0 * TILE_SIZE / 64.0:
		var x = -20.0 * TILE_SIZE / 64.0
		while x < 20.0 * TILE_SIZE / 64.0:
			var cell = PackedVector2Array([
				Vector2(x, y), Vector2(x + size, y), Vector2(x + size, y + size), Vector2(x, y + size),
			])
			var pieces = clip_to(polys, cell)
			if not pieces.is_empty():
				var mid = Vector2(x + size / 2, y + size / 2)
				# Store chunk shapes relative to their own middle so they can spin
				var local = []
				for poly in pieces:
					var moved = PackedVector2Array()
					for v in poly:
						moved.append(v - mid)
					local.append(moved)
				chunks.append({
					"polys": local,
					"mid": mid,
					"vel": Vector2(mid.x * 3.0 + randf_range(-30, 30), randf_range(-150, -40)),
					"spin": randf_range(-8.0, 8.0),
				})
			x += size
		y += size
	return chunks


func faded(color: Color, alpha: float) -> Color:
	var c = color
	c.a = alpha
	return c


func draw_polys(polys: Array, fill: Color, edge: Color):
	for poly in polys:
		if poly.size() >= 3:
			draw_colored_polygon(poly, fill)
			var closed = poly.duplicate()
			closed.append(poly[0])
			draw_polyline(closed, edge, 1.5)


func draw_death(death: Dictionary):
	var age: float = death["age"]
	var total: float = DEATH_TIME[death["kind"]]
	var center = cell_center(death["pos"])
	var type: String = death["type"]
	var body: Color = death.get("color", ENEMY_COLOR)
	var line: Color = death.get("outline", OUTLINE_COLOR)

	match death["kind"]:
		"fall":
			# Tip over around the base, then fade once it hits the ground
			var tip_time = 0.45
			var t = minf(age / tip_time, 1.0)
			var angle = death["dir"] * PI / 2 * t * t  # speeds up as it falls
			var alpha = 1.0 if age < tip_time else 1.0 - (age - tip_time) / (total - tip_time)
			var base = Vector2(0, 23 * TILE_SIZE / 64.0)
			draw_set_transform(center + base, angle)
			draw_piece(type, -base, faded(body, alpha), faded(line, alpha))

		"slice":
			var cut: Vector2 = death["cut"]
			var pivot = Vector2(0, -2)
			var top = clip_to(piece_polygons(type, 1.0), half_plane(pivot, cut, 1.0))
			var bottom = clip_to(piece_polygons(type, 1.0), half_plane(pivot, cut, -1.0))
			var slide = clampf((age - 0.12) / 0.4, 0.0, 1.0)
			var alpha = clampf(1.0 - (age - 0.5) / (total - 0.5), 0.0, 1.0)
			var fill = faded(body, alpha)
			var edge = faded(line, alpha)
			# Bottom half stays put
			draw_set_transform(center, 0.0)
			draw_polys(bottom, fill, edge)
			# Top half slides along the cut and drops a little
			var offset = cut * 16.0 * slide + Vector2(0, 10.0 * slide * slide)
			draw_set_transform(center + offset, 0.35 * slide)
			draw_polys(top, fill, edge)
			# Quick white slash across the piece
			if age < 0.25:
				draw_set_transform(center, 0.0)
				var slash_alpha = 1.0 - age / 0.25
				draw_line(pivot - cut * 30, pivot + cut * 30, Color(1, 1, 1, slash_alpha), 3.0)

		"crumble":
			if age < CRUMBLE_DELAY:
				# Shake in one piece first
				draw_piece(type, center + shake_offset(death), body, line)
			else:
				var t = age - CRUMBLE_DELAY
				var alpha = clampf(1.0 - t / (total - CRUMBLE_DELAY), 0.0, 1.0)
				for chunk in death["chunks"]:
					var pos = center + chunk["mid"] + chunk["vel"] * t + Vector2(0, GRAVITY * t * t / 2)
					draw_set_transform(pos, chunk["spin"] * t)
					draw_polys(chunk["polys"], faded(body, alpha), faded(line, alpha))

	draw_set_transform(Vector2.ZERO, 0.0)  # back to normal drawing


# =====================================================================
#  Drawing
# =====================================================================

# =====================================================================
#  Credits
# =====================================================================

func show_credits():
	credits_scroll = 0.0
	state = "credits"
	queue_redraw()


# Each line: [text, font size, color]
func credits_lines() -> Array:
	var dim = Color(1, 1, 1, 0.55)
	var lines = [
		["PAWN'S PROMOTION", 52, GOLD],
		["A chess tactics RPG", 20, dim],
		["", 40, dim],
		["Created by", 18, dim],
		[CREATOR_NAME, 34, Color.WHITE],
		["", 30, dim],
		["Game design, programming and testing", 18, dim],
		[CREATOR_NAME, 24, Color.WHITE],
		["", 30, dim],
		["Made with", 18, dim],
		["Godot Engine", 26, Color.WHITE],
		["", 30, dim],
		["Art", 18, dim],
		["Kenney (kenney.nl)", 26, Color.WHITE],
		["", 50, dim],
		["Thanks for playing!", 40, GOLD],
		["", 80, dim],
		["Godot Engine license", 16, dim],
	]
	# Godot's MIT license asks games to include its license text
	for license_line in Engine.get_license_text().split("\n"):
		lines.append([license_line, 12, Color(1, 1, 1, 0.4)])
	return lines


func draw_credits(font: Font):
	var screen = get_viewport_rect().size
	var top_left = -position
	draw_rect(Rect2(top_left, screen), Color("#0d0c10"))
	var y = screen.y - credits_scroll
	var total = 0.0
	for line in credits_lines():
		var gap = line[1] * 1.6
		if line[0] != "" and y > -40 and y < screen.y + 40:
			draw_string(font, top_left + Vector2(0, y), line[0],
				HORIZONTAL_ALIGNMENT_CENTER, screen.x, line[1], line[2])
		y += gap
		total += gap
	# Start over once everything has scrolled past
	if credits_scroll > total + screen.y:
		credits_scroll = 0.0
	draw_string(font, top_left + Vector2(0, screen.y - 14), "Press any key to return",
		HORIZONTAL_ALIGNMENT_RIGHT, screen.x - 16, 13, Color(1, 1, 1, 0.35))


# The promotion arch: Pawn to Queen along a golden arc, each rank larger and more golden.
# Pieces light up one by one when the title opens, then the Queen's glow pulses.
# (Character portraits will replace these icons later.)
const ARCH_START = Vector2(200, 176)   # centered on the red banner
const ARCH_END = Vector2(952, 176)     # centered on the blue banner
const ARCH_TOP = 64
const ARCH_REVEAL_DELAY = 0.25         # seconds between pieces lighting up


func arch_point(t: float) -> Vector2:
	var center_x = (ARCH_START.x + ARCH_END.x) / 2
	var radius_x = (ARCH_END.x - ARCH_START.x) / 2
	var angle = PI * (1.0 - t)
	return Vector2(center_x + cos(angle) * radius_x, ARCH_START.y - sin(angle) * (ARCH_START.y - ARCH_TOP))


# Points spaced evenly by distance along the arch (not by angle)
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


func draw_soft_glow(center: Vector2, radius: float, color: Color, strength: float):
	var steps = 10
	for k in steps:
		var r = radius * (1.0 - float(k) / steps)
		draw_circle(center, r, Color(color, strength / steps))


func draw_promotion_arch(offset: Vector2):
	var path = PackedVector2Array()
	for k in 61:
		path.append(offset + arch_point(k / 60.0))
	draw_polyline(path, Color(GOLD, 0.8), 3.0, true)

	var points = arch_even_points(RANKS.size())
	for i in RANKS.size():
		var t = float(i) / (RANKS.size() - 1)
		var reveal = clampf((title_time - i * ARCH_REVEAL_DELAY) / 0.3, 0.0, 1.0)
		if reveal <= 0.0:
			continue
		var center = offset + points[i]
		var size = (56.0 + t * 50.0) * (0.85 + 0.15 * reveal)
		var glow = (0.15 + t * 0.45) * reveal
		if i == RANKS.size() - 1 and title_time > RANKS.size() * ARCH_REVEAL_DELAY:
			glow *= 0.8 + 0.2 * sin(title_time * 2.5)  # the Queen's glow pulses
		draw_soft_glow(center, size * 0.75, GOLD, glow)
		var tint = Color(0.93, 0.93, 0.94).lerp(GOLD, t)
		tint.a = reveal
		var tex = art("icons/chess_" + RANKS[i])
		var rect = Rect2(center - Vector2(size, size) / 2, Vector2(size, size))
		if tex != null:
			draw_texture_rect(tex, Rect2(rect.position + Vector2(4, 5), rect.size), false, Color(0, 0, 0, 0.6 * reveal))
			draw_texture_rect(tex, rect, false, tint)
		else:
			draw_piece(RANKS[i], center, tint, OUTLINE_COLOR)
		# Placeholder for the crowned Final Form: a gold crown over the Queen once earned
		if i == RANKS.size() - 1 and crown_earned:
			draw_icon("crown_b", center + Vector2(0, -size * 0.75), size * 0.45, GOLD)


func draw_title_screen(font: Font):
	var screen = get_viewport_rect().size
	var top_left = -position
	var cx = screen.x / 2
	if not draw_art_fullscreen("title_bg"):
		draw_rect(Rect2(top_left, screen), Color("#1e1e1e"))

	draw_promotion_arch(top_left)

	draw_text(font, top_left + Vector2(0, 290), "PAWN'S PROMOTION", 64, GOLD,
		HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	draw_text(font, top_left + Vector2(0, 330), "A chess tactics RPG", 22, Color(1, 1, 1, 0.9),
		HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	if crown_earned:
		draw_text(font, top_left + Vector2(0, 362), "The Black Queen has been defeated", 18, GOLD,
			HORIZONTAL_ALIGNMENT_CENTER, screen.x)

	# Menu buttons (keys still work: C, N, H, K)
	var y = 395.0
	if has_save:
		add_button(font, Rect2(top_left + Vector2(cx - 150, y), Vector2(300, 50)), "Continue", "continue", true, 22)
		draw_text(font, top_left + Vector2(0, y + 70),
			"Lv %d %s  -  %d of %d levels cleared" % [char_level, player_rank().capitalize(),
				regular_cleared_count(), level_count],
			15, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
		y += 88
	var new_label = "Start" if not has_save else "New Game"
	add_button(font, Rect2(top_left + Vector2(cx - 150, y), Vector2(300, 44)), new_label, "new_game",
		not has_save, 20)
	y += 56
	add_button(font, Rect2(top_left + Vector2(cx - 150, y), Vector2(144, 40)), "How to Play", "help", false, 16)
	add_button(font, Rect2(top_left + Vector2(cx + 6, y), Vector2(144, 40)), "Credits", "credits", false, 16)
	if confirm_new_game:
		draw_text(font, top_left + Vector2(0, y + 64),
			"This will erase your save. Click New Game again to start over.",
			17, Color("#ff8a7a"), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	draw_text(font, top_left + Vector2(0, screen.y - 18), "Created by " + CREATOR_NAME, 14,
		Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, screen.x)


# =====================================================================
#  Stage backgrounds: a scene behind the board that matches its theme.
#  Placeholder drawings until res://art/bg_<theme>.png images exist.
# =====================================================================

func draw_stage_background():
	if draw_art_fullscreen("bg_" + current_theme):
		return
	var screen = get_viewport_rect().size
	var o = -position  # top-left of the window in local coordinates
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(current_theme)  # same scene every time for a theme
	match current_theme:
		"stone":
			# Ruined stone wall
			for row in range(0, int(screen.y / 32) + 1):
				var shift = 0 if row % 2 == 0 else 40
				for col in range(-1, int(screen.x / 80) + 1):
					var block = Rect2(o + Vector2(col * 80 + shift, row * 32), Vector2(80, 32))
					draw_rect(block.grow(-2), Color(1, 1, 1, rng.randf_range(0.02, 0.06)))
		"wood":
			# Forest: dark trunks with canopy above
			for i in 14:
				var x = rng.randf_range(0, screen.x)
				var w = rng.randf_range(18, 46)
				draw_rect(Rect2(o + Vector2(x, 60), Vector2(w, screen.y)), Color(0.12, 0.08, 0.05, 0.55))
				draw_circle(o + Vector2(x + w / 2, rng.randf_range(20, 90)), rng.randf_range(60, 110),
					Color(0.14, 0.2, 0.1, 0.45))
		"slate":
			# Jagged cliffs along the bottom and top
			for edge in [0, 1]:
				var pts = PackedVector2Array()
				var base_y = screen.y if edge == 0 else 0.0
				pts.append(o + Vector2(0, base_y))
				var x = 0.0
				while x <= screen.x:
					var peak = rng.randf_range(60, 180)
					pts.append(o + Vector2(x, base_y - peak if edge == 0 else base_y + peak * 0.5))
					x += rng.randf_range(50, 110)
				pts.append(o + Vector2(screen.x, base_y))
				draw_colored_polygon(pts, Color(0.1, 0.14, 0.17, 0.75))
		"final":
			# Throne room: pillars and hanging banners
			for i in 6:
				var x = screen.x * (i + 0.5) / 6
				draw_rect(Rect2(o + Vector2(x - 22, 0), Vector2(44, screen.y)), Color(0.2, 0.15, 0.28, 0.7))
				if i % 2 == 0:
					var banner = PackedVector2Array([
						o + Vector2(x + 30, 0), o + Vector2(x + 70, 0),
						o + Vector2(x + 70, 150), o + Vector2(x + 50, 130), o + Vector2(x + 30, 150),
					])
					draw_colored_polygon(banner, Color(0.45, 0.12, 0.2, 0.6))
					draw_rect(Rect2(o + Vector2(x + 30, 0), Vector2(40, 6)), Color(GOLD, 0.6))
		"secret":
			# Obsidian tower: faint gold cracks
			for i in 22:
				var start = o + Vector2(rng.randf_range(0, screen.x), rng.randf_range(0, screen.y))
				var end = start + Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(40, 140)
				draw_line(start, end, Color(GOLD, rng.randf_range(0.08, 0.2)), 1.5)


# With the Gold Crown, the player's Queen is trimmed in gold
func player_outline() -> Color:
	return GOLD if crown_earned and player_rank() == "queen" else OUTLINE_COLOR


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
			"slit":
				if size_mult == 1.0:  # only on the fill pass
					draw_line(c + part[1] * k, c + part[2] * k, detail_color, part[3] * k)


# "LVL" with the level number underneath, drawn on the body of a piece
func draw_level_label(font: Font, center: Vector2, level: int, color: Color, outline: Color):
	var k = TILE_SIZE / 64.0
	var left = center.x - 20 * k
	var width = 40 * k
	var lines = [["LVL", 5.0, 9], [str(level), 16.0, 12]]  # text, baseline offset, font size
	for line in lines:
		var pos = Vector2(left, center.y + line[1] * k)
		var font_size = roundi(line[2] * k)
		if outline.a > 0.0:
			draw_string_outline(font, pos, line[0], HORIZONTAL_ALIGNMENT_CENTER, width,
				font_size, 3, outline)
		draw_string(font, pos, line[0], HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


# =====================================================================
#  Character panel (right side): portrait, rank, level, HP, XP, stats
# =====================================================================

# Highest value each stat can reach (at level 20), used to scale the stat bars
func stat_max(stat: String) -> float:
	match stat:
		"STR":
			return BASE_STRENGTH + (MAX_LEVEL - 1) * STRENGTH_PER_LEVEL
		"DEF":
			return BASE_DEFENSE + floori((MAX_LEVEL - 1) / 2.0)
		"LUCK":
			return BASE_LUCK + (MAX_LEVEL - 1) * LUCK_PER_LEVEL
		"REGEN":
			return RANK_REGEN["queen"]
	return 1.0


func next_promotion_text() -> String:
	var index = RANKS.find(player_rank())
	if index >= RANKS.size() - 1:
		return "Fully promoted"
	var next_rank = RANKS[index + 1]
	return "Next: %s at Lv %d" % [next_rank.capitalize(), RANK_LEVELS[next_rank]]


# A labeled bar: label on the left, bar in the middle, value text on the right
# Kenney bar made of a left cap, a stretched middle and a right cap
func draw_bar_pieces(prefix: String, rect: Rect2) -> bool:
	var left = art("ui/%s_horizontalLeft" % prefix)
	var mid = art("ui/%s_horizontalMid" % prefix)
	var right = art("ui/%s_horizontalRight" % prefix)
	if left == null or mid == null or right == null:
		return false
	var cap = minf(rect.size.y / 2.0, rect.size.x / 2.0)
	draw_texture_rect(left, Rect2(rect.position, Vector2(cap, rect.size.y)), false)
	draw_texture_rect(mid, Rect2(rect.position + Vector2(cap, 0), Vector2(rect.size.x - cap * 2, rect.size.y)), false)
	draw_texture_rect(right, Rect2(rect.position + Vector2(rect.size.x - cap, 0), Vector2(cap, rect.size.y)), false)
	return true


func draw_kenney_bar(rect: Rect2, ratio: float, color_name: String) -> bool:
	if not draw_bar_pieces("barBack", rect):
		return false
	var fill_w = rect.size.x * clampf(ratio, 0.0, 1.0)
	if fill_w >= 2.0:
		draw_bar_pieces("bar" + color_name, Rect2(rect.position, Vector2(fill_w, rect.size.y)))
	return true


func draw_panel_bar(font: Font, pos: Vector2, width: float, label: String, ratio: float,
		value_text: String, color: Color):
	var label_w = 64.0
	var value_w = 70.0
	var bar = Rect2(pos + Vector2(label_w, -13), Vector2(width - label_w - value_w, 16))
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.85))
	var bar_colors = {"HP": "Green", "XP": "Blue", "STR": "Red", "DEF": "Blue", "LUCK": "Yellow", "REGEN": "Green"}
	if not draw_kenney_bar(bar, ratio, bar_colors.get(label, "Green")):
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(ratio, 0.0, 1.0), bar.size.y)), color)
		draw_rect(bar, Color(1, 1, 1, 0.25), false, 1.0)
	draw_string(font, Vector2(bar.end.x + 8, pos.y), value_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


func draw_character_panel(font: Font):
	var screen = get_viewport_rect().size
	var panel = Rect2(Vector2(screen.x - PANEL_WIDTH - PANEL_MARGIN, PANEL_MARGIN) - position,
		Vector2(PANEL_WIDTH, screen.y - PANEL_MARGIN * 2))
	draw_panel(panel, "panel_brown", 16.0, Color(0, 0, 0, 0.35))
	var x = panel.position.x + 20
	var inner = panel.size.x - 40
	var y = panel.position.y

	# Portrait (placeholder: the current rank's piece drawn large)
	var portrait = Rect2(Vector2(x, y + 20), Vector2(inner, 190))
	draw_rect(portrait, Color(0, 0, 0, 0.45))
	draw_rect(portrait, GOLD, false, 2.0)
	draw_set_transform(portrait.get_center() + Vector2(0, -4), 0.0, Vector2(2.6, 2.6))
	draw_piece(player_rank(), Vector2.ZERO, PLAYER_COLOR, player_outline())
	draw_set_transform(Vector2.ZERO, 0.0)
	draw_string(font, portrait.position + Vector2(0, portrait.size.y - 8), "placeholder art",
		HORIZONTAL_ALIGNMENT_CENTER, portrait.size.x, 12, Color(1, 1, 1, 0.35))

	# Rank and level
	y = portrait.end.y
	draw_string(font, Vector2(x, y + 36), player_rank().to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 28, GOLD)
	draw_string(font, Vector2(x, y + 36), "Level %d" % char_level,
		HORIZONTAL_ALIGNMENT_RIGHT, inner, 22, Color.WHITE)

	# HP and XP
	y += 70
	draw_panel_bar(font, Vector2(x, y), inner, "HP", float(player_hp) / max_hp(),
		"%d/%d" % [player_hp, max_hp()], PLAYER_HP_COLOR)
	y += 28
	var xp_ratio = 1.0 if char_level >= MAX_LEVEL else float(xp) / xp_to_next()
	var xp_text = "MAX" if char_level >= MAX_LEVEL else "%d%%" % floori(xp_ratio * 100)
	draw_panel_bar(font, Vector2(x, y), inner, "XP", xp_ratio, xp_text, XP_COLOR)
	if char_level < MAX_LEVEL:
		y += 18
		draw_string(font, Vector2(x, y), "%d / %d XP to level %d" % [xp, xp_to_next(), char_level + 1],
			HORIZONTAL_ALIGNMENT_RIGHT, inner, 12, Color(1, 1, 1, 0.5))

	# Stat graph
	y += 34
	draw_string(font, Vector2(x, y), "STATS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.5))
	var stats = [
		["STR", strength(), str(strength()), Color("#e67e22")],
		["DEF", defense(), str(defense()), Color("#95a5a6")],
		["LUCK", luck(), "%d%%" % luck(), Color("#f1c40f")],
		["REGEN", RANK_REGEN[player_rank()], "+%d" % RANK_REGEN[player_rank()], PLAYER_HP_COLOR],
	]
	for stat in stats:
		y += 28
		draw_panel_bar(font, Vector2(x, y), inner, stat[0], stat[1] / stat_max(stat[0]),
			stat[2], stat[3])

	# Next promotion and badge
	y += 40
	draw_string(font, Vector2(x, y), next_promotion_text(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.75))
	if crown_earned:
		y += 34
		draw_glowing_label(font, Vector2(x, y), inner, "GOLD CROWN", 20, 0.0)
	var tag = ""
	if has_flawless_badge():
		tag = "FLAWLESS BADGE"
	elif is_flawless() and not in_secret():
		tag = "FLAWLESS RUN"
	if tag != "":
		y += 36
		draw_glowing_label(font, Vector2(x, y), inner, tag, 20, 1.3)


# Gold text centered in a box, with a soft glow that gently pulses
func draw_glowing_label(font: Font, pos: Vector2, width: float, text: String, size: int, phase: float):
	var pulse = 0.5 + 0.5 * sin(ui_time * 2.4 + phase)
	var text_w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var center = Vector2(pos.x + width / 2, pos.y - size * 0.35)
	# Glow: a wide soft oval behind the text (a circle glow stretched sideways)
	var oval_h = size + 24.0
	draw_set_transform(center, 0.0, Vector2((text_w + 50.0) / oval_h, 1.0))
	draw_soft_glow(Vector2.ZERO, oval_h * 0.6, GOLD, 0.25 + 0.2 * pulse)
	draw_set_transform(Vector2.ZERO, 0.0)
	# then layered gold outlines around the letters
	for outline_size in [12, 8, 4]:
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, outline_size,
			Color(GOLD, (0.08 + 0.14 * pulse) * (4.0 / outline_size)))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, GOLD.lightened(0.25 * pulse))


func draw_hp_bar(cell: Vector2i, hp: int, max_value: int, color: Color):
	var r = cell_rect(cell)
	var width = r.size.x - 12
	var back = Rect2(r.position + Vector2(6, TILE_SIZE - 6), Vector2(width, 4))
	draw_rect(back, Color(0, 0, 0, 0.6))
	var ratio = clampf(float(hp) / max_value, 0.0, 1.0)
	draw_rect(Rect2(back.position, Vector2(width * ratio, 4)), color)


const HELP_LINES = [
	["HOW TO PLAY", "title"],
	["Defeat every enemy piece on the board to win the level.", ""],
	["", ""],
	["Each turn you get one move and one attack, in either order.", ""],
	["Yellow squares: where you can move. Click one to move there.", ""],
	["Red-tinted enemy: in range. Click it to attack.", ""],
	["Green outlines: squares you can attack right now.", "green"],
	["Red outlines: squares enemies can attack right now. Avoid them!", "red"],
	["End your turn early with the End Turn button, Space, or a right-click.", ""],
	["Then every enemy moves and attacks.", ""],
	["", ""],
	["Win levels to earn XP (replayed levels give 50%). Level up to get stronger.", ""],
	["Promotions: Knight at Lv 4, Bishop at Lv 8, Rook at Lv 12, Queen at Lv 15.", "gold"],
	["Each rank adds new attacks. Bishops, Rooks, and Queens hit whole lines of enemies.", ""],
	["", ""],
	["Do you have what it takes to beat the King?", "gold"],
	["", ""],
	["Space = end turn   R = restart   T = outlines   H = this help   Esc = lobby", "dim"],
	["Press any key or click to close", "dim"],
]


func draw_help(font: Font):
	var screen = get_viewport_rect().size
	var top_left = -position
	draw_rect(Rect2(top_left, screen), Color(0, 0, 0, 0.8))
	var panel = Rect2(top_left + Vector2(screen.x / 2 - 470, 30), Vector2(940, 590))
	draw_panel(panel, "panel_brown", 16.0, Color("#262626"))

	var y = panel.position.y + 55
	for entry in HELP_LINES:
		var text: String = entry[0]
		var size = 18
		var color = Color.WHITE
		match entry[1]:
			"title":
				size = 32
				color = GOLD
			"green":
				color = Color("#5fd38a")
			"red":
				color = Color("#ff7b6b")
			"gold":
				color = GOLD
			"dim":
				size = 15
				color = Color(1, 1, 1, 0.6)
		if text != "":
			draw_string(font, Vector2(panel.position.x, y), text,
				HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, size, color)
		y += 44 if entry[1] == "title" else (14 if text == "" else 29)


func _draw():
	var font = ThemeDB.fallback_font
	buttons.clear()

	if state == "lobby":
		draw_lobby(font)
		if show_help:
			buttons.clear()
			draw_help(font)
		return

	if state == "credits":
		draw_credits(font)
		return

	if state == "title":
		draw_title_screen(font)
		if show_help:
			buttons.clear()
			draw_help(font)
		return

	draw_stage_background()

	# Board
	for y in layout.size():
		for x in layout[y].length():
			if layout[y][x] == "#":
				var color = board_light if (x + y) % 2 == 0 else board_dark
				draw_rect(cell_rect(Vector2i(x, y)), color)

	# Gold edge around the board on the dark secret level so its shape stays clear
	if current_theme == "secret":
		for y in layout.size():
			for x in layout[y].length():
				var cell = Vector2i(x, y)
				if not is_tile(cell):
					continue
				var r = cell_rect(cell)
				if not is_tile(cell + Vector2i.UP):
					draw_line(r.position, Vector2(r.end.x, r.position.y), GOLD, 3.0)
				if not is_tile(cell + Vector2i.DOWN):
					draw_line(Vector2(r.position.x, r.end.y), r.end, GOLD, 3.0)
				if not is_tile(cell + Vector2i.LEFT):
					draw_line(r.position, Vector2(r.position.x, r.end.y), GOLD, 3.0)
				if not is_tile(cell + Vector2i.RIGHT):
					draw_line(Vector2(r.end.x, r.position.y), r.end, GOLD, 3.0)

	# Highlights (player's turn only)
	if state == "player_turn":
		if show_danger:
			var danger = {}
			for cell in danger_cells():
				danger[cell] = true
				draw_rect(cell_rect(cell).grow(-3), DANGER_COLOR, false, 2.5)
			for cell in player_reach_cells():
				# Green sits inside the red when both land on the same square
				var inset = -10 if danger.has(cell) else -3
				draw_rect(cell_rect(cell).grow(inset), REACH_COLOR, false, 2.5)
		if not has_moved:
			for cell in move_targets(player_pos, player_rank()):
				draw_rect(cell_rect(cell), MOVE_HIGHLIGHT)
		if not has_attacked:
			for enemy in enemies:
				if not attack_for(enemy["pos"]).is_empty():
					draw_rect(cell_rect(enemy["pos"]), ATTACK_HIGHLIGHT)

	# Player
	draw_piece(player_rank(), cell_center(player_pos), PLAYER_COLOR, player_outline())
	draw_hp_bar(player_pos, player_hp, max_hp(), PLAYER_HP_COLOR)

	# Enemies
	for enemy in enemies:
		var center = cell_center(enemy["pos"]) + shake_offset(enemy)
		draw_piece(enemy["type"], center, enemy.get("color", ENEMY_COLOR), enemy.get("outline", OUTLINE_COLOR))
		var label_color = enemy.get("outline", Color.WHITE) if enemy.has("color") else Color.WHITE
		draw_level_label(font, center, enemy["level"], label_color, OUTLINE_COLOR)
		draw_hp_bar(enemy["pos"], enemy["hp"], enemy["max_hp"], ENEMY_HP_COLOR)

	# Death animations
	for death in deaths:
		draw_death(death)

	# Status lines above the board (character info is in the panel on the right)
	var level_label = "SECRET" if in_secret() else "Level %d" % (current_level + 1)
	var line1 = "%s: %s" % [level_label, level_name]
	var line2 = "Turn %d    Move: %s    Attack: %s" % [
		turn_number,
		"used" if has_moved else "ready",
		"used" if has_attacked else "ready",
	]
	if state == "enemy_turn":
		line2 = "Turn %d    Enemy turn..." % turn_number
	var help = "Space / right-click = end turn    R = restart    T = outlines    H = how to play    Esc = lobby"
	draw_text(font, Vector2(0, -80), line1, 22, Color.WHITE)
	draw_text(font, Vector2(0, -50), line2, 17, Color.WHITE)
	draw_text(font, Vector2(0, -22), help, 13, Color(1, 1, 1, 0.8))

	# End Turn button
	if state == "player_turn" or state == "enemy_turn":
		var button = end_turn_button_rect()
		var can_click = state == "player_turn"
		draw_rect(button, Color(GOLD, 0.9) if can_click else Color(1, 1, 1, 0.15))
		draw_rect(button, Color(0, 0, 0, 0.6), false, 2.0)
		draw_string(font, button.position + Vector2(0, 24), "End Turn",
			HORIZONTAL_ALIGNMENT_CENTER, button.size.x, 18,
			OUTLINE_COLOR if can_click else Color(1, 1, 1, 0.4))

	draw_character_panel(font)

	# Message log below the board
	var log_y = layout.size() * TILE_SIZE + 26
	for i in messages.size():
		draw_text(font, Vector2(0, log_y + i * 20), messages[i], 16, Color.WHITE)

	# Debug hint in the top-left corner of the window
	if OS.is_debug_build():
		draw_string(font, -position + Vector2(10, 22), "Debug: U = level up   Del = new game",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.4))

	# Floating damage numbers
	for p in popups:
		var t = p["age"] / POPUP_TIME
		var popup_pos = Vector2(p["cell"].x * TILE_SIZE, p["cell"].y * TILE_SIZE + 24 - p["offset"] - t * 30)
		var popup_color: Color = p["color"]
		popup_color.a = 1.0 - t
		draw_string_outline(font, popup_pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER,
			TILE_SIZE, 22, 5, Color(0, 0, 0, popup_color.a))
		draw_string(font, popup_pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER,
			TILE_SIZE, 22, popup_color)

	# Victory / defeat overlay
	if state == "won" or state == "lost":
		var screen = get_viewport_rect().size
		var top_left = -position
		var mid_y = screen.y / 2
		var secret_win = secret_victory and state == "won"
		draw_rect(Rect2(top_left, screen), Color(0, 0, 0, 0.88 if secret_win else 0.7))
		if checkmate and state == "won":
			draw_confetti()
		if secret_win:
			draw_embers()
			draw_splats()

		var title = "VICTORY!" if state == "won" else "DEFEATED"
		var title_color = GOLD if state == "won" else ENEMY_HP_COLOR
		var title_size = 56
		var title_outline = Color(0, 0, 0, 0.8)
		if checkmate and state == "won":
			title = "CHECKMATE!"
			title_size = 72
		if secret_win:
			# Graffiti style: black letters with a light gold edge on the gold splash
			title = "THE BLACK QUEEN HAS FALLEN"
			title_size = 50
			title_color = Color("#111111")
			title_outline = Color("#f7dc6f")
		draw_string_outline(font, top_left + Vector2(0, mid_y - 70), title,
			HORIZONTAL_ALIGNMENT_CENTER, screen.x, title_size, 8, title_outline)
		draw_string(font, top_left + Vector2(0, mid_y - 70), title,
			HORIZONTAL_ALIGNMENT_CENTER, screen.x, title_size, title_color)

		var text_y = mid_y - 25
		if secret_win:
			text_y = mid_y + 15  # leave room for the paint splash and drips
		if state == "won":
			for line in reward_lines:
				var highlight = (line.begins_with("PROMOTED") or line.begins_with("FLAWLESS")
						or line.begins_with("SECRET") or line.begins_with("You defeated the King")
						or line.begins_with("REWARD"))
				var line_color = GOLD if highlight else Color.WHITE
				draw_string(font, top_left + Vector2(0, text_y), line,
					HORIZONTAL_ALIGNMENT_CENTER, screen.x, 24, line_color)
				text_y += 32

		# Buttons (keys: N = next, R = replay/retry, L = lobby, C = credits)
		var entries = []
		if state == "lost":
			entries = [["Retry", "replay", true], ["Lobby", "lobby", false]]
		elif secret_win:
			entries = [["Credits", "credits", true], ["Replay", "replay", false], ["Lobby", "lobby", false]]
		elif not in_secret() and current_level + 1 < level_count:
			entries = [["Next Level", "next", true], ["Replay", "replay", false], ["Lobby", "lobby", false]]
		else:
			entries = [["Lobby", "lobby", true], ["Replay", "replay", false]]
		add_button_row(font, top_left.y + minf(text_y + 6, screen.y - 64), entries)

	# Restart / menu confirmation banner across the middle of the board
	if pending_confirm != "":
		var board_px = Vector2(board_width * TILE_SIZE, layout.size() * TILE_SIZE)
		var banner = Rect2(Vector2(-40, board_px.y / 2 - 50), Vector2(board_px.x + 80, 100))
		draw_rect(banner, Color(0, 0, 0, 0.85))
		draw_rect(banner, GOLD, false, 2.0)
		var what = "Restarting" if pending_confirm == "restart" else "Leaving"
		var key_name = "R" if pending_confirm == "restart" else "Esc"
		draw_string(font, banner.position + Vector2(0, 40),
			"%s now counts as a defeat and ends your FLAWLESS RUN." % what,
			HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 19, Color.WHITE)
		draw_string(font, banner.position + Vector2(0, 72),
			"Press %s again to confirm, or any other key to cancel." % key_name,
			HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 17, GOLD)

	if show_help:
		draw_help(font)


# =====================================================================
#  Input
# =====================================================================

func _unhandled_input(event):
	# Any key or click leaves the credits
	if state == "credits":
		var any_key = event is InputEventKey and event.pressed and not event.echo
		var any_click = event is InputEventMouseButton and event.pressed
		if any_key or any_click:
			go_to_title()
		return

	# Track the mouse for hover effects on buttons
	if event is InputEventMouseMotion:
		mouse_pos = to_local(event.position)
		if state != "player_turn" and state != "enemy_turn":
			queue_redraw()
		return

	# Any key or click closes the How to Play screen
	if show_help:
		var key_press = event is InputEventKey and event.pressed and not event.echo
		var click = event is InputEventMouseButton and event.pressed
		if key_press or click:
			show_help = false
			queue_redraw()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if handle_key(event.keycode):
			return

	# Clickable buttons (menus, lobby, victory screen)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local = to_local(event.position)
		for b in buttons:
			if b["rect"].has_point(local):
				do_action(b["action"])
				return

	if state != "player_turn":
		return

	if event.is_action_pressed("ui_accept"):
		try_end_turn()
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			try_end_turn()  # right-click anywhere ends the turn
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var local = to_local(event.position)
			if end_turn_button_rect().has_point(local):
				try_end_turn()
			else:
				handle_click(cell_from_position(local))


# Space, right-click or the End Turn button
func try_end_turn():
	if pending_confirm != "":
		pending_confirm = ""  # cancels a pending restart/menu instead
		queue_redraw()
		return
	mark_fight_started()
	end_player_turn()


# Button in the top-right corner above the board
func end_turn_button_rect() -> Rect2:
	return Rect2(Vector2(board_width * TILE_SIZE - 170, -74), Vector2(170, 36))


# Returns true if the key was used
func handle_key(key: Key) -> bool:
	if key == KEY_H and state != "enemy_turn":
		show_help = true
		queue_redraw()
		return true

	if state == "title":
		return handle_title_key(key)

	if state == "lobby":
		return handle_lobby_key(key)

	if state == "enemy_turn":
		return false

	# A pending confirmation: same key confirms, any other key cancels
	if pending_confirm != "":
		var confirmed = ((pending_confirm == "restart" and key == KEY_R)
				or (pending_confirm == "menu" and key == KEY_ESCAPE))
		var action = pending_confirm
		pending_confirm = ""
		queue_redraw()
		if confirmed:
			abandon_fight()
			if action == "restart":
				reset_level()
			else:
				go_to_lobby()
		return true

	if key == KEY_ESCAPE or ((state == "won" or state == "lost") and key == KEY_L):
		if needs_confirm():
			pending_confirm = "menu"
			queue_redraw()
		else:
			if state == "player_turn":
				abandon_fight()
			go_to_lobby()
		return true

	if key == KEY_T:
		show_danger = not show_danger
		queue_redraw()
		return true

	if key == KEY_R:
		if needs_confirm():
			pending_confirm = "restart"
			queue_redraw()
		else:
			if state == "player_turn":
				abandon_fight()
			reset_level()
		return true

	if state == "won" and key == KEY_C and secret_victory:
		show_credits()
		return true

	if state == "won" and key == KEY_N:
		if not in_secret() and current_level + 1 < level_count:
			load_level(current_level + 1)
		return true


	if key == KEY_U and state == "player_turn" and OS.is_debug_build():
		debug_level_up()
		return true

	if key == KEY_DELETE and OS.is_debug_build():
		new_game()
		log_message("[debug] Save erased - new game")
		return true

	return false


func handle_click(cell: Vector2i):
	if pending_confirm != "":
		pending_confirm = ""  # clicking cancels a pending restart/menu
		queue_redraw()
		return
	if enemy_index_at(cell) != -1:
		if not has_attacked and not attack_for(cell).is_empty():
			mark_fight_started()
			player_attack(cell)
	elif not has_moved and move_targets(player_pos, player_rank()).has(cell):
		mark_fight_started()
		player_pos = cell
		has_moved = true
	queue_redraw()

	# Both actions used: end the turn automatically
	if state == "player_turn" and has_moved and has_attacked:
		end_player_turn()
