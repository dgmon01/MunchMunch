#pragma once
// Smoothed lines and fills as one ready-made triangle mesh.
// Godot's own smoothed polyline costs about 0.36 ms per 2,500 points on a desktop PC (canvas_item_add_polyline with
// antialiasing), and a land is drawn with six of them, so a frame where several big lands change in late Chaos took
// over 10 ms. This builds the same layers (thick lines with a one-pixel soft edge, and fills) in C++ into a single
// vertex, colour and index list, drawn with one canvas_item_add_triangle_array. Buffers are reused between calls.

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/rid.hpp>

#include <vector>

namespace godot {

class MunchMesh : public RefCounted {
	GDCLASS(MunchMesh, RefCounted)

	std::vector<float> vx, vy, cr, cg, cb, ca;
	std::vector<int32_t> ix;
	std::vector<float> nx, ny;   // per point: miter direction times its length factor

	void stroke(const Vector2 *p, int n, bool closed, float w, const Color &c);
	void disc(float x, float y, float r, const Color &c);
	void make(const PackedVector2Array &pts, const PackedInt32Array &lens, bool closed, const PackedInt32Array &fill_idx,
			const PackedFloat32Array &ops);
	PackedVector2Array out_v;
	PackedColorArray out_c;
	PackedInt32Array out_i;

protected:
	static void _bind_methods();

public:
	// pts: all loops back to back (lens = their lengths); closed: each loop wraps round. fill_idx: triangles over pts.
	// ops: groups of 8 floats [kind, width, r, g, b, a, p, q]: kind 0 = smoothed line of that width (pixels) along loop
	// p (-1 = every loop); kind 1 = the fill (fill_idx); kind 2 = a disc of that diameter at (p, q). Layers come out in
	// order. Returns {v, c, i} for canvas_item_add_triangle_array.
	Dictionary build(const PackedVector2Array &pts, const PackedInt32Array &lens, bool closed, const PackedInt32Array &fill_idx,
			const PackedFloat32Array &ops);
	void draw(const RID &ci, const PackedVector2Array &pts, const PackedInt32Array &lens, bool closed, const PackedInt32Array &fill_idx,
			const PackedFloat32Array &ops);
};

} // namespace godot
