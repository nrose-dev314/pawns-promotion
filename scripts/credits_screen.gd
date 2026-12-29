extends RefCounted

# =====================================================================
#  Pawn's Promotion - credits_screen.gd
#  The scrolling credits, with little chess fights playing out beside the names.
#  The special (Dark Queen) version unlocks after beating the secret boss.
# =====================================================================

var credits_return_to_lobby = false  # opened from the lobby: go back there afterwards
const CREDIT_THEMES = {"pawn": "stone", "knight": "wood", "bishop": "slate", "rook": "slate",
	"queen": "final", "final": "secret"}
# The fights along the bottom of the credits: [hero, enemy type, what happens, critical hit?]
# Normal credits: one fight per rank, looping.
const CREDIT_SCENES = [
	["pawn", "pawn", "fall", false],
	["knight", "knight", "slice", false],
	["bishop", "bishop", "fly", true],
	["rook", "rook", "crumble", true],
	["queen", "king", "king_end", false],
]
const CREDIT_SCENE_TIME = 3.4     # seconds per normal fight
const CREDITS_TEXT_BOTTOM = 508.0  # the text fades out above the fight strip
var credit_deaths: Array = []
const CREDITS_HOLD_Y = 300.0      # the last line stops here
const SPECIAL_CONGRATS = "Congratulations!"
var credits_special = false    # the Dark Queen version of the credits
const CREDIT_EVENT_TIME = {"deny": 1.1, "transform": 1.6, "finale": 1.25}
const CREDIT_KIND_TIME = {"deny": 2.4, "transform": 2.6, "finale": 3.6, "king_end": 5.5}
# Dark Queen credits: every early form is blocked, then the Final Form finishes her. Plays once.
const CREDIT_SPECIAL_SCENES = [
	["pawn", "dark_queen", "deny", false],
	["knight", "dark_queen", "deny", false],
	["bishop", "dark_queen", "deny", false],
	["rook", "dark_queen", "deny", false],
	["queen", "dark_queen", "transform", false],
	["final", "dark_queen", "finale", true],
]
const CREDIT_PORTRAITS = {"pawn": 3, "knight": 7, "bishop": 11, "rook": 14, "queen": 20, "final": 0}
const SPECIAL_THANKS = "Thank You So Much for Playing My Game!"
var credits_scene_shown = -1   # which fight's blow has already landed
const CREDITS_LAST_LINE = "Thanks for playing!"

var game  # main.gd: the game state, shared helpers and the canvas everything is drawn on


func _init(main_game) -> void:
	game = main_game


## Starts the credits (the special version if the Gold Crown has been earned).
func show_credits() -> void:
	# The special version plays after beating the Dark Queen
	credits_special = (game.secret_victory and game.state == "won") or \
		(game.state == "title" and game.any_slot_has("crown_earned")) or (game.state == "lobby" and game.crown_earned)
	credits_return_to_lobby = game.state == "lobby"
	game.credits_scroll = 0.0
	if credits_special:
		game.credits_scroll = game.get_viewport_rect().size.y - 170  # the congratulations is on screen at once
	# Work out when the last line reaches its resting place: the credits end then
	var offset = 0.0
	var all_lines = credits_lines()
	for n in all_lines.size() - 1:  # everything above the last line
		offset += all_lines[n][1] * 1.6
	game.credits_hold_scroll = game.get_viewport_rect().size.y + offset - CREDITS_HOLD_Y
	game.credits_end_time = (game.credits_hold_scroll - game.credits_scroll) / game.CREDITS_SPEED
	game.credits_time = 0.0
	credits_scene_shown = -1
	credit_deaths.clear()
	game.position = Vector2.ZERO
	game.state = "credits"
	game.queue_redraw()


## Returns to the title screen, or to the lobby if the credits were opened from there.
func leave_credits() -> void:
	if credits_return_to_lobby:
		game.go_to_lobby()
	else:
		game.go_to_title()


func credit_scenes() -> Array:
	return CREDIT_SPECIAL_SCENES if credits_special else CREDIT_SCENES


func credit_scene_length(scene: Array) -> float:
	return CREDIT_KIND_TIME.get(scene[2], CREDIT_SCENE_TIME)


