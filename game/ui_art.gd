class_name UiArt
extends RefCounted
## The menus' look:
## buttons and the logo are drawn in the game's own land style, a dark outer line, a thin light line, a bright fill.
## Static drawing helpers used by Hud (ui.gd). Nothing here touches the game rules.

const DISPLAY_FONT := "res://game/fonts/BagelFatOne-Regular.ttf"
const BODY_FONT := "res://game/fonts/Outfit-Variable.ttf"


## an organic blob (a piece of land): an ellipse with a few slow wobbles; seed changes the shape
static func blob(c: Vector2, rx: float, ry: float, seed: float, wob := 0.08, k := 80, sq := 2.0) -> PackedVector2Array:
	# sq > 2 squares the ellipse off (a superellipse), so long blobs get round, full ends instead of points
	var p := PackedVector2Array()
	for i in k:
		var a := TAU * i / k
		var r0 := pow(pow(absf(cos(a)), sq) + pow(absf(sin(a)), sq), -1.0 / sq)
		var r := r0 + wob * (sin(3 * a + seed) * 0.6 + sin(5 * a + seed * 2.1) * 0.25 + sin(2 * a + seed * 0.7) * 0.5 + sin(a + seed * 1.3) * 0.35)
		p.append(c + Vector2(cos(a) * rx * r, sin(a) * ry * r))
	return p


static func _ring(ci: CanvasItem, p: PackedVector2Array, col: Color, w: float) -> void:
	var q := p.duplicate(); q.append(p[0])
	ci.draw_polyline(q, col, w, true)


