// SimCore: C++ port of the v5.2 game logic. Read side by side with index.html lines 199-1184.
#include "sim_core.h"
#include "fdlibm.h"

#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>

namespace munch {

static inline int64_t now_ns() {
	return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
static inline int floori(double v) { return (int)std::floor(v); }
static inline int ceili(double v) { return (int)std::ceil(v); }
static inline int jsround(double v) { return (int)std::floor(v + 0.5); }   // Math.round
static inline uint32_t imul(uint32_t a, uint32_t b) { return a * b; }        // Math.imul, low 32 bits

SimCore::SimCore() {
	owner.assign(CELLS, 0); trail.assign(CELLS, 0); arena.assign(CELLS, 0); mark.assign(CELLS, 0);
	tidx.assign(CELLS, 0); claimTick.assign(CELLS, 0); fq.assign(FQ_SIZE, 0); hist.assign(640, 0);
	killFlag.assign(MAXP + 1, 0); hitMask.assign(MAXP + 1, 0); wallFlag.assign(MAXP + 1, 0);
	evType.assign(EV_MAX, 0); evA.assign(EV_MAX, 0); evB.assign(EV_MAX, 0); evX.assign(EV_MAX, 0); evY.assign(EV_MAX, 0);
	for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) {
		if (sdf(x + 0.5, y + 0.5) < 0) { arena[y * N + x] = 1; ARENA_CELLS++; }
	}
	for (int i = 0; i <= MAXP; i++) {
		Player &p = players[i];
		p.id = i; p.look = i; p.isHuman = i == 1; p.ai = i > 1;
		p.tc.assign(8192, 0);           // JS starts at 1024 and doubles; capacity never changes results
		p.ptx.assign(2048, 0); p.pty.assign(2048, 0);
	}
}

// ---------- seedable PRNG (mulberry32) ----------
double SimCore::rnd() {
	rs = rs + 0x6D2B79F5u;
	uint32_t t = imul(rs ^ (rs >> 15), 1u | rs);
	t = (t + imul(t ^ (t >> 7), 61u | t)) ^ t;
	return (double)(t ^ (t >> 14)) / 4294967296.0;
}
int SimCore::rint(int a, int b) { return a + floori(rnd() * (b - a + 1)); }
double SimCore::wrap(double a) {
	if (!(a > -1e6 && a < 1e6)) return 0;
	while (a > PI) a -= TAU;
	while (a < -PI) a += TAU;
	return a;
}
double SimCore::sdf(double x, double y) {                // < 0 inside the arena
	double qx = (x < CX ? CX - x : x - CX) - (HALF - RC), qy = (y < CY ? CY - y : y - CY) - (HALF - RC);
	if (qx > 0 && qy > 0) return std::sqrt(qx * qx + qy * qy) - RC;
	return (qx > qy ? qx : qy) - RC;
}

void SimCore::pushEvent(int type, int a, int b, double x, double y) {
	if (evN >= EV_MAX) return;
	int i = evN++; evType[i] = (uint8_t)type; evA[i] = a; evB[i] = b; evX[i] = (float)x; evY[i] = (float)y;
}
void SimCore::touch(int x0, int y0, int x1, int y1) {
	if (x0 < chgX0) chgX0 = x0; if (y0 < chgY0) chgY0 = y0;
	if (x1 > chgX1) chgX1 = x1; if (y1 > chgY1) chgY1 = y1;
}
void SimCore::pushPt(Player &p, double x, double y) {
	if (p.ptsN >= (int)p.ptx.size()) { p.ptx.resize(p.ptx.size() * 2); p.pty.resize(p.pty.size() * 2); }
	p.ptx[p.ptsN] = (float)x; p.pty[p.ptsN] = (float)y; p.ptsN++;
}

void SimCore::resetPlayer(Player &p) {
	p.alive = false; p.active = false; p.x = 0; p.y = 0; p.nx = 0; p.ny = 0; p.ang = 0; p.want = 0; p.steer = false;
	p.speed = BASE_SPEED; p.trailLen = 0; p.ptsN = 0; p.pAng = 0; p.land = 0;
	p.lx0 = N; p.ly0 = N; p.lx1 = -1; p.ly1 = -1; p.tx0 = N; p.ty0 = N; p.tx1 = -1; p.ty1 = -1;
	p.kills = 0; p.tier = 0; p.rev = ++revC; p.claimed = 0; p.bonus = 0; p.combo = 0; p.lastCap = -100000;
	p.mode = M_HOME; p.modeUntil = 0; p.legLeft = 0; p.outAng = 0; p.sideAng = 0; p.turnDir = 1; p.huntUntil = 0; p.willHunt = false; p.spare = false;
	p.react = -1; p.homeDist = 0; p.hx = 0; p.hy = 0; p.homeAt = 0; p.tgx = 0; p.tgy = 0; p.tgAt = 0; p.wx = 0; p.wy = 0; p.wanderAt = 0;
	p.blocked = false; p.turnBias = 1;
	p.respawnTick = -1; p.deathTick = -100000; p.deathCause = 0; p.spawnTick = 0;
	p.capTick = -100000; p.cx0 = 0; p.cy0 = 0; p.cx1 = -1; p.cy1 = -1;
	p.ai = p.id > 1; p.fresh = false;
}

void SimCore::reset(const Options &o) {
	uint32_t s = o.has_seed ? o.seed : 1u;
	rs = s; seed = s;
	std::fill(owner.begin(), owner.end(), 0); std::fill(trail.begin(), trail.end(), 0); std::fill(tidx.begin(), tidx.end(), 0);
	std::fill(claimTick.begin(), claimTick.end(), -100000); std::fill(mark.begin(), mark.end(), 0); std::fill(killFlag.begin(), killFlag.end(), 0);
	tick = 0; over = false; overTick = 0; overCause = 0; peak = 0;
	evN = 0; resets++; chgX0 = 0; chgY0 = 0; chgX1 = N - 1; chgY1 = N - 1;
	std::memset(botDeaths, 0, sizeof(botDeaths)); std::memset(tierSpawns, 0, sizeof(tierSpawns));
	botSpawns = 0; decays = 0; decayCells = 0; maxBots = 0; spawnFails = 0; trappedMoves = 0; captures = 0;
	plans = 0; replans = 0; blindReturns = 0;
	double sk = o.has_skill && std::isfinite(o.skill) ? o.skill : 0.5;
	if (sk < 0) sk = 0; if (sk > 1) sk = 1;
	mode = o.mode == 1 ? 1 : 0; spd = (mode == 1 ? CHAOS_SPEED : 1) * (std::isfinite(o.speed) && o.speed > 0 ? o.speed : 1); botMul = mode == 1 ? 2 : 1;
	skill = sk; kResp = 1 + (0.5 - sk) * 0.6; kHunt = 0.5 + sk; kTime = 1 + (0.5 - sk) * 0.8;
	ease = sk >= 0.5 ? 0 : ((0.5 - sk) / 0.25 > 1 ? 1 : (0.5 - sk) / 0.25);
	respawnRule = o.respawn == RESPAWN_V6 ? RESPAWN_V6 : RESPAWN_V52;
	revLook = o.revenge > 1 && o.revenge <= MAXP ? o.revenge : 0; revDone = false;
	combo = 0; bestCombo = 0; lastCapTick = -100000; humanCaps = 0;
	overBy = 0; overByLook = 0; overMargin = -1; hold = false; t0 = 0;
	for (int i = 0; i <= MAXP; i++) { resetPlayer(players[i]); players[i].look = i; }
	director_on = !o.empty;
	if (o.empty) return;
	assignLooks(seed, revLook);
	Player &h = players[1];
	int pos = findSpawn(false, 40, 0);
	int hx = pos % N, hy = pos / N;
	spawnAt(h, hx, hy, fdlibm::atan2(CY - hy - 0.5, CX - hx - 0.5 + 0.001));
	h.speed = BASE_SPEED * spd;
	hold = o.hold; holdX = h.x; holdY = h.y;
	if (o.solo) { director_on = false; maxBots = 0; peak = (double)h.land / ARENA_CELLS * 100; return; }
	for (int i = 2; i <= 1 + 5 * botMul; i++) {
		players[i].active = true; players[i].respawnTick = 0;
		// the first rivals start at least 2.5 s of travel from the player
		trySpawnBot(players[i], i <= 1 + 3 * botMul ? 0 : 1, 2.5 * BASE_SPEED * spd);
	}
	maxBots = 5 * botMul;
	peak = (double)h.land / ARENA_CELLS * 100;
}

void SimCore::assignLooks(uint32_t seed_, int rev) {
	int n = mode == 1 ? MAXP : 12, i, j, t;
	uint32_t s = seed_ ^ 0x5bd1e995u;
	for (i = n; i > 2; i--) {
		s = imul(s, 1664525u) + 1013904223u;
		j = 2 + (int)((s >> 8) % (uint32_t)(i - 1));
		t = players[i].look; players[i].look = players[j].look; players[j].look = t;
	}
	if (rev > 1) {
		for (i = 2; i <= MAXP; i++) if (players[i].look == rev) break;
		if (i <= MAXP && i != 2) { t = players[2].look; players[2].look = rev; players[i].look = t; }
	}
}

// ---------- spawning ----------
bool SimCore::blockClean(int cx, int cy, bool tight) const {
	int r = SPAWN_R + (tight ? 0 : 2);
	for (int y = cy - r; y <= cy + r; y++) {
		int row = y * N;
		for (int x = cx - r; x <= cx + r; x++) if (owner[row + x] != 0 || trail[row + x] != 0) return false;
	}
	return true;
}
bool SimCore::headDistOK(double cx, double cy, double minD) const {
	for (int i = 1; i <= MAXP; i++) {
		const Player &q = players[i];
		if (!q.alive) continue;
		double ax = q.x - cx, ay = q.y - cy;
		if (ax * ax + ay * ay < minD * minD) return false;
	}
	return true;
}
int SimCore::areaScore(int cx, int cy) const {
	int n = 0;
	for (int y = cy - 24; y <= cy + 24; y += 2) {
		if (y < 0 || y >= N) continue;
		int row = y * N;
		for (int x = cx - 24; x <= cx + 24; x += 2) {
			if (x < 0 || x >= N) continue;
			if (arena[row + x] == 1 && owner[row + x] == 0 && trail[row + x] == 0) n++;
		}
	}
	return n;
}
bool SimCore::nearHumanLine(double cx, double cy) const {
	const Player &h = players[1];
	double d = 2 * BASE_SPEED * spd * 1.15, dx, dy;
	if (!h.alive || h.trailLen == 0) return false;
	for (int k = 0; k < h.ptsN; k++) { dx = h.ptx[k] - cx; dy = h.pty[k] - cy; if (dx * dx + dy * dy < d * d) return true; }
	dx = h.x - cx; dy = h.y - cy;
	return dx * dx + dy * dy < d * d;
}
int SimCore::findSpawn(bool bias, double wallMargin, double humanD) {
	double need = SPAWN_R + (wallMargin > 6 ? wallMargin : 6), bestScore = -1e9, sc;
	int best = -1, bx, by;
	const Player &h = players[1];
	int lo = ceili(CX - HALF + need), hi = floori(CX + HALF - need);
	for (int s = 0; s < 40; s++) {
		bx = rint(lo, hi); by = rint(lo, hi);
		if (bias && h.alive && s < 28) {
			bx = jsround(h.x) + rint(-96, 96); by = jsround(h.y) + rint(-96, 96);
			if (bx < lo) bx = lo; if (bx > hi) bx = hi; if (by < lo) by = lo; if (by > hi) by = hi;
		}
		if (sdf(bx + 0.5, by + 0.5) > -need) continue;
		if (!headDistOK(bx + 0.5, by + 0.5, 48) || !blockClean(bx, by, false)) continue;
		if (nearHumanLine(bx + 0.5, by + 0.5)) continue;
		if (humanD > 0 && h.alive && (h.x - bx - 0.5) * (h.x - bx - 0.5) + (h.y - by - 0.5) * (h.y - by - 0.5) < humanD * humanD) continue;
		sc = areaScore(bx, by);
		if (bias && h.alive) sc -= 0.75 * (std::fabs(h.x - bx) + std::fabs(h.y - by));
		if (sc > bestScore) { bestScore = sc; best = by * N + bx; }
	}
	if (best >= 0) return best;
	// crowded arena: one sweep over a coarse grid; prefer places far from every head, fall back to nearer ones
	int b1 = -1, b2 = -1, found = 0;
	double s1 = -1e9, s2 = -1e9, d, dmin, ax, ay;
	int rows = floori((hi - lo) / 4.0) + 1, r0 = rint(0, rows - 1);
	for (int rr = 0; rr < rows && found < 6; rr++) for (by = lo + ((r0 + rr) % rows) * 4, bx = lo; bx <= hi; bx += 4) {
		if (sdf(bx + 0.5, by + 0.5) > -need) continue;
		dmin = 1e9;
		for (int i = 1; i <= MAXP; i++) {
			const Player &q = players[i];
			if (!q.alive) continue;
			ax = q.x - bx - 0.5; ay = q.y - by - 0.5; d = ax * ax + ay * ay;
			if (d < dmin) dmin = d;
		}
		if (dmin < 36 || !blockClean(bx, by, false)) continue;
		ax = h.x - bx - 0.5; ay = h.y - by - 0.5;
		if (nearHumanLine(bx + 0.5, by + 0.5) || (humanD > 0 && h.alive && ax * ax + ay * ay < humanD * humanD)) continue;
		sc = areaScore(bx, by);
		if (dmin >= 2304) { found++; if (sc > bestScore) { bestScore = sc; best = by * N + bx; } }
		else if (dmin >= 576) { if (sc > s1) { s1 = sc; b1 = by * N + bx; } }
		else if (sc > s2) { s2 = sc; b2 = by * N + bx; }
	}
	if (best >= 0) return best;
	if (b1 >= 0 || b2 >= 0) return b1 >= 0 ? b1 : b2;
	for (by = lo; by <= hi; by += 2) for (bx = lo; bx <= hi; bx += 2) {
		if (sdf(bx + 0.5, by + 0.5) > -need || !headDistOK(bx + 0.5, by + 0.5, 6) || nearHumanLine(bx + 0.5, by + 0.5)) continue;
		ax = h.x - bx - 0.5; ay = h.y - by - 0.5;
		if (h.alive && ax * ax + ay * ay < (humanD > 48 ? humanD * humanD : 2304)) continue;
		if (blockClean(bx, by, true)) return by * N + bx;
	}
	return -1;
}
void SimCore::claimDisc(Player &p, int cx, int cy, int r) {
	int id = p.id;
	for (int y = cy - r; y <= cy + r; y++) for (int x = cx - r; x <= cx + r; x++) {
		if (x < 0 || y < 0 || x >= N || y >= N) continue;
		int dx = x - cx, dy = y - cy;
		if (dx * dx + dy * dy > r * r + 1) continue;
		int c = y * N + x, o = owner[c];
		if (arena[c] == 0 || o == id) continue;
		if (o != 0) { players[o].land--; players[o].rev = ++revC; }
		owner[c] = (uint8_t)id; p.land++; p.claimed++;
		if (x < p.lx0) p.lx0 = x; if (x > p.lx1) p.lx1 = x; if (y < p.ly0) p.ly0 = y; if (y > p.ly1) p.ly1 = y;
	}
	p.rev = ++revC;
	touch(cx - r, cy - r, cx + r, cy + r);
}
void SimCore::spawnAt(Player &p, int cx, int cy, double ang) {
	p.lx0 = N; p.ly0 = N; p.lx1 = -1; p.ly1 = -1; p.land = 0; p.claimed = 0;
	claimDisc(p, cx, cy, SPAWN_R);
	p.tx0 = N; p.ty0 = N; p.tx1 = -1; p.ty1 = -1;
	p.x = cx + 0.5; p.y = cy + 0.5; p.nx = p.x; p.ny = p.y; p.ang = wrap(ang); p.want = p.ang; p.steer = false;
	p.trailLen = 0; p.ptsN = 0;
	p.alive = true; p.active = true; p.spawnTick = tick;
	p.bonus = 0; p.combo = 0; p.lastCap = -100000;
	p.mode = M_HOME; p.modeUntil = tick + rint(30, 90) * TK; p.react = -1; p.willHunt = false;
	p.wanderAt = 0; p.homeAt = 0; p.tgAt = 0; p.blocked = false; p.turnBias = rnd() < 0.5 ? 1 : -1;
	pushEvent(EV_SPAWN, p.id, 0, p.x, p.y);
}
double SimCore::humanShare() const { return players[1].alive ? (double)players[1].land / ARENA_CELLS : 0; }
double SimCore::runT() const { return hold ? 0 : (tick - t0) * DT; }

// ---------- death ----------
void SimCore::clearTrail(Player &p) {
	int id = p.id;
	for (int k = 0; k < p.trailLen; k++) { int c = p.tc[k]; if (trail[c] == id) trail[c] = 0; }
	p.trailLen = 0; p.ptsN = 0; p.tx0 = N; p.ty0 = N; p.tx1 = -1; p.ty1 = -1;
}
void SimCore::kill(Player &p, int cause, int killerId) {
	if (!p.alive) return;
	int id = p.id;
	if (p.isHuman) {
		overBy = killerId > 0 && killerId != id ? killerId : 0; overByLook = overBy > 0 ? players[overBy].look : 0;
		overMargin = -1;
		if (p.trailLen > 0 && p.speed > 0) { int c = blindReturns; findHome(p); blindReturns = c; overMargin = p.homeDist / p.speed; }
	}
	p.alive = false; p.deathTick = tick; p.deathCause = cause;
	clearTrail(p);
	if (p.land > 0) {
		for (int y = p.ly0; y <= p.ly1; y++) {
			int r = y * N;
			for (int x = p.lx0; x <= p.lx1; x++) { int c = r + x; if (owner[c] == id) owner[c] = 0; }
		}
		touch(p.lx0, p.ly0, p.lx1, p.ly1);
	}
	p.land = 0; p.lx0 = N; p.ly0 = N; p.lx1 = -1; p.ly1 = -1; p.rev = ++revC;
	if (killerId > 0 && killerId != id) {
		players[killerId].kills++;
		pushEvent(EV_KILL, killerId, id, p.x, p.y);
		if (killerId == 1 && revLook > 1 && p.look == revLook && !revDone) {
			revDone = true; players[1].bonus += REVENGE_BONUS; pushEvent(EV_REVENGE, 1, id, p.x, p.y);
		}
	}
	pushEvent(EV_DEATH, id, cause, p.x, p.y);
	if (p.isHuman) { over = true; overTick = tick; overCause = cause; }
	else { botDeaths[cause]++; p.respawnTick = tick + respawnDelay(); }
}
int SimCore::respawnDelayTicks() const {           // v5.2: 3 s shrinking to 1 s over 5 minutes, scaled by kResp
	double f = runT() / 300; if (f > 1) f = 1;
	return jsround((3 - 2 * f) * 60 * TK * kResp);
}
int SimCore::respawnDelay() const {
	return respawnRule == RESPAWN_V6 ? jsround(V6_RESPAWN_S / DT) : respawnDelayTicks();
}

// ---------- capture: thicken the trail by one cell, flood fill from outside, claim what was not reached ----------
int SimCore::capture(Player &p, double ex, double ey) {
	int64_t t0_ = now_ns();
	int g = captureInner(p, ex, ey);
	int64_t dt = now_ns() - t0_;
	timing.last_capture = dt; timing.total_capture += dt; timing.captures++;
	if (dt > timing.max_capture) timing.max_capture = dt;
	return g;
}
int SimCore::captureInner(Player &p, double ex, double ey) {
	int id = p.id, x, y, c, n, o, k, row;
	int x0 = (p.lx0 < p.tx0 ? p.lx0 : p.tx0) - 2, y0 = (p.ly0 < p.ty0 ? p.ly0 : p.ty0) - 2;
	int x1 = (p.lx1 > p.tx1 ? p.lx1 : p.tx1) + 2, y1 = (p.ly1 > p.ty1 ? p.ly1 : p.ty1) + 2;
	if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > N - 1) x1 = N - 1; if (y1 > N - 1) y1 = N - 1;
	int64_t box = (int64_t)(x1 - x0 + 1) * (y1 - y0 + 1);
	if (box > timing.max_capture_box) timing.max_capture_box = box;
	uint8_t *mk = mark.data();
	const uint8_t *ow = owner.data(), *ar = arena.data();
	for (y = y0; y <= y1; y++) { row = y * N; std::memset(mk + row + x0, 0, (size_t)(x1 - x0 + 1)); }
	for (k = 0; k < p.trailLen; k++) {
		c = p.tc[k];
		for (int dy = -N; dy <= N; dy += N) for (int dx = -1; dx <= 1; dx++) { n = c + dy + dx; if (ar[n] == 1) mk[n] = 2; }
	}
	// scanline flood from the box edge
	int qt = 0, l, r, lo, hi;
	bool run;
	int32_t *q = fq.data();
	for (x = x0; x <= x1; x++) { q[qt++] = y0 * N + x; q[qt++] = y1 * N + x; }
	for (y = y0 + 1; y < y1; y++) { q[qt++] = y * N + x0; q[qt++] = y * N + x1; }
	const uint8_t uid = (uint8_t)id;
	while (qt > 0) {
		c = q[--qt];
		if (mk[c] != 0 || ow[c] == uid) continue;
		y = c / N; row = y * N; lo = row + x0; hi = row + x1;
		l = c; while (l > lo && mk[l - 1] == 0 && ow[l - 1] != uid) l--;
		r = c; while (r < hi && mk[r + 1] == 0 && ow[r + 1] != uid) r++;
		std::memset(mk + l, 1, (size_t)(r - l + 1));
		if (qt > FQ_SAFE) continue;
		if (y > y0) {
			run = false;
			for (n = l - N; n <= r - N; n++) {
				if (mk[n] == 0 && ow[n] != uid) { if (!run) { q[qt++] = n; run = true; } } else run = false;
			}
		}
		if (y < y1) {
			run = false;
			for (n = l + N; n <= r + N; n++) {
				if (mk[n] == 0 && ow[n] != uid) { if (!run) { q[qt++] = n; run = true; } } else run = false;
			}
		}
	}
	int gained = 0, gx0 = N, gy0 = N, gx1 = -1, gy1 = -1;
	uint8_t *own = owner.data();
	for (y = y0; y <= y1; y++) {
		row = y * N;
		for (x = x0; x <= x1; x++) {
			c = row + x;
			if (mk[c] == 1 || ar[c] == 0) continue;
			o = own[c];
			if (o == id) continue;
			if (o == 1 && hold) continue;
			if (o != 0) { players[o].land--; players[o].rev = ++revC; }
			own[c] = uid; claimTick[c] = tick; gained++;
			if (x < gx0) gx0 = x; if (x > gx1) gx1 = x; if (y < gy0) gy0 = y; if (y > gy1) gy1 = y;
			o = trail[c];
			if (o != 0 && o != id) killFlag[o] = 1;
		}
	}
	p.land += gained; p.claimed += gained;
	clearTrail(p);
	if (gained > 0) {
		if (gx0 < p.lx0) p.lx0 = gx0; if (gy0 < p.ly0) p.ly0 = gy0;
		if (gx1 > p.lx1) p.lx1 = gx1; if (gy1 > p.ly1) p.ly1 = gy1;
		touch(gx0, gy0, gx1, gy1);
		p.cx0 = gx0; p.cy0 = gy0; p.cx1 = gx1; p.cy1 = gy1;
	} else { p.cx0 = 0; p.cy0 = 0; p.cx1 = -1; p.cy1 = -1; }
	p.capTick = tick; p.rev = ++revC;
	captures++;
	if (gained > 0) captured(p);
	pushEvent(EV_CAPTURE, id, gained, ex, ey);
	for (k = 1; k <= MAXP; k++) {
		Player &e = players[k];
		if (k == id || !e.alive) { killFlag[k] = 0; continue; }
		c = ((int)e.y * N) + (int)e.x;
		if (killFlag[k] != 0) kill(e, C_ENCLOSED, id);
		else if (owner[c] == id && claimTick[c] == tick) kill(e, C_ENCLOSED, id);
		else if (e.land <= 0) kill(e, C_NOLAND, id);
		killFlag[k] = 0;
	}
	return gained;
}
void SimCore::captured(Player &p) {
	p.combo = tick - p.lastCap <= COMBO_TICKS * TK ? p.combo + 1 : 1;
	if (p.combo > 1) p.bonus += COMBO_PTS * (p.combo > 9 ? 8 : p.combo - 1);
	p.lastCap = tick;
	if (p.id == 1) {
		combo = p.combo; lastCapTick = tick; humanCaps++;
		if (combo > bestCombo) bestCombo = combo;
	}
}