## Start time of each fight. Special: back to back from the start. Normal: spread out so the
## King's final crumble lands just as the last line of the credits arrives.
func credit_starts() -> Array:
	var scenes = credit_scenes()
	var starts = []
	if credits_special:
		# Four blocked attacks spread out, then the transformation runs straight into the finale,
		# timed so the Dark Queen crumbles just as the closing words arrive
		var finale_start = maxf(game.credits_end_time - (CREDIT_EVENT_TIME["finale"] + game.FINALE_CRUMBLE), 14.0)
		var transform_start = finale_start - credit_scene_length(scenes[4])
		var gap = (transform_start - 1.0) / 4.0
		for k in 4:
			starts.append(1.0 + gap * k)
		starts.append(transform_start)
		starts.append(finale_start)
		return starts
	var king_start = maxf(game.credits_end_time - game.KING_CRUMBLE_AT, 8.0)
	var gap = (king_start - 2.0) / (scenes.size() - 1)
	for k in scenes.size():
		starts.append(2.0 + gap * k)
	return starts


## [scene, seconds into it, scene index, holding the Dark Queen victory pose?]
func credit_scene_now() -> Array:
	var scenes = credit_scenes()
	var starts = credit_starts()
	var k = 0
	for n in scenes.size():
		if game.credits_time >= starts[n]:
			k = n
	var t = game.credits_time - starts[k]
	var holding = credits_special and k == scenes.size() - 1 and t >= credit_scene_length(scenes[k])
	return [scenes[k], t, k, holding]


## Advances the fight scenes; called every frame while the credits run.
func update_credit_fights(delta: float) -> void:
	game.credits_time += delta
	var now = credit_scene_now()
	var scene: Array = now[0]
	var event_time = CREDIT_EVENT_TIME.get(scene[2], game.CREDIT_HIT_TIME)
	if not now[3] and now[1] >= event_time and credits_scene_shown != now[2]:
		credits_scene_shown = now[2]  # this scene's big moment happens once
		match scene[2]:
			"deny":
				game.audio.play_sfx("block")
			"transform":
				game.audio.play_sfx("promotion")
			_:
				start_credit_death(scene)
	for death in credit_deaths:
		death["age"] += delta
		if death.has("shake"):
			death["shake"] = maxf(0.0, death["shake"] - delta)
	credit_deaths = credit_deaths.filter(func(d): return d["age"] < game.DEATH_TIME[d["kind"]])


func start_credit_death(scene: Array) -> void:
	var info = game.ENEMY_TYPES[scene[1]]
	var death = {"type": info.get("piece", scene[1]), "pos": Vector2i(5, 0), "age": 0.0,
		"kind": scene[2], "color": info.get("color", game.ENEMY_COLOR),
		"outline": info.get("outline", game.OUTLINE_COLOR)}
	match scene[2]:
		"fall": death["dir"] = 1.0
		"slice": death["cut"] = Vector2(1, -0.45).normalized()
		"fly": death["fly_dir"] = Vector2(1, -0.25).normalized()
		"crumble":
			death["chunks"] = game.death_fx.make_chunks(death["type"])
			death["shake"] = game.SHAKE_TIME
		"finale":
			death["cut"] = Vector2(1, -0.45).normalized()
			death["chunks"] = game.death_fx.make_chunks(death["type"])
		"king_end":
			death["chunks"] = game.death_fx.make_chunks(death["type"])
	credit_deaths.append(death)
	if not credits_special:
		return  # the normal credits play their fights silently, under the music
	game.audio.play_sfx("crit" if scene[3] else "hit")
	match scene[2]:
		"finale":
			game.audio.play_sfx_later("death_slice", game.FINALE_SLASH + 0.05)
			game.audio.play_sfx_later("death_crumble", game.FINALE_CRUMBLE + 0.05)
		_:
			var sound = {"fall": "death_fall", "slice": "death_slice", "fly": "death_fly",
				"crumble": "death_crumble"}[scene[2]]
			game.audio.play_sfx_later(sound, 0.12)


