#pragma once
// SimCore: C++ port of the v5.2 game logic (index.html lines 199-1184, the `Sim` module).
// Plain C++ (no Godot types) so it can be tested and timed on its own. Same names and order of operations as the JS.
//
// Exactness rules:
//   JS numbers -> double; Float32Array -> float; Int32Array -> int32_t; Uint8Array -> uint8_t.
//   x | 0 on a double -> (int) cast (truncates toward zero).   Math.round(x) -> floor(x + 0.5).
//   Math.imul / >>> -> uint32_t arithmetic.                    No fast-math, no FMA contraction (-ffp-contract=off).
// Memory: every buffer is allocated once in the constructor. The per-tick loop does not allocate in steady state
// (trail and point buffers start large and only double in the rare case a trail outgrows them, exactly when the JS does).

#include <cstdint>
#include <string>
#include <vector>

namespace munch {

constexpr int N = 384;
constexpr int CELLS = N * N;
constexpr int MAXP = 23;
constexpr int U = 4;
constexpr double BASE_SPEED = 28, TURN = 6;
constexpr double R_CUT = 1.4, R_SELF = 1.1, HEAD_D = 2.2, WALL_PAD = 1.0;
constexpr int SELF_SKIP = 10, SPAWN_R = 10;
constexpr int CX = N / 2, CY = N / 2, HALF = 184, RC = 48;
constexpr int THINK = 3, PLAN_H = 22;
constexpr double PI = 3.141592653589793, TAU = 3.141592653589793 * 2;
constexpr int C_SELF = 1, C_WALL = 2, C_CUT = 3, C_HEADON = 4, C_ENCLOSED = 5, C_NOLAND = 6;
constexpr int M_HOME = 0, M_EXIT = 1, M_OUT = 2, M_SIDE = 3, M_RETURN = 4, M_HUNT = 5;
constexpr int EV_CAPTURE = 1, EV_KILL = 2, EV_DEATH = 3, EV_SPAWN = 4, EV_DECAY = 5, EV_REVENGE = 7, EV_MAX = 64;
constexpr double CHAOS_SPEED = 1.3, HOLD_SPEED = 0.6;
constexpr int COMBO_TICKS = 240;
constexpr int LAND_PTS = 10000, KILL_PTS = 100, COMBO_PTS = 10, REVENGE_BONUS = 200;
constexpr int FADE_TICKS = 24, WAVE_TICKS = 20;
constexpr int GRACE_T = 30, GRACE_GAP = 2;
constexpr int HUNT_HUMAN_R = 20 * U;
constexpr double RATES[5] = { 1, -1, 0.5, -0.5, 0 };
// the one gameplay change from v5.2: V52 = v5.2's shrinking respawn delay; V6 = a flat 5 s, and a respawn
// at least 2.5 s of travel from the player's head
constexpr int RESPAWN_V52 = 0, RESPAWN_V6 = 1;
constexpr double V6_RESPAWN_S = 5.0, V6_RESPAWN_TRAVEL_S = 2.5;

struct Tier {
	const char *name;
	int legMin, legMax, sideMin, sideMax, margin;
	double aggro;
	int huntR;
	double waste;
	int reactMax;
	bool preferHuman;
	int maxTrail;
};
// personalities (leg / side / margin / huntR are in units of U cells)
constexpr Tier TIERS[3] = {
	{ "Coward", 2, 4, 2, 3, 5, 0.0, 0, 0.15, 0, false, 150 },
	{ "Greedy", 5, 9, 3, 7, 1, 0.3, 6, 0.0, 3, false, 260 },
	{ "Hunter", 4, 7, 2, 5, 1, 0.9, 10, 0.0, 1, true, 180 },
};
constexpr int FQ_SIZE = 2 * CELLS + 4 * N + 16, FQ_SAFE = FQ_SIZE - 2 * N - 8;

struct Player {
	int id = 0, look = 0;
	bool isHuman = false, ai = false, alive = false, active = false;
	double x = 0, y = 0, nx = 0, ny = 0, ang = 0, want = 0;
	bool steer = false;
	double speed = BASE_SPEED;
	std::vector<int32_t> tc;      // trail cells (JS Int32Array, capacity = tc.size())
	int trailLen = 0;
	std::vector<float> ptx, pty;  // trail polyline (JS Float32Array)
	int ptsN = 0;
	double pAng = 0;
	int land = 0, lx0 = N, ly0 = N, lx1 = -1, ly1 = -1, tx0 = N, ty0 = N, tx1 = -1, ty1 = -1;
	int kills = 0, tier = 0, rev = 0, claimed = 0, bonus = 0, combo = 0, lastCap = -100000;
	int mode = M_HOME, modeUntil = 0;
	double legLeft = 0, outAng = 0, sideAng = 0;
	int turnDir = 1, huntUntil = 0;
	bool willHunt = false, spare = false;
	int react = -1;
	double homeDist = 0, hx = 0, hy = 0;
	int homeAt = 0;
	double tgx = 0, tgy = 0;
	int tgAt = 0;
	double wx = 0, wy = 0;
	int wanderAt = 0;
	bool blocked = false;
	int turnBias = 1;
	int respawnTick = -1, deathTick = -100000, deathCause = 0, spawnTick = 0;
	int capTick = -100000, cx0 = 0, cy0 = 0, cx1 = -1, cy1 = -1;
	bool fresh = false;           // v6: a slot opened by the rival count growing, not yet spawned (not a respawn)
};

struct Options {
	bool has_seed = false;
	uint32_t seed = 1;
	bool has_skill = false;
	double skill = 0.5;
	int mode = 0;
	int revenge = 0;
	bool empty = false;
	bool hold = false;
	bool solo = false;   // not in v5.2: the player alone, no rivals (tests, screenshots)
	int respawn = RESPAWN_V52;
	double speed = 1;    // v6.0: game speed; 1 = v5.2, the game uses 1.12 (everyone 12 % faster)
};

struct Timing {             // instrumentation for the benchmark (nanoseconds)
	int64_t last_step = 0, max_step = 0, total_step = 0, steps = 0;
	int64_t last_capture = 0, max_capture = 0, total_capture = 0, captures = 0;
	int64_t max_capture_box = 0;
	void clear() { *this = Timing(); }
};

class SimCore {
public:
	SimCore();

