#include "munch_sim.h"

#include <chrono>

using namespace godot;

void MunchSim::_bind_methods() {
	ClassDB::bind_method(D_METHOD("reset", "seed", "opts"), &MunchSim::reset, DEFVAL(Variant()), DEFVAL(Dictionary()));
	ClassDB::bind_method(D_METHOD("step"), &MunchSim::step);
	ClassDB::bind_method(D_METHOD("step_n", "n"), &MunchSim::step_n);
	ClassDB::bind_method(D_METHOD("set_steer", "id", "a"), &MunchSim::set_steer);
	ClassDB::bind_method(D_METHOD("set_dt", "dt"), &MunchSim::set_dt);
	ClassDB::bind_method(D_METHOD("get_dt"), &MunchSim::get_dt);
	ClassDB::bind_method(D_METHOD("get_tick"), &MunchSim::get_tick);
	ClassDB::bind_method(D_METHOD("is_over"), &MunchSim::is_over);
	ClassDB::bind_method(D_METHOD("get_over_cause"), &MunchSim::get_over_cause);
	ClassDB::bind_method(D_METHOD("is_hold"), &MunchSim::is_hold);
	ClassDB::bind_method(D_METHOD("get_peak"), &MunchSim::get_peak);
	ClassDB::bind_method(D_METHOD("score"), &MunchSim::score);
	ClassDB::bind_method(D_METHOD("score_of", "id"), &MunchSim::score_of);
	ClassDB::bind_method(D_METHOD("seconds"), &MunchSim::seconds);
	ClassDB::bind_method(D_METHOD("percent"), &MunchSim::percent);
	ClassDB::bind_method(D_METHOD("get_combo"), &MunchSim::get_combo);
	ClassDB::bind_method(D_METHOD("combo_left"), &MunchSim::combo_left);
	ClassDB::bind_method(D_METHOD("get_captures"), &MunchSim::get_captures);
	ClassDB::bind_method(D_METHOD("arena_cells"), &MunchSim::arena_cells);
	ClassDB::bind_method(D_METHOD("p_alive", "id"), &MunchSim::p_alive);
	ClassDB::bind_method(D_METHOD("p_x", "id"), &MunchSim::p_x);
	ClassDB::bind_method(D_METHOD("p_y", "id"), &MunchSim::p_y);
	ClassDB::bind_method(D_METHOD("p_ang", "id"), &MunchSim::p_ang);
	ClassDB::bind_method(D_METHOD("p_speed", "id"), &MunchSim::p_speed);
	ClassDB::bind_method(D_METHOD("p_land", "id"), &MunchSim::p_land);
	ClassDB::bind_method(D_METHOD("p_look", "id"), &MunchSim::p_look);
	ClassDB::bind_method(D_METHOD("p_trail_len", "id"), &MunchSim::p_trail_len);
	ClassDB::bind_method(D_METHOD("p_rev", "id"), &MunchSim::p_rev);
	ClassDB::bind_method(D_METHOD("p_death_tick", "id"), &MunchSim::p_death_tick);
	ClassDB::bind_method(D_METHOD("p_trail_points", "id"), &MunchSim::p_trail_points);
	ClassDB::bind_method(D_METHOD("p_pts_n", "id"), &MunchSim::p_pts_n);
	ClassDB::bind_method(D_METHOD("p_cap_tick", "id"), &MunchSim::p_cap_tick);
	ClassDB::bind_method(D_METHOD("p_land_box", "id"), &MunchSim::p_land_box);
	ClassDB::bind_method(D_METHOD("owner_at", "x", "y"), &MunchSim::owner_at);
	ClassDB::bind_method(D_METHOD("land_shape", "id"), &MunchSim::land_shape);
	ClassDB::bind_method(D_METHOD("claim_shape", "id"), &MunchSim::claim_shape);
	ClassDB::bind_method(D_METHOD("owner_bytes"), &MunchSim::owner_bytes);
	ClassDB::bind_method(D_METHOD("owner_region", "x0", "y0", "x1", "y1"), &MunchSim::owner_region);
	ClassDB::bind_method(D_METHOD("take_changes"), &MunchSim::take_changes);
	ClassDB::bind_method(D_METHOD("take_events"), &MunchSim::take_events);
	ClassDB::bind_method(D_METHOD("set_rect", "id", "x0", "y0", "x1", "y1"), &MunchSim::set_rect);
	ClassDB::bind_method(D_METHOD("set_disc", "id", "cx", "cy", "r"), &MunchSim::set_disc);
	ClassDB::bind_method(D_METHOD("place", "id", "x", "y", "ang", "ai"), &MunchSim::place);
	ClassDB::bind_method(D_METHOD("set_ai", "id", "ai"), &MunchSim::set_ai);
	ClassDB::bind_method(D_METHOD("trace_line"), &MunchSim::trace_line);
	ClassDB::bind_method(D_METHOD("world_hash"), &MunchSim::world_hash);
	ClassDB::bind_method(D_METHOD("timing"), &MunchSim::timing);
	ClassDB::bind_method(D_METHOD("clear_timing"), &MunchSim::clear_timing);
	// game screen
	ClassDB::bind_method(D_METHOD("run_info"), &MunchSim::run_info);
	ClassDB::bind_method(D_METHOD("p_kills", "id"), &MunchSim::p_kills);
	ClassDB::bind_method(D_METHOD("p_spawn_tick", "id"), &MunchSim::p_spawn_tick);
	ClassDB::bind_method(D_METHOD("p_get", "id","name"), &MunchSim::p_get);
	ClassDB::bind_method(D_METHOD("p_set", "id","name","v"), &MunchSim::p_set);
	ClassDB::bind_method(D_METHOD("s_get", "name"), &MunchSim::s_get);
	ClassDB::bind_method(D_METHOD("s_set", "name","v"), &MunchSim::s_set);
	ClassDB::bind_method(D_METHOD("tier_get", "k","name"), &MunchSim::tier_get);
	ClassDB::bind_method(D_METHOD("constants"), &MunchSim::constants);
	ClassDB::bind_method(D_METHOD("trail_bytes"), &MunchSim::trail_bytes);
	ClassDB::bind_method(D_METHOD("arena_bytes"), &MunchSim::arena_bytes);
	ClassDB::bind_method(D_METHOD("trail_at", "c"), &MunchSim::trail_at);
	ClassDB::bind_method(D_METHOD("arena_at", "c"), &MunchSim::arena_at);
	ClassDB::bind_method(D_METHOD("tidx_at", "c"), &MunchSim::tidx_at);
	ClassDB::bind_method(D_METHOD("owner_set", "c","v"), &MunchSim::owner_set);
	ClassDB::bind_method(D_METHOD("p_tc", "id"), &MunchSim::p_tc);
	ClassDB::bind_method(D_METHOD("p_ptx", "id"), &MunchSim::p_ptx);
	ClassDB::bind_method(D_METHOD("p_pty", "id"), &MunchSim::p_pty);
	ClassDB::bind_method(D_METHOD("snapshot"), &MunchSim::snapshot);
	ClassDB::bind_method(D_METHOD("advance", "id"), &MunchSim::advance);
	ClassDB::bind_method(D_METHOD("find_spawn", "bias","wall_margin","human_d"), &MunchSim::find_spawn);
	ClassDB::bind_method(D_METHOD("spawn_at", "id","cx","cy","ang"), &MunchSim::spawn_at);
	ClassDB::bind_method(D_METHOD("capture", "id","ex","ey"), &MunchSim::capture);
	ClassDB::bind_method(D_METHOD("kill", "id","cause","killer"), &MunchSim::kill);
	ClassDB::bind_method(D_METHOD("decay"), &MunchSim::decay);
	ClassDB::bind_method(D_METHOD("find_home", "id"), &MunchSim::find_home);
	ClassDB::bind_method(D_METHOD("find_target", "id"), &MunchSim::find_target);
	ClassDB::bind_method(D_METHOD("plan", "id","tx","ty"), &MunchSim::plan);
	ClassDB::bind_method(D_METHOD("sim_plan", "id","rate","n1","tx","ty"), &MunchSim::sim_plan);
	ClassDB::bind_method(D_METHOD("rnd"), &MunchSim::rnd);
	ClassDB::bind_method(D_METHOD("rint", "a","b"), &MunchSim::rint);
	ClassDB::bind_method(D_METHOD("sdf", "x","y"), &MunchSim::sdf);
	ClassDB::bind_method(D_METHOD("wrap", "a"), &MunchSim::wrap);
	ClassDB::bind_method(D_METHOD("respawn_delay"), &MunchSim::respawn_delay);
	ClassDB::bind_method(D_METHOD("check_invariants", "tag"), &MunchSim::check_invariants);
	ClassDB::bind_method(D_METHOD("check_cheap"), &MunchSim::check_cheap);
	ClassDB::bind_method(D_METHOD("state_hash"), &MunchSim::state_hash);
}

