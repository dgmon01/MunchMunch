#include "munch_mesh.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/classes/rendering_server.hpp>

#include <cmath>

using namespace godot;

void MunchMesh::_bind_methods() {
	ClassDB::bind_method(D_METHOD("build", "pts", "lens", "closed", "fill_idx", "ops"), &MunchMesh::build);
	ClassDB::bind_method(D_METHOD("draw", "canvas_item", "pts", "lens", "closed", "fill_idx", "ops"), &MunchMesh::draw);
}

// One line along p[0..n): a solid core with a one-pixel soft edge on each side (alpha falls to 0 over one pixel,
// outside the core, as Godot's own smoothed polyline). Lines under 1 px keep a zero-width core, alpha times width.
// Joins use the miter direction, its length capped so a sharp corner can't spike.
void MunchMesh::stroke(const Vector2 *p, int n, bool closed, float w, const Color &c) {
	if (n < 2) return;
	nx.resize(n); ny.resize(n);
	float pnx = 0, pny = 0;
	for (int k = 0; k < n; k++) {
		int a = k > 0 ? k - 1 : (closed ? n - 1 : k), b = k < n - 1 ? k + 1 : (closed ? 0 : k);
		float d0x = p[k].x - p[a].x, d0y = p[k].y - p[a].y, d1x = p[b].x - p[k].x, d1y = p[b].y - p[k].y;
		float l0 = std::sqrt(d0x * d0x + d0y * d0y), l1 = std::sqrt(d1x * d1x + d1y * d1y);
		if (l0 > 1e-6f) { d0x /= l0; d0y /= l0; }
		if (l1 > 1e-6f) { d1x /= l1; d1y /= l1; }
		if (l0 <= 1e-6f) { d0x = d1x; d0y = d1y; }
		if (l1 <= 1e-6f) { d1x = d0x; d1y = d0y; }
		float n0x = -d0y, n0y = d0x, n1x = -d1y, n1y = d1x;
		float mx = n0x + n1x, my = n0y + n1y, ml = std::sqrt(mx * mx + my * my);
		if (ml < 1e-6f) { mx = pnx; my = pny; ml = 1; if (mx == 0 && my == 0) { mx = n1x; my = n1y; } }
		else { mx /= ml; my /= ml; }
		float cosh = mx * n1x + my * n1y;
		float s = cosh > 0.4f ? 1.0f / cosh : 2.5f;
		nx[k] = mx * s; ny[k] = my * s;
		pnx = mx; pny = my;
	}
	// as Godot's smoothed polyline: the solid core is the full width, the soft edge one pixel outside it
	float hc = w * 0.5f, hf = w * 0.5f + 1.0f, ac = c.a;
	if (w < 1) { hc = 0; hf = 1.0f; ac = c.a * w; }
	// 4 vertices per point (fringe out, core out, core in, fringe in); 3 vertices when the core has no width
	int per = hc > 0 ? 4 : 3;
	const float offs4[4] = { hf, hc, -hc, -hf }, offs3[3] = { hf, 0, -hf };
	const float al4[4] = { 0, ac, ac, 0 }, al3[3] = { 0, ac, 0 };
	const float *offs = per == 4 ? offs4 : offs3, *al = per == 4 ? al4 : al3;
	int32_t base = (int32_t)vx.size();
	for (int k = 0; k < n; k++) {
		for (int j = 0; j < per; j++) {
			vx.push_back(p[k].x + nx[k] * offs[j]); vy.push_back(p[k].y + ny[k] * offs[j]);
			cr.push_back(c.r); cg.push_back(c.g); cb.push_back(c.b); ca.push_back(al[j]);
		}
	}
	int segs = closed ? n : n - 1;
	for (int k = 0; k < segs; k++) {
		int32_t a = base + k * per, b = base + ((k + 1) % n) * per;
		for (int j = 0; j < per - 1; j++) {
			ix.push_back(a + j); ix.push_back(b + j); ix.push_back(b + j + 1);
			ix.push_back(a + j); ix.push_back(b + j + 1); ix.push_back(a + j + 1);
		}
	}
}