## Each line: [text, font size, color]
func credits_lines() -> Array:
	var dim = Color(1, 1, 1, 0.55)
	var lines = []
	if credits_special:
		lines.append_array([
			["THE DARK QUEEN HAS FALLEN", 46, game.GOLD],
			["You claimed the Gold Crown.", 22, Color.WHITE],
			["Your Pawn's promotion is complete.", 20, Color(1, 1, 1, 0.8)],
			["", 70, dim],
		])
	lines.append_array([
		["PAWN'S PROMOTION", 52, game.GOLD],
		["A chess tactics RPG", 20, dim],
		["", 40, dim],
		["Created by", 18, dim],
		[game.CREATOR_NAME, 34, Color.WHITE],
		["", 30, dim],
		["Game design, programming and testing", 18, dim],
		[game.CREATOR_NAME, 24, Color.WHITE],
		["", 30, dim],
		["Made with", 18, dim],
		["Godot Engine", 26, Color.WHITE],
		["", 30, dim],
		["Art", 18, dim],
		["Kenney (kenney.nl)", 26, Color.WHITE],
		["Portrait chess pieces: Screaming Brain Studios (CC0)", 18, Color.WHITE],
		["", 30, dim],
		["Sound", 18, dim],
		["Kenney (kenney.nl)", 26, Color.WHITE],
		["Extra sounds were generated in code", 18, Color.WHITE],
		["", 30, dim],
		["Music", 18, dim],
		["\"Medieval: King's Feast\" and \"The Old Tower Inn\" (chiptune) by RandomMind", 18, Color.WHITE],
		["\"Mysterious Ambience (song21)\" by cynicmusic (pixelsphere.org)", 18, Color.WHITE],
		["\"War Theme\" by Spring Spring", 18, Color.WHITE],
		["\"Boss Battle #2 [Symphonic Metal]\" by nene", 18, Color.WHITE],
		["via OpenGameArt.org (CC0)", 16, dim],
		["", 14, dim],
		["\"Throne Room\" by Of Far Different Nature (fardifferent.carrd.co)", 18, Color.WHITE],
		["CC-BY 4.0, via OpenGameArt.org", 16, dim],
		["", 50, dim],
		["Godot Engine license", 16, dim],
	])
	# Godot's MIT license asks games to include its license text
	for license_line in Engine.get_license_text().split("\n"):
		lines.append([license_line, 12, Color(1, 1, 1, 0.4)])
	lines.append(["", 70, dim])
	if credits_special:
		lines.append([SPECIAL_CONGRATS, 54, game.GOLD])
		lines.append([SPECIAL_THANKS, 30, game.GOLD])  # the credits stop with this line on screen
	else:
		lines.append([CREDITS_LAST_LINE, 40, game.GOLD])
	return lines