// ---------- input ----------
bool SimCore::setSteer(int id, double a) {
	if (id < 0 || id > MAXP) return false;
	Player &p = players[id];
	if (!p.alive) return false;
	if (!std::isfinite(a)) return false;
	if (id == 1 && hold) { hold = false; t0 = tick; p.speed = BASE_SPEED * spd; }
	p.want = wrap(a); p.steer = true;
	return true;
}

void SimCore::findHome(Player &p) {
	int id = p.id;
	double best = 1e9, a, dx, dy, x, y, d;
	for (int k = 0; k < 32; k++) {
		a = p.ang + k * (TAU / 32);
		dx = fdlibm::cos(a); dy = fdlibm::sin(a); x = p.x; y = p.y;
		for (int s = 1; s <= 170; s++) {
			x += dx; y += dy;
			int c = ((int)y * N) + (int)x;
			if (c < 0 || c >= CELLS || arena[c] == 0) break;      // JS reads undefined there (never reached: the arena border stops it)
			if (owner[c] == id) {
				d = s + (k <= 16 ? k : 32 - k) * 0.75;
				if (d < best) { best = d; p.hx = x + dx * 2; p.hy = y + dy * 2; p.homeDist = s; }
				break;
			}
			if (s > 3 && trail[c] == id) break;
		}
	}
	if (best >= 1e9) {
		blindReturns++;
		if (p.ptsN > 0) { p.hx = p.ptx[0]; p.hy = p.pty[0]; } else { p.hx = (p.lx0 + p.lx1 + 1) / 2.0; p.hy = (p.ly0 + p.ly1 + 1) / 2.0; }
		dx = p.hx - p.x; dy = p.hy - p.y; p.homeDist = std::sqrt(dx * dx + dy * dy);
	}
}

