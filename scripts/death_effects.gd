extends RefCounted

# =====================================================================
#  Pawn's Promotion - death_effects.gd
#  Visual effects: pieces falling, slicing, crumbling and flying off the board,
#  plus the victory confetti, gold embers and paint splash.
#  Death animations:
#    crumble - 70% of critical-hit kills: shakes, then breaks into falling chunks
#    fly     - 30% of critical-hit kills: knocked off the board, spinning away from the attacker
#    king_end - credits only: the King falls over, lies still, shakes, then crumbles
#    finale  - credits only: the Dark Queen backflips, is sliced in two, and both halves crumble
#    slice   - 20% of normal kills: cut diagonally, top half slides off
#    fall    - 80% of normal kills: tips over and fades
# =====================================================================

const PieceShapes = preload("res://scripts/piece_shapes.gd")

const SLICE_CHANCE = 0.2       # normal kills: 20% slice in half, 80% fall over
const CRUMBLE_DELAY = 0.18     # crit kills shake briefly before crumbling
const GRAVITY = 700.0
const FINALE_FLIP = 0.75        # finale: backflip time
const FLY_CHANCE = 0.3          # share of critical-hit kills that knock the piece off the board

var game  # main.gd: the game state, shared helpers and the canvas everything is drawn on


func _init(main_game) -> void:
	game = main_game


## Starts the right death animation for an enemy that was just defeated.
func start_death(enemy: Dictionary, crit: bool) -> void:
	var death = enemy  # reuse the enemy's data (type, pos, shake)
	death["age"] = 0.0
	if crit and randf() < FLY_CHANCE:
		death["kind"] = "fly"
		var away = Vector2(enemy["pos"] - game.player_pos)  # straight away from you, at any angle
		death["fly_dir"] = away.normalized() if away != Vector2.ZERO else Vector2.RIGHT
		game.audio.play_sfx_later("death_fly", 0.04)
	elif crit:
		death["kind"] = "crumble"
		death["chunks"] = make_chunks(enemy["type"])
		game.audio.play_sfx_later("death_crumble", CRUMBLE_DELAY + 0.05)
	elif randf() < SLICE_CHANCE:
		death["kind"] = "slice"
		death["cut"] = Vector2(1, -0.45).normalized()  # direction of the cut line
		game.audio.play_sfx_later("death_slice", 0.12)
	else:
		death["kind"] = "fall"
		death["dir"] = 1.0 if randf() < 0.5 else -1.0  # fall left or right
		game.audio.play_sfx_later("death_fall", 0.12)
	game.deaths.append(death)


## Breaks the piece into small square chunks, each with its own velocity and spin
func make_chunks(type: String) -> Array:
	var chunks = []
	var polys = game.piece_polygons(type, 1.0)
	var size = 9.0 * game.TILE_SIZE / 64.0
	var y = -28.0 * game.TILE_SIZE / 64.0
	while y < 26.0 * game.TILE_SIZE / 64.0:
		var x = -20.0 * game.TILE_SIZE / 64.0
		while x < 20.0 * game.TILE_SIZE / 64.0:
			var cell = PackedVector2Array([
				Vector2(x, y), Vector2(x + size, y), Vector2(x + size, y + size), Vector2(x, y + size),
			])
			var pieces = PieceShapes.clip_to(polys, cell)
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


func draw_polys(polys: Array, fill: Color, edge: Color) -> void:
	for poly in polys:
		if poly.size() >= 3:
			game.draw_colored_polygon(poly, fill)
			var closed = poly.duplicate()
			closed.append(poly[0])
			game.draw_polyline(closed, edge, 1.5)