## Draws the scrolling names and the current fight scene.
func draw_credits(font: Font) -> void:
	var screen = game.get_viewport_rect().size
	var top_left = -game.position
	game.draw_rect(Rect2(top_left, screen), Color("#140d1c") if credits_special else Color("#0d0c10"))
	var now = credit_scene_now()
	var scene: Array = now[0]
	var local_t: float = now[1]
	var holding: bool = now[3]

	# Background: this fight's portrait, large and dim, fading between fights
	var level = CREDIT_PORTRAITS[scene[0]]
	var picture = game.art("portraits/portrait_final" if level == 0 else "portraits/portrait_%02d" % level)
	if picture != null:
		var fade = 1.0 if holding else clampf(minf(local_t / 0.6, (credit_scene_length(scene) - local_t) / 0.6), 0.0, 1.0)
		var size = Vector2(728, 532)
		game.draw_texture_rect(picture, Rect2(Vector2((screen.x - size.x) / 2, 0), size), false,
			Color(1, 1, 1, 0.22 * fade))

	# Twinkling sparkles drifting upward (purple and gold for the Dark Queen version)
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	for k in 46:
		var x = rng.randf_range(0, screen.x)
		var speed = rng.randf_range(6, 18)
		var sy = fposmod(rng.randf_range(0, screen.y) - game.credits_time * speed, screen.y)
		var twinkle = pow(maxf(0.0, sin(game.credits_time * rng.randf_range(1.5, 3.5) + k)), 3.0)
		var spark = game.GOLD
		if credits_special and k % 2 == 0:
			spark = Color("#b07cff")
		var r = rng.randf_range(1.5, 3.2) * (0.6 + 0.6 * twinkle)
		game.draw_circle(top_left + Vector2(x, sy), r * 2.5, Color(spark, 0.12 * twinkle))
		game.draw_circle(top_left + Vector2(x, sy), r, Color(spark.lightened(0.4), 0.8 * twinkle))

	# Scrolling credits text, faded at the top and above the fight strip
	var y = screen.y - game.credits_scroll
	var total = 0.0
	for line in credits_lines():
		var gap = line[1] * 1.6
		if line[0] != "" and y > -40 and y < CREDITS_TEXT_BOTTOM + 20:
			var alpha = clampf(minf((y - 10) / 60.0, (CREDITS_TEXT_BOTTOM - y) / 60.0), 0.0, 1.0)
			var col: Color = line[2]
			if credits_special and (line[0] == SPECIAL_CONGRATS or line[0] == SPECIAL_THANKS):
				# The closing words glow and pulse, with a crown above them
				if line[0] == SPECIAL_CONGRATS:
					game.draw_soft_glow(top_left + Vector2(screen.x / 2, y - 18), 200.0, game.GOLD, 0.25 * alpha)
					game.draw_icon("crown_a", top_left + Vector2(screen.x / 2, y - 92), 64, Color(1, 1, 1, alpha))
				game.draw_glowing_label(font, top_left + Vector2(0, y), screen.x, line[0], line[1],
					0.0 if line[0] == SPECIAL_CONGRATS else 1.2)
			else:
				game.draw_text(font, top_left + Vector2(0, y), line[0], line[1], Color(col, col.a * alpha),
					HORIZONTAL_ALIGNMENT_CENTER, screen.x)
		y += gap
		total += gap

	draw_credit_fight(font, screen, scene, local_t, holding)
	game.draw_string(font, top_left + Vector2(0, screen.y - 10), "Press any key to return",
		HORIZONTAL_ALIGNMENT_RIGHT, screen.x - 16, 13, Color(1, 1, 1, 0.35))


func draw_ground_shadow(pos: Vector2, alpha: float) -> void:
	game.draw_set_transform(pos, 0.0, Vector2(1.0, 0.22))
	game.draw_circle(Vector2.ZERO, 22.0, Color(0, 0, 0, 0.45 * alpha))
	game.draw_set_transform(Vector2.ZERO, 0.0)