void SimCore::headOn(Player &a, Player &b, bool safeA, bool safeB) {
	if (safeA && safeB) return;
	if (safeA) kill(b, C_HEADON, a.id);
	else if (safeB) kill(a, C_HEADON, b.id);
	else if (a.land > b.land) kill(b, C_HEADON, a.id);
	else if (b.land > a.land) kill(a, C_HEADON, b.id);
	else { kill(a, C_HEADON, 0); kill(b, C_HEADON, 0); }
}

int SimCore::scanHits(Player &p) {
	int id = p.id;
	double dx = p.nx - p.x, dy = p.ny - p.y, len = std::sqrt(dx * dx + dy * dy);
	int n = ceili(len / 0.5), m = 0;
	if (n < 1) n = 1;
	if (n > 4096) n = 4096;
	int lim = p.trailLen - 1 - SELF_SKIP;
	for (int s = 1; s <= n; s++) {
		double sx = p.x + dx * s / n, sy = p.y + dy * s / n;
		int x0 = (int)(sx - R_CUT), x1 = (int)(sx + R_CUT), y0 = (int)(sy - R_CUT), y1 = (int)(sy + R_CUT);
		if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > N - 1) x1 = N - 1; if (y1 > N - 1) y1 = N - 1;
		for (int cy = y0; cy <= y1; cy++) {
			int row = cy * N;
			for (int cx = x0; cx <= x1; cx++) {
				int c = row + cx, t = trail[c];
				if (t == 0) continue;
				double ex = cx + 0.5 - sx, ey = cy + 0.5 - sy, d2 = ex * ex + ey * ey;
				if (t == id) { if (d2 <= R_SELF * R_SELF && tidx[c] < lim) m |= 1 << id; }
				else if (d2 <= R_CUT * R_CUT) m |= 1 << t;
			}
		}
	}
	return m;
}

