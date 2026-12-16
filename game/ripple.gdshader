shader_type canvas_item;
// v5.2 land ripple: the old picture over newly claimed land, with a hole growing from where the loop closed
// (a half-strength band 0.7 cells wide at the hole's edge). Coordinates are the canvas item's own (pixels).
uniform vec2 center = vec2(0.0);
uniform float radius = 0.0;
uniform float band = 1.0;
varying vec2 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float d = distance(lp, center);
	if (d < radius) discard;
	if (d < radius + band) COLOR.a *= 0.5;
}