// what the screen needs about the run that is not per player
Dictionary MunchSim::run_info() const {
	Dictionary d;
	d["over_by"] = core.overBy; d["over_by_look"] = core.overByLook; d["over_margin"] = core.overMargin;
	d["rev_look"] = core.revLook; d["rev_done"] = core.revDone; d["mode"] = core.mode;
	d["best_combo"] = core.bestCombo; d["human_caps"] = core.humanCaps; d["max_bots"] = core.maxBots;
	d["captures"] = core.captures; d["bot_spawns"] = core.botSpawns; d["respawn_rule"] = core.respawnRule;
	return d;

}

void MunchSim::reset(const Variant &seed, const Dictionary &opts) {
	munch::Options o;
	if (seed.get_type() == Variant::INT || seed.get_type() == Variant::FLOAT) { o.has_seed = true; o.seed = (uint32_t)(int64_t)seed; }
	if (opts.has("skill")) {
		Variant s = opts["skill"];
		if (s.get_type() == Variant::FLOAT || s.get_type() == Variant::INT) { o.has_skill = true; o.skill = (double)s; }
	}
	o.mode = (int)(int64_t)opts.get("mode", 0);
	o.revenge = (int)(int64_t)opts.get("revenge", 0);
	o.empty = (bool)opts.get("empty", false);
	o.hold = (bool)opts.get("hold", false);
	o.solo = (bool)opts.get("solo", false);
	o.respawn = (int)opts.get("respawn", 0);    // 0 = v5.2, 1 = v6 (flat 5 s, 2.5 s from the player)
	o.speed = (double)opts.get("speed", 1.0);    // 1 = v5.2; the game uses GAME_SPEED (1.12)
	core.reset(o);
}
void MunchSim::step() { core.step(); }
void MunchSim::step_n(int64_t n) { for (int64_t i = 0; i < n; i++) core.step(); }
bool MunchSim::set_steer(int64_t id, double a) { return core.setSteer((int)id, a); }

