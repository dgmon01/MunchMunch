shader_type canvas_item;
// v5.2's glossy head (index.html buildAssets), drawn analytically in device pixels around the node's origin:
// (player only) a white disc 1.2r, the edge disc r, a disc 0.86r with the two-circle radial gradient
// (HI -> FILL -> BODY), a tilted white highlight, and a thin light arc. The symbol is drawn on top by another node.

uniform float r = 20.0;
uniform vec4 c_ring : source_color = vec4(1.0);
uniform vec4 c_edge : source_color;
uniform vec4 c_hi : source_color;
uniform vec4 c_fill : source_color;
uniform vec4 c_body : source_color;
uniform float ring_on = 0.0;
uniform float gloss_a = 0.6;
uniform float arc_a = 0.45;

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

// coverage of a shape from its signed distance (negative inside), one pixel of smoothing
float cov(float d) {
	float w = max(fwidth(d), 1e-4);
	return clamp(0.5 - d / w, 0.0, 1.0);
}

vec4 over(vec4 dst, vec3 c, float a) {
	float oa = a + dst.a * (1.0 - a);
	vec3 oc = (c * a + dst.rgb * dst.a * (1.0 - a)) / max(oa, 1e-6);
	return vec4(oc, oa);
}

void fragment() {
	vec2 p = lp;
	float L = length(p);
	vec4 col = vec4(0.0);
	if (ring_on > 0.5) col = over(col, c_ring.rgb, cov(L - r * 1.2));
	col = over(col, c_edge.rgb, cov(L - r));
	// createRadialGradient(m - 0.3r, m - 0.34r, 0.08r, m, m, r): the largest t with p on circle(t) and radius(t) >= 0
	vec2 c0 = vec2(-0.3 * r, -0.34 * r);
	float r0 = 0.08 * r;
	vec2 dc = -c0;
	float dr = r - r0;
	vec2 pd = p - c0;
	float A = dot(dc, dc) - dr * dr;
	float B = dot(pd, dc) + r0 * dr;
	float C = dot(pd, pd) - r0 * r0;
	float disc = B * B - A * C;
	float t = 1.0;
	if (disc >= 0.0) {
		float sq = sqrt(disc);
		float t1 = (B + sq) / A;
		float t2 = (B - sq) / A;
		t = max(t1, t2);
		if (r0 + t * dr < 0.0) t = min(t1, t2);
	}
	t = clamp(t, 0.0, 1.0);
	vec3 g = t < 0.5 ? mix(c_hi.rgb, c_fill.rgb, t * 2.0) : mix(c_fill.rgb, c_body.rgb, t * 2.0 - 1.0);
	col = over(col, g, cov(L - 0.86 * r));
	// gloss: unit disc under setTransform(0.8776*0.36r, -0.4794*0.36r, 0.4794*0.19r, 0.8776*0.19r, m-0.3r, m-0.42r)
	vec2 q = p - vec2(-0.3 * r, -0.42 * r);
	vec2 u = vec2(dot(q, vec2(0.8776, -0.4794)) / (0.36 * r), dot(q, vec2(0.4794, 0.8776)) / (0.19 * r));
	col = over(col, vec3(1.0), gloss_a * cov((length(u) - 1.0) * 0.19 * r));
	// arc(m, m, 0.7r, 0.35, 1.25), width max(0.5, 0.07r), round caps
	float lw = max(0.5, r * 0.07);
	float ang = atan(p.y, p.x);
	float da;
	if (ang >= 0.35 && ang <= 1.25) {
		da = abs(L - 0.7 * r) - lw * 0.5;
	} else {
		vec2 e1 = 0.7 * r * vec2(cos(0.35), sin(0.35));
		vec2 e2 = 0.7 * r * vec2(cos(1.25), sin(1.25));
		da = min(length(p - e1), length(p - e2)) - lw * 0.5;
	}
	col = over(col, c_hi.rgb, arc_a * cov(da));
	COLOR = col;
}