## Draws one death animation in progress.
func draw_death(death: Dictionary, origin: Vector2 = Vector2.ZERO) -> void:
	var age: float = death["age"]
	var total: float = game.DEATH_TIME[death["kind"]]
	var center = origin + game.cell_center(death["pos"])
	var type: String = death["type"]
	var body: Color = death.get("color", game.ENEMY_COLOR)
	var line: Color = death.get("outline", game.OUTLINE_COLOR)

	match death["kind"]:
		"fall":
			# Tip over around the base, then fade once it hits the ground
			var tip_time = 0.45
			var t = minf(age / tip_time, 1.0)
			var angle = death["dir"] * PI / 2 * t * t  # speeds up as it falls
			var alpha = 1.0 if age < tip_time else 1.0 - (age - tip_time) / (total - tip_time)
			var base = Vector2(0, 23 * game.TILE_SIZE / 64.0)
			game.draw_set_transform(center + base, angle)
			game.draw_piece(type, -base, game.faded(body, alpha), game.faded(line, alpha))

		"slice":
			var cut: Vector2 = death["cut"]
			var pivot = Vector2(0, -2)
			var top = PieceShapes.clip_to(game.piece_polygons(type, 1.0), PieceShapes.half_plane(pivot, cut, 1.0))
			var bottom = PieceShapes.clip_to(game.piece_polygons(type, 1.0), PieceShapes.half_plane(pivot, cut, -1.0))
			var slide = clampf((age - 0.12) / 0.4, 0.0, 1.0)
			var alpha = clampf(1.0 - (age - 0.5) / (total - 0.5), 0.0, 1.0)
			var fill = game.faded(body, alpha)
			var edge = game.faded(line, alpha)
			# Bottom half stays put
			game.draw_set_transform(center, 0.0)
			draw_polys(bottom, fill, edge)
			# Top half slides along the cut and drops a little
			var offset = cut * 16.0 * slide + Vector2(0, 10.0 * slide * slide)
			game.draw_set_transform(center + offset, 0.35 * slide)
			draw_polys(top, fill, edge)
			# Quick white slash across the piece
			if age < 0.25:
				game.draw_set_transform(center, 0.0)
				var slash_alpha = 1.0 - age / 0.25
				game.draw_line(pivot - cut * 30, pivot + cut * 30, Color(1, 1, 1, slash_alpha), 3.0)

		"fly":
			# Launched away along the hit's direction, arcing up then down, spinning and shrinking
			var dir: Vector2 = death["fly_dir"]
			var pos = center + dir * 520.0 * age + Vector2(0, -260.0 * age + 600.0 * age * age)
			var spin = (1.0 if dir.x >= 0 else -1.0) * 11.0 * age
			var size = 1.0 - 0.35 * age
			var alpha = clampf(1.0 - (age - 0.6) / (total - 0.6), 0.0, 1.0)
			game.draw_set_transform(pos, spin, Vector2(size, size))
			game.draw_piece(type, Vector2.ZERO, game.faded(body, alpha), game.faded(line, alpha))

		"king_end":
			# Topples slowly, lies still, starts to shake... then crumbles where he lies
			var base = Vector2(0, 23 * game.TILE_SIZE / 64.0)
			if age < 2.2:
				var tip = clampf(age / 0.8, 0.0, 1.0)
				var shake = Vector2.ZERO
				if age > 1.4:
					var s = (age - 1.4) / 0.8
					shake = Vector2(sin(age * 70.0), cos(age * 55.0)) * 3.0 * s
				game.draw_set_transform(center + base + shake, PI / 2 * tip * tip)
				game.draw_piece(type, -base, body, line)
			else:
				var t = age - 2.2
				var alpha = clampf(1.0 - t / (total - 2.2), 0.0, 1.0)
				for chunk in death["chunks"]:
					var lying = base + (chunk["mid"] - base).rotated(PI / 2)  # where it sat on the fallen King
					var pos = center + lying + chunk["vel"] * t * 0.7 + Vector2(0, GRAVITY * t * t / 2)
					game.draw_set_transform(pos, PI / 2 + chunk["spin"] * t)
					draw_polys(chunk["polys"], game.faded(body, alpha), game.faded(line, alpha))

		"finale":
			var cut: Vector2 = death["cut"]
			var pivot = Vector2(0, -2)
			var top_shift = cut * 16.0 + Vector2(0, 10.0)  # where the top half ends up after the slice
			if age < game.FINALE_SLASH:
				# A full backflip away from the hit, then she lands
				var k = clampf(age / FINALE_FLIP, 0.0, 1.0)
				var ease_k = k * k * (3.0 - 2.0 * k)
				var hop = Vector2(10.0 * ease_k, -sin(PI * k) * 46.0)
				game.draw_set_transform(center + hop, -TAU * ease_k)
				game.draw_piece(type, Vector2.ZERO, body, line)
			elif age < game.FINALE_CRUMBLE:
				var land = center + Vector2(10, 0)
				var top = PieceShapes.clip_to(game.piece_polygons(type, 1.0), PieceShapes.half_plane(pivot, cut, 1.0))
				var bottom = PieceShapes.clip_to(game.piece_polygons(type, 1.0), PieceShapes.half_plane(pivot, cut, -1.0))
				var k = clampf((age - game.FINALE_SLASH) / (game.FINALE_CRUMBLE - game.FINALE_SLASH), 0.0, 1.0)
				game.draw_set_transform(land, 0.0)
				draw_polys(bottom, body, line)
				game.draw_set_transform(land + top_shift * k, 0.35 * k)
				draw_polys(top, body, line)
				if age < game.FINALE_SLASH + 0.22:
					game.draw_set_transform(land, 0.0)
					var slash_a = 1.0 - (age - game.FINALE_SLASH) / 0.22
					game.draw_line(pivot - cut * 40, pivot + cut * 40, Color(1, 0.95, 0.7, slash_a), 4.0)
			else:
				# Both halves break apart and fall, with a burst of gold
				var t = age - game.FINALE_CRUMBLE
				var land = center + Vector2(10, 0)
				var alpha = clampf(1.0 - t / (total - game.FINALE_CRUMBLE), 0.0, 1.0)
				game.draw_set_transform(Vector2.ZERO, 0.0)
				game.draw_soft_glow(land, 30.0 + 120.0 * t, game.GOLD, 0.5 * maxf(0.0, 1.0 - t * 1.6))
				for chunk in death["chunks"]:
					var mid: Vector2 = chunk["mid"]
					var on_top = mid.y < pivot.y + (mid.x - pivot.x) * cut.y / cut.x
					var start = land + mid + (top_shift if on_top else Vector2.ZERO)
					var pos = start + chunk["vel"] * t + Vector2(0, GRAVITY * t * t / 2)
					game.draw_set_transform(pos, chunk["spin"] * t)
					draw_polys(chunk["polys"], game.faded(body, alpha), game.faded(line, alpha))

		"crumble":
			if age < CRUMBLE_DELAY:
				# Shake in one piece first
				game.draw_piece(type, center + game.shake_offset(death), body, line)
			else:
				var t = age - CRUMBLE_DELAY
				var alpha = clampf(1.0 - t / (total - CRUMBLE_DELAY), 0.0, 1.0)
				for chunk in death["chunks"]:
					var pos = center + chunk["mid"] + chunk["vel"] * t + Vector2(0, GRAVITY * t * t / 2)
					game.draw_set_transform(pos, chunk["spin"] * t)
					draw_polys(chunk["polys"], game.faded(body, alpha), game.faded(line, alpha))

	game.draw_set_transform(Vector2.ZERO, 0.0)  # back to normal drawing