PackedVector2Array MunchSim::p_trail_points(int64_t id) const {
	PackedVector2Array out;
	const munch::Player &p = core.players[id];
	if (!p.alive || p.trailLen == 0) return out;
	out.resize(p.ptsN);
	Vector2 *w = out.ptrw();
	for (int k = 0; k < p.ptsN; k++) w[k] = Vector2(p.ptx[k], p.pty[k]);
	return out;
}
PackedByteArray MunchSim::owner_bytes() const {
	PackedByteArray out;
	out.resize(munch::CELLS);
	memcpy(out.ptrw(), core.owner.data(), munch::CELLS);
	return out;
}
PackedByteArray MunchSim::owner_region(int64_t x0, int64_t y0, int64_t x1, int64_t y1) const {
	PackedByteArray out;
	if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > munch::N - 1) x1 = munch::N - 1; if (y1 > munch::N - 1) y1 = munch::N - 1;
	if (x1 < x0 || y1 < y0) return out;
	int64_t w = x1 - x0 + 1, h = y1 - y0 + 1;
	out.resize(w * h);
	uint8_t *d = out.ptrw();
	for (int64_t y = 0; y < h; y++) memcpy(d + y * w, core.owner.data() + (y0 + y) * munch::N + x0, (size_t)w);
	return out;
}
Rect2i MunchSim::take_changes() {
	Rect2i r;
	if (core.chgX1 >= core.chgX0 && core.chgY1 >= core.chgY0) r = Rect2i(core.chgX0, core.chgY0, core.chgX1 - core.chgX0 + 1, core.chgY1 - core.chgY0 + 1);
	core.chgX0 = munch::N; core.chgY0 = munch::N; core.chgX1 = -1; core.chgY1 = -1;
	return r;
}
PackedFloat32Array MunchSim::take_events() {
	PackedFloat32Array out;
	out.resize(core.evN * 5);
	float *w = out.ptrw();
	for (int i = 0; i < core.evN; i++) {
		w[i * 5] = core.evType[i]; w[i * 5 + 1] = (float)core.evA[i]; w[i * 5 + 2] = (float)core.evB[i]; w[i * 5 + 3] = core.evX[i]; w[i * 5 + 4] = core.evY[i];
	}
	core.evN = 0;
	return out;
}
Dictionary MunchSim::timing() const {
	const munch::Timing &t = core.timing;
	Dictionary d;
	d["last_step_us"] = t.last_step / 1000.0; d["max_step_us"] = t.max_step / 1000.0;
	d["mean_step_us"] = t.steps > 0 ? t.total_step / 1000.0 / t.steps : 0.0; d["steps"] = t.steps;
	d["last_capture_us"] = t.last_capture / 1000.0; d["max_capture_us"] = t.max_capture / 1000.0;
	d["mean_capture_us"] = t.captures > 0 ? t.total_capture / 1000.0 / t.captures : 0.0; d["captures"] = t.captures;
	d["max_capture_box"] = t.max_capture_box;
	return d;
}

