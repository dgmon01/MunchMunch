#pragma once
// Smooth territory outlines (v5.2 "smooth territory outlines", index.html traceLoop / traceMask / emitLoops).
// The boundary of a set of cells is followed crack by crack (inside kept on the right); the crack midpoints form a
// closed loop that is smoothed ([1 2 1]/4, Float32 like v5.2), thinned, and read as quadratic curves through the
// midpoints of consecutive points. v5.2 hands those curves to the canvas; here they are flattened into polylines
// and triangulated (earcut, with holes) so the GPU can fill them. Buffers are reused between builds.

#include <cstdint>
#include <vector>

namespace munch {

struct Shape {
	std::vector<float> vx, vy;          // flattened outline points, all loops one after the other (cell units)
	std::vector<int32_t> loopLen;       // points per loop
	std::vector<int32_t> tri;           // triangle indices into vx/vy
	int x0 = 0, y0 = 0, x1 = -1, y1 = -1;
	int loops() const { return (int)loopLen.size(); }
};

class Outliner {
public:
	Outliner();
	// mask(c) is 1 for cells of the set. Fills `out` with the outline of the cells inside the box (clamped to 1..N-2).
	// mode 0: land of player id (owner == id). mode 1: the latest claim of id (owner == id && claimTick == tick).
	bool build(const uint8_t *owner, const int32_t *claimTick, int id, int tick, int mode, int x0, int y0, int x1, int y1, Shape &out);
	int64_t tracePts = 0;

private:
	std::vector<uint8_t> mk;
	std::vector<int32_t> seen;
	int32_t epoch = 0;
	std::vector<float> bx, by, sx2, sy2;      // per-loop work (Float32Array in v5.2)
	std::vector<float> ex, ey;                // thinned points of all loops
	std::vector<int32_t> exLen;
	void traceLoop(int x, int y);
	void flattenAndTriangulate(Shape &out);
};

} // namespace munch