	// ---------- world ----------
	std::vector<uint8_t> owner, trail, arena, mark, killFlag, wallFlag, evType;
	std::vector<int32_t> tidx, claimTick, fq, hist, hitMask, evA, evB;
	std::vector<float> evX, evY;
	int ARENA_CELLS = 0, revC = 1;
	double DT = 1.0 / 60.0;
	// Steps per v5.2 step: 1 at 60 Hz (parity), 2 at 120 Hz (the game). Every timer v5.2 counts in 60 Hz ticks is
	// multiplied by it, so it lasts the same time in seconds; the bots plan in v5.2's 1/30 s steps at any rate.
	int TK = 1;
	void setDt(double dt) { DT = dt; double r = (1.0 / 60.0) / dt; TK = r < 1.5 ? 1 : (int)(r + 0.5); }

	// ---------- run state (the JS `S` object) ----------
	int tick = 0;
	bool over = false;
	int overTick = 0, overCause = 0;
	double peak = 0;
	uint32_t seed = 1;
	int evN = 0, resets = 0, chgX0 = N, chgY0 = N, chgX1 = -1, chgY1 = -1;
	int botDeaths[8] = {}, tierSpawns[3] = {};
	int botSpawns = 0, decays = 0, decayCells = 0, maxBots = 0, spawnFails = 0, trappedMoves = 0, captures = 0;
	int plans = 0, replans = 0, blindReturns = 0;
	int mode = 0;
	double spd = 1, skill = 0.5, kResp = 1, kHunt = 1, kTime = 1, ease = 0;
	int botMul = 1, revLook = 0;
	bool revDone = false;
	int combo = 0, bestCombo = 0, lastCapTick = -100000, humanCaps = 0;
	int overBy = 0, overByLook = 0;
	double overMargin = -1;
	bool hold = false;
	double holdX = 0.5, holdY = 0.5;
	int t0 = 0;
	bool director_on = true;
	int respawnRule = RESPAWN_V52;
	double planX = 0, planY = 0;

	Player players[MAXP + 1];
	uint32_t rs = 1;
	Timing timing;

	// ---------- API (same names as the JS) ----------
	double rnd();
	int rint(int a, int b);
	static double wrap(double a);
	static double sdf(double x, double y);
	void reset(const Options &o);
	void step();
	bool setSteer(int id, double a);
	int findSpawn(bool bias, double wallMargin, double humanD);
	void spawnAt(Player &p, int cx, int cy, double ang);
	int capture(Player &p, double ex, double ey);
	void kill(Player &p, int cause, int killerId);
	void findHome(Player &p);
	int scanHits(Player &p);
	void advance(Player &p);
	double seconds() const;
	double percent() const;
	int scoreOf(int id) const;
	int score() const { return scoreOf(1); }
	double comboLeft() const;
	double runT() const;
	double humanShare() const;
	// test helpers
	void setRect(int id, int x0, int y0, int x1, int y1);
	void setDisc(int id, int cx, int cy, int r);
	Player &place(int id, double x, double y, double ang, bool ai);
	// golden-trace line, for comparing runs with v5.2
	std::string traceLine() const;

// everything is public: the test bindings in munch_sim.cpp reach into the state and the private helpers
public:
	void pushEvent(int type, int a, int b, double x, double y);
	void touch(int x0, int y0, int x1, int y1);
	void pushPt(Player &p, double x, double y);
	void resetPlayer(Player &p);
	void assignLooks(uint32_t seed_, int rev);
	bool blockClean(int cx, int cy, bool tight) const;
	bool headDistOK(double cx, double cy, double minD) const;
	int areaScore(int cx, int cy) const;
	bool nearHumanLine(double cx, double cy) const;
	void claimDisc(Player &p, int cx, int cy, int r);
	void clearTrail(Player &p);
	int respawnDelayTicks() const;
	void captured(Player &p);
	void headOn(Player &a, Player &b, bool safeA, bool safeB);
	void enterCell(Player &p, int c, double x0, double y0);
	void holdCircle(Player &p);
	void director();
	void botThink(Player &p);
	int captureInner(Player &p, double ex, double ey);
	// rivals
	double botSpeed() const;
	void rollSpare(Player &p);
	bool graceFor(const Player &p) const;
	int pickTier();
	bool trySpawnBot(Player &p, int forcedTier, double humanD);
	void decay();
	double rayRoom(double x, double y, double a, double maxD) const;
	bool trailNear(const Player &p, double x, double y, bool skipRecent) const;
	int simPlan(Player &p, double rate, int n1, double tx, double ty);
	bool keepOffLine(double x, double y) const;
	double plan(Player &p, double tx, double ty);
	void enterHome(Player &p);
	void toReturn(Player &p);
	void pickOut(Player &p);
	void startSide(Player &p);
	bool findTarget(Player &p);
	bool huntOk(Player &p);
	bool threatened(const Player &p) const;
	int respawnDelay() const;     // ticks a dead rival waits (by the respawn rule)
};

} // namespace munch