String MunchSim::world_hash() const {
	uint64_t h = 0;
	for (int i = 0; i < munch::CELLS; i++) { uint32_t v = core.owner[i] | (core.trail[i] << 5); if (v != 0) h = (h + (uint64_t)v * (uint64_t)(i + 1)) % 4294967296ull; }
	char hb[16]; snprintf(hb, sizeof hb, "%08llx", (unsigned long long)h);
	return String(hb);
}

Dictionary MunchSim::shape_dict(bool ok, int64_t usec) {
	Dictionary d;
	if (!ok) return d;
	PackedVector2Array v;
	v.resize((int64_t)shape.vx.size());
	Vector2 *w = v.ptrw();
	for (size_t i = 0; i < shape.vx.size(); i++) w[i] = Vector2(shape.vx[i], shape.vy[i]);
	PackedInt32Array t;
	t.resize((int64_t)shape.tri.size());
	int32_t *tw = t.ptrw();
	for (size_t i = 0; i < shape.tri.size(); i++) tw[i] = shape.tri[i];
	PackedInt32Array l;
	l.resize((int64_t)shape.loopLen.size());
	int32_t *lw = l.ptrw();
	for (size_t i = 0; i < shape.loopLen.size(); i++) lw[i] = shape.loopLen[i];
	d["v"] = v; d["i"] = t; d["l"] = l; d["us"] = usec;
	d["box"] = Rect2i(shape.x0, shape.y0, shape.x1 - shape.x0 + 1, shape.y1 - shape.y0 + 1);
	return d;
}
Dictionary MunchSim::land_shape(int64_t id) {
	if (id < 1 || id > munch::MAXP) return Dictionary();
	const munch::Player &p = core.players[id];
	if (p.land <= 0) return Dictionary();
	auto t0 = std::chrono::steady_clock::now();
	bool ok = outliner.build(core.owner.data(), core.claimTick.data(), (int)id, 0, 0, p.lx0, p.ly0, p.lx1, p.ly1, shape);
	int64_t us = std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now() - t0).count();
	return shape_dict(ok, us);
}
Dictionary MunchSim::claim_shape(int64_t id) {
	if (id < 1 || id > munch::MAXP) return Dictionary();
	const munch::Player &p = core.players[id];
	if (p.cx1 < p.cx0) return Dictionary();
	auto t0 = std::chrono::steady_clock::now();
	bool ok = outliner.build(core.owner.data(), core.claimTick.data(), (int)id, p.capTick, 1, p.cx0, p.cy0, p.cx1, p.cy1, shape);
	int64_t us = std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now() - t0).count();
	return shape_dict(ok, us);
}

// =====================================================================================================================
// Test accessors. Read/write by JS field name, raw arrays, pass-throughs, and the whole-state checks from the
// original test suite's common.js. None of this changes how the game plays.
// =====================================================================================================================
#include <cmath>
#include <cstring>
#include <string>
#include <unordered_map>
#include <godot_cpp/variant/utility_functions.hpp>