// A round disc of radius r with the same one-pixel soft edge (a fan, then a fringe ring); for trail ends.
void MunchMesh::disc(float x, float y, float r, const Color &c) {
	int seg = (int)std::ceil(r * 0.8f);
	if (seg < 12) seg = 12; else if (seg > 64) seg = 64;
	int32_t base = (int32_t)vx.size();
	vx.push_back(x); vy.push_back(y); cr.push_back(c.r); cg.push_back(c.g); cb.push_back(c.b); ca.push_back(c.a);
	for (int k = 0; k < seg; k++) {
		float a = 6.28318530718f * k / seg, cs = std::cos(a), sn = std::sin(a);
		vx.push_back(x + cs * r); vy.push_back(y + sn * r); cr.push_back(c.r); cg.push_back(c.g); cb.push_back(c.b); ca.push_back(c.a);
		vx.push_back(x + cs * (r + 1)); vy.push_back(y + sn * (r + 1)); cr.push_back(c.r); cg.push_back(c.g); cb.push_back(c.b); ca.push_back(0);
	}
	for (int k = 0; k < seg; k++) {
		int32_t a0 = base + 1 + 2 * k, a1 = base + 1 + 2 * ((k + 1) % seg);
		ix.push_back(base); ix.push_back(a0); ix.push_back(a1);
		ix.push_back(a0); ix.push_back(a0 + 1); ix.push_back(a1 + 1);
		ix.push_back(a0); ix.push_back(a1 + 1); ix.push_back(a1);
	}
}

Dictionary MunchMesh::build(const PackedVector2Array &pts, const PackedInt32Array &lens, bool closed, const PackedInt32Array &fill_idx,
		const PackedFloat32Array &ops) {
	make(pts, lens, closed, fill_idx, ops);
	Dictionary d;
	d["v"] = out_v; d["c"] = out_c; d["i"] = out_i;
	return d;
}

// the same mesh, added straight to a canvas item (no round trip through the script)
void MunchMesh::draw(const RID &ci, const PackedVector2Array &pts, const PackedInt32Array &lens, bool closed, const PackedInt32Array &fill_idx,
		const PackedFloat32Array &ops) {
	make(pts, lens, closed, fill_idx, ops);
	if (out_i.size() > 0) RenderingServer::get_singleton()->canvas_item_add_triangle_array(ci, out_i, out_v, out_c);
}

void MunchMesh::make(const PackedVector2Array &pts, const PackedInt32Array &lens, bool closed, const PackedInt32Array &fill_idx,
		const PackedFloat32Array &ops) {
	vx.clear(); vy.clear(); cr.clear(); cg.clear(); cb.clear(); ca.clear(); ix.clear();
	const Vector2 *P = pts.ptr();
	int np = (int)pts.size(), nl = (int)lens.size(), no = (int)ops.size() / 8;
	for (int q = 0; q < no; q++) {
		const float *op = ops.ptr() + q * 8;
		int kind = (int)op[0];
		float w = op[1];
		Color c(op[2], op[3], op[4], op[5]);
		if (kind == 0) {
			int o = 0, only = (int)op[6];
			for (int j = 0; j < nl; j++) {
				int m = lens[j];
				if (o + m > np) break;
				if (only < 0 || only == j) stroke(P + o, m, closed, w, c);
				o += m;
			}
		} else if (kind == 2) {
			disc(op[6], op[7], w * 0.5f, c);
		} else {
			// the fill: its own copy of the points, so it can carry its own colour
			int32_t base = (int32_t)vx.size();
			for (int k = 0; k < np; k++) {
				vx.push_back(P[k].x); vy.push_back(P[k].y);
				cr.push_back(c.r); cg.push_back(c.g); cb.push_back(c.b); ca.push_back(c.a);
			}
			const int32_t *F = fill_idx.ptr();
			for (int k = 0; k < (int)fill_idx.size(); k++) ix.push_back(base + F[k]);
		}
	}
	// fresh arrays each time: the renderer keeps a reference to what it is given
	out_v = PackedVector2Array(); out_c = PackedColorArray(); out_i = PackedInt32Array();
	out_v.resize((int64_t)vx.size()); out_c.resize((int64_t)vx.size()); out_i.resize((int64_t)ix.size());
	Vector2 *V = out_v.ptrw(); Color *C = out_c.ptrw(); int32_t *I = out_i.ptrw();
	for (size_t k = 0; k < vx.size(); k++) { V[k] = Vector2(vx[k], vy[k]); C[k] = Color(cr[k], cg[k], cb[k], ca[k]); }
	for (size_t k = 0; k < ix.size(); k++) I[k] = ix[k];
}