void SimCore::enterCell(Player &p, int c, double x0, double y0) {
	int id = p.id, v;
	if (owner[c] == id) {
		if (p.trailLen > 0) capture(p, (c % N) + 0.5, (c / N) + 0.5);
		return;
	}
	v = trail[c];
	if (v == id) return;
	if (v != 0) kill(players[v], C_CUT, id);
	if (p.trailLen == 0) { p.ptsN = 0; pushPt(p, x0, y0); p.pAng = p.ang; }
	if (p.trailLen >= (int)p.tc.size()) p.tc.resize(p.tc.size() * 2);
	trail[c] = (uint8_t)id; tidx[c] = p.trailLen; p.tc[p.trailLen++] = c;
	int x = c % N, y = c / N;
	if (x < p.tx0) p.tx0 = x; if (x > p.tx1) p.tx1 = x; if (y < p.ty0) p.ty0 = y; if (y > p.ty1) p.ty1 = y;
}
void SimCore::advance(Player &p) {
	double x0 = p.x, y0 = p.y, x1 = p.nx, y1 = p.ny;
	int cx = floori(x0), cy = floori(y0), ex = floori(x1), ey = floori(y1);
	if (cx != ex || cy != ey) {
		double dx = x1 - x0, dy = y1 - y0;
		int sx = dx > 0 ? 1 : -1, sy = dy > 0 ? 1 : -1;
		double tdx = dx != 0 ? std::fabs(1 / dx) : 1e30, tdy = dy != 0 ? std::fabs(1 / dy) : 1e30;
		double tmx = dx != 0 ? (dx > 0 ? cx + 1 - x0 : x0 - cx) * tdx : 1e30;
		double tmy = dy != 0 ? (dy > 0 ? cy + 1 - y0 : y0 - cy) * tdy : 1e30;
		int guard = std::abs(ex - cx) + std::abs(ey - cy);
		while (guard-- > 0) {
			if (cx == ex) cy += sy;
			else if (cy == ey) cx += sx;
			else if (tmx < tmy) { cx += sx; tmx += tdx; }
			else { cy += sy; tmy += tdy; }
			enterCell(p, cy * N + cx, x0, y0);
			if (!p.alive) return;
		}
	}
	p.x = x1; p.y = y1;
	if (p.trailLen > 0) {
		double da = wrap(p.ang - p.pAng), ax = x1 - p.ptx[p.ptsN - 1], ay = y1 - p.pty[p.ptsN - 1];
		if (da < 0) da = -da;
		if (da > 0.2 || ax * ax + ay * ay > 64) { pushPt(p, x1, y1); p.pAng = p.ang; }
	}
}
void SimCore::holdCircle(Player &p) {
	p.speed = BASE_SPEED * spd * HOLD_SPEED; p.want = wrap(p.ang + 1); p.spawnTick = tick;
}