namespace {
using munch::Player;
using munch::SimCore;
#define PF(f) { #f, &Player::f }
const std::unordered_map<std::string, int Player::*> P_INT = {
	PF(id), PF(look), PF(trailLen), PF(ptsN), PF(land), PF(lx0), PF(ly0), PF(lx1), PF(ly1), PF(tx0), PF(ty0), PF(tx1), PF(ty1),
	PF(kills), PF(tier), PF(rev), PF(claimed), PF(bonus), PF(combo), PF(lastCap), PF(mode), PF(modeUntil), PF(turnDir), PF(huntUntil),
	PF(react), PF(homeAt), PF(tgAt), PF(wanderAt), PF(turnBias), PF(respawnTick), PF(deathTick), PF(deathCause), PF(spawnTick),
	PF(capTick), PF(cx0), PF(cy0), PF(cx1), PF(cy1) };
const std::unordered_map<std::string, double Player::*> P_DBL = {
	PF(x), PF(y), PF(nx), PF(ny), PF(ang), PF(want), PF(speed), PF(pAng), PF(legLeft), PF(outAng), PF(sideAng), PF(homeDist),
	PF(hx), PF(hy), PF(tgx), PF(tgy), PF(wx), PF(wy) };
const std::unordered_map<std::string, bool Player::*> P_BOOL = {
	PF(isHuman), PF(ai), PF(alive), PF(active), PF(steer), PF(willHunt), PF(spare), PF(blocked), PF(fresh) };
#undef PF
#define SF(f) { #f, &SimCore::f }
const std::unordered_map<std::string, int SimCore::*> S_INT = {
	SF(tick), SF(overTick), SF(overCause), SF(evN), SF(resets), SF(botSpawns), SF(decays), SF(decayCells), SF(maxBots), SF(spawnFails),
	SF(trappedMoves), SF(captures), SF(plans), SF(replans), SF(blindReturns), SF(mode), SF(botMul), SF(revLook), SF(combo), SF(bestCombo),
	SF(lastCapTick), SF(humanCaps), SF(overBy), SF(overByLook), SF(t0), SF(respawnRule), SF(revC), SF(ARENA_CELLS) };
const std::unordered_map<std::string, double SimCore::*> S_DBL = {
	SF(peak), SF(spd), SF(skill), SF(kResp), SF(kHunt), SF(kTime), SF(ease), SF(overMargin), SF(holdX), SF(holdY), SF(DT), SF(planX), SF(planY) };
const std::unordered_map<std::string, bool SimCore::*> S_BOOL = {
	SF(over), SF(revDone), SF(hold), SF(director_on) };
#undef SF
std::string key_of(const String &n) { return std::string(n.utf8().get_data()); }
}