static func _poly(ci: CanvasItem, p: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(p, col)
	_ring(ci, p, col, 1.2)


## the three nested shapes of a land (outer, light line, fill), made once and drawn every frame
static func land_shapes(p: PackedVector2Array, line_w: float, case_w: float) -> Array:
	var a := Geometry2D.offset_polygon(p, -line_w)
	var b := Geometry2D.offset_polygon(p, -(line_w + case_w))
	return [p, a[0] if a.size() > 0 else PackedVector2Array(), b[0] if b.size() > 0 else PackedVector2Array()]


static func land(ci: CanvasItem, shapes: Array, fill: Color, edge: Color, case: Color, shadow: Color, sh_dy: float) -> void:
	var p: PackedVector2Array = shapes[0]
	if shadow.a > 0.0:
		var sp := PackedVector2Array()
		for v in p: sp.append(v + Vector2(0, sh_dy))
		_poly(ci, sp, shadow)
	_poly(ci, p, edge)
	if (shapes[1] as PackedVector2Array).size() > 2: _poly(ci, shapes[1], case)
	if (shapes[2] as PackedVector2Array).size() > 2: _poly(ci, shapes[2], fill)


static func _sb(bg: Color, rad: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(int(round(maxf(rad, 0.0))))
	s.corner_detail = 12
	s.anti_aliasing = true
	return s


## a land slab (the PLAY button, the picked mode): lip underneath, dark line, light line, fill. Pressed, the face
## sinks onto its lip.
static func slab(ci: CanvasItem, r: Rect2, fill: Color, line: Color, case: Color, rad: float, lip: float, lw: float, cw: float, pressed := false) -> void:
	var face := Rect2(r.position, Vector2(r.size.x, r.size.y - lip))
	if lip > 0.0:
		ci.draw_style_box(_sb(line, rad), Rect2(r.position + Vector2(0, lip), face.size))
		if pressed: face.position.y += lip * 0.7
	ci.draw_style_box(_sb(line, rad), face)
	if cw > 0.0: ci.draw_style_box(_sb(case, rad - lw), face.grow(-lw))
	ci.draw_style_box(_sb(fill, rad - lw - cw), face.grow(-(lw + cw)))


## a player ball: shadow, edge ring, body, a highlight, the symbol
static func ball(ci: CanvasItem, c: Vector2, r: float, fill: Color, edge: Color, look: int, sym := Color.WHITE) -> void:
	ci.draw_circle(c + Vector2(0, r * 0.28), r * 1.02, Color(0, 0, 0, 0.16), true, -1.0, true)
	ci.draw_circle(c, r, edge, true, -1.0, true)
	ci.draw_circle(c, r * 0.8, fill, true, -1.0, true)
	ci.draw_circle(c + Vector2(-r * 0.32, -r * 0.36), r * 0.2, Color(1, 1, 1, 0.45), true, -1.0, true)
	Symbols.paint(ci, look, c, r * 0.46, sym, Color.BLACK, 0.0)


## a trail in the game's edge style (dark, light line, core) with round ends
static func trail(ci: CanvasItem, p: PackedVector2Array, fill: Color, edge: Color, case: Color, w: float, alpha := 1.0) -> void:
	if p.size() < 2:
		return
	var e := Color(edge, alpha); var cs := Color(case, alpha); var f := Color(fill, alpha)
	ci.draw_polyline(p, e, w, true)
	ci.draw_polyline(p, cs, w * 0.68, true)
	ci.draw_polyline(p, f, w * 0.5, true)
	for q in [p[0], p[p.size() - 1]]:
		ci.draw_circle(q, w * 0.5, e, true, -1.0, true)
		ci.draw_circle(q, w * 0.34, cs, true, -1.0, true)
		ci.draw_circle(q, w * 0.25, f, true, -1.0, true)


static func curve(pts: Array, k := 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]; var p1: Vector2 = pts[i]; var p2: Vector2 = pts[i + 1]; var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		for j in k:
			var t := float(j) / k
			out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
	out.append(pts[-1])
	return out


## toggle icons: sound, vibration, dark; "off" adds a slash
static func icon(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color, bg: Color, off: bool) -> void:
	var w := s * 0.1
	match kind:
		"sound":
			_poly(ci, PackedVector2Array([c + Vector2(-0.55, -0.2) * s, c + Vector2(-0.25, -0.2) * s, c + Vector2(0.05, -0.48) * s,
				c + Vector2(0.05, 0.48) * s, c + Vector2(-0.25, 0.2) * s, c + Vector2(-0.55, 0.2) * s]), col)
			ci.draw_arc(c + Vector2(0.05, 0) * s, 0.3 * s, -0.8, 0.8, 16, col, w, true)
			ci.draw_arc(c + Vector2(0.05, 0) * s, 0.52 * s, -0.8, 0.8, 16, col, w, true)
		"vibe":
			var r := Rect2(c - Vector2(0.22, 0.42) * s, Vector2(0.44, 0.84) * s)
			var b := StyleBoxFlat.new(); b.draw_center = false; b.set_border_width_all(int(round(maxf(w, 1.0)))); b.border_color = col
			b.set_corner_radius_all(int(0.1 * s)); b.anti_aliasing = true
			ci.draw_style_box(b, r)
			for sd in [-1.0, 1.0]:
				var x: float = sd * 0.42
				ci.draw_polyline(PackedVector2Array([c + Vector2(x, -0.3) * s, c + Vector2(x + sd * 0.1, -0.15) * s, c + Vector2(x, 0) * s,
					c + Vector2(x + sd * 0.1, 0.15) * s, c + Vector2(x, 0.3) * s]), col, w * 0.9, true)
		"dark":
			ci.draw_circle(c, 0.42 * s, col, true, -1.0, true)
			ci.draw_circle(c + Vector2(0.2, -0.16) * s, 0.36 * s, bg, true, -1.0, true)
	if off:
		ci.draw_line(c + Vector2(-0.55, -0.55) * s, c + Vector2(0.55, 0.55) * s, bg, w * 3.2, true)
		ci.draw_line(c + Vector2(-0.55, -0.55) * s, c + Vector2(0.55, 0.55) * s, col, w * 1.2, true)


static func ease_out_back(t: float) -> float:
	var c1 := 1.70158; var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3) + c1 * pow(t - 1.0, 2)