void SimCore::step() {
	int64_t st = now_ns();
	int i, j, m, any = 0;
	double d, dx, dy, lim = TURN * DT;
	tick++;
	if (director_on) director();

	// 1. think, steer, propose the move; the wall is checked on the proposed position
	for (i = 1; i <= MAXP; i++) {
		Player &p = players[i];
		wallFlag[i] = 0; hitMask[i] = 0;
		if (!p.alive) continue;
		if (i == 1 && hold && p.ai) { hold = false; t0 = tick - 1; }
		if (p.ai && (tick + i) % (THINK * TK) == 0) botThink(p);
		else if (i == 1 && hold && !p.ai) holdCircle(p);
		if (p.steer || (i == 1 && hold && !p.ai)) {
			d = wrap(p.want - p.ang);
			if (d > lim) d = lim; else if (d < -lim) d = -lim;
			p.ang = wrap(p.ang + d);
		}
		p.nx = p.x + fdlibm::cos(p.ang) * p.speed * DT;
		p.ny = p.y + fdlibm::sin(p.ang) * p.speed * DT;
		if (!(sdf(p.nx, p.ny) <= -WALL_PAD)) wallFlag[i] = 1;
	}
	for (i = 1; i <= MAXP; i++) if (wallFlag[i] != 0) kill(players[i], C_WALL, 0);

	// 2. head-on: a head inside its own land survives; otherwise the bigger land wins
	for (i = 1; i < MAXP; i++) {
		Player &p = players[i];
		if (!p.alive) continue;
		if (i == 1 && hold) continue;
		for (j = i + 1; j <= MAXP; j++) {
			if (!p.alive) break;
			Player &q = players[j];
			if (!q.alive) continue;
			dx = p.nx - q.nx; dy = p.ny - q.ny;
			if (dx * dx + dy * dy < HEAD_D * HEAD_D) {
				headOn(p, q, owner[((int)p.ny * N) + (int)p.nx] == i, owner[((int)q.ny * N) + (int)q.nx] == j);
			}
		}
	}

	// 3. read every trail hit before anything is written, then apply them
	for (i = 1; i <= MAXP; i++) {
		Player &p = players[i];
		if (!p.alive) continue;
		hitMask[i] = i == 1 && hold ? 0 : scanHits(p); any |= hitMask[i];
	}
	if (any != 0) {
		for (i = 1; i <= MAXP; i++) {
			m = hitMask[i];
			if (m == 0) continue;
			for (j = 1; j <= MAXP; j++) {
				if ((m & (1 << j)) != 0 && players[j].alive) kill(players[j], j == i ? C_SELF : C_CUT, i);
			}
		}
	}

	// 4. commit the moves: lay trail, close loops
	for (i = 1; i <= MAXP; i++) {
		Player &p = players[i];
		if (p.alive) advance(p);
	}

	Player &h = players[1];
	if (h.alive) { d = (double)h.land / ARENA_CELLS * 100; if (d > peak) peak = d; }

	int64_t dt = now_ns() - st;
	timing.last_step = dt; timing.total_step += dt; timing.steps++;
	if (dt > timing.max_step) timing.max_step = dt;
}