Variant MunchSim::p_get(int64_t id, const String &name) const {
	if (id < 0 || id > munch::MAXP) return Variant();
	const Player &p = core.players[id];
	std::string k = key_of(name);
	auto a = P_INT.find(k); if (a != P_INT.end()) return (int64_t)(p.*(a->second));
	auto b = P_DBL.find(k); if (b != P_DBL.end()) return p.*(b->second);
	auto c = P_BOOL.find(k); if (c != P_BOOL.end()) return p.*(c->second);
	UtilityFunctions::push_error("p_get: unknown player field ", name);
	return Variant();
}
bool MunchSim::p_set(int64_t id, const String &name, const Variant &v) {
	if (id < 0 || id > munch::MAXP) return false;
	Player &p = core.players[id];
	std::string k = key_of(name);
	auto a = P_INT.find(k); if (a != P_INT.end()) { p.*(a->second) = (int)(int64_t)v; return true; }
	auto b = P_DBL.find(k); if (b != P_DBL.end()) { p.*(b->second) = (double)v; return true; }
	auto c = P_BOOL.find(k); if (c != P_BOOL.end()) { p.*(c->second) = (bool)v; return true; }
	UtilityFunctions::push_error("p_set: unknown player field ", name);
	return false;
}
Variant MunchSim::s_get(const String &name) const {
	std::string k = key_of(name);
	auto a = S_INT.find(k); if (a != S_INT.end()) return (int64_t)(core.*(a->second));
	auto b = S_DBL.find(k); if (b != S_DBL.end()) return core.*(b->second);
	auto c = S_BOOL.find(k); if (c != S_BOOL.end()) return core.*(c->second);
	if (k == "seed") return (int64_t)core.seed;
	if (k == "director") return core.director_on;
	if (k == "botDeaths") { PackedInt32Array r; r.resize(8); for (int i = 0; i < 8; i++) r.set(i, core.botDeaths[i]); return r; }
	if (k == "tierSpawns") { PackedInt32Array r; r.resize(3); for (int i = 0; i < 3; i++) r.set(i, core.tierSpawns[i]); return r; }
	UtilityFunctions::push_error("s_get: unknown run-state field ", name);
	return Variant();
}
bool MunchSim::s_set(const String &name, const Variant &v) {
	std::string k = key_of(name);
	auto a = S_INT.find(k); if (a != S_INT.end()) { core.*(a->second) = (int)(int64_t)v; return true; }
	auto b = S_DBL.find(k); if (b != S_DBL.end()) { core.*(b->second) = (double)v; return true; }
	auto c = S_BOOL.find(k); if (c != S_BOOL.end()) { core.*(c->second) = (bool)v; return true; }
	if (k == "director") { core.director_on = (bool)v; return true; }
	UtilityFunctions::push_error("s_set: unknown run-state field ", name);
	return false;
}
Variant MunchSim::tier_get(int64_t k, const String &name) const {
	if (k < 0 || k > 2) return Variant();
	const munch::Tier &t = munch::TIERS[k];
	std::string n = key_of(name);
	if (n == "name") return String(t.name);
	if (n == "legMin") return (int64_t)t.legMin;
	if (n == "legMax") return (int64_t)t.legMax;
	if (n == "sideMin") return (int64_t)t.sideMin;
	if (n == "sideMax") return (int64_t)t.sideMax;
	if (n == "margin") return (int64_t)t.margin;
	if (n == "aggro") return t.aggro;
	if (n == "huntR") return (int64_t)t.huntR;
	if (n == "waste") return t.waste;
	if (n == "reactMax") return (int64_t)t.reactMax;
	if (n == "preferHuman") return t.preferHuman;
	if (n == "maxTrail") return (int64_t)t.maxTrail;
	return Variant();
}
Dictionary MunchSim::constants() const {
	using namespace munch;
	Dictionary d;
	d["N"] = N; d["CELLS"] = CELLS; d["MAXP"] = MAXP; d["U"] = U; d["BASE_SPEED"] = BASE_SPEED; d["TURN"] = TURN;
	d["R_CUT"] = R_CUT; d["R_SELF"] = R_SELF; d["HEAD_D"] = HEAD_D; d["WALL_PAD"] = WALL_PAD; d["SELF_SKIP"] = SELF_SKIP; d["SPAWN_R"] = SPAWN_R;
	d["CX"] = CX; d["CY"] = CY; d["HALF"] = HALF; d["RC"] = RC; d["THINK"] = THINK; d["PLAN_H"] = PLAN_H;
	d["CHAOS_SPEED"] = CHAOS_SPEED; d["HOLD_SPEED"] = HOLD_SPEED; d["COMBO_TICKS"] = COMBO_TICKS; d["LAND_PTS"] = LAND_PTS; d["KILL_PTS"] = KILL_PTS;
	d["COMBO_PTS"] = COMBO_PTS; d["REVENGE_BONUS"] = REVENGE_BONUS; d["FADE_TICKS"] = FADE_TICKS; d["WAVE_TICKS"] = WAVE_TICKS;
	d["GRACE_T"] = GRACE_T; d["GRACE_GAP"] = GRACE_GAP; d["HUNT_HUMAN_R"] = HUNT_HUMAN_R; d["ARENA_CELLS"] = core.ARENA_CELLS;
	return d;
}
PackedByteArray MunchSim::trail_bytes() const { PackedByteArray o; o.resize(munch::CELLS); memcpy(o.ptrw(), core.trail.data(), munch::CELLS); return o; }
PackedByteArray MunchSim::arena_bytes() const { PackedByteArray o; o.resize(munch::CELLS); memcpy(o.ptrw(), core.arena.data(), munch::CELLS); return o; }
PackedInt32Array MunchSim::p_tc(int64_t id) const {
	PackedInt32Array o; const Player &p = core.players[id]; o.resize(p.trailLen);
	for (int k = 0; k < p.trailLen; k++) o.set(k, p.tc[k]);
	return o;
}
PackedFloat32Array MunchSim::p_ptx(int64_t id) const { PackedFloat32Array o; const Player &p = core.players[id]; o.resize(p.ptsN); for (int k = 0; k < p.ptsN; k++) o.set(k, p.ptx[k]); return o; }
PackedFloat32Array MunchSim::p_pty(int64_t id) const { PackedFloat32Array o; const Player &p = core.players[id]; o.resize(p.ptsN); for (int k = 0; k < p.ptsN; k++) o.set(k, p.pty[k]); return o; }
PackedFloat64Array MunchSim::snapshot() const {
	PackedFloat64Array o; o.resize(munch::MAXP * 7);
	for (int i = 1; i <= munch::MAXP; i++) {
		const Player &p = core.players[i]; int b = (i - 1) * 7;
		o.set(b, p.alive ? 1 : 0); o.set(b + 1, p.x); o.set(b + 2, p.y); o.set(b + 3, p.speed); o.set(b + 4, p.spawnTick); o.set(b + 5, p.trailLen); o.set(b + 6, p.land);
	}
	return o;
}