## Gold embers drifting upward on the secret victory screen
func start_embers() -> void:
	game.embers.clear()
	var screen = game.get_viewport_rect().size
	for i in (35 if game.lite else 70):
		game.embers.append({
			"pos": Vector2(randf() * screen.x, randf_range(0, screen.y)),
			"speed": randf_range(25, 70),
			"wobble": randf() * TAU,
			"size": randf_range(1.5, 3.5),
			"color": game.GOLD if i % 3 else Color("#ff9f43"),
		})


## Moves the embers; called every frame on the secret victory screen.
func update_embers(delta: float) -> void:
	var screen_h = game.get_viewport_rect().size.y
	for e in game.embers:
		e["wobble"] += delta * 2.0
		e["pos"] += Vector2(sin(e["wobble"]) * 12.0, -e["speed"]) * delta
		if e["pos"].y < -10:
			e["pos"] = Vector2(e["pos"].x, screen_h + 10)  # loop back to the bottom


## Draws the embers, fading as they rise.
func draw_embers() -> void:
	var screen_h = game.get_viewport_rect().size.y
	for e in game.embers:
		var color: Color = e["color"]
		color.a = clampf(e["pos"].y / screen_h, 0.0, 1.0)  # fade as they rise
		game.draw_circle(-game.position + e["pos"], e["size"], color)


