class_name Symbols
extends RefCounted
## v5.2's player symbols (index.html SYMS / symPaint): one per look, a few primitives in a -1..1 box.
##   ["p", x, y, ...] filled polygon, ["c", cx, cy, r] disc, ["r", cx, cy, r, w] ring, ["o", w, x, y, ...] outlined polygon.

static var SYMS: Array = []


static func _r3(v: float) -> float:
	return floorf(v * 1000.0 + 0.5) / 1000.0     # Math.round(v * 1000) / 1000


static func _star(n: int, ro: float, ri: float) -> Array:
	var a: Array = ["p"]
	for i in 2 * n:
		var t := -1.5708 + i * 3.14159265 / n
		var rr := ri if (i & 1) else ro
		a.append(_r3(cos(t) * rr)); a.append(_r3(sin(t) * rr))
	return a


static func _dome() -> Array:
	var a: Array = ["p"]
	for i in 11:
		var t := 3.14159265 + i * 3.14159265 / 10
		a.append(floorf(cos(t) * 900.0 + 0.5) / 1000.0); a.append(floorf((0.45 + sin(t) * 0.9) * 1000.0 + 0.5) / 1000.0)
	return a


static func table() -> Array:
	if SYMS.is_empty():
		SYMS = [
			[],
			[_star(5, 1, 0.46)],
			[["c", 0, 0, 0.7]],
			[["r", 0, 0, 0.62, 0.38]],
			[["p", 0, -0.85, 0.92, 0.7, -0.92, 0.7]],
			[["p", -0.72, -0.72, 0.72, -0.72, 0.72, 0.72, -0.72, 0.72]],
			[["p", 0, -0.98, 0.8, 0, 0, 0.98, -0.8, 0]],
			[["c", -0.42, -0.3, 0.46], ["c", 0.42, -0.3, 0.46], ["p", -0.84, -0.1, 0, -0.3, 0.84, -0.1, 0, 0.92]],
			[["p", -0.28, -0.9, 0.28, -0.9, 0.28, -0.28, 0.9, -0.28, 0.9, 0.28, 0.28, 0.28, 0.28, 0.9, -0.28, 0.9, -0.28, 0.28, -0.9, 0.28, -0.9, -0.28, -0.28, -0.28]],
			[["p", 0, -0.36, 0.5, -0.86, 0.86, -0.5, 0.36, 0, 0.86, 0.5, 0.5, 0.86, 0, 0.36, -0.5, 0.86, -0.86, 0.5, -0.36, 0, -0.86, -0.5, -0.5, -0.86]],
			[["p", 0, 0.85, 0.92, -0.7, -0.92, -0.7]],
			[["p", -0.92, -0.32, 0.92, -0.32, 0.92, 0.32, -0.92, 0.32]],
			[["c", -0.5, 0, 0.42], ["c", 0.5, 0, 0.42]],
			[["p", 0, -0.8, 0.95, 0.4, 0.6, 0.8, 0, 0, -0.6, 0.8, -0.95, 0.4]],
			[["p", -0.88, -0.68, 0.88, -0.68, 0.88, -0.2, -0.88, -0.2], ["p", -0.88, 0.2, 0.88, 0.2, 0.88, 0.68, -0.88, 0.68]],
			[["r", 0, 0, 0.74, 0.26], ["c", 0, 0, 0.3]],
			[["p", -0.88, -0.76, 0, -0.14, 0.88, -0.76, 0.88, 0.76, 0, 0.14, -0.88, 0.76]],
			[["c", 0, -0.5, 0.37], ["c", -0.52, 0.42, 0.37], ["c", 0.52, 0.42, 0.37]],
			[["p", -0.32, -0.92, 0.32, -0.92, 0.32, 0.92, -0.32, 0.92]],
			[_dome()],
			[["p", -0.88, -0.82, 0.88, -0.82, 0.88, -0.3, 0.29, -0.3, 0.29, 0.88, -0.29, 0.88, -0.29, -0.3, -0.88, -0.3]],
			[["p", 0, 0.8, 0.95, -0.4, 0.6, -0.8, 0, 0, -0.6, -0.8, -0.95, -0.4]],
			[["c", -0.46, -0.46, 0.34], ["c", 0.46, -0.46, 0.34], ["c", -0.46, 0.46, 0.34], ["c", 0.46, 0.46, 0.34]],
			[["o", 0.36, -0.64, -0.64, 0.64, -0.64, 0.64, 0.64, -0.64, 0.64]],
		]
	return SYMS


static func _poly(q: Array, from: int, c: Vector2, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for j in range(from, q.size(), 2):
		pts.append(c + Vector2(float(q[j]), float(q[j + 1])) * h)
	return pts


## a closed stroke with round joins: the polyline plus a disc at every corner
static func _stroke_closed(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, col, w, true)
	for p in pts:
		ci.draw_circle(p, w * 0.5, col, true, -1.0, true)


## symPaint: first a casing of width ow in colour outc, then the shape in col
static func paint(ci: CanvasItem, k: int, c: Vector2, h: float, col: Color, outc: Color, ow: float) -> void:
	var t := table()
	if k <= 0 or k >= t.size():
		return
	var sy: Array = t[k]
	for pass_i in range(0 if ow > 0 else 1, 2):
		var cc := col if pass_i == 1 else outc
		for q in sy:
			var kind: String = q[0]
			if kind == "p":
				var pts := _poly(q, 1, c, h)
				if pass_i == 1:
					ci.draw_colored_polygon(pts, cc)
				else:
					_stroke_closed(ci, pts, cc, 2 * ow)
			elif kind == "c":
				ci.draw_circle(c + Vector2(float(q[1]), float(q[2])) * h, float(q[3]) * h + (0.0 if pass_i == 1 else ow), cc, true, -1.0, true)
			elif kind == "r":
				var w := float(q[4]) * h + (0.0 if pass_i == 1 else 2 * ow)
				ci.draw_arc(c + Vector2(float(q[1]), float(q[2])) * h, float(q[3]) * h, 0, TAU, 48, cc, w, true)
			else:
				var w2 := float(q[1]) * h + (0.0 if pass_i == 1 else 2 * ow)
				_stroke_closed(ci, _poly(q, 2, c, h), cc, w2)
