#include "outline.h"
#include "sim_core.h"

#include <array>
#include <cmath>

#include "../third_party/earcut/earcut.hpp"   // ISC licence, Mapbox (third_party/earcut/LICENSE)

namespace munch {

Outliner::Outliner() : mk(CELLS, 0), seen(CELLS, 0), bx(4096), by(4096), sx2(4096), sy2(4096) {
	ex.reserve(8192); ey.reserve(8192); exLen.reserve(256);
}

static inline int clampBox(int v) { return v < 1 ? 1 : (v > N - 2 ? N - 2 : v); }

void Outliner::traceLoop(int x, int y) {
	int vx = x, vy = y + 1, d = 3, n = 0, limit = 4 * CELLS, al = 0, ar = 0;
	do {
		if (n >= (int)bx.size()) { size_t m = bx.size() * 2; bx.resize(m); by.resize(m); sx2.resize(m); sy2.resize(m); }
		if (d == 0) { bx[n] = (float)(vx + 0.5); by[n] = (float)vy; vx++; al = (vy - 1) * N + vx; ar = vy * N + vx; }
		else if (d == 1) { bx[n] = (float)vx; by[n] = (float)(vy + 0.5); vy++; al = vy * N + vx; ar = vy * N + vx - 1; }
		else if (d == 2) { bx[n] = (float)(vx - 0.5); by[n] = (float)vy; vx--; al = vy * N + vx - 1; ar = (vy - 1) * N + vx - 1; }
		else { bx[n] = (float)vx; by[n] = (float)(vy - 0.5); vy--; seen[vy * N + vx] = epoch; al = (vy - 1) * N + vx - 1; ar = (vy - 1) * N + vx; }
		n++;
		if (mk[ar] == 0) d = (d + 1) & 3; else if (mk[al] == 1) d = (d + 3) & 3;
	} while (!(vx == x && vy == y + 1 && d == 3) && n < limit);
	tracePts += n;
	int passes = n >= 24 ? 3 : (n >= 12 ? 1 : 0);
	for (int pass = 0; pass < passes; pass++) {
		for (int i = 0; i < n; i++) {
			int a = i == 0 ? n - 1 : i - 1, b = i == n - 1 ? 0 : i + 1;
			sx2[i] = (float)(((double)bx[a] + 2.0 * bx[i] + bx[b]) * 0.25);
			sy2[i] = (float)(((double)by[a] + 2.0 * by[i] + by[b]) * 0.25);
		}
		bx.swap(sx2); by.swap(sy2);
	}
	size_t start = ex.size();
	double turn = 0;
	int since = 0;
	for (int i = 0; i < n; i++) {
		int a = i == 0 ? n - 1 : i - 1, b = i == n - 1 ? 0 : i + 1;
		double ux = (double)bx[i] - bx[a], uy = (double)by[i] - by[a], wx = (double)bx[b] - bx[i], wy = (double)by[b] - by[i];
		double la = ux * ux + uy * uy, lb = wx * wx + wy * wy;
		double cr = (la > 1e-12 && lb > 1e-12) ? (ux * wy - uy * wx) / std::sqrt(la * lb) : 0;
		turn += cr; since++;
		if (since >= 6 || turn > 0.1 || turn < -0.1 || n <= 16) { ex.push_back(bx[i]); ey.push_back(by[i]); turn = 0; since = 0; }
	}
	if (ex.size() - start < 3) { ex.resize(start); ey.resize(start); return; }
	exLen.push_back((int32_t)(ex.size() - start));
}

bool Outliner::build(const uint8_t *owner, const int32_t *claimTick, int id, int tick, int mode, int bx0, int by0, int bx1, int by1, Shape &out) {
	out.vx.clear(); out.vy.clear(); out.loopLen.clear(); out.tri.clear();
	int x0 = clampBox(bx0), y0 = clampBox(by0), x1 = clampBox(bx1), y1 = clampBox(by1);
	out.x0 = x0; out.y0 = y0; out.x1 = x1; out.y1 = y1;
	if (bx1 < bx0 || x1 < x0 || y1 < y0) return false;
	for (int y = y0 - 1; y <= y1 + 1; y++) {
		int r = y * N;
		for (int x = x0 - 1; x <= x1 + 1; x++) {
			int c = r + x;
			mk[c] = (owner[c] == id && (mode == 0 || claimTick[c] == tick)) ? 1 : 0;
		}
	}
	epoch++;
	ex.clear(); ey.clear(); exLen.clear();
	for (int y = y0; y <= y1; y++) {
		int r = y * N;
		for (int x = x0; x <= x1; x++) {
			int c = r + x;
			if (mk[c] == 1 && mk[c - 1] == 0 && seen[c] != epoch) traceLoop(x, y);
		}
	}
	if (exLen.empty()) return false;
	flattenAndTriangulate(out);
	return true;
}

// v5.2 draws each loop as quadratic curves through the kept points (emitLoops). For a smoother look
// the same kept points are the control points of a closed cubic B-spline: curvature is spread out, so there are no
// flat runs with tight bends between them. Each piece is cut into more straight bits the more it bends.
void Outliner::flattenAndTriangulate(Shape &out) {
	size_t k = 0;
	for (size_t j = 0; j < exLen.size(); j++) {
		int m = exLen[j];
		size_t first = out.vx.size();
		for (int i = 0; i < m; i++) {
			size_t i0 = k + (i + m - 1) % m, i1 = k + i, i2 = k + (i + 1) % m, i3 = k + (i + 2) % m;
			double x0 = ex[i0], y0 = ey[i0], x1 = ex[i1], y1 = ey[i1], x2 = ex[i2], y2 = ey[i2], x3 = ex[i3], y3 = ey[i3];
			// how much this piece bends (second differences of its control points, in cells): straight runs get one
			// bit, tight bends up to eight
			double c = std::hypot(x0 - 2 * x1 + x2, y0 - 2 * y1 + y2) + std::hypot(x1 - 2 * x2 + x3, y1 - 2 * y2 + y3);
			int steps = (int)std::ceil(std::sqrt(c * 6.0));
			if (steps < 1) steps = 1; else if (steps > 8) steps = 8;
			for (int s = 0; s < steps; s++) {
				double t = (double)s / steps, t2 = t * t, t3 = t2 * t, u = 1 - t;
				double b0 = u * u * u, b1 = 3 * t3 - 6 * t2 + 4, b2 = -3 * t3 + 3 * t2 + 3 * t + 1, b3 = t3;
				out.vx.push_back((float)((b0 * x0 + b1 * x1 + b2 * x2 + b3 * x3) / 6.0));
				out.vy.push_back((float)((b0 * y0 + b1 * y1 + b2 * y2 + b3 * y3) / 6.0));
			}
		}
		out.loopLen.push_back((int32_t)(out.vx.size() - first));
		k += m;
	}
	// classify loops: the first loop met in the raster scan is an outer boundary; same winding = outer, opposite = hole
	int nl = (int)out.loopLen.size();
	std::vector<double> area(nl);
	std::vector<size_t> off(nl);
	size_t o = 0;
	for (int j = 0; j < nl; j++) {
		off[j] = o;
		int m = out.loopLen[j];
		double s = 0;
		for (int i = 0; i < m; i++) {
			size_t a = o + i, b = i == m - 1 ? o : a + 1;
			s += (double)out.vx[a] * out.vy[b] - (double)out.vx[b] * out.vy[a];
		}
		area[j] = s * 0.5;
		o += m;
	}
	double outerSign = area[0] >= 0 ? 1 : -1;
	std::vector<int> parent(nl, -1);
	for (int j = 0; j < nl; j++) {
		if (area[j] * outerSign >= 0) continue;
		// a hole belongs to the smallest outer loop that contains its first point
		double hx = out.vx[off[j]], hy = out.vy[off[j]], best = 1e300;
		for (int q = 0; q < nl; q++) {
			if (area[q] * outerSign < 0) continue;
			double aq = std::fabs(area[q]);
			if (aq >= best) continue;
			bool in = false;
			int m = out.loopLen[q];
			for (int i = 0, p = m - 1; i < m; p = i++) {
				double yi = out.vy[off[q] + i], yp = out.vy[off[q] + p], xi = out.vx[off[q] + i], xp = out.vx[off[q] + p];
				if ((yi > hy) != (yp > hy) && hx < (xp - xi) * (hy - yi) / (yp - yi) + xi) in = !in;
			}
			if (in) { best = aq; parent[j] = q; }
		}
	}
	using Pt = std::array<float, 2>;
	std::vector<std::vector<Pt>> poly;
	std::vector<int> ringLoop;
	for (int q = 0; q < nl; q++) {
		if (area[q] * outerSign < 0) continue;
		poly.clear(); ringLoop.clear();
		poly.emplace_back(); ringLoop.push_back(q);
		for (int i = 0; i < out.loopLen[q]; i++) poly.back().push_back({ out.vx[off[q] + i], out.vy[off[q] + i] });
		for (int j = 0; j < nl; j++) {
			if (parent[j] != q) continue;
			poly.emplace_back(); ringLoop.push_back(j);
			for (int i = 0; i < out.loopLen[j]; i++) poly.back().push_back({ out.vx[off[j] + i], out.vy[off[j] + i] });
		}
		std::vector<uint32_t> idx = mapbox::earcut<uint32_t>(poly);
		// earcut numbers the vertices ring after ring: map back to the shared vertex arrays
		std::vector<int32_t> base(poly.size());
		uint32_t acc = 0;
		std::vector<uint32_t> ringStart(poly.size());
		for (size_t r = 0; r < poly.size(); r++) { ringStart[r] = acc; acc += (uint32_t)poly[r].size(); }
		for (uint32_t v : idx) {
			size_t r = poly.size() - 1;
			while (ringStart[r] > v) r--;
			out.tri.push_back((int32_t)(off[ringLoop[r]] + (v - ringStart[r])));
		}
	}
}

} // namespace munch
