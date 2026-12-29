extends RefCounted

# =====================================================================
#  Pawn's Promotion - piece_shapes.gd
#  The chess pieces are drawn from simple shapes instead of images.
#  Shapes are designed on a 64px tile, centered on (0, 0).
#  Also holds the polygon math used to slice and crumble pieces when they fall.
# =====================================================================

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


## The piece's outline as polygons (circles and rectangles converted), centered on 0,0.
## k scales the 64px design (1.0 = a normal piece on a 64px tile).
static func polygons(type: String, k: float) -> Array:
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


static func circle_polygon(c: Vector2, r: float, segments: int = 16) -> PackedVector2Array:
	var pts = PackedVector2Array()
	for i in segments:
		var a = TAU * i / segments
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## Keeps only the parts of the polygons inside `clip`
static func clip_to(polys: Array, clip: PackedVector2Array) -> Array:
	var result = []
	for poly in polys:
		for piece in Geometry2D.intersect_polygons(poly, clip):
			if polygon_area(piece) > 1.0:  # skip tiny slivers that can't be drawn
				result.append(piece)
	return result


static func polygon_area(poly: PackedVector2Array) -> float:
	var area = 0.0
	for i in poly.size():
		var a = poly[i]
		var b = poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	return absf(area) / 2.0


## A big rectangle covering one side of a line through `point` along `dir`
static func half_plane(point: Vector2, dir: Vector2, side: float) -> PackedVector2Array:
	var normal = Vector2(dir.y, -dir.x) * side
	return PackedVector2Array([
		point - dir * 200, point + dir * 200,
		point + dir * 200 + normal * 200, point - dir * 200 + normal * 200,
	])


static func star_points(center: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var pts = PackedVector2Array()
	for k in 10:
		var r = outer if k % 2 == 0 else inner
		var angle = -PI / 2 + k * PI / 5
		pts.append(center + Vector2(cos(angle), sin(angle)) * r)
	return pts
