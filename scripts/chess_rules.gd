extends RefCounted

# =====================================================================
#  Pawn's Promotion - chess_rules.gd
#  How each piece moves and attacks, with no board or game state involved.
#  main.gd combines these rules with the current board (walls, other pieces).
# =====================================================================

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

# Promotion order: the player climbs these ranks, reaching each one at this character level
const RANKS = ["pawn", "knight", "bishop", "rook", "queen"]
const RANK_LEVELS = {"pawn": 1, "knight": 4, "bishop": 8, "rook": 12, "queen": 15}


## True if diff = dir * k for some k >= 1 (diff lies along that direction)
static func is_on_ray(diff: Vector2i, dir: Vector2i) -> bool:
	if diff == Vector2i.ZERO:
		return false
	var k = maxi(absi(diff.x), absi(diff.y))
	return dir * k == diff


## Each rule is [directions, max squares]
static func move_rules(type: String) -> Array:
	match type:
		"bishop", "king":
			return [[ORTHOGONAL, 1], [DIAGONAL, 1]]
		"rook":
			return [[ORTHOGONAL, 2], [DIAGONAL, 1]]
		"queen":
			return [[ORTHOGONAL, 2], [DIAGONAL, 2]]
	return [[ORTHOGONAL, 1]]  # pawn and knight


## Every offset a piece of this type could move to on an empty board
static func move_offsets(type: String) -> Array:
	var offsets = []
	for rule in move_rules(type):
		for dir in rule[0]:
			for step in range(1, rule[1] + 1):
				offsets.append(dir * step)
	return offsets


static func single_offsets_for(rank: String) -> Array:
	var offsets = []
	offsets.append_array(ORTHOGONAL)
	offsets.append_array(DIAGONAL)
	if RANKS.find(rank) >= RANKS.find("knight"):
		offsets.append_array(KNIGHT_OFFSETS)
	return offsets


static func line_attacks_for(rank: String) -> Array:
	match rank:
		"bishop":
			return [[DIAGONAL, 2]]
		"rook":
			return [[DIAGONAL, 2], [ORTHOGONAL, 2]]
		"queen":
			return [[DIAGONAL, 99], [ORTHOGONAL, 99]]
	return []


static func calc_damage(attack_strength: int, target_defense: int) -> int:
	return maxi(1, attack_strength - target_defense)
