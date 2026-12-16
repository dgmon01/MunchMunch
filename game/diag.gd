class_name Diag
extends RefCounted
## The "Test" button: runs the auto-drive several times, each time with one drawing feature switched off,
## and reports GPU and frame pacing for each, plus every long frame with what happened in it.
## Shows what costs GPU time and where hitches come from. Debug builds only.

const RUN_SECS := 12.0
const WARM_SECS := 2.0         # skipped at the start of each run (the game restarts)
const VARIANTS := [
	["all on", []],
	["old way: 4x MSAA on", ["msaa"]],
	["no MSAA (Qualcomm strip fix off)", ["nomsaa"]],
	["no paper specks", ["grain"]],
	["no halo round the map", ["halo"]],
	["no land shadow + lip layers", ["layers"]],
	["no balls (heads)", ["heads"]],
	["no trails", ["trails"]],
	["all of these off", ["grain", "halo", "layers", "heads", "trails"]],
	["all on (again)", []],
	["late Chaos, 22 rivals (5 min in)", ["late"]],
	["late Chaos, old way: Godot's smoothed lines", ["late", "oldlines"]],
]

var m: Node                    # the main scene
var on := false
var vi := 0
var t_start := 0
var t_run := 0
var iv := PackedFloat64Array()
var cpu := PackedFloat64Array()
var gpu := PackedFloat64Array()
var pipe0 := 0
var rows: PackedStringArray = []
var longs: PackedStringArray = []
var deaths := 0
var running_med := 16.7
var worst_c := 0.0
var worst_note := ""


func _init(main: Node) -> void:
	m = main


func pipelines() -> int:
	var s := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		s += RenderingServer.get_rendering_info(k)
	return s


func start() -> void:
	on = true; vi = 0; rows.clear(); longs.clear()
	if OS.get_cmdline_user_args().has("--diag-late"):
		vi = VARIANTS.size() - 2    # desktop checks: only the two late-Chaos rows
	t_start = Time.get_ticks_usec()
	rows.append("Test (%s build, %s, screen %.0f Hz%s)" % ["debug" if OS.is_debug_build() else "release", OS.get_name(),
		DisplayServer.screen_get_refresh_rate(), (", asked %.0f Hz" % AndroidDisplay.asked_hz) if AndroidDisplay.asked_hz > 0 else ""])
	rows.append("what was off | frames/s | GPU avg / worst ms | CPU avg / worst ms | late frames | worst gap ms | new GPU programs")
	begin_run()


func apply(flags: Array, off: bool) -> void:
	for f in flags:
		match f:
			"msaa": m.get_viewport().msaa_2d = Viewport.MSAA_4X if off else m.base_msaa
			"nomsaa": m.get_viewport().msaa_2d = Viewport.MSAA_DISABLED if off else m.base_msaa
			"grain": m.grain.visible = not off
			"halo": m.halo.visible = not off
			"layers": m.shadows.visible = not off; m.lips.visible = not off
			"heads": m.heads.visible = not off
			"trails": m.trails.visible = not off
			"late": m.diag_late = off
			"oldlines": m.mesh_lines = not off


func begin_run() -> void:
	apply(VARIANTS[vi][1], true)
	iv.clear(); cpu.clear(); gpu.clear(); deaths = 0; worst_c = 0.0; worst_note = ""
	pipe0 = pipelines()
	m.diag_restart()
	t_run = Time.get_ticks_usec()


## called by the main scene once per frame while the test runs
func frame(gap_ms: float, work_ms: float, notes: String) -> void:
	var now := Time.get_ticks_usec()
	var vp: RID = m.get_viewport().get_viewport_rid()
	var g := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var c := work_ms + RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	var el := (now - t_run) / 1e6
	if notes.find("fast-forward") >= 0:
		return    # the late-Chaos restart's fast-forward is setup, not a frame (this frame and the gap after it)
	# a long frame: over 3 times the usual gap of this run so far (or over 50 ms)
	if (gap_ms > maxf(3.0 * running_med, 25.0) or gap_ms > 50.0) and longs.size() < 60:
		longs.append("%6.1f s  %-28s gap %7.1f ms  CPU %5.2f  GPU %5.2f  %s" % [(now - t_start) / 1e6, VARIANTS[vi][0], gap_ms, c, g, notes])
	if el >= WARM_SECS:
		iv.append(gap_ms); cpu.append(c); gpu.append(g)
		if c > worst_c:
			worst_c = c; worst_note = "%.2f ms (game work %.2f): %s" % [c, work_ms, notes]
	running_med += clampf(gap_ms - running_med, -0.5, 0.5)    # a slow running median of the gap
	if el >= RUN_SECS:
		end_run()


func died() -> void:
	deaths += 1


func end_run() -> void:
	apply(VARIANTS[vi][1], false)
	var s := iv.duplicate(); s.sort()
	var med: float = s[s.size() / 2] if s.size() > 0 else 0.0
	var late := 0
	var worst := 0.0
	var tot := 0.0
	for v in iv:
		tot += v; worst = maxf(worst, v)
		if v > med * 1.5: late += 1
	var ca := avg_max(cpu)
	var ga := avg_max(gpu)
	var tm: Dictionary = m.sim.timing()
	var extra := ""
	if "late" in VARIANTS[vi][1]:
		var o4 := 0; var o8 := 0
		for c in cpu:
			if c > 4.0: o4 += 1
			if c > 8.0: o8 += 1
		extra = "  (rivals %d, game step avg %.3f / worst %.2f ms; CPU frames over 4 ms: %d, over 8 ms: %d, of %d)" % [int(m.sim.run_info().max_bots),
			float(tm.mean_step_us) / 1000.0, float(tm.max_step_us) / 1000.0, o4, o8, cpu.size()]
	rows.append("%s | %.1f | %.2f / %.2f | %.2f / %.2f | %d | %.1f | %d%s%s" % [VARIANTS[vi][0], iv.size() / maxf(tot / 1000.0, 0.001),
		ga[0], ga[1], ca[0], ca[1], late, worst, pipelines() - pipe0, ("  (%d deaths)" % deaths) if deaths > 0 else "", extra])
	longs.append("worst CPU frame in \"%s\": %s" % [VARIANTS[vi][0], worst_note.right(700)])
	vi += 1
	if vi < VARIANTS.size():
		begin_run()
	else:
		finish()


static func avg_max(a: PackedFloat64Array) -> Array:
	var s := 0.0
	var mx := 0.0
	for v in a:
		s += v; mx = maxf(mx, v)
	return [s / maxi(1, a.size()), mx]


func finish() -> void:
	on = false
	var txt := "\n".join(rows)
	txt += "\nLong frames (gap over 2 refreshes), time since the test began:\n"
	txt += "\n".join(longs) if longs.size() > 0 else "none"
	for l in AndroidDisplay.log_lines:
		txt += "\n120 Hz request: " + l
	for line in txt.split("\n"):
		print("MUNCH_DIAG: " + line)
	m.diag_done(txt)
