class_name Store
extends RefCounted
## The saved data (v5.2 store, one JSON file instead of localStorage): per mode the best score, best rank, longest run,
## most kills and longest streak; the settings; the quiet difficulty and its last ten runs; the rival to get even with.

const PATH := "user://store.json"
const STORE_V := 4
const MAXP := 23
const REC_KEYS := ["bestScore", "bestRank", "bestTime", "bestKills", "bestCombo"]
const REC_MAX := [1e9, MAXP, 1e7, 1e6, 1e6]

var normal := new_rec()
var chaos := new_rec()
var muted := false          # vibration off
var sound := true
var dark := false
var mode := 0
var skill := [0.35, 0.35]
var hist := [[], []]
var rev := 0


static func new_rec() -> Dictionary:
	return {"bestScore": 0, "bestRank": 0, "bestTime": 0.0, "bestKills": 0, "bestCombo": 0}


func rec_of(m: int) -> Dictionary:
	return chaos if m == 1 else normal


static func ok_num(v: Variant, lo: float, hi: float) -> bool:
	return (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v)) and float(v) >= lo and float(v) <= hi


static func clamp_skill(v: float) -> float:
	return clampf(v, 0.1, 0.9)


func _load_rec(dst: Dictionary, o: Variant, old: bool) -> void:
	if typeof(o) != TYPE_DICTIONARY:
		return
	for i in range(2 if old else 0, REC_KEYS.size()):
		var k: String = REC_KEYS[i]
		if ok_num(o.get(k), 0, REC_MAX[i]):
			dst[k] = float(o[k]) if i == 2 else int(floor(float(o[k])))


func load() -> void:
	var o: Variant = null
	# the saved file, or the copy kept by the last save if the file is missing or damaged
	for p in [PATH, PATH + ".bak"]:
		if FileAccess.file_exists(p):
			o = JSON.parse_string(FileAccess.get_file_as_string(p))
			if typeof(o) == TYPE_DICTIONARY:
				break
	if typeof(o) != TYPE_DICTIONARY:
		return    # nothing usable: play without it
	var old: bool = not ok_num(o.get("v"), STORE_V, STORE_V)
	_load_rec(normal, o, old); _load_rec(chaos, o.get("chaos"), old)
	# booleans only: a damaged value (number, text) keeps the default instead of stopping the load
	muted = o.get("muted") is bool and o.get("muted"); sound = not (o.get("sound") is bool and not o.get("sound"))
	dark = o.get("dark") is bool and o.get("dark")
	mode = 1 if ok_num(o.get("mode"), 1, 1) else 0
	var sk: Variant = o.get("skill")
	if typeof(sk) == TYPE_ARRAY and sk.size() == 2 and ok_num(sk[0], 0, 1) and ok_num(sk[1], 0, 1):
		skill = [clamp_skill(sk[0]), clamp_skill(sk[1])]
	var h: Variant = o.get("hist")
	if typeof(h) == TYPE_ARRAY and h.size() == 2:
		for i in 2:
			if typeof(h[i]) == TYPE_ARRAY:
				for j in range(maxi(0, h[i].size() - 10), h[i].size()):
					hist[i].append(1 if ok_num(h[i][j], 1, 1) else 0)
	if ok_num(o.get("rev"), 2, MAXP):
		rev = int(floor(float(o.rev)))
	if old:
		save()


func save() -> void:
	var o := {"v": STORE_V}
	o.merge(normal)
	o["chaos"] = chaos
	o["muted"] = muted; o["sound"] = sound; o["dark"] = dark; o["mode"] = mode
	o["skill"] = skill; o["hist"] = hist; o["rev"] = rev
	# safe save: write a new file, then swap it in, so a crash or a dead battery mid-write never loses the bests
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(o))
	f.close()
	if FileAccess.file_exists(PATH):
		DirAccess.copy_absolute(PATH, PATH + ".bak")
		DirAccess.remove_absolute(PATH)
	DirAccess.rename_absolute(tmp, PATH)


## quiet difficulty: the last ten runs steer how hard the next one is (never shown). v5.2 updateSkill.
func update_skill(m: int, good: bool) -> float:
	var h: Array = hist[m]
	h.append(1 if good else 0)
	while h.size() > 10:
		h.pop_front()
	if h.size() < 3:
		return skill[m]
	var n := 0.0
	for v in h: n += v
	n /= h.size()
	var three: bool = h.size() >= 3 and h[-1] + h[-2] + h[-3] == 0
	if good and n > 0.8: skill[m] += 0.05
	elif not good and (n < 0.6 or three): skill[m] -= 0.07
	skill[m] = clamp_skill(skill[m])
	return skill[m]