// ---------- rivals: spawning ----------
// Quiet difficulty in the opening seconds. Whether a rival is spared is a hash of the seed, its slot and the spawn
// count, so the game's random stream is untouched.
void SimCore::rollSpare(Player &p) {
	if (!(ease > 0)) { p.spare = false; return; }
	uint32_t h = imul(seed ^ 0x2c1b3c6du, 0x9e3779b1u) ^ imul((uint32_t)(p.id + 1), 0x85ebca6bu) ^ imul((uint32_t)(botSpawns + 7), 0xc2b2ae35u);
	h = imul(h ^ (h >> 15), 0x2c1b3c6du); h ^= h >> 13;
	p.spare = (double)((h >> 8) & 0xffffu) / 65536 < ease;
}
bool SimCore::graceFor(const Player &p) const { return p.spare && runT() < GRACE_T; }
int SimCore::pickTier() {
	double t = runT();
	if (humanShare() > 0.40) return 2;
	double ph = (t >= 300 * kTime ? 0.6 : (t >= 150 * kTime ? 0.3 : 0)) * kHunt;
	if (rnd() < ph) return 2;
	return rnd() < (t >= 60 ? 0.5 : 0.4) ? 1 : 0;
}
bool SimCore::trySpawnBot(Player &p, int forcedTier, double humanD) {
	int tier = forcedTier >= 0 ? forcedTier : pickTier();
	int pos = findSpawn(tier == 2 && humanShare() > 0.40, 6, humanD);
	if (pos < 0) { spawnFails++; p.respawnTick = tick + jsround(2.0 / DT); return false; }   // retry in 2 s (120 ticks)
	p.tier = tier; p.kills = 0;
	spawnAt(p, pos % N, pos / N, rnd() * TAU - PI);
	rollSpare(p);
	p.speed = botSpeed();
	p.fresh = false;
	botSpawns++; tierSpawns[tier]++;
	return true;
}
double SimCore::botSpeed() const {
	double b = 0.02 * runT() / 60;
	if (b > 0.15) b = 0.15;
	return BASE_SPEED * spd * (1 + b);
}

// ---------- rivals: helpers ----------
double SimCore::rayRoom(double x, double y, double a, double maxD) const {   // free distance towards a before the wall zone
	double dx = fdlibm::cos(a) * 4, dy = fdlibm::sin(a) * 4, d = 0;
	while (d < maxD) { x += dx; y += dy; if (sdf(x, y) > -8) break; d += 4; }
	return d;
}
bool SimCore::trailNear(const Player &p, double x, double y, bool skipRecent) const {   // own trail within 2 cells of a point
	int id = p.id, x0 = (int)(x - 2), x1 = (int)(x + 2), y0 = (int)(y - 2), y1 = (int)(y + 2);
	int lim = p.trailLen - 1 - SELF_SKIP - 4;
	for (int cy = y0; cy <= y1; cy++) {
		int row = cy * N;
		for (int cx = x0; cx <= x1; cx++) {
			int c = row + cx;
			if (trail[c] != id) continue;
			if (skipRecent && tidx[c] >= lim) continue;
			double dx = cx + 0.5 - x, dy = cy + 0.5 - y;
			if (dx * dx + dy * dy <= 4) return true;
		}
	}
	return false;
}
// Forward-simulates the head: turn at `rate` for n1 double-steps, then steer for the target. Returns the double-step at
// which it would hit the wall zone or its own trail, PLAN_H when it survives the horizon, PLAN_H + 1 when it gets home.
int SimCore::simPlan(Player &p, double rate, int n1, double tx, double ty) {
	double x = p.x, y = p.y, a = p.ang, v = p.speed * DT * 2 * TK, w = TURN * DT * 2 * TK, d;
	int id = p.id;
	bool hasTrail = p.trailLen > 0;
	bool keepOff = id != 1 && players[1].trailLen > 0 && graceFor(p);
	for (int i = 0; i < PLAN_H; i++) {
		if (i < n1) a += rate * w;
		else { d = wrap(fdlibm::atan2(ty - y, tx - x) - a); a += d > w ? w : (d < -w ? -w : d); }
		x += fdlibm::cos(a) * v; y += fdlibm::sin(a) * v;
		if (sdf(x, y) > -2.4) return i;
		if (keepOff && keepOffLine(x, y)) return i;
		if (hasTrail) {
			if (owner[((int)y * N) + (int)x] == id) { planX = x; planY = y; return PLAN_H + 1; }
			if (trailNear(p, x, y, i < 3)) return i;
		}
	}
	planX = x; planY = y;
	return PLAN_H;
}
bool SimCore::keepOffLine(double x, double y) const {   // the player's open line within GRACE_GAP cells of (x, y)
	int x0 = (int)(x - GRACE_GAP), x1 = (int)(x + GRACE_GAP), y0 = (int)(y - GRACE_GAP), y1 = (int)(y + GRACE_GAP);
	if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > N - 1) x1 = N - 1; if (y1 > N - 1) y1 = N - 1;
	for (int cy = y0; cy <= y1; cy++) for (int cx = x0; cx <= x1; cx++) if (trail[cy * N + cx] == 1) return true;
	return false;
}
// Picks the heading to ask for: straight for the target when that is safe, otherwise the turn that survives longest.
double SimCore::plan(Player &p, double tx, double ty) {
	int r = simPlan(p, 0, 0, tx, ty), bestR = r;
	double best = -1e9, bestRate = 0, rate, sc;
	plans++;
	if (r >= PLAN_H) { p.blocked = false; return fdlibm::atan2(ty - p.y, tx - p.x); }
	p.blocked = true; replans++;
	for (int k = 0; k < 5; k++) {
		rate = RATES[k] * p.turnBias;
		for (int m = 0; m < 3; m++) {
			int n1 = m == 0 ? 5 : (m == 1 ? 11 : PLAN_H);
			r = simPlan(p, rate, n1, tx, ty);
			sc = (double)(r > PLAN_H ? PLAN_H : r) * 100 + (r > PLAN_H ? 50 : 0) - m * 10 - k;
			if (sc > best) { best = sc; bestRate = rate; bestR = r; }
			if (rate == 0) break;
		}
	}
	if (bestR < PLAN_H) trappedMoves++;
	if (bestRate > 0) p.turnBias = 1; else if (bestRate < 0) p.turnBias = -1;
	return p.ang + bestRate * TURN * DT * THINK * TK;
}
void SimCore::enterHome(Player &p) {
	p.mode = M_HOME; p.modeUntil = tick + rint(30, 90) * TK; p.react = -1; p.wanderAt = 0;
	p.willHunt = rnd() < TIERS[p.tier].aggro;
}
void SimCore::toReturn(Player &p) { p.mode = M_RETURN; p.homeAt = 0; }
void SimCore::pickOut(Player &p) {
	const Player &h = players[1];
	const Tier &t = TIERS[p.tier];
	double a, room, w, bestW = -1, base;
	bool found = false;
	if (h.alive && t.preferHuman && rnd() < 0.6) {
		a = fdlibm::atan2(h.y - p.y, h.x - p.x);
		if (rayRoom(p.x, p.y, a, 40) >= 24) { p.outAng = a; return; }
	}
	base = rnd() * TAU;
	for (int k = 0; k < 10; k++) {
		a = base + k * TAU / 10;
		room = rayRoom(p.x, p.y, a, 64);
		if (room < 24) continue;
		w = rnd() * (room > 48 ? 48 : room);
		if (w > bestW) { bestW = w; p.outAng = wrap(a); found = true; }
	}
	if (!found) p.outAng = fdlibm::atan2(CY - p.y, CX - p.x);
}
void SimCore::startSide(Player &p) {
	const Tier &t = TIERS[p.tier];
	int len = rint(t.sideMin, t.sideMax) * U;
	double turn = 1.25 + rnd() * 0.6;
	double a = wrap(p.outAng + p.turnDir * turn);
	if (rayRoom(p.x, p.y, a, len + 12) < len + 8) {
		p.turnDir = -p.turnDir; a = wrap(p.outAng + p.turnDir * turn);
		if (rayRoom(p.x, p.y, a, len + 12) < len + 8) { toReturn(p); return; }
	}
	p.mode = M_SIDE; p.sideAng = a; p.legLeft = len;
}
bool SimCore::findTarget(Player &p) {
	const Tier &t = TIERS[p.tier];
	int R = t.huntR * U, id = p.id;
	double best = 1e9, dist, dx, dy;
	if (R <= 0) return false;
	bool skip1 = id != 1 && graceFor(p);
	if (t.preferHuman && id != 1 && !skip1) {             // the player's open line first, from much further away
		const Player &h = players[1];
		int bk = -1;
		if (h.alive && h.ptsN > 1) {
			for (int k = 1; k < h.ptsN; k++) {
				dx = h.ptx[k] - p.x; dy = h.pty[k] - p.y; dist = dx * dx + dy * dy;
				if (dist < best) { best = dist; bk = k; }
			}
			if (bk > 0 && best <= (double)HUNT_HUMAN_R * HUNT_HUMAN_R && trail[((int)h.pty[bk] * N) + (int)h.ptx[bk]] == 1) {
				p.tgx = h.ptx[bk]; p.tgy = h.pty[bk]; p.tgAt = tick + 9 * TK;
				return true;
			}
			best = 1e9;
		}
	}
	int px = (int)p.x, py = (int)p.y, x0 = px - R, x1 = px + R, y0 = py - R, y1 = py + R;
	if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > N - 1) x1 = N - 1; if (y1 > N - 1) y1 = N - 1;
	for (int y = y0; y <= y1; y++) {
		int row = y * N;
		for (int x = x0; x <= x1; x++) {
			int o = trail[row + x];
			if (o == 0 || o == id || (o == 1 && skip1)) continue;
			dx = x - px; dy = y - py; dist = dx * dx + dy * dy;
			if (o == 1 && t.preferHuman) dist *= 0.36;
			if (dist < best) { best = dist; p.tgx = x + 0.5; p.tgy = y + 0.5; }
		}
	}
	p.tgAt = tick + 9 * TK;
	return best < 1e9;
}
bool SimCore::huntOk(Player &p) {                         // keeps the current target while it is still a foreign trail
	if (tick < p.tgAt) {
		int o = trail[((int)p.tgy * N) + (int)p.tgx];
		if (o != 0 && o != p.id) return true;
	}
	return findTarget(p);
}
bool SimCore::threatened(const Player &p) const {
	double lim = p.homeDist + TIERS[p.tier].margin * U + 4, l2 = lim * lim, dx, dy;
	int id = p.id;
	for (int i = 1; i <= MAXP; i++) {
		const Player &e = players[i];
		if (i == id || !e.alive) continue;
		if (e.x < p.tx0 - lim || e.x > p.tx1 + 1 + lim || e.y < p.ty0 - lim || e.y > p.ty1 + 1 + lim) continue;
		dx = p.x - e.x; dy = p.y - e.y;
		if (dx * dx + dy * dy <= l2) return true;
		for (int k = 0; k < p.ptsN; k++) {
			dx = p.ptx[k] - e.x; dy = p.pty[k] - e.y;
			if (dx * dx + dy * dy <= l2) return true;
		}
	}
	return false;
}