## A graffiti-style gold paint splash behind the secret victory title
func make_splats() -> void:
	game.splats.clear()
	var screen = game.get_viewport_rect().size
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
	game.splats.append({"kind": "poly", "points": blob})
	# Drips running down from the bottom edge
	for i in 7:
		var x = center.x + randf_range(-260, 260)
		var length = randf_range(30, 90)
		game.splats.append({"kind": "drip", "x": x, "top": center.y + 50, "length": length,
			"width": randf_range(5, 10)})
	# Flecks of paint around the splash
	for i in 18:
		var a = randf() * TAU
		var dist = randf_range(1.15, 1.6)
		game.splats.append({"kind": "dot", "pos": center + Vector2(cos(a) * 330 * dist, sin(a) * 85 * dist),
			"size": randf_range(3, 9)})


## Draws the gold paint splash.
func draw_splats() -> void:
	game.draw_set_transform(-game.position, 0.0)
	var paint = Color("#c9a227")
	for sp in game.splats:
		match sp["kind"]:
			"poly":
				game.draw_colored_polygon(sp["points"], paint)
			"drip":
				var rect = Rect2(Vector2(sp["x"] - sp["width"] / 2, sp["top"]), Vector2(sp["width"], sp["length"]))
				game.draw_rect(rect, paint)
				game.draw_circle(Vector2(sp["x"], sp["top"] + sp["length"]), sp["width"] * 0.7, paint)
			"dot":
				game.draw_circle(sp["pos"], sp["size"], paint)
	game.draw_set_transform(Vector2.ZERO, 0.0)


## Gold, white and purple confetti for the Checkmate screen
func start_confetti() -> void:
	game.confetti.clear()
	var screen = game.get_viewport_rect().size
	var colors = [game.GOLD, Color.WHITE, Color("#9b7fd4"), Color("#f7dc6f")]
	for i in (45 if game.lite else 90):
		game.confetti.append({
			"pos": Vector2(randf() * screen.x, randf_range(-screen.y, 0)),
			"speed": randf_range(70, 160),
			"drift": randf_range(-30, 30),
			"angle": randf() * TAU,
			"spin": randf_range(-5, 5),
			"color": colors[i % colors.size()],
			"size": Vector2(randf_range(5, 9), randf_range(9, 14)),
		})


## Moves the confetti; called every frame on the victory screen.
func update_confetti(delta: float) -> void:
	var screen_h = game.get_viewport_rect().size.y
	for c in game.confetti:
		c["pos"] += Vector2(c["drift"], c["speed"]) * delta
		c["angle"] += c["spin"] * delta
		if c["pos"].y > screen_h + 20:
			c["pos"] = Vector2(c["pos"].x, -20)  # loop back to the top


## Draws the falling confetti.
func draw_confetti() -> void:
	for c in game.confetti:
		game.draw_set_transform(-game.position + c["pos"], c["angle"])
		game.draw_rect(Rect2(-c["size"] / 2, c["size"]), c["color"])
	game.draw_set_transform(Vector2.ZERO, 0.0)