## One fight along a glowing ground line: the hero slides up and strikes
func draw_credit_fight(font: Font, screen: Vector2, scene: Array, t: float, holding: bool) -> void:
	var origin = Vector2(screen.x / 2 - game.TILE_SIZE * 4, 548)
	# A soft glowing ground line instead of a board, fading out at both ends
	var ground_y = origin.y + game.TILE_SIZE - 8
	var ground_col = Color("#b07cff") if credits_special else game.GOLD
	for i in 64:
		var f = float(i) / 63.0
		var a = sin(PI * f) * 0.35
		game.draw_rect(Rect2(Vector2(origin.x + f * game.TILE_SIZE * 8 - 4, ground_y), Vector2(9, 2)), Color(ground_col, a))
	var kind: String = scene[2]
	var length = credit_scene_length(scene)
	var event_time = CREDIT_EVENT_TIME.get(kind, game.CREDIT_HIT_TIME)
	var enemy_cell = origin + game.cell_center(Vector2i(5, 0))

	# Hero: normal fights and denied attacks fade in and slide up from square 1
	var appear = clampf(minf(t / 0.3, (length - t) / 0.4), 0.0, 1.0)
	var slide = clampf((t - 0.3) / 0.6, 0.0, 1.0)
	slide = slide * slide * (3.0 - 2.0 * slide)
	var hero_pos = origin + game.cell_center(Vector2i(1, 0)).lerp(game.cell_center(Vector2i(4, 0)), slide)
	if kind == "transform":
		appear = clampf(t / 0.3, 0.0, 1.0)
		hero_pos = origin + game.cell_center(Vector2i(1, 0))  # transforms where every attacker started
	elif kind == "finale":
		appear = 1.0  # then the Final Form slides up and strikes
	var lunge_t = (t - (event_time - 0.15)) / 0.3
	if kind != "transform" and lunge_t > 0.0 and lunge_t < 1.0:
		hero_pos.x += sin(PI * lunge_t) * 18.0
	if kind == "deny" and t > event_time:
		# Blocked: knocked back half a square with a little hop
		var k = clampf((t - event_time) / 0.35, 0.0, 1.0)
		hero_pos += Vector2(-34.0 * k, -sin(PI * k) * 14.0)

	var final_form = scene[0] == "final" or (kind == "transform" and t >= event_time)
	if kind == "transform" and t < event_time:
		# Gold light gathers around the Queen, and she trembles
		var build = clampf((t - 0.5) / (event_time - 0.5), 0.0, 1.0)
		game.draw_soft_glow(hero_pos, 30.0 + 40.0 * build, game.GOLD, 0.6 * build)
		hero_pos += Vector2(sin(t * 60.0), cos(t * 47.0)) * 2.0 * build
	if final_form:
		game.draw_soft_glow(hero_pos, 46.0, game.GOLD, 0.35 + 0.15 * sin(game.credits_time * 3.0))
	var hero_piece = "queen" if final_form else scene[0]
	var hero_fill = Color("#f7d774") if final_form else game.PLAYER_COLOR
	var hero_line = game.GOLD if final_form else game.OUTLINE_COLOR
	draw_ground_shadow(Vector2(hero_pos.x, ground_y), appear)
	game.draw_piece(hero_piece, hero_pos, Color(hero_fill, appear), Color(hero_line, appear))
	if final_form:
		game.draw_icon("crown_a", hero_pos + Vector2(0, -38), 26, Color(1, 1, 1, appear))
	if kind == "transform" and t >= event_time:
		var a = clampf(1.0 - (t - event_time) / 0.45, 0.0, 1.0)  # the flash
		game.draw_rect(Rect2(origin + Vector2(0, -60), Vector2(game.TILE_SIZE * 8, game.TILE_SIZE + 70)), Color(1, 1, 1, 0.85 * a))
		var text_a = clampf((t - event_time) / 0.3, 0.0, 1.0)
		game.draw_text(font, Vector2(hero_pos.x - 110, origin.y - 16), "FINAL FORM", 22, Color(game.GOLD, text_a),
			HORIZONTAL_ALIGNMENT_CENTER, 220)

	# Enemy: alive until the blow lands (the Dark Queen survives every denied attack)
	var info = game.ENEMY_TYPES[scene[1]]
	var enemy_alive = (t < event_time or kind == "deny" or kind == "transform") and not holding
	if enemy_alive:
		var enemy_appear = 1.0 if credits_special else clampf(t / 0.3, 0.0, 1.0)
		draw_ground_shadow(Vector2(enemy_cell.x, ground_y), enemy_appear)
		game.draw_piece(info.get("piece", scene[1]), enemy_cell,
			Color(info.get("color", game.ENEMY_COLOR), enemy_appear), Color(info.get("outline", game.OUTLINE_COLOR), enemy_appear))
	if kind == "deny" and t >= event_time and t < event_time + 0.6:
		# Her shield flashes and the attack bounces off
		var k = (t - event_time) / 0.6
		game.draw_arc(enemy_cell, 30.0 + 14.0 * k, 0, TAU, 40, Color("#b07cff", 1.0 - k), 4.0)
		game.draw_soft_glow(enemy_cell, 40.0, Color("#b07cff"), 0.5 * (1.0 - k))
		game.draw_text(font, enemy_cell + Vector2(-110, -40 - 22 * k), "BLOCKED!", 18, Color("#d4b8ff", 1.0 - k),
			HORIZONTAL_ALIGNMENT_CENTER, 220)
	for death in credit_deaths:
		game.death_fx.draw_death(death, origin)
	if scene[3] and t >= event_time and t < event_time + 0.9:  # a crit: say so
		var a = 1.0 - (t - event_time) / 0.9
		game.draw_text(font, enemy_cell + Vector2(-110, -46 - 20 * (1.0 - a)), "CRITICAL HIT!", 17,
			Color(game.GOLD, a), HORIZONTAL_ALIGNMENT_CENTER, 220)