// ---------- bot brain: runs every THINK ticks, sets the heading the bot asks for ----------
void SimCore::botThink(Player &p) {
	const Tier &t = TIERS[p.tier];
	int id = p.id;
	double tx, ty, a, d, x, y, dx, dy;
	if (p.trailLen == 0) {
		if (p.mode == M_OUT || p.mode == M_SIDE || p.mode == M_RETURN) enterHome(p);
		if (p.mode == M_HUNT && (tick >= p.huntUntil || !huntOk(p))) enterHome(p);
		if (p.mode == M_HOME) {
			if (p.willHunt && tick >= p.tgAt && findTarget(p)) { p.mode = M_HUNT; p.huntUntil = tick + 180 * TK; p.willHunt = false; }
			else if (tick >= p.modeUntil) { p.mode = M_EXIT; pickOut(p); }
		} else if (p.mode == M_EXIT && p.blocked) pickOut(p);
	} else {
		if (p.mode == M_HOME || p.mode == M_EXIT) {
			if (p.mode == M_HOME) p.outAng = p.ang;
			p.mode = M_OUT; p.legLeft = rint(t.legMin, t.legMax) * U; p.turnDir = rnd() < 0.5 ? 1 : -1;
		}
		if (p.mode == M_HUNT && (tick >= p.huntUntil || !huntOk(p))) toReturn(p);
		if (p.trailLen >= t.maxTrail && p.mode != M_RETURN) toReturn(p);
		if (p.mode != M_RETURN) {
			dx = p.x - p.ptx[0]; dy = p.y - p.pty[0]; p.homeDist = std::sqrt(dx * dx + dy * dy);
			if (threatened(p)) {
				if (p.react < 0) p.react = rint(0, t.reactMax);
				if (p.react == 0) toReturn(p); else p.react--;
			}
		}
		if (p.mode == M_OUT) {
			p.legLeft -= p.speed * DT * THINK * TK;
			if (p.legLeft <= 0 || p.blocked || (t.waste > 0 && rnd() < t.waste * 0.3)) startSide(p);
		} else if (p.mode == M_SIDE) {
			p.legLeft -= p.speed * DT * THINK * TK;
			if (p.legLeft <= 0 || p.blocked) toReturn(p);
		}
	}
	if (p.mode == M_HOME) {
		dx = p.wx - p.x; dy = p.wy - p.y;
		if (tick >= p.wanderAt || dx * dx + dy * dy < 16) {
			p.wx = (p.lx0 + p.lx1 + 1) / 2.0; p.wy = (p.ly0 + p.ly1 + 1) / 2.0;
			for (int k = 0; k < 4; k++) {
				a = rnd() * TAU; d = 6 + rnd() * 14;
				x = p.x + fdlibm::cos(a) * d; y = p.y + fdlibm::sin(a) * d;
				if (x >= 1 && y >= 1 && x < N - 1 && y < N - 1 && owner[((int)y * N) + (int)x] == id) { p.wx = x; p.wy = y; break; }
			}
			p.wanderAt = tick + rint(20, 50) * TK;
		}
		tx = p.wx; ty = p.wy;
	} else if (p.mode == M_EXIT || p.mode == M_OUT) {
		tx = p.x + fdlibm::cos(p.outAng) * 200; ty = p.y + fdlibm::sin(p.outAng) * 200;
	} else if (p.mode == M_SIDE) {
		tx = p.x + fdlibm::cos(p.sideAng) * 200; ty = p.y + fdlibm::sin(p.sideAng) * 200;
	} else if (p.mode == M_RETURN) {
		if (tick >= p.homeAt) { findHome(p); p.homeAt = tick + 9 * TK; }
		tx = p.hx; ty = p.hy;
	} else { tx = p.tgx; ty = p.tgy; }
	p.want = wrap(plan(p, tx, ty)); p.steer = true;
}