// ---- common.js checkInvariants / checkCheap / stateHash ----
String MunchSim::check_invariants(const String &tag) const {
	using namespace munch;
	const SimCore &S = core;
	auto fail = [&](const std::string &m) { return String("INVARIANT ") + tag + " tick " + String::num_int64(S.tick) + " seed " + String::num_int64(S.seed) + ": " + String(m.c_str()); };
	int cnt[32] = {}, tcnt[32] = {};
	for (int c = 0; c < CELLS; c++) {
		int o = S.owner[c], t = S.trail[c];
		if (o == 0 && t == 0) continue;
		if (o > MAXP || t > MAXP) return fail("bad id in raster");
		if (S.arena[c] == 0) return fail("land or trail outside the arena at cell " + std::to_string(c));
		cnt[o]++; tcnt[t]++;
		if (o != 0) { const Player &p = S.players[o]; int x = c % N, y = c / N; if (x < p.lx0 || x > p.lx1 || y < p.ly0 || y > p.ly1) return fail("land outside its box for " + std::to_string(o)); }
	}
	int aliveBots = 0;
	for (int i = 1; i <= MAXP; i++) {
		const Player &p = S.players[i]; std::string id = std::to_string(i);
		if (p.land != cnt[i]) return fail("land count drift for " + id + ": " + std::to_string(p.land) + " vs raster " + std::to_string(cnt[i]));
		if (p.trailLen != tcnt[i]) return fail("trail count for " + id + ": " + std::to_string(p.trailLen) + " vs raster " + std::to_string(tcnt[i]));
		if (p.kills < 0) return fail("kills " + std::to_string(p.kills));
		if (!p.alive) {
			if (p.land != 0) return fail("dead player " + id + " owns land");
			if (p.trailLen != 0 || p.ptsN != 0) return fail("dead player " + id + " has trail");
			continue;
		}
		if (i > 1) aliveBots++;
		if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.ang) || !std::isfinite(p.want)) return fail("NaN in player " + id);
		if (!(p.ang >= -PI - 1e-9 && p.ang <= PI + 1e-9)) return fail("heading out of range " + std::to_string(p.ang));
		if (!(SimCore::sdf(p.x, p.y) <= -WALL_PAD + 1e-9)) return fail("alive head " + id + " outside the arena, sdf " + std::to_string(SimCore::sdf(p.x, p.y)));
		if (!(p.speed > 0 && p.speed < (S.mode == 1 ? 40 * CHAOS_SPEED : 40))) return fail("speed " + id + " " + std::to_string(p.speed));
		if (p.land <= 0) return fail("alive player " + id + " with no land");
		int head = ((int)std::floor(p.y) * N) + (int)std::floor(p.x);
		if (p.trailLen == 0) {
			if (S.owner[head] != i) return fail("player " + id + " has no trail but is not on own land");
			if (p.ptsN != 0) return fail("polyline without trail for " + id);
		} else {
			if (S.trail[head] != i) return fail("player " + id + " head is not on its own trail");
			if (p.ptsN < 1) return fail("trail without polyline for " + id);
			for (int k = 0; k < p.ptsN; k++) if (!std::isfinite(p.ptx[k]) || !std::isfinite(p.pty[k])) return fail("NaN polyline point");
			for (int k = 0; k < p.trailLen; k++) {
				int c = p.tc[k], x = c % N, y = c / N;
				if (S.trail[c] != i) return fail("trail list cell not marked for " + id);
				if (S.tidx[c] != k) return fail("trail index wrong for " + id);
				if (S.owner[c] == i) return fail("trail cell on own land for " + id);
				if (x < p.tx0 || x > p.tx1 || y < p.ty0 || y > p.ty1) return fail("trail outside its box " + id);
				if (k > 0) {
					bool adj = false;
					for (int b = k - 1; b >= 0 && b >= k - 8 && !adj; b--) { int q = p.tc[b]; if (std::abs((q % N) - x) + std::abs((q / N) - y) == 1) adj = true; }
					if (!adj) return fail("trail not contiguous for " + id + " at " + std::to_string(k));
				}
			}
		}
	}
	if (S.players[1].active && S.over != !S.players[1].alive) return fail("over flag vs human alive");
	double pct = S.percent(), sc = S.score(), sec = S.seconds();
	if (!(pct >= 0 && pct <= 100)) return fail("percent " + std::to_string(pct));
	if (!(S.peak >= 0 && S.peak <= 100)) return fail("peak " + std::to_string(S.peak));
	if (!std::isfinite(sc) || sc < 0) return fail("score " + std::to_string(sc));
	if (!std::isfinite(sec) || sec < 0) return fail("seconds " + std::to_string(sec));
	if (aliveBots > (S.mode == 1 ? 22 : 11)) return fail("too many bots " + std::to_string(aliveBots));
	if (S.mode != 1) for (int i = 13; i <= MAXP; i++) if (S.players[i].alive || S.players[i].active) return fail("slot " + std::to_string(i) + " used in Normal mode");
	if (S.combo < 0 || S.bestCombo < S.combo) return fail("combo state");
	for (int i = 1; i <= MAXP; i++) {
		const Player &q = S.players[i]; int v = S.scoreOf(i);
		if (q.bonus < 0 || q.combo < 0 || q.claimed < 0 || q.claimed < q.land) return fail("bonus / combo / land claimed of player " + std::to_string(i));
		if (v < 0) return fail("score of player " + std::to_string(i) + ": " + std::to_string(v));
	}
	if (S.score() != S.scoreOf(1)) return fail("score() is the player's scoreOf");
	return String();
}
String MunchSim::check_cheap() const {
	using namespace munch;
	const SimCore &S = core;
	auto fail = [&](const std::string &m) { return String("INVARIANT cheap: ") + String(m.c_str()) + " tick " + String::num_int64(S.tick) + " seed " + String::num_int64(S.seed); };
	for (int i = 1; i <= MAXP; i++) {
		const Player &p = S.players[i];
		if (!p.alive) { if (p.land != 0 || p.trailLen != 0) return fail("dead player state " + std::to_string(i)); continue; }
		if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.ang) || !(p.land > 0) || !(SimCore::sdf(p.x, p.y) <= -WALL_PAD + 1e-9))
			return fail("player " + std::to_string(i) + " x " + std::to_string(p.x) + " y " + std::to_string(p.y) + " a " + std::to_string(p.ang) + " land " + std::to_string(p.land));
		int head = ((int)std::floor(p.y) * N) + (int)std::floor(p.x);
		if (p.trailLen == 0 ? S.owner[head] != i : S.trail[head] != i) return fail("head/trail mismatch for " + std::to_string(i));
	}
	if (!std::isfinite((double)S.score()) || !(S.percent() >= 0 && S.percent() <= 100)) return fail("score/percent");
	return String();
}
String MunchSim::state_hash() const {
	using namespace munch;
	uint32_t h = 2166136261u;
	auto mix = [&](uint32_t v) { h ^= v; h *= 16777619u; };
	auto mixF = [&](double v) { uint64_t u; memcpy(&u, &v, 8); mix((uint32_t)(u & 0xffffffffu)); mix((uint32_t)(u >> 32)); };
	for (int c = 0; c < CELLS; c++) { int o = core.owner[c], t = core.trail[c]; if (o != 0 || t != 0) { mix(c); mix(o); mix(t + 31); } }
	for (int i = 1; i <= MAXP; i++) {
		const Player &p = core.players[i];
		mix(p.alive ? 1 : 0); mixF(p.x); mixF(p.y); mixF(p.ang); mix(p.land); mix(p.trailLen); mix(p.kills);
	}
	mix(core.tick);
	char b[16]; snprintf(b, sizeof b, "%08x", h);
	return String(b);
}
