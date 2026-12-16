#pragma once
// MunchSim: the Godot face of SimCore (all game rules in C++). GDScript keeps drawing, touch, menus, sound and saving.

#include "sim_core.h"
#include "outline.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>

namespace godot {

class MunchSim : public RefCounted {
	GDCLASS(MunchSim, RefCounted)

	munch::SimCore core;
	munch::Outliner outliner;
	munch::Shape shape;
	Dictionary shape_dict(bool ok, int64_t usec);

protected:
	static void _bind_methods();

public:
	void reset(const Variant &seed, const Dictionary &opts);
	void step();
	void step_n(int64_t n);
	bool set_steer(int64_t id, double a);
	void set_dt(double dt) { core.setDt(dt); }
	double get_dt() const { return core.DT; }

	// run state
	int64_t get_tick() const { return core.tick; }
	bool is_over() const { return core.over; }
	int64_t get_over_cause() const { return core.overCause; }
	bool is_hold() const { return core.hold; }
	double get_peak() const { return core.peak; }
	int64_t score() const { return core.score(); }
	int64_t score_of(int64_t id) const { return core.scoreOf((int)id); }
	double seconds() const { return core.seconds(); }
	double percent() const { return core.percent(); }
	int64_t get_combo() const { return core.combo; }
	double combo_left() const { return core.comboLeft(); }
	int64_t get_captures() const { return core.captures; }
	int64_t arena_cells() const { return core.ARENA_CELLS; }

	// players (for drawing)
	bool p_alive(int64_t id) const { return core.players[id].alive; }
	double p_x(int64_t id) const { return core.players[id].x; }
	double p_y(int64_t id) const { return core.players[id].y; }
	double p_ang(int64_t id) const { return core.players[id].ang; }
	double p_speed(int64_t id) const { return core.players[id].speed; }
	int64_t p_land(int64_t id) const { return core.players[id].land; }
	int64_t p_look(int64_t id) const { return core.players[id].look; }
	int64_t p_trail_len(int64_t id) const { return core.players[id].trailLen; }
	int64_t p_rev(int64_t id) const { return core.players[id].rev; }
	int64_t p_death_tick(int64_t id) const { return core.players[id].deathTick; }
	PackedVector2Array p_trail_points(int64_t id) const;
	int64_t p_pts_n(int64_t id) const { return core.players[id].ptsN; }
	int64_t p_cap_tick(int64_t id) const { return core.players[id].capTick; }
	Rect2i p_land_box(int64_t id) const { const munch::Player &p = core.players[id]; return Rect2i(p.lx0, p.ly0, p.lx1 - p.lx0 + 1, p.ly1 - p.ly0 + 1); }
	int64_t owner_at(int64_t x, int64_t y) const { return (x < 0 || y < 0 || x >= munch::N || y >= munch::N) ? -1 : core.owner[y * munch::N + x]; }

	// smooth outlines, flattened and triangulated: {v: PackedVector2Array, i: PackedInt32Array (triangles), l: PackedInt32Array (points per loop), us: build time}
	Dictionary land_shape(int64_t id);
	Dictionary claim_shape(int64_t id);

	// rasters and changes (for drawing)
	PackedByteArray owner_bytes() const;
	PackedByteArray owner_region(int64_t x0, int64_t y0, int64_t x1, int64_t y1) const;
	Rect2i take_changes();
	PackedFloat32Array take_events();

	// test helpers
	void set_rect(int64_t id, int64_t x0, int64_t y0, int64_t x1, int64_t y1) { core.setRect((int)id, (int)x0, (int)y0, (int)x1, (int)y1); }
	void set_disc(int64_t id, int64_t cx, int64_t cy, int64_t r) { core.setDisc((int)id, (int)cx, (int)cy, (int)r); }
	void place(int64_t id, double x, double y, double ang, bool ai) { core.place((int)id, x, y, ang, ai); }
	void set_ai(int64_t id, bool ai) { core.players[id].ai = ai; }
	String trace_line() const { return String(core.traceLine().c_str()); }
	String world_hash() const;


	// ---------- test accessors: thin read/write and pass-through bindings, no game logic ----------
	// Player and run-state fields by their JS names (p_get returns null and prints an error for an unknown name).
	Variant p_get(int64_t id, const String &name) const;
	bool p_set(int64_t id, const String &name, const Variant &v);
	Variant s_get(const String &name) const;
	bool s_set(const String &name, const Variant &v);
	Variant tier_get(int64_t k, const String &name) const;
	Dictionary constants() const;
	// rasters and per-player arrays
	PackedByteArray trail_bytes() const;
	PackedByteArray arena_bytes() const;
	int64_t trail_at(int64_t c) const { return core.trail[c]; }
	int64_t arena_at(int64_t c) const { return core.arena[c]; }
	int64_t tidx_at(int64_t c) const { return core.tidx[c]; }
	void owner_set(int64_t c, int64_t v) { core.owner[c] = (uint8_t)v; }
	PackedInt32Array p_tc(int64_t id) const;           // the trail cells in order (first trailLen of the buffer)
	PackedFloat32Array p_ptx(int64_t id) const;        // the trail polyline x / y (first ptsN)
	PackedFloat32Array p_pty(int64_t id) const;
	PackedFloat64Array snapshot() const;               // per player 1..MAXP: alive x y speed spawnTick trailLen land (7 numbers each)
	// pass-throughs to the JS Sim functions of the same name
	void advance(int64_t id) { core.advance(core.players[id]); }
	int64_t find_spawn(bool bias, double wall_margin, double human_d) { return core.findSpawn(bias, wall_margin, human_d); }
	void spawn_at(int64_t id, int64_t cx, int64_t cy, double ang) { core.spawnAt(core.players[id], (int)cx, (int)cy, ang); }
	int64_t capture(int64_t id, double ex, double ey) { return core.capture(core.players[id], ex, ey); }
	void kill(int64_t id, int64_t cause, int64_t killer) { core.kill(core.players[id], (int)cause, (int)killer); }
	void decay() { core.decay(); }
	void find_home(int64_t id) { core.findHome(core.players[id]); }
	bool find_target(int64_t id) { return core.findTarget(core.players[id]); }
	double plan(int64_t id, double tx, double ty) { return core.plan(core.players[id], tx, ty); }
	int64_t sim_plan(int64_t id, double rate, int64_t n1, double tx, double ty) { return core.simPlan(core.players[id], rate, (int)n1, tx, ty); }
	double rnd() { return core.rnd(); }
	int64_t rint(int64_t a, int64_t b) { return core.rint((int)a, (int)b); }
	double sdf(double x, double y) const { return munch::SimCore::sdf(x, y); }
	double wrap(double a) const { return munch::SimCore::wrap(a); }
	int64_t respawn_delay() const { return core.respawnDelay(); }
	// whole-state checks ported from the test suite's common.js (read-only; they return "" when everything is fine)
	String check_invariants(const String &tag) const;
	String check_cheap() const;
	String state_hash() const;                          // FNV over the rasters and the exact bits of every player (same idea as common.js stateHash)

	// benchmark
	Dictionary timing() const;
	void clear_timing() { core.timing.clear(); }
	Dictionary run_info() const;
	int64_t p_kills(int64_t id) const { return id >= 1 && id <= munch::MAXP ? core.players[id].kills : 0; }
	int64_t p_spawn_tick(int64_t id) const { return id >= 1 && id <= munch::MAXP ? core.players[id].spawnTick : 0; }
};

} // namespace godot