// ---------- endless-mode director ----------
void SimCore::director() {
	double t = runT(), sp = botSpeed();
	int cap = 5 + floori(t / 45);
	if (cap > 11) cap = 11;
	cap *= botMul;
	if (cap > maxBots) maxBots = cap;
	for (int i = 2; i <= MAXP; i++) {
		Player &p = players[i];
		if (p.alive) { p.speed = sp; continue; }
		if (i > 1 + cap) continue;
		if (!p.active) { p.active = true; p.respawnTick = tick; p.fresh = true; }
		// v6: a respawn after a death keeps 2.5 s of travel from the player's head; slots opened by the growing count
		// appear as in v5.2
		double humanD = respawnRule == RESPAWN_V6 && !p.fresh ? V6_RESPAWN_TRAVEL_S * BASE_SPEED * spd : 0;
		if (tick >= p.respawnTick) trySpawnBot(p, -1, humanD);
	}
	if (tick % (300 * TK) == 0 && !over) decay();
}
// Above 70% share: shed about 1% of the arena from the land furthest from the head.
void SimCore::decay() {
	Player &h = players[1];
	if (!h.alive || h.land <= ARENA_CELLS * 0.70) return;
	int want = jsround(ARENA_CELLS * 0.01), x, y, c, d, dx, dy, cum = 0, th = -1, removed = 0, row;
	int hx = (int)h.x, hy = (int)h.y, x0 = N, y0 = N, x1 = -1, y1 = -1;
	std::fill(hist.begin(), hist.end(), 0);
	for (y = h.ly0; y <= h.ly1; y++) {
		row = y * N;
		for (x = h.lx0; x <= h.lx1; x++) {
			if (owner[row + x] != 1) continue;
			dx = x - hx; dy = y - hy;
			hist[(int)std::sqrt((double)(dx * dx + dy * dy))]++;
		}
	}
	for (d = 639; d >= 32; d--) { cum += hist[d]; if (hist[d] > 0) th = d; if (cum >= want) break; }
	if (th < 0) return;
	for (y = h.ly0; y <= h.ly1 && removed < want; y++) {
		row = y * N;
		for (x = h.lx0; x <= h.lx1 && removed < want; x++) {
			c = row + x;
			if (owner[c] != 1) continue;
			dx = x - hx; dy = y - hy;
			if ((int)std::sqrt((double)(dx * dx + dy * dy)) < th) continue;
			if (h.land <= 400) { y = N; break; }
			owner[c] = 0; h.land--; removed++;
			if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y;
		}
	}
	if (removed > 0) {
		decays++; decayCells += removed; h.rev = ++revC; touch(x0, y0, x1, y1);
		pushEvent(EV_DECAY, 1, removed, h.x, h.y);
	}
}

// ---------- derived values ----------
double SimCore::seconds() const { int t = (over ? overTick : tick) - players[1].spawnTick; return (t > 0 ? t : 0) * DT; }
double SimCore::percent() const { return (double)players[1].land / ARENA_CELLS * 100; }
int SimCore::scoreOf(int id) const {
	const Player &p = players[id];
	int end = p.alive ? tick : p.deathTick;
	if (end < p.spawnTick) end = p.spawnTick;
	return jsround((double)p.claimed * LAND_PTS / ARENA_CELLS) + p.kills * KILL_PTS + floori((end - p.spawnTick) * DT) + p.bonus;
}
double SimCore::comboLeft() const { return combo > 0 && players[1].alive ? 1 - (double)(tick - lastCapTick) / (COMBO_TICKS * TK) : 0; }

// ---------- helpers used by the test-suite to build states by hand ----------
void SimCore::setRect(int id, int x0, int y0, int x1, int y1) {
	Player &p = players[id];
	for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) {
		int c = y * N + x, o = owner[c];
		if (arena[c] == 0 || o == id) continue;
		if (o != 0) { players[o].land--; players[o].rev = ++revC; }
		owner[c] = (uint8_t)id;
		if (id != 0) {
			p.land++; p.claimed++;
			if (x < p.lx0) p.lx0 = x; if (x > p.lx1) p.lx1 = x; if (y < p.ly0) p.ly0 = y; if (y > p.ly1) p.ly1 = y;
		}
	}
	if (id != 0) p.rev = ++revC;
	touch(x0, y0, x1, y1);
}
void SimCore::setDisc(int id, int cx, int cy, int r) { claimDisc(players[id], cx, cy, r); }
Player &SimCore::place(int id, double x, double y, double ang, bool ai) {
	Player &p = players[id];
	clearTrail(p);
	if (id == 1) hold = false;
	p.alive = true; p.active = true; p.x = x; p.y = y; p.nx = x; p.ny = y; p.ang = wrap(ang); p.want = p.ang; p.steer = false;
	p.ai = ai; p.speed = BASE_SPEED * spd; p.spawnTick = tick;
	p.mode = M_HOME; p.modeUntil = tick; p.react = -1; p.wanderAt = 0; p.homeAt = 0; p.tgAt = 0; p.blocked = false;
	return p;
}

// ---------- golden trace line, for comparing runs with v5.2 ----------
static void bits(char *out, double v) {
	uint64_t u; std::memcpy(&u, &v, 8);
	std::snprintf(out, 17, "%016llx", (unsigned long long)u);
}
std::string SimCore::traceLine() const {
	std::string s = std::to_string(tick) + " ";
	if (tick % 30 == 0) {
		uint64_t h = 0;
		for (int i = 0; i < CELLS; i++) { uint32_t v = owner[i] | (trail[i] << 5); if (v != 0) h = (h + (uint64_t)v * (uint64_t)(i + 1)) % 4294967296ull; }
		char hb[16]; std::snprintf(hb, sizeof hb, "%08llx", (unsigned long long)h); s += hb;
	} else s += "-";
	char bx[17], by[17], ba[17], buf[96];
	for (int i = 1; i <= MAXP; i++) {
		const Player &p = players[i];
		if (!p.alive) continue;
		bits(bx, p.x); bits(by, p.y); bits(ba, p.ang);
		std::snprintf(buf, sizeof buf, " %d:%s,%s,%s,%d,%d", i, bx, by, ba, p.land, p.trailLen);
		s += buf;
	}
	return s;
}

} // namespace munch
