extends Node2D
## The game screen: drag anywhere to steer, the trail, capturing land, drawn in v5.2's pastel look.
## All game rules run in C++ (MunchSim). This script does what v5.2's page does around its Sim: the fixed step
## loop, steering input, the camera, drawing, and the flow between screens.

const N := 384
const CX := 192
const CY := 192
const HALF := 184
const RC := 48
const MAXP := 23
# The game logic runs at 120 steps a second (v5.2: 60). TK = steps per v5.2 step; every timer v5.2 counts in
# 60 Hz ticks is multiplied by it. --hz=60 runs at v5.2's rate (for comparisons).
var TPS := 120
var TK := 2
var STEP_MS := 1000.0 / 120.0
var DT := 1.0 / 120.0
const TURN := 6.0
const ANCHOR_Y := 0.55
const VIEW_CELLS := 62.0
const DEAD_ZONE := 8.0          # CSS px
const STICK_R := 46.0           # CSS px
const CAM_PAD := 14.0
const HEAD_VR0 := 1.75         # v5.2 drawn head radius, in cells (look only: the touch rules use HEAD_D in the sim)
const BALL_SCALE := 1.2         # all balls drawn 20 % bigger (look only; touch rules unchanged)
var HEAD_VR := HEAD_VR0 * BALL_SCALE
var fixed_seed := -1            # --seed=N (desktop screenshots)
var cam_force := Vector2(-1, -1)  # --cam=x,y (desktop screenshots)
var cur_sppc := 1.0
## v6.0: the game runs 12 % faster than v5.2 from the start (players and rivals alike; the rivals'
## speed-up over time stays as it was, on top). 1.0 = v5.2.
const GAME_SPEED := 1.12
var base_msaa := Viewport.MSAA_DISABLED


## Qualcomm (Adreno) phones: some GPU drivers corrupt thin horizontal strips at fixed screen
## rows when Godot's Vulkan renderer draws 2D without MSAA (Godot issue #115217, a driver
## fault). Any of MSAA 2x, a non-native render size or the Compatibility
## renderer avoids it. 2x MSAA is the cheapest and also smooths edges; only Qualcomm GPUs get it.
func adreno_fix() -> void:
	var v := RenderingServer.get_video_adapter_vendor().to_lower() + " " + RenderingServer.get_video_adapter_name().to_lower()
	# The game ships on the Compatibility renderer (OpenGL ES 3), which avoids the fault
	# and has no 2D MSAA; this only applies if the Mobile (Vulkan) renderer is ever switched back on.
	var vulkan := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	if vulkan and (v.find("qualcomm") >= 0 or v.find("adreno") >= 0 or OS.get_cmdline_user_args().has("--msaa2")):
		base_msaa = Viewport.MSAA_2X
		get_viewport().msaa_2d = base_msaa
	print("MUNCH: GPU %s, renderer %s, 2D MSAA %s" % [v, RenderingServer.get_current_rendering_method(), "2x (Adreno strip fix)" if base_msaa == Viewport.MSAA_2X else "off"])
var mouth_cam := false            # --mouthcam: camera held on the player's start (trail-join angle sheets)
var big_land := false           # --bigland (desktop screenshots): start with 9.6 % of the map, to see a zoom step
var edge_style := "C"           # screenshot switch: "A" = dark edge on land and trail, "B" = white casing on both, "C" = shared edge (--edges=A|B|C)
# Style C: land and trail share one edge: a dark outer line with a thin light line just
# inside it, and the trail runs out of its land as one shape with no join.
const C_DARK := 0.5              # cells of dark line seen
const C_LIGHT := 0.3             # cells of light line seen, just inside the dark one
const C_TRAIL := 3.0             # cells, whole trail width
var land_loops: Array = []       # per player: the land's outline loops in pixels (style C)
var mouth_key: Array = []        # per player: [first trail point, land rev] the mouth below was found for
var mouth: Array = []            # per player: [point on the land edge where the trail leaves, edge piece round it]
const ZOOMS := [1.0, 1.17, 1.34, 1.5]
const ZOOM_AT := [10.0, 20.0, 30.0]
const ZOOM_SECS := 1.3
const SYM_R := 0.44
const RING_R := 3.0            # streak ring radius, cells (grows with the ball)
const EYE_R := 0.2
const EYE_AT := 0.7
const EDGE_W := 0.5
var WAVE_TICKS := 40             # 1/3 s
const EV_CAPTURE := 1
const EV_KILL := 2
const EV_DEATH := 3
const EV_SPAWN := 4
const EV_DECAY := 5
const EV_REVENGE := 7
var FADE_TICKS := 48             # 0.4 s
var RIPPLE_TICKS := 36           # 0.3 s
const RIP_N := 3
const NPART := 160
const HUD_CSS := 215.0           # the play HUD's height from the top of the screen, CSS px
const HOLD := INF
var RANK_FROM := 2400            # ticks: the rank is held from 20 s into a run (before that everyone is level)
const BENCH_SECS := 30.0

var sim: Object
var mesher: Object               # MunchMesh (C++): smoothed lines and fills as one mesh
var mesh_lines := true           # false = Godot's own smoothed polylines (--meshlines=0, the Test's "old way" row)
var pal := Palette.new()
var dark := false
var css := 1.0                  # device pixels per CSS pixel

# run state
var state := "menu"             # menu | playing | dying | over
var paused := false
var over_at := 0                 # ms when the results showed (stray taps from the last drag are ignored for a moment)
var punch := false
var new_best := false
var pb_base := 0
var store := Store.new()
var hud_ui: Hud
var sound: Sound
var acc := 0.0
var last_us := -1
var time_scale := 1.0
var dying_ms := 0.0
var pend_tick := PackedInt32Array()
var pend_ang := PackedFloat64Array()
var touch_id := -1
var touches := {}               # finger index -> position, for every finger down
var stick := false
var st_o := Vector2.ZERO
var st_j := Vector2.ZERO

# view
var bw := 1.0
var bh := 1.0
var ppc_base := 1.0
var ppc := 1.0                  # scale of the land, trails and head sprites (v5.2's layer scale)
var zoom_lvl := 0
var zoom_k := 1.0
var zoom_from := 1.0
var zoom_t := 1.0
var vw := 1.0
var vh := 1.0
var cam := Vector2(CX, CY)
var view_ox := 0.0
var view_oy := 0.0
var alpha := 0.0
var frames := 0
var dbg_t := 0
var dbg_work := 0.0
var dbg_n := 0

# game options
var game_mode := 0               # 0 Normal, 1 Chaos
var rev_target := 0              # the look that ended the last run (its skull badge), 0 = none

# effects (v5.2): particles, shake, ripples, dead land fading
var part_x := PackedFloat32Array()
var part_y := PackedFloat32Array()
var part_vx := PackedFloat32Array()
var part_vy := PackedFloat32Array()
var part_life := PackedFloat32Array()
var part_max := PackedFloat32Array()
var part_size := PackedFloat32Array()
var part_col := PackedInt32Array()
var part_next := 0
var part_ci: RID
var parts: Node2D
var shake := 0.0
var shake_ph := 0.0
var fade_ci: Array[RID] = []
var fade_at := PackedInt32Array()
var fade_on := PackedByteArray()
var fade_ppc := PackedFloat32Array()
var last_fill_v: Array = []      # per player: the land fill last drawn (pixels) and its triangles, for the fade
var last_fill_i: Array = []
var rip_ci: Array[RID] = []
var rip_mat: Array[ShaderMaterial] = []
var rip_on := PackedByteArray()
var rip_t0 := PackedInt32Array()
var rip_c: Array[Vector2] = []
var rip_max := PackedFloat32Array()
var rip_ppc := PackedFloat32Array()
var skull: Node2D
var rinfo := {}
var follow := 0                  # --follow=N (desktop screenshots): the camera follows player N

# per player drawing state
var shape_rev := PackedInt32Array()
var shadow_ci: Array[RID] = []
var lip_ci: Array[RID] = []
var top_ci: Array[RID] = []
var flash_ci: Array[RID] = []
var cap_at := PackedInt32Array()
var cap_on := PackedByteArray()
var cap_ppc := PackedFloat32Array()   # ppc when each capture flash was built (it is rescaled after a zoom step)
var trail_ci: Array[RID] = []   # one canvas item per player: rim, case, line, core strokes + round caps
var trail_on := PackedByteArray()
var trail_pts: Array[PackedVector2Array] = []
var trail_n := PackedInt32Array()
var head_nodes: Array = []      # [i] = {group, shadow, head, body, sym, eye}
var sq := PackedFloat32Array()
var sq_ang := PackedFloat64Array()
var sq_tick := 0
var sq_v := PackedFloat32Array()    # squash spring speed
var turn_s := PackedFloat32Array()  # smoothed signed turn rate, -1..1 (for the lean)
var face := PackedFloat64Array()    # drawn facing, eased toward the sim's heading

# Movement feel, in two parts.
# A, look only: eased facing, lean into turns, springy squash, softer camera with a little lead.
# B: the player's steering eases in and out before it reaches the sim (rules unchanged; rivals unaffected).
#    Strength 0 = exactly v5.2. Saved in user://settings.cfg.
const FACE_TAU := 0.045          # s, drawn facing catch-up
const LEAN := 0.26               # rad of symbol lean at the fastest turn
const SQ_W := 26.0               # rad/s, squash spring
const SQ_Z := 0.45               # squash spring damping (a little jiggle)
const CAM_K := 7.0               # camera follow (v5.2: 11)
const CAM_LEAD := 3.0            # cells the camera looks ahead
const EASE_STEPS := [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
var steer_ease := 0.4
var ease_on := false
var ease_target := 0.0
var ease_v := 0.0                # rad/s
var ease_coast := false          # finger lifted: let the turn die out, no target to swing back to
var ease_button: Button

# nodes
var world: Node2D
var halo: Node2D
var mask: Node2D
var ground: Node2D
var grain: Node2D
var shadows: Node2D
var lips: Node2D
var tops: Node2D
var rim: Node2D
var flash: Node2D
var trails: Node2D
var ring: Node2D
var heads: Node2D
var stick_node: Node2D
var ui: CanvasLayer
var info_label: Label
var bench_button: Button
var arena_pts := PackedVector2Array()
var grain_tex: ImageTexture
var shadow_tex: GradientTexture2D
var body_shader: Shader

# benchmark (auto-drive): frame times on the device
var bench_on := false
var diag: Diag = null
var test_button: Button
var notes := ""               # what happened this frame, for the test's long-frame log
var notes_prev := ""
var prof := PackedInt64Array([0, 0, 0, 0, 0])   # this frame's parts, us: steps, events, lands, trails, heads
var bench_t0 := 0
var bench_work := PackedFloat64Array()
var bench_rcpu := PackedFloat64Array()
var bench_gpu := PackedFloat64Array()
var bench_iv := PackedFloat64Array()
var bench_shape_max := 0
var shape_us_max := 0
var drv_k := 0
var drv_phase := 0
var drv_d := 0.0
var drv_side := 0.0
var drv_p0 := Vector2.ZERO
var drv_exit := Vector2.ZERO
var drv_l1 := 20.0
var drv_l2 := 16.0
var drv_rng := RandomNumberGenerator.new()


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#D6E4EC"))
	if not ClassDB.class_exists("MunchSim"):
		push_error("MunchSim (C++ game logic) is not loaded")
		# say so on screen instead of a blank page (e.g. a phone whose CPU type the app was not built for)
		var l := Label.new()
		l.text = "MunchMunch can't start on this phone.
Please tell the person who sent it to you."
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", Color("#2E3440"))
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		var cl := CanvasLayer.new(); add_child(cl); cl.add_child(l)
		return
	sim = ClassDB.instantiate("MunchSim")
	mesher = ClassDB.instantiate("MunchMesh")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hz="): TPS = 60 if int(a.substr(5)) == 60 else 120
	TK = TPS / 60; DT = 1.0 / TPS; STEP_MS = 1000.0 / TPS
	WAVE_TICKS = 20 * TK; FADE_TICKS = 24 * TK; RIPPLE_TICKS = 18 * TK; RANK_FROM = 1200 * TK
	sim.set_dt(DT)
	if OS.get_name() == "Android":
		css = maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	body_shader = load("res://game/head_body.gdshader")
	store.load()
	dark = store.dark
	game_mode = store.mode
	Fx.vib_on = not store.muted
	sound = Sound.new(); sound.name = "Sound"; add_child(sound)
	sound.on = store.sound
	Fx.audio = sound
	adreno_fix()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="): fixed_seed = int(a.substr(7))
		if a == "--dark": dark = true
		if a == "--light": dark = false
		if a == "--mouthcam": mouth_cam = true
		if a == "--bigland": big_land = true
		if a.begins_with("--follow="): follow = int(a.substr(9))
		if a == "--chaos": game_mode = 1
		if a == "--meshlines=0": mesh_lines = false
		if a.begins_with("--edges="): edge_style = a.substr(8)
		if a.begins_with("--cam="): cam_force = Vector2(float(a.substr(6).split(",")[0]), float(a.substr(6).split(",")[1]))
	build_nodes()
	load_settings()
	get_viewport().size_changed.connect(_on_resize)
	# the home screen shows over a quiet world (v5.2 init: Sim.reset(1))
	sim.reset(1, {"respawn": 1, "speed": GAME_SPEED})
	apply_palette()
	resize()
	hud_ui.update_menu(store)
	var direct := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") and not a.ends_with("@menu"): direct = true
	if direct:
		start_game()
		for a2 in OS.get_cmdline_user_args():
			if a2.begins_with("--steer="): push_input(float(a2.substr(8)))    # screenshots: one steer at the start
	else:
		show_home()
	parse_shot_args()
	print("MUNCH: ready, viewport ", get_viewport_rect().size, ", css ", css)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	AndroidDisplay.request_max()
	diag = Diag.new(self)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--headscale="):
			HEAD_VR = HEAD_VR0 * float(a.substr(12))    # desktop screenshots: try other sizes
			build_assets()
	if OS.get_cmdline_user_args().has("--diag") or OS.get_cmdline_user_args().has("--diag-late"):
		_on_test_pressed.call_deferred()


func _exit_tree() -> void:
	for arr in [shadow_ci, lip_ci, top_ci, flash_ci, trail_ci, fade_ci, rip_ci]:
		for r in arr: RenderingServer.free_rid(r)
	RenderingServer.free_rid(part_ci)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			notes += "[app paused] "
			pause()
			last_us = -1
		NOTIFICATION_APPLICATION_RESUMED:
			notes += "[app resumed] "
			last_us = -1
			AndroidDisplay.request_max()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			notes += "[focus lost] "
			if OS.get_name() == "Android": pause()     # v5.2 pauses on blur (the desktop window keeps playing for checks)
		NOTIFICATION_APPLICATION_FOCUS_IN: notes += "[focus back] "
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# Android back: a running game pauses; the pause and results screens go home; the home screen leaves
			if not back():
				get_tree().quit()


# ---------------------------------------------------------------- setup

func build_nodes() -> void:
	# The world is drawn in screen pixels at the current land scale (cell * ppc), not in cells: Godot's smoothed
	# (antialiased) lines get a soft edge one drawing unit wide, so drawing in cells would blur every edge.
	world = Node2D.new(); world.name = "World"; add_child(world)
	ground = add_drawn(world, "Ground", _draw_ground)
	grain = add_drawn(ground, "Grain", _draw_grain)
	grain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	shadows = Node2D.new(); shadows.name = "Shadows"; ground.add_child(shadows)
	lips = Node2D.new(); lips.name = "Lips"; ground.add_child(lips)
	tops = Node2D.new(); tops.name = "Tops"; ground.add_child(tops)
	# land never reaches past the arena, but its shadow and the specks do: a frame in the outside colour hides them
	# (cheaper on the phone than clipping the whole ground layer)
	mask = add_drawn(world, "Mask", _draw_mask)
	halo = add_drawn(world, "Halo", _draw_halo)
	rim = add_drawn(world, "Rim", _draw_rim)
	var fades := Node2D.new(); fades.name = "Fades"; world.add_child(fades)
	flash = Node2D.new(); flash.name = "Flash"; world.add_child(flash)
	var rips := Node2D.new(); rips.name = "Ripples"; world.add_child(rips)
	var rsh: Shader = load("res://game/ripple.gdshader")
	for k in RIP_N:
		var ci := new_ci(rips)
		var mt := ShaderMaterial.new(); mt.shader = rsh
		RenderingServer.canvas_item_set_material(ci, mt.get_rid())
		rip_ci.append(ci); rip_mat.append(mt); rip_c.append(Vector2.ZERO)
	rip_on.resize(RIP_N); rip_t0.resize(RIP_N); rip_max.resize(RIP_N); rip_ppc.resize(RIP_N)
	trails = Node2D.new(); trails.name = "Trails"; world.add_child(trails)
	ring = add_drawn(world, "Ring", _draw_ring)
	heads = Node2D.new(); heads.name = "Heads"; add_child(heads)
	skull = add_drawn(self, "Skull", _draw_skull)
	parts = Node2D.new(); parts.name = "Particles"; add_child(parts)
	part_ci = new_ci(parts)
	for arr in [part_x, part_y, part_vx, part_vy, part_life, part_max, part_size]: arr.resize(NPART)
	part_col.resize(NPART)
	stick_node = add_drawn(self, "Stick", _draw_stick)
	for i in MAXP + 1:
		shadow_ci.append(new_ci(shadows)); lip_ci.append(new_ci(lips)); top_ci.append(new_ci(tops)); flash_ci.append(new_ci(flash))
		fade_ci.append(new_ci(fades)); last_fill_v.append(PackedVector2Array()); last_fill_i.append(PackedInt32Array())
		trail_pts.append(PackedVector2Array())
		trail_ci.append(new_ci(trails))
		head_nodes.append({})
	fade_at.resize(MAXP + 1); fade_on.resize(MAXP + 1); fade_ppc.resize(MAXP + 1)
	shape_rev.resize(MAXP + 1); cap_at.resize(MAXP + 1); cap_on.resize(MAXP + 1); cap_ppc.resize(MAXP + 1); trail_n.resize(MAXP + 1); trail_on.resize(MAXP + 1)
	land_loops.resize(MAXP + 1); mouth_key.resize(MAXP + 1); mouth.resize(MAXP + 1)
	for k in MAXP + 1: land_loops[k] = []; mouth[k] = []
	sq.resize(MAXP + 1); sq_ang.resize(MAXP + 1); sq_v.resize(MAXP + 1); turn_s.resize(MAXP + 1); face.resize(MAXP + 1)
	# heads: the player last, so it is drawn on top
	for i in range(MAXP, 0, -1):
		var g := Node2D.new(); g.visible = false; heads.add_child(g)
		var sh := Sprite2D.new(); g.add_child(sh)
		var hd := Node2D.new(); g.add_child(hd)
		var body := Node2D.new(); hd.add_child(body)
		var mat := ShaderMaterial.new(); mat.shader = body_shader; body.material = mat
		var sym := Node2D.new(); hd.add_child(sym)
		var eye := Node2D.new(); g.add_child(eye)
		var rec := {"group": g, "shadow": sh, "head": hd, "body": body, "sym": sym, "eye": eye, "r": 10.0, "er": 10.0, "mat": mat}
		head_nodes[i] = rec
		var ii := i
		body.draw.connect(func() -> void: _draw_body(ii))
		sym.draw.connect(func() -> void: _draw_sym(ii))
		eye.draw.connect(func() -> void: _draw_eye(ii))
	# the HUD and menus (layer 1); the test tools above them (layer 2), shown on the home screen only
	hud_ui = Hud.new(self); hud_ui.name = "Ui"; add_child(hud_ui)
	hud_ui.play_pressed.connect(func() -> void: start_game())
	hud_ui.again_pressed.connect(func() -> void: if Time.get_ticks_msec() - over_at >= 700: start_game())
	hud_ui.home_pressed.connect(func() -> void: if Time.get_ticks_msec() - over_at >= 700: go_home())
	hud_ui.quit_pressed.connect(func() -> void: go_home())
	hud_ui.pause_pressed.connect(func() -> void: pause())
	hud_ui.resume_pressed.connect(func() -> void: resume())
	hud_ui.mode_pressed.connect(func(md: int) -> void: store.mode = md; game_mode = md; store.save(); hud_ui.update_menu(store))
	hud_ui.haptic_pressed.connect(func() -> void:
		store.muted = not store.muted; Fx.vib_on = not store.muted; store.save(); hud_ui.update_menu(store)
		Fx.vibrate(15))
	hud_ui.sound_pressed.connect(func() -> void:
		store.sound = not store.sound; sound.on = store.sound; store.save(); hud_ui.update_menu(store)
		if store.sound: Fx.snd("pop", 1)
		else: sound.trail_cut())
	hud_ui.dark_pressed.connect(func() -> void:
		store.dark = not store.dark; dark = store.dark; store.save()
		apply_theme())
	ui = CanvasLayer.new(); ui.layer = 2; add_child(ui)
	bench_button = Button.new(); bench_button.text = "Benchmark"; bench_button.focus_mode = Control.FOCUS_NONE
	bench_button.pressed.connect(_on_bench_pressed)
	ui.add_child(bench_button)
	ease_button = Button.new(); ease_button.focus_mode = Control.FOCUS_NONE
	ease_button.pressed.connect(_on_ease_pressed)
	ui.add_child(ease_button)
	test_button = Button.new(); test_button.text = "Test"; test_button.focus_mode = Control.FOCUS_NONE
	test_button.pressed.connect(_on_test_pressed)
	ui.add_child(test_button)
	info_label = Label.new()
	info_label.add_theme_color_override("font_color", Color(Palette.INK))
	info_label.add_theme_color_override("font_outline_color", Color.WHITE)
	info_label.add_theme_constant_override("outline_size", 6)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.88)
	box.set_corner_radius_all(14)
	box.set_content_margin_all(12)
	info_label.add_theme_stylebox_override("normal", box)
	info_label.visible = false
	ui.add_child(info_label)


func add_drawn(parent: Node, nm: String, f: Callable) -> Node2D:
	var n := Node2D.new(); n.name = nm
	parent.add_child(n)
	n.draw.connect(f)
	return n


func new_ci(parent: CanvasItem) -> RID:
	var ci := RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(ci, parent.get_canvas_item())
	return ci


func _on_resize() -> void:
	resize()


func resize() -> void:
	var sz := get_viewport_rect().size
	bw = maxf(1.0, sz.x); bh = maxf(1.0, sz.y)
	var cell := bw / VIEW_CELLS if bw <= bh else bh / 100.0
	ppc_base = maxf(2.0 * css, cell)
	ppc = ppc_base / ZOOMS[zoom_lvl]
	vw = bw / (ppc * zoom_k); vh = bh / (ppc * zoom_k)
	var top := 0.0
	if OS.get_name() == "Android":
		top = float(DisplayServer.get_display_safe_area().position.y)
	# test tools: a quiet row along the bottom of the home screen
	var by := bh - 46 * css
	if OS.get_name() == "Android":
		by -= float(DisplayServer.window_get_size().y - DisplayServer.get_display_safe_area().end.y)
	test_button.add_theme_font_size_override("font_size", int(round(12 * css)))
	test_button.position = Vector2(12 * css, by); test_button.size = Vector2(70 * css, 32 * css)
	ease_button.add_theme_font_size_override("font_size", int(round(12 * css)))
	ease_button.position = Vector2(bw / 2 - 54 * css, by); ease_button.size = Vector2(108 * css, 32 * css)
	bench_button.add_theme_font_size_override("font_size", int(round(12 * css)))
	bench_button.position = Vector2(bw - 120 * css, by); bench_button.size = Vector2(108 * css, 32 * css)
	hud_ui.build(dark, css, top)
	hud_ui.update_menu(store)
	for b in [test_button, ease_button, bench_button]: (b as Button).modulate.a = 0.55
	info_label.add_theme_font_size_override("font_size", int(round(14 * css)))
	info_label.position = Vector2(16 * css, top + 64 * css); info_label.size = Vector2(bw - 32 * css, 0)
	build_assets()
	clamp_camera()


## sizes that follow the pixel scale: grain, head sprites (v5.2 buildAssets)
func build_assets() -> void:
	arena_pts = rounded_rect(CX - HALF, CY - HALF, CX + HALF, CY + HALF, RC)
	if grain_tex == null:
		grain_tex = make_grain()
	if shadow_tex == null:
		shadow_tex = GradientTexture2D.new()
		shadow_tex.width = 128; shadow_tex.height = 128
		shadow_tex.fill = GradientTexture2D.FILL_RADIAL
		shadow_tex.fill_from = Vector2(0.5, 0.5); shadow_tex.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.offsets = PackedFloat32Array([0.35, 1.0])
		gr.colors = PackedColorArray([Color8(90, 75, 55, 92), Color8(90, 75, 55, 0)])
		shadow_tex.gradient = gr
	var hpc := ppc * head_scale()
	for i in range(1, MAXP + 1):
		var h: Dictionary = head_nodes[i]
		h.r = hpc * HEAD_VR * (1.08 if i == 1 else 1.0)
		h.er = hpc * HEAD_VR
		var mat: ShaderMaterial = h.mat
		mat.set_shader_parameter("r", h.r)
		mat.set_shader_parameter("c_ring", Color(Palette.DARK_CREAM) if dark else Color.WHITE)
		mat.set_shader_parameter("c_edge", pal.edge[i]); mat.set_shader_parameter("c_hi", pal.hi[i])
		mat.set_shader_parameter("c_fill", pal.fill[i]); mat.set_shader_parameter("c_body", pal.body[i])
		mat.set_shader_parameter("ring_on", 1.0 if i == 1 else 0.0)
		mat.set_shader_parameter("gloss_a", 0.42 if dark else 0.6)
		mat.set_shader_parameter("arc_a", 0.35 if dark else 0.45)
		var sh: Sprite2D = h.shadow
		sh.texture = shadow_tex
		var s := maxf(8.0, ceilf(hpc * HEAD_VR * 3.4) + 4.0)
		sh.set_meta("px", s)
		sh.visible = not dark
		(h.body as Node2D).queue_redraw(); (h.sym as Node2D).queue_redraw(); (h.eye as Node2D).queue_redraw()
	shadows.position = Vector2(0, 1.1 * ppc); lips.position = Vector2(0, 0.45 * ppc)
	trail_n.fill(-1)    # cached trail points are in pixels at the old scale
	for n in [halo, mask, ground, grain, rim]:
		(n as Node2D).queue_redraw()
	shape_rev.fill(-1)


## paper grain: 2400 barely visible specks in a 384 px tile (v5.2 grainSpr, same generator)
func make_grain() -> ImageTexture:
	var G := 384
	var img := Image.create_empty(G, G, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var k := 20240607
	var white := Color.WHITE
	var shade := Color(Palette.SHADOW_L)
	for i in 2400:
		k = lcg(k); var r := ((k & 0xFFFFFFFF) >> 8) % G
		k = lcg(k); var s := ((k & 0xFFFFFFFF) >> 8) % G
		k = lcg(k); var u := (((k & 0xFFFFFFFF) >> 8) & 255) / 255.0
		var a := 0.02 + u * 0.035
		var c := shade if (k & 0x10000) else white
		var w := 1 + (((k & 0xFFFFFFFF) >> 20) & 1)
		var hh := 1 + (((k & 0xFFFFFFFF) >> 21) & 1)
		for yy in hh:
			for xx in w:
				var px := (r + xx) % G
				var py := (s + yy) % G
				if r + xx >= G or s + yy >= G:
					continue
				var dst := img.get_pixel(px, py)
				img.set_pixel(px, py, blend_over(dst, Color(c.r, c.g, c.b, a)))
	return ImageTexture.create_from_image(img)


static func lcg(k: int) -> int:
	var v := ((k & 0xFFFFFFFF) * 1664525 + 1013904223) & 0xFFFFFFFF
	return v - 0x100000000 if v >= 0x80000000 else v


static func blend_over(d: Color, s: Color) -> Color:
	var oa := s.a + d.a * (1.0 - s.a)
	if oa <= 0.0:
		return Color(0, 0, 0, 0)
	return Color((s.r * s.a + d.r * d.a * (1.0 - s.a)) / oa, (s.g * s.a + d.g * d.a * (1.0 - s.a)) / oa, (s.b * s.a + d.b * d.a * (1.0 - s.a)) / oa, oa)


func rounded_rect(x0: float, y0: float, x1: float, y1: float, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [[x1 - r, y0 + r, -PI / 2], [x1 - r, y1 - r, 0.0], [x0 + r, y1 - r, PI / 2], [x0 + r, y0 + r, PI]]
	for c in corners:
		for s in 25:
			var a: float = c[2] + s * (PI / 2) / 24
			pts.append(Vector2(c[0] + cos(a) * r, c[1] + sin(a) * r))
	return pts


func head_scale() -> float:
	return sqrt(ZOOMS[zoom_lvl])


# ---------------------------------------------------------------- run flow

func start_game() -> void:
	var seed := (int(Time.get_unix_time_from_system() * 1000.0) & 0x7fffffff) ^ (randi() & 0x7fffffff)
	if fixed_seed >= 0: seed = fixed_seed
	# the game always uses the v6 respawn rule; revenge: last run's killer starts in slot 2 with a skull.
	# Test runs leave out the quiet difficulty and the grudge, so they stay comparable.
	if bench_on:
		sim.reset(seed, {"mode": game_mode, "hold": true, "respawn": 1, "speed": GAME_SPEED})
	else:
		sim.reset(seed, {"mode": store.mode, "skill": store.skill[store.mode], "revenge": store.rev, "hold": true, "respawn": 1, "speed": GAME_SPEED})
	apply_palette()
	state = "playing"; paused = false; acc = 0.0; last_us = Time.get_ticks_usec(); time_scale = 1.0; dying_ms = 0.0
	pend_tick.clear(); pend_ang.clear(); touch_id = -1; stick = false; touches.clear()
	zoom_lvl = 0; zoom_k = 1.0; zoom_from = 1.0; zoom_t = 1.0
	sq.fill(0); sq_v.fill(0); turn_s.fill(0); sq_tick = 0
	for i in range(1, MAXP + 1): face[i] = sim.p_ang(i); sq_ang[i] = sim.p_ang(i)
	ease_on = false; ease_v = 0.0
	cap_on.fill(0); trail_n.fill(-1)
	fade_on.fill(0); rip_on.fill(0); part_life.fill(0); part_next = 0; shake = 0.0
	for i in range(1, MAXP + 1):
		RenderingServer.canvas_item_clear(fade_ci[i]); RenderingServer.canvas_item_clear(flash_ci[i])
	for k in RIP_N: RenderingServer.canvas_item_clear(rip_ci[k])
	if big_land:
		var px0 := int(sim.p_x(1)); var py0 := int(sim.p_y(1))
		sim.set_rect(1, px0 - 59, py0 - 55, px0 + 59, py0 + 54)
	cam = Vector2(sim.p_x(1), sim.p_y(1))
	drv_k = 0; drv_phase = 0
	resize()
	info_label.visible = bench_on and info_label.visible
	new_best = false; pb_base = store.rec_of(store.mode).bestScore; punch = false
	hud_ui.new_run()
	hud_ui.show_screen("play")
	hud_ui.show_pause(false)
	set_tools(false)
	# the rival under the skull is introduced in the feed: its symbol, its name, what happened
	var rl: int = sim.run_info().rev_look
	if rl > 1 and not bench_on:
		hud_ui.feed_push(Hud.NAMES[rl] + " ate you last run", "", Time.get_ticks_msec(), 2, 0)
	hud_ui.update_hud(0, true, sim.score(), false); hud_ui.update_board(0, true, RANK_FROM); hud_ui.feed_tick(0)


func finish_game() -> void:
	state = "over"
	if diag.on:
		diag.died()
		notes += "[death, restart] "
		diag_restart()
		return
	if bench_on:
		bench_finish()
		return
	time_scale = 1.0; pend_tick.clear(); pend_ang.clear(); touch_id = -1; stick = false
	over_at = Time.get_ticks_msec()
	var r := record_run(true)
	var rec := store.rec_of(r.mode)
	rinfo = sim.run_info()
	var eaten: bool = rinfo.over_by_look > 1
	paused = false
	sound.trail_cut()
	hud_ui.show_over(r, rec, eaten, rinfo.over_by, rinfo.over_by_look, sim.get_over_cause(), rinfo.over_margin)


## the colours of this run: slot -> look -> palette, in the current theme (v5.2 applyPalette)
func apply_palette() -> void:
	var looks := PackedInt32Array()
	looks.resize(MAXP + 1)
	for i in range(1, MAXP + 1):
		looks[i] = sim.p_look(i)
	pal.apply(dark, looks)
	RenderingServer.set_default_clear_color(pal.out)


## the dark switch: every colour, the cached land, the screens (v5.2 applyTheme)
func apply_theme() -> void:
	apply_palette()
	rip_on.fill(0)
	for k in RIP_N: RenderingServer.canvas_item_clear(rip_ci[k])
	resize()
	hud_ui.update_menu(store)
	hud_ui.feed_dirty = true
	# the HUD was rebuilt in the new colours: put the run's score, top five and feed back at once (switching theme on
	# the pause screen used to leave them blank until resume)
	if state == "playing" or state == "dying":
		var now := Time.get_ticks_msec()
		update_hud(now, true); hud_ui.update_board(now, true, RANK_FROM); hud_ui.feed_tick(now)


## writes a run into the records of its mode. A run that ended in a death (full) also feeds the quiet difficulty and
## the grudge for the next run; a run quit from the pause screen keeps only its personal bests. (v5.2 recordRun)
func record_run(full: bool) -> Dictionary:
	rinfo = sim.run_info()
	var mode: int = rinfo.mode
	var rec := store.rec_of(mode)
	var sc: int = sim.score()
	var secs: float = sim.seconds()
	var kills: int = sim.p_kills(1)
	var streak: int = rinfo.best_combo
	var rank := hud_ui.best_rank if hud_ui.best_rank > 0 else hud_ui.last_rank
	var of := hud_ui.best_of if hud_ui.best_rank > 0 else hud_ui.last_of
	if not is_finite(secs): secs = 0.0
	var r := {"mode": mode, "sc": sc, "secs": secs, "kills": kills, "streak": streak, "rank": rank, "of": of, "oldBest": rec.bestScore,
		"isBest": sc > rec.bestScore, "nbRank": rank > 0 and (rec.bestRank == 0 or rank < rec.bestRank),
		"nbKills": kills > rec.bestKills, "nbTime": secs > rec.bestTime, "nbStreak": streak > rec.bestCombo}
	if r.isBest: rec.bestScore = sc
	if r.nbRank: rec.bestRank = rank
	if r.nbKills: rec.bestKills = kills
	if r.nbTime: rec.bestTime = secs
	if r.nbStreak: rec.bestCombo = streak
	if full:
		store.update_skill(mode, secs >= 45.0 and int(rinfo.human_caps) >= 3)
		store.rev = int(rinfo.over_by_look) if int(rinfo.over_by_look) > 1 else 0    # who to get even with next run
	store.save()
	return r


func show_home() -> void:
	state = "menu"; paused = false
	hud_ui.show_screen("start")
	hud_ui.update_menu(store)
	set_tools(true)


## leaving a run from the pause screen: a death that was still playing out counts in full; a live run keeps its bests
## (a run whose clock never started, because he never steered, is not recorded). (v5.2 goHome)
func go_home() -> void:
	if state == "dying": record_run(true)
	elif state == "playing" and not sim.is_hold() and sim.p_alive(1): record_run(false)
	rip_on.fill(0)
	for k in RIP_N: RenderingServer.canvas_item_clear(rip_ci[k])
	sound.trail_cut()
	show_home()


func pause() -> void:
	if (state != "playing" and state != "dying") or paused or bench_on:
		return
	paused = true; pend_tick.clear(); pend_ang.clear(); touch_id = -1; stick = false; touches.clear()
	sound.trail_cut()
	hud_ui.show_pause(true); hud_ui.show_hint(false)


func resume() -> void:
	if not paused:
		return
	paused = false; last_us = Time.get_ticks_usec(); pend_tick.clear(); pend_ang.clear(); touch_id = -1; stick = false
	hud_ui.show_pause(false)


## Android back: true = handled, false = leave the app (v5.2 back())
func back() -> bool:
	if bench_on:
		return true
	if (state == "playing" or state == "dying") and not paused:
		pause(); return true
	if paused or state == "over":
		go_home(); return true
	if info_label.visible:
		info_label.visible = false; return true
	return false


## the Test, Ease and Benchmark buttons are developer tools: debug builds only (never in the shared release)
func set_tools(on: bool) -> void:
	for b in [test_button, ease_button, bench_button]: (b as Button).visible = on and OS.is_debug_build()


# ---------------------------------------------------------------- input (v5.2 pushInput / steerTo / touch handlers)

func push_input(ang: float) -> void:
	if state != "playing" or paused:
		return
	var el := (Time.get_ticks_usec() - last_us) / 1000.0
	if last_us < 0 or not (el >= 0.0): el = 0.0
	if el > 250.0: el = 250.0
	var tick: int = sim.get_tick() + int(floor((acc + el * time_scale) / STEP_MS))
	var n := pend_tick.size()
	if n > 0 and pend_tick[n - 1] >= tick:
		pend_ang[n - 1] = ang
		return
	if n >= 16:
		pend_tick.remove_at(0); pend_ang.remove_at(0)
	pend_tick.append(tick); pend_ang.append(ang)


func apply_inputs() -> void:
	var t: int = sim.get_tick()
	var i := 0
	while i < pend_tick.size():
		if pend_tick[i] <= t:
			var target: float = sim.p_ang(1) if pend_ang[i] == HOLD else pend_ang[i]
			if steer_ease <= 0.0:
				sim.set_steer(1, target)    # exactly v5.2
			else:
				ease_target = target; ease_on = true; ease_coast = pend_ang[i] == HOLD
			pend_tick.remove_at(i); pend_ang.remove_at(i)
		else:
			i += 1
	if ease_on and steer_ease > 0.0 and sim.p_alive(1):
		ease_step()


## B: instead of turning at full rate the instant the stick moves, the turn speeds up over a few hundredths of a
## second and slows down as the heading reaches the stick's direction. The sim still gets an ordinary heading each
## step (never more than its own turn limit away), so its rules are untouched.
## A damped spring on the turn speed: time constant tau, slow-down zone 12 * tau radians (damping ratio about 0.7).
func ease_step() -> void:
	var tau := 0.06 * steer_ease
	var zone := 12.0 * tau
	var ang: float = sim.p_ang(1)
	if ease_coast:
		ease_v *= exp(-DT / tau)
		if absf(ease_v) < 0.05:
			ease_v = 0.0; ease_on = false
		sim.set_steer(1, ang + ease_v * DT)
		return
	var d := wrapa(ease_target - ang)
	var want := clampf(TURN * d / zone, -TURN, TURN)
	ease_v += (want - ease_v) * (1.0 - exp(-DT / tau))
	ease_v = clampf(ease_v, -TURN, TURN)
	sim.set_steer(1, ang + ease_v * DT)


func steer_to(p: Vector2) -> void:
	var d := p - st_o
	var dist := d.length()
	st_j = p
	if dist > STICK_R * css:
		st_o += d * ((dist - STICK_R * css) / dist)
	if dist < DEAD_ZONE * css:
		return
	stick = true
	push_input(atan2(d.y, d.x))


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed and not t.canceled:
			if info_label.visible and not bench_on:
				info_label.visible = false
				return
			if state != "playing" or paused or hud_ui.pause_rect().has_point(t.position):
				return
			touches[t.index] = t.position
			# a second finger never steals the steering, unless the first one is gone and its lift was lost
			if touch_id != -1 and touches.has(touch_id):
				return
			touch_id = t.index; st_o = t.position; st_j = st_o; stick = false
		else:
			# a lift or a cancelled touch (v5.2 onTouchEnd, also bound to touchcancel)
			touches.erase(t.index)
			if t.index != touch_id:
				return
			touch_id = -1
			var was := stick
			stick = false
			# another finger is still down: it takes over the stick, anchored where it is now (no jump in heading)
			for k in touches:
				touch_id = k; st_o = touches[k]; st_j = st_o
				break
			if touch_id == -1 and was:
				push_input(HOLD)    # no finger left: stop turning, keep going straight
	elif ev is InputEventScreenDrag:
		var dr := ev as InputEventScreenDrag
		touches[dr.index] = dr.position
		if dr.index == touch_id:
			steer_to(dr.position)
	elif ev is InputEventKey and ev.pressed:
		var k := (ev as InputEventKey).keycode
		var a := NAN
		if k == KEY_UP or k == KEY_W: a = -PI / 2
		elif k == KEY_RIGHT or k == KEY_D: a = 0.0
		elif k == KEY_DOWN or k == KEY_S: a = PI / 2
		elif k == KEY_LEFT or k == KEY_A: a = PI
		if not is_nan(a):
			push_input(a)
		elif k == KEY_SPACE or k == KEY_ENTER:
			if paused: resume()
			elif state == "menu" or state == "over": start_game()
		elif k == KEY_ESCAPE or k == KEY_P:
			if paused: resume()
			else: pause()


# ---------------------------------------------------------------- frame (v5.2 frame(): fixed 60 Hz steps, heads extrapolated)

func _process(_delta: float) -> void:
	if sim == null:
		return
	var t0 := Time.get_ticks_usec()
	frames += 1
	var dt_ms := (t0 - last_us) / 1000.0
	var iv := dt_ms
	last_us = t0
	if shot_at > 0: dt_ms = STEP_MS    # screenshots: one game step per frame, so every run reaches the same moment
	if not (dt_ms >= 0.0): dt_ms = 0.0
	if dt_ms > 250.0: dt_ms = 250.0
	var running := (state == "playing" or state == "dying") and not paused
	if running:
		acc += dt_ms * time_scale
		var steps := 0
		while acc >= STEP_MS and steps < 5 * TK:
			if state == "playing":
				if bench_on:
					if not diag_late: drive()
				else: apply_inputs()
			sim.step()
			acc -= STEP_MS
			steps += 1
			if state == "playing" and sim.is_over():
				state = "dying"; time_scale = 0.25; dying_ms = 0.0; pend_tick.clear(); pend_ang.clear()
		if acc >= STEP_MS: acc = fmod(acc, STEP_MS)
		prof[0] = Time.get_ticks_usec() - t0
		var tp := Time.get_ticks_usec()
		drain_events()
		prof[1] = Time.get_ticks_usec() - tp
		if state == "dying":
			dying_ms += dt_ms
			if dying_ms >= 600.0:
				finish_game()
		if running and (state == "playing" or state == "dying"):
			var now := Time.get_ticks_msec()
			update_hud(now)
			hud_ui.update_board(now, false, RANK_FROM)
			hud_ui.feed_tick(now)
			hud_ui.show_hint(state == "playing" and sim.is_hold() and sim.p_alive(1) and not bench_on)
	sound.trail_tick(state == "playing" and not paused and sim.p_alive(1) and sim.p_trail_len(1) > 0 and not bench_on,
		sim.p_trail_len(1), dt_ms / 1000.0)
	hud_ui.tick(dt_ms / 1000.0)
	alpha = acc / STEP_MS if (running and acc < STEP_MS) else 0.0
	render(dt_ms / 1000.0 if running else 0.0)
	var fw := Time.get_ticks_usec() - t0
	if fw > 3000:
		notes += "[slow frame: steps %.2f, events %.2f, lands %.2f, trails %.2f, heads %.2f, all %.2f ms] " % [prof[0] / 1000.0, prof[1] / 1000.0, prof[2] / 1000.0, prof[3] / 1000.0, prof[4] / 1000.0, fw / 1000.0]
	if diag.on:
		diag.frame(iv, (Time.get_ticks_usec() - t0) / 1000.0, ("before: " + notes_prev if notes_prev != "" else "") + ("this frame: " + notes if notes != "" else ""))
	elif bench_on and state == "playing":
		bench_sample(t0, iv)
	notes_prev = notes; notes = ""
	prof.fill(0)
	dbg_work += (Time.get_ticks_usec() - t0) / 1000.0
	dbg_n += 1
	if OS.is_debug_build() and t0 - dbg_t > 2000000:
		var vp := get_viewport().get_viewport_rid()
		print("MUNCH: fps %.1f, script %.2f ms/frame, render cpu %.2f gpu %.2f ms" % [dbg_n / ((t0 - dbg_t) / 1e6), dbg_work / maxi(1, dbg_n), RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp)])
		dbg_t = t0; dbg_work = 0.0; dbg_n = 0
	if shot_at > 0 and frames == shot_at - 3 and OS.is_debug_build():
		# screenshots of the results and pause screens (nothing is recorded or saved)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shot=") and a.ends_with("@over"):
				var fr := {"mode": 0, "sc": 1234, "isBest": true, "oldBest": 842, "rank": 2, "of": 9, "nbRank": true, "kills": 3,
					"nbKills": false, "secs": 151.0, "nbTime": true, "streak": 4, "nbStreak": false}
				var frec := {"bestRank": 1, "bestKills": 6, "bestTime": 151.0, "bestCombo": 7}
				hud_ui.show_over(fr, frec, true, 4, sim.p_look(4), 3, 1.8)
			elif a.begins_with("--shot=") and a.ends_with("@pause"):
				pause()
	if shot_at > 0 and frames == shot_at:
		save_shot()


## --shot=<png path>@<frame>[@bench] (desktop checks): saves the screen at that frame and quits
var shot_at := -1
var shot_path := ""


func parse_shot_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			var parts := a.substr(7).split("@")
			if parts.size() >= 3 and parts[2] == "bench":
				_on_bench_pressed()
				parts.remove_at(parts.size() - 1)
			shot_path = parts[0]
			shot_at = int(parts[1])


func save_shot() -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_path)
	print("MUNCH_SHOT: saved ", shot_path)
	if mouth_cam and mouth[1] is Array and not (mouth[1] as Array).is_empty():
		var q: Vector2 = mouth[1][0] / ppc    # cells
		print("MUNCH_MOUTH: %.1f %.1f" % [view_ox + q.x * cur_sppc, view_oy + q.y * cur_sppc])
	get_tree().quit()


func drain_events() -> void:
	var ev: PackedFloat32Array = sim.take_events()
	var n := ev.size() / 5
	for q in n:
		var k := q * 5
		var t := int(ev[k])
		var a := int(ev[k + 1])
		var b := int(ev[k + 2])
		var x := ev[k + 3]
		var y := ev[k + 4]
		if t == EV_CAPTURE:
			notes += "[capture] "
			if a == 1 and b > 0:
				var g: float = float(b) / sim.arena_cells() * 100.0
				Fx.vibrate(15)                                  # short buzz: loop closed
				burst(x, y, 1, 12 + mini(28, int(floor(g * 7 + 0.5))), 26 + minf(14.0, g * 3))
				on_player_capture()
			if sim.p_alive(a) and sim.get_tick() - sim.p_cap_tick(a) < 5 * TK:
				var d: Dictionary = sim.claim_shape(a)
				RenderingServer.canvas_item_clear(flash_ci[a])
				if not d.is_empty():
					shape_us_max = maxi(shape_us_max, int(d.us))
					var pv := px(d.v)
					RenderingServer.canvas_item_add_triangle_array(flash_ci[a], d.i, pv, PackedColorArray([pal.glow[a] if dark else Color.WHITE]))
					cap_ppc[a] = ppc
					cap_on[a] = 1
					start_ripple(a, pv, d.i, Vector2(x, y))
				else:
					cap_on[a] = 0
				cap_at[a] = sim.p_cap_tick(a)
		elif t == EV_KILL:
			var rev := a == 1 and q + 1 < n and int(ev[k + 5]) == EV_REVENGE
			on_kill(a, b, rev)
			if a == 1:
				Fx.vibrate_pattern([40, 30, 90]); burst(x, y, b, 22, 38)    # heavier pattern: a kill
		elif t == EV_REVENGE:
			Fx.snd("good")
		elif t == EV_DEATH:
			notes += "[death %d] " % a
			if a == 1:
				Fx.vibrate(120); burst(x, y, 1, 34, 42); shake = 1.0; Fx.snd("death")
			else:
				burst(x, y, a, 12, 26)


## the score chip; passing the personal best of this mode is said once, as a line in the feed (v5.2 updateHud)
func update_hud(now: int, force := false) -> void:
	if not force and now - hud_ui.hud_at < 250:
		return
	var sc: int = sim.score()
	hud_ui.update_hud(now, force, sc, punch)
	punch = false
	if pb_base > 0 and not new_best and sc > pb_base and state == "playing" and not bench_on:
		new_best = true
		hud_ui.feed_push("New best score!", "me", now, 0, 0)
		Fx.vibrate_pattern([20, 30, 20, 30, 60]); Fx.snd("good")


func on_player_capture() -> void:
	var cb: int = sim.get_combo()
	Fx.snd("pop", cb)
	punch = true                                # the score chip punches when its number changes (next HUD update)
	if cb >= 2: hud_ui.combo_pop(cb)
	hud_ui.hud_at = -1000000000; hud_ui.board_at = -1000000000


func on_kill(killer: int, victim: int, rev: bool) -> void:
	var now := Time.get_ticks_msec()
	hud_ui.feed_push(hud_ui.feed_text(sim.p_look(killer), sim.p_look(victim), rev), "me" if killer == 1 else ("bad" if victim == 1 else ""), now, killer, victim)
	if killer == 1:
		Fx.snd("crunch")
		punch = true; hud_ui.hud_at = -1000000000; hud_ui.board_at = -1000000000


# ---------------------------------------------------------------- effects (v5.2 burst / updateParticles / startRipple)

func burst(wx: float, wy: float, col: int, count: int, speed: float) -> void:
	for i in count:
		var k := part_next; part_next = (part_next + 1) % NPART
		var a := randf() * 6.2832
		var v := speed * (0.35 + randf() * 0.65)
		part_x[k] = wx; part_y[k] = wy; part_vx[k] = cos(a) * v; part_vy[k] = sin(a) * v
		part_max[k] = 0.35 + randf() * 0.4; part_life[k] = part_max[k]; part_col[k] = col; part_size[k] = 0.45 + randf() * 0.5


func update_particles(dt: float) -> void:
	var damp := pow(0.93, dt * 60.0)
	RenderingServer.canvas_item_clear(part_ci)
	var vx0 := cam.x - vw; var vx1 := cam.x + vw; var vy0 := cam.y - vh; var vy1 := cam.y + vh
	for i in NPART:
		if part_life[i] <= 0.0:
			continue
		part_life[i] -= dt
		part_x[i] += part_vx[i] * dt; part_y[i] += part_vy[i] * dt
		part_vx[i] *= damp; part_vy[i] *= damp
		if part_life[i] <= 0.0 or part_x[i] < vx0 or part_x[i] > vx1 or part_y[i] < vy0 or part_y[i] > vy1:
			continue
		var a: float = minf(1.0, part_life[i] / part_max[i])
		RenderingServer.canvas_item_add_circle(part_ci, Vector2(part_x[i], part_y[i]) * ppc, part_size[i] * (0.25 + 0.75 * a) * ppc, pal.deep[part_col[i]], true)


## the old picture over the new land, with a hole growing from where the loop closed (v5.2 startRipple). v5.2 copies
## the cached picture; here the claimed shape is drawn in the paper colour (land taken from a rival shows paper for
## those 0.3 s instead of the rival's colour).
func start_ripple(id: int, pv: PackedVector2Array, idx: PackedInt32Array, e: Vector2) -> void:
	var slot := 0 if id == 1 else (1 if rip_on[1] == 0 else (2 if rip_on[2] == 0 else -1))
	if slot < 0 or pv.size() < 3:
		return
	var r := Rect2(pv[0], Vector2.ZERO)
	for v in pv: r = r.expand(v)
	var vis := Rect2((cam - Vector2(vw, vh)) * ppc, Vector2(vw, vh) * 2.0 * ppc)
	if not r.grow(3 * ppc).intersects(vis) or (slot > 0 and r.size.x * r.size.y > 1200000.0):
		return
	var c := e * ppc
	var mx := 0.0
	for k in 4:
		var corner := Vector2(r.end.x if k & 1 else r.position.x, r.end.y if k & 2 else r.position.y)
		mx = maxf(mx, corner.distance_to(c))
	var ci := rip_ci[slot]
	RenderingServer.canvas_item_clear(ci)
	RenderingServer.canvas_item_add_triangle_array(ci, idx, pv, PackedColorArray([pal.ground]))
	RenderingServer.canvas_item_set_transform(ci, Transform2D.IDENTITY)
	rip_on[slot] = 1; rip_t0[slot] = sim.get_tick(); rip_c[slot] = c; rip_max[slot] = mx + ppc; rip_ppc[slot] = ppc
	rip_mat[slot].set_shader_parameter("center", c)
	rip_mat[slot].set_shader_parameter("band", 0.7 * ppc)
	rip_mat[slot].set_shader_parameter("radius", 0.0)


func update_ripples() -> void:
	for k in RIP_N:
		if rip_on[k] == 0:
			continue
		var a: float = (sim.get_tick() + alpha - rip_t0[k]) / RIPPLE_TICKS
		if not (a >= 0.0 and a < 1.0):
			rip_on[k] = 0
			RenderingServer.canvas_item_clear(rip_ci[k])
			continue
		rip_mat[k].set_shader_parameter("radius", (1.0 - (1.0 - a) * (1.0 - a)) * rip_max[k])
		var fs := ppc / rip_ppc[k]
		RenderingServer.canvas_item_set_transform(rip_ci[k], Transform2D(0.0, Vector2(fs, fs), 0.0, Vector2.ZERO))


func head_pos(i: int) -> Vector2:
	var x: float = sim.p_x(i)
	var y: float = sim.p_y(i)
	if sim.p_alive(i):
		var s: float = sim.p_speed(i) * DT * alpha
		var a: float = sim.p_ang(i)
		x += cos(a) * s; y += sin(a) * s
	return Vector2(x, y)


func clamp_camera() -> void:
	var lo := CX - HALF - CAM_PAD + vw / 2
	var hi := CX + HALF + CAM_PAD - vw / 2
	cam.x = CX if lo > hi else clampf(cam.x, lo, hi)
	lo = CY - HALF - CAM_PAD + ANCHOR_Y * vh
	hi = CY + HALF + CAM_PAD - (1 - ANCHOR_Y) * vh
	cam.y = CY if lo > hi else clampf(cam.y, lo, hi)


func zoom_for(peak: float) -> int:
	return 3 if peak >= ZOOM_AT[2] else (2 if peak >= ZOOM_AT[1] else (1 if peak >= ZOOM_AT[0] else 0))


func start_zoom(lvl: int) -> void:
	print("MUNCH: zoom step to %d at frame %d" % [lvl, frames])
	var view := ppc * zoom_k
	zoom_lvl = lvl
	ppc = ppc_base / ZOOMS[lvl]
	zoom_from = view / ppc; zoom_k = zoom_from; zoom_t = 0.0
	build_assets()


func render(dt: float) -> void:
	var in_run := state == "playing" or state == "dying"
	if in_run:
		var k := zoom_for(sim.get_peak())
		if k > zoom_lvl: start_zoom(k)
	if zoom_k > 1.0:
		zoom_t += (dt if in_run else 0.02) / ZOOM_SECS
		if zoom_t >= 1.0:
			zoom_t = 1.0; zoom_k = 1.0
		else:
			var e := zoom_t * zoom_t * (3 - 2 * zoom_t)
			zoom_k = 1 + (zoom_from - 1) * (1 - e)
	var z := zoom_k
	var sppc := ppc * z
	cur_sppc = sppc
	vw = bw / sppc; vh = bh / sppc
	rinfo = sim.run_info()
	if in_run:
		var kf := 1.0 - exp(-CAM_K * dt)
		var tc := head_pos(1) + Vector2(cos(face[1]), sin(face[1])) * CAM_LEAD
		# death by a rival who was off the screen: during the slow-motion moment the camera slides just far enough to
		# bring the killer into view (v5.2)
		var kq: int = rinfo.over_by
		if state == "dying" and kq > 1 and sim.p_alive(kq):
			tc = head_pos(1)
			var kx: float = sim.p_x(kq); var ky: float = sim.p_y(kq)
			var m := minf(10.0, vw / 5.0)
			var e := vw / 2.0 - m
			tc.x = clampf(tc.x, kx - e, kx + e)
			e = (1.0 - ANCHOR_Y) * vh - m
			if tc.y < ky - e: tc.y = ky - e
			e = ANCHOR_Y * vh - maxf(m, minf(0.4, HUD_CSS * css / bh) * vh)
			if tc.y > ky + e: tc.y = ky + e
			kf = 1.0 - exp(-7.0 * dt)
		cam += (tc - cam) * kf
	if mouth_cam and cam_force.x < 0.0: cam_force = head_pos(1)
	if cam_force.x >= 0.0: cam = cam_force
	if follow > 0 and sim.p_alive(follow): cam = head_pos(follow)
	clamp_camera()
	view_ox = bw / 2 - cam.x * sppc
	view_oy = ANCHOR_Y * bh - cam.y * sppc
	if shake > 0.01:
		shake_ph += dt * 60.0
		view_ox += sin(shake_ph * 1.7) * 5 * css * shake; view_oy += cos(shake_ph * 2.3) * 5 * css * shake
		shake *= exp(-6.0 * dt)
	else:
		shake = 0.0
	view_ox = roundf(view_ox); view_oy = roundf(view_oy)
	world.transform = Transform2D(0.0, Vector2(z, z), 0.0, Vector2(view_ox, view_oy))
	parts.transform = world.transform
	var tp := Time.get_ticks_usec()
	sync_shapes()
	prof[2] = Time.get_ticks_usec() - tp
	var tick: int = sim.get_tick()
	# land of the dead fading back to neutral
	for i in range(1, MAXP + 1):
		if fade_on[i] == 0:
			continue
		var fa := 1.0 - float(tick - fade_at[i]) / FADE_TICKS
		if not (fa > 0.0) or fa > 1.0:
			fade_on[i] = 0
			RenderingServer.canvas_item_clear(fade_ci[i])
			continue
		RenderingServer.canvas_item_set_modulate(fade_ci[i], Color(1, 1, 1, fa * 0.75))
		var ffs: float = ppc / fade_ppc[i]
		RenderingServer.canvas_item_set_transform(fade_ci[i], Transform2D(0.0, Vector2(ffs, ffs), 0.0, Vector2.ZERO))
	update_ripples()
	# the flash of freshly claimed land
	for i in range(1, MAXP + 1):
		if cap_on[i] == 0:
			continue
		var a := 1.0 - (tick + alpha - cap_at[i]) / WAVE_TICKS
		if not (a > 0.0) or a > 1.0 or not sim.p_alive(i):
			cap_on[i] = 0
			RenderingServer.canvas_item_clear(flash_ci[i])
			continue
		RenderingServer.canvas_item_set_modulate(flash_ci[i], Color(1, 1, 1, a * a * (0.4 if dark else 0.6)))
		var fs: float = ppc / cap_ppc[i] if cap_ppc[i] > 0.0 else 1.0
		RenderingServer.canvas_item_set_transform(flash_ci[i], Transform2D(0.0, Vector2(fs, fs), 0.0, Vector2.ZERO))
	tp = Time.get_ticks_usec()
	update_trails()
	prof[3] = Time.get_ticks_usec() - tp
	tp = Time.get_ticks_usec()
	update_heads(z, sppc, tick, dt)
	prof[4] = Time.get_ticks_usec() - tp
	update_particles(dt)
	skull.queue_redraw()
	ring.queue_redraw()
	stick_node.queue_redraw()


## rebuilds the outlines of players whose land changed (v5.2 syncShapes)
## Land redraws have a time budget per frame: after LAND_BUDGET_US of them (at least one, the player's own first), the
## rest wait for the next frame, so several big lands changing at once never make one long frame.
const LAND_BUDGET_US := 1500


func sync_shapes() -> void:
	var t_start := Time.get_ticks_usec()
	for i in range(1, MAXP + 1):
		var rev: int = sim.p_rev(i)
		if shape_rev[i] == rev:
			continue
		if i > 1 and Time.get_ticks_usec() - t_start > LAND_BUDGET_US:
			notes += "[land %d waits a frame] " % i
			continue
		shape_rev[i] = rev
		RenderingServer.canvas_item_clear(shadow_ci[i]); RenderingServer.canvas_item_clear(lip_ci[i]); RenderingServer.canvas_item_clear(top_ci[i])
		if not sim.p_alive(i) or sim.p_land(i) <= 0:
			# just died: the land fades back to neutral over FADE_TICKS (v5.2 fadeShape)
			if last_fill_v[i].size() > 0 and sim.get_tick() - sim.p_death_tick(i) < FADE_TICKS:
				RenderingServer.canvas_item_clear(fade_ci[i])
				RenderingServer.canvas_item_add_triangle_array(fade_ci[i], last_fill_i[i], last_fill_v[i], PackedColorArray([pal.fill[i]]))
				fade_on[i] = 1; fade_at[i] = sim.p_death_tick(i); fade_ppc[i] = ppc
			last_fill_v[i] = PackedVector2Array(); last_fill_i[i] = PackedInt32Array()
			continue
		var tl0 := Time.get_ticks_usec()
		var d: Dictionary = sim.land_shape(i)
		var tl1 := Time.get_ticks_usec()
		if d.is_empty():
			continue
		shape_us_max = maxi(shape_us_max, int(d.us))
		if diag.on: notes += "[land %d redrawn, %d points, %.2f ms (call %.2f)] " % [i, d.v.size(), int(d.us) / 1000.0, (tl1 - tl0) / 1000.0]
		var v: PackedVector2Array = px(d.v)
		var idx: PackedInt32Array = d.i
		last_fill_v[i] = v; last_fill_i[i] = idx
		var lens: PackedInt32Array = d.l
		var shc := pal.shadow
		if not mesh_lines:
			draw_land_old(i, v, idx, lens)
			continue
		# each layer is one ready-made mesh (C++ MunchMesh): Godot's own smoothed lines cost too much on big lands
		var sa := Color(shc, 0.14 if dark else 0.07)
		mesher.draw(shadow_ci[i], v, lens, true, idx, PackedFloat32Array([1, 0, shc.r, shc.g, shc.b, 0.35 if dark else 0.16, 0, 0,
			0, 1.6 * ppc, sa.r, sa.g, sa.b, sa.a, -1, 0, 0, 0.8 * ppc, sa.r, sa.g, sa.b, sa.a, -1, 0]))
		var lc: Color = pal.lip[i]
		mesher.draw(lip_ci[i], v, lens, true, idx, PackedFloat32Array([1, 0, lc.r, lc.g, lc.b, lc.a, 0, 0,
			0, 1.0, lc.r, lc.g, lc.b, lc.a, -1, 0]))    # a one-pixel smoothed rim on the lip, standing in for edge smoothing
		var tl2 := Time.get_ticks_usec()
		if edge_style == "C":
			land_loops[i] = loop_list(v, lens)
			var ec: Color = pal.edge[i]; var tc: Color = pal.cases[i]; var fc: Color = pal.fill[i]
			# dark line, light line just inside it, the fill, then a one-pixel smoothed line in the fill colour that hides
			# the fill's own unsmoothed border
			mesher.draw(top_ci[i], v, lens, true, idx, PackedFloat32Array([0, 2.0 * (C_DARK + C_LIGHT) * ppc, ec.r, ec.g, ec.b, ec.a, -1, 0,
				0, 2.0 * C_LIGHT * ppc, tc.r, tc.g, tc.b, tc.a, -1, 0, 1, 0, fc.r, fc.g, fc.b, fc.a, 0, 0, 0, 1.0, fc.r, fc.g, fc.b, fc.a, -1, 0]))
			if diag.on: notes += "[land %d: shadow+lip %.2f, top %.2f, all %.2f ms] " % [i, (tl2 - tl1) / 1000.0, (Time.get_ticks_usec() - tl2) / 1000.0, (Time.get_ticks_usec() - tl0) / 1000.0]
			continue
		var loops := loop_list(v, lens)
		if edge_style == "B":
			# casing style, like the trail: dark rim line, white casing, then the coloured edge, all outside the fill
			for lp in loops:
				RenderingServer.canvas_item_add_polyline(top_ci[i], lp, PackedColorArray([Color(pal.rimline, 0.75 if dark else 0.85)]), 1.9 * ppc, true)
			for lp in loops:
				RenderingServer.canvas_item_add_polyline(top_ci[i], lp, PackedColorArray([pal.cases[i]]), 1.4 * ppc, true)
		RenderingServer.canvas_item_add_triangle_array(top_ci[i], idx, v, PackedColorArray([pal.fill[i]]))
		for lp in loops:
			RenderingServer.canvas_item_add_polyline(top_ci[i], lp, PackedColorArray([pal.edge[i]]), EDGE_W * ppc, true)


## the land layers drawn with Godot's own smoothed polylines (the older way; kept for the Test's comparison row)
func draw_land_old(i: int, v: PackedVector2Array, idx: PackedInt32Array, lens: PackedInt32Array) -> void:
	var loops := loop_list(v, lens)
	var shc := pal.shadow
	RenderingServer.canvas_item_add_triangle_array(shadow_ci[i], idx, v, PackedColorArray([Color(shc, 0.35 if dark else 0.16)]))
	for lp in loops:
		RenderingServer.canvas_item_add_polyline(shadow_ci[i], lp, PackedColorArray([Color(shc, 0.14 if dark else 0.07)]), 1.6 * ppc, true)
		RenderingServer.canvas_item_add_polyline(shadow_ci[i], lp, PackedColorArray([Color(shc, 0.14 if dark else 0.07)]), 0.8 * ppc, true)
	RenderingServer.canvas_item_add_triangle_array(lip_ci[i], idx, v, PackedColorArray([pal.lip[i]]))
	for lp in loops:
		RenderingServer.canvas_item_add_polyline(lip_ci[i], lp, PackedColorArray([pal.lip[i]]), 1.0, true)
	land_loops[i] = loops
	for lp in loops:
		RenderingServer.canvas_item_add_polyline(top_ci[i], lp, PackedColorArray([pal.edge[i]]), 2.0 * (C_DARK + C_LIGHT) * ppc, true)
	for lp in loops:
		RenderingServer.canvas_item_add_polyline(top_ci[i], lp, PackedColorArray([pal.cases[i]]), 2.0 * C_LIGHT * ppc, true)
	RenderingServer.canvas_item_add_triangle_array(top_ci[i], idx, v, PackedColorArray([pal.fill[i]]))
	for lp in loops:
		RenderingServer.canvas_item_add_polyline(top_ci[i], lp, PackedColorArray([pal.fill[i]]), 1.0, true)


func add_mesh(ci: RID, m: Dictionary) -> void:
	RenderingServer.canvas_item_add_triangle_array(ci, m.i, m.v, m.c)


func loop_list(v: PackedVector2Array, lens: PackedInt32Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var o := 0
	for m in lens:
		var lp := v.slice(o, o + m)
		lp.append(v[o])
		out.append(lp)
		o += m
	return out


## v5.2's trail: four round-capped strokes (rim, case, line, core). Drawn as smoothed polylines plus smoothed end
## discs: Line2D's round joins are not smoothed without MSAA. Trail points are dense, so the strip turns smoothly.
const TRAIL_W := [3.6, 3.1, 2.2, 0.7]

func update_trails() -> void:
	for i in range(1, MAXP + 1):
		var ci := trail_ci[i]
		var on: bool = sim.p_alive(i) and sim.p_trail_len(i) > 0 and sim.p_pts_n(i) > 0
		if not on:
			if trail_on[i] != 0:
				RenderingServer.canvas_item_clear(ci)
				trail_on[i] = 0
			trail_n[i] = -1
			continue
		var n: int = sim.p_pts_n(i)
		if n != trail_n[i]:
			trail_pts[i] = px(sim.p_trail_points(i))
			trail_n[i] = n
		var pts := trail_pts[i].duplicate()
		pts.append(head_pos(i) * ppc)
		var cols := [Color(pal.rimline, 0.75 if dark else 0.85), pal.cases[i], pal.deep[i], pal.fill[i]]
		var widths: Array = TRAIL_W
		if edge_style == "A":
			# dark edge style, like the land: the coloured edge line round a fill-coloured core, no casing
			cols = [pal.edge[i], pal.fill[i]]
			widths = [2.2, 2.2 - 2 * EDGE_W]
		RenderingServer.canvas_item_clear(ci)
		trail_on[i] = 1
		if edge_style == "C":
			draw_trail_c(i, ci, pts)
			continue
		var p0 := pts[0]
		var p1 := pts[pts.size() - 1]
		for k in widths.size():
			var w: float = widths[k] * ppc
			var c: Color = cols[k]
			var cc := PackedColorArray([c])
			RenderingServer.canvas_item_add_circle(ci, p0, w * 0.5, c, true)
			RenderingServer.canvas_item_add_circle(ci, p1, w * 0.5, c, true)
			if pts.size() >= 2:
				RenderingServer.canvas_item_add_polyline(ci, pts, cc, w, true)


## Style C trail: dark line, light line, fill core, starting flat at the land edge so it reads as part of the land.
## The trail's dark and light lines start just outside the land's light line, so the two light lines meet in a clean
## corner; the core starts a little inside the land and covers the land's edge across the mouth.
func draw_trail_c(i: int, ci: RID, pts: PackedVector2Array) -> void:
	var wd := C_TRAIL * ppc
	var wl := (C_TRAIL - 2.0 * C_DARK) * ppc
	var wc := (C_TRAIL - 2.0 * (C_DARK + C_LIGHT)) * ppc
	var tip := pts[pts.size() - 1]
	var m := find_mouth(i, pts[0])
	var body := pts
	var core := pts
	if not m.is_empty():
		var q: Vector2 = m[0]
		# direction the trail leaves in; skip trail points not yet clear of the land's light line
		var k := 0
		while k < pts.size() - 1 and pts[k].distance_to(q) < 1.0 * ppc: k += 1
		var dirv := (pts[k] - q).normalized()
		k = 0
		while k < pts.size() - 1 and (pts[k] - q).dot(dirv) < (C_LIGHT + 0.3) * ppc: k += 1
		body = PackedVector2Array([q + dirv * C_LIGHT * ppc]); body.append_array(pts.slice(k))
		core = PackedVector2Array([q - dirv * (C_DARK + C_LIGHT + 0.2) * ppc, q]); core.append_array(body)
	if mesh_lines:
		draw_trail_mesh(i, ci, pts, m, wd, wl, wc, tip)
		return
	if m.is_empty():
		RenderingServer.canvas_item_add_circle(ci, pts[0], wd * 0.5, pal.edge[i], true)
	RenderingServer.canvas_item_add_circle(ci, tip, wd * 0.5, pal.edge[i], true)
	if body.size() >= 2: RenderingServer.canvas_item_add_polyline(ci, body, PackedColorArray([pal.edge[i]]), wd, true)
	if m.is_empty():
		RenderingServer.canvas_item_add_circle(ci, pts[0], wl * 0.5, pal.cases[i], true)
	RenderingServer.canvas_item_add_circle(ci, tip, wl * 0.5, pal.cases[i], true)
	if body.size() >= 2: RenderingServer.canvas_item_add_polyline(ci, body, PackedColorArray([pal.cases[i]]), wl, true)
	if m.is_empty(): RenderingServer.canvas_item_add_circle(ci, pts[0], wc * 0.5, pal.fill[i], true)
	RenderingServer.canvas_item_add_circle(ci, tip, wc * 0.5, pal.fill[i], true)
	if core.size() >= 2: RenderingServer.canvas_item_add_polyline(ci, core, PackedColorArray([pal.fill[i]]), wc, true)


## Style C trail as one shape with its land, at any exit angle. Near the mouth the trail is drawn in the land's own
## layer order: trail dark line, the land's light line (the edge piece round the mouth), trail light line, the land's
## fill (a patch: the land inside a circle round the mouth), trail core. Painting layer by layer like this gives the
## outline of land and trail together, so the trail's lines turn into the land's lines with no square cut-off or notch,
## whatever the angle (the old flat start only lined up when the trail left straight out).
func draw_trail_mesh(i: int, ci: RID, pts: PackedVector2Array, m: Array, wd: float, wl: float, wc: float, tip: Vector2) -> void:
	var ec: Color = pal.edge[i]; var lc: Color = pal.cases[i]; var fc: Color = pal.fill[i]
	var body := pts
	var piece := PackedVector2Array()
	var patch := PackedVector2Array()
	var pidx := PackedInt32Array()
	if not m.is_empty():
		var q: Vector2 = m[0]
		piece = m[1]; patch = m[2]; pidx = m[3]
		var k := 0
		while k < pts.size() - 1 and pts[k].distance_to(q) < 1.0 * ppc: k += 1
		var d := pts[k] - q
		if d.length() > 0.05 * ppc:
			# start a little inside the land, so the core joins the land fill with no gap
			body = PackedVector2Array([q - d.normalized() * 1.2 * ppc, q]); body.append_array(pts.slice(k))
	var all := body.duplicate(); all.append_array(piece); all.append_array(patch)
	var off := body.size() + piece.size()
	var fidx := PackedInt32Array()
	for t in pidx: fidx.append(t + off)
	var ops := PackedFloat32Array()
	var start_disc := m.is_empty()
	# trail dark line (with round ends)
	ops.append_array([2, wd, ec.r, ec.g, ec.b, ec.a, tip.x, tip.y])
	if start_disc: ops.append_array([2, wd, ec.r, ec.g, ec.b, ec.a, body[0].x, body[0].y])
	if body.size() >= 2: ops.append_array([0, wd, ec.r, ec.g, ec.b, ec.a, 0, 0])
	# the land's light line round the mouth, over the trail's dark line
	if piece.size() >= 2: ops.append_array([0, 2.0 * C_LIGHT * ppc, lc.r, lc.g, lc.b, lc.a, 1, 0])
	# trail light line
	ops.append_array([2, wl, lc.r, lc.g, lc.b, lc.a, tip.x, tip.y])
	if start_disc: ops.append_array([2, wl, lc.r, lc.g, lc.b, lc.a, body[0].x, body[0].y])
	if body.size() >= 2: ops.append_array([0, wl, lc.r, lc.g, lc.b, lc.a, 0, 0])
	# the land's fill round the mouth (and its one-pixel smoothed border)
	if fidx.size() > 0:
		ops.append_array([1, 0, fc.r, fc.g, fc.b, fc.a, 0, 0])
		if piece.size() >= 2: ops.append_array([0, 1.0, fc.r, fc.g, fc.b, fc.a, 1, 0])
	# trail core
	ops.append_array([2, wc, fc.r, fc.g, fc.b, fc.a, tip.x, tip.y])
	if start_disc: ops.append_array([2, wc, fc.r, fc.g, fc.b, fc.a, body[0].x, body[0].y])
	if body.size() >= 2: ops.append_array([0, wc, fc.r, fc.g, fc.b, fc.a, 0, 0])
	mesher.draw(ci, all, PackedInt32Array([body.size(), piece.size(), patch.size()]), false, fidx, ops)


## Where the trail leaves its land: the nearest point of the land's outline to the trail's first point, and the piece
## of outline round it. Found once per trail start and land change.
func find_mouth(i: int, p0: Vector2) -> Array:
	var key := [p0, shape_rev[i]]
	if mouth_key[i] == key:
		return mouth[i]
	mouth_key[i] = key
	mouth[i] = []
	var best := INF
	var bl := -1
	var bk := -1
	var bq := Vector2.ZERO
	var loops: Array = land_loops[i]
	for li in loops.size():
		var lp: PackedVector2Array = loops[li]
		for k in lp.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p0, lp[k], lp[k + 1])
			var dd := q.distance_squared_to(p0)
			if dd < best:
				best = dd; bl = li; bk = k; bq = q
	if bl < 0 or best > pow(2.5 * ppc, 2):
		return mouth[i]
	# the edge piece: walk both ways along the loop up to R from the mouth
	var lp: PackedVector2Array = loops[bl]
	var n := lp.size() - 1
	var r := (C_TRAIL * 0.5 + 2.0) * ppc
	var back := PackedVector2Array()
	var j := bk
	for t in n:
		if lp[j].distance_to(bq) > r: break
		back.append(lp[j]); j = (j - 1 + n) % n
	var piece := PackedVector2Array()
	for t in range(back.size() - 1, -1, -1): piece.append(back[t])
	piece.append(bq)
	j = (bk + 1) % n
	for t in n:
		if lp[j].distance_to(bq) > r: break
		piece.append(lp[j]); j = (j + 1) % n
	# the land inside a circle round the mouth, triangulated (drawn again over the trail's dark and light lines)
	var rr := r + (C_LIGHT + 0.6) * ppc
	var circ := PackedVector2Array()
	for t in 40: circ.append(bq + Vector2.from_angle(TAU * t / 40.0) * rr)
	var poly := lp.slice(0, n)
	var outer: bool = Geometry2D.is_polygon_clockwise(poly) == Geometry2D.is_polygon_clockwise((loops[0] as PackedVector2Array).slice(0, (loops[0] as PackedVector2Array).size() - 1))
	var parts: Array = Geometry2D.intersect_polygons(circ, poly) if outer else Geometry2D.clip_polygons(circ, poly)
	var patch := PackedVector2Array()
	var pidx := PackedInt32Array()
	for pg in parts:
		var pg2: PackedVector2Array = pg
		if Geometry2D.is_polygon_clockwise(pg2): continue    # a hole of the clipping result: never round a mouth
		var tri := Geometry2D.triangulate_polygon(pg2)
		for t in tri: pidx.append(t + patch.size())
		patch.append_array(pg2)
	mouth[i] = [bq, piece, patch, pidx]
	return mouth[i]


func update_heads(z: float, sppc: float, tick: int, dt: float) -> void:
	# squash and stretch follows how hard each head is turning (once per sim step)
	if tick != sq_tick:
		var k := tick - sq_tick
		if not (k > 0) or k > 6 * TK: k = 6 * TK
		sq_tick = tick
		for i in range(1, MAXP + 1):
			if not sim.p_alive(i):
				sq[i] = 0.0; sq_v[i] = 0.0; turn_s[i] = 0.0; sq_ang[i] = sim.p_ang(i); face[i] = sim.p_ang(i)
				continue
			var rate := clampf(wrapa(sim.p_ang(i) - sq_ang[i]) / (k * TURN * DT), -1.0, 1.0)
			turn_s[i] += (rate - turn_s[i]) * (1.0 - pow(0.75, float(k) / TK))
			# squash follows how hard the head turns, on a soft spring so it settles with a little wobble
			for st in k:
				var acc := SQ_W * SQ_W * (absf(rate) - sq[i]) - 2.0 * SQ_Z * SQ_W * sq_v[i]
				sq_v[i] += acc * DT
				sq[i] += sq_v[i] * DT
			sq_ang[i] = sim.p_ang(i)
	var fk := 1.0 - exp(-maxf(dt, 0.0) / FACE_TAU)
	for i in range(1, MAXP + 1):
		face[i] = wrapa(face[i] + wrapa(sim.p_ang(i) - face[i]) * fk)
	var vx0 := -view_ox / sppc - 3
	var vy0 := -view_oy / sppc - 3
	var vx1 := (bw - view_ox) / sppc + 3
	var vy1 := (bh - view_oy) / sppc + 3
	for i in range(1, MAXP + 1):
		var h: Dictionary = head_nodes[i]
		var g: Node2D = h.group
		if not sim.p_alive(i):
			g.visible = false
			continue
		var hp := head_pos(i)
		if hp.x < vx0 or hp.x > vx1 or hp.y < vy0 or hp.y > vy1:
			g.visible = false
			continue
		g.visible = true
		g.position = Vector2(view_ox + hp.x * sppc, view_oy + hp.y * sppc)
		var ang: float = face[i]
		var cs := cos(ang)
		var sn := sin(ang)
		var sh: Sprite2D = h.shadow
		var spx: float = sh.get_meta("px", 32.0)
		sh.position = Vector2(0, 0.55 * sppc)
		sh.scale = Vector2.ONE * (z * spx / 128.0)
		var q := clampf(sq[i], -0.3, 1.3)
		var s1 := (1.07 - 0.17 * q) * z
		var s2 := (0.95 + 0.15 * q) * z
		(h.sym as Node2D).rotation = turn_s[i] * LEAN
		var mb := cs * sn * (s1 - s2)
		(h.head as Node2D).transform = Transform2D(Vector2(cs * cs * s1 + sn * sn * s2, mb), Vector2(mb, sn * sn * s1 + cs * cs * s2), Vector2.ZERO)
		var ea: float = ppc * head_scale() * HEAD_VR * EYE_AT * s1
		(h.eye as Node2D).transform = Transform2D(Vector2(cs * z, sn * z), Vector2(-sn * z, cs * z), Vector2(cs * ea, sn * ea))


static func wrapa(a: float) -> float:
	while a > PI: a -= TAU
	while a < -PI: a += TAU
	return a


# ---------------------------------------------------------------- drawing callbacks

## cell coordinates -> world drawing coordinates (pixels at the land scale)
func px(v: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(ppc, ppc), 0.0, Vector2.ZERO) * v


## the arena outline grown by d cells (a rounded rectangle with radius RC + d), closed
func arena_loop(d: float) -> PackedVector2Array:
	var lp := px(rounded_rect(CX - HALF - d, CY - HALF - d, CX + HALF + d, CY + HALF + d, RC + d))
	lp.append(lp[0])
	return lp


## v5.2 draws the halo (8 and 4 wide) under the ground, so only its outer half shows: draw just that half
func _draw_halo() -> void:
	halo.draw_polyline(arena_loop(2.0), Color(pal.foam, 0.5), 4.0 * ppc, true)
	halo.draw_polyline(arena_loop(1.0), Color(pal.foam, 0.8), 2.0 * ppc, true)


func _draw_mask() -> void:
	var w := 40.0    # cells; the camera never shows more than CAM_PAD past the arena
	mask.draw_polyline(arena_loop(w / 2), pal.out, w * ppc)


func _draw_ground() -> void:
	ground.draw_colored_polygon(px(arena_pts), pal.ground)


func _draw_grain() -> void:
	if dark or grain_tex == null:
		return
	grain.draw_texture_rect(grain_tex, Rect2(Vector2.ZERO, Vector2(N, N) * ppc), true)


func _draw_rim() -> void:
	var lp := arena_loop(0.0)
	rim.draw_polyline(lp, pal.rim, 1.8 * ppc, true)
	rim.draw_polyline(lp, pal.rim_hi, 0.5 * ppc, true)


## the skull badge over the rival that ended the last run (v5.2 skullSpr): a round cranium, a small jaw, two eye
## holes, a nose and teeth gaps, bobbing above its head
func _draw_skull() -> void:
	var rl: int = rinfo.get("rev_look", 0)
	if rl <= 1 or rinfo.get("rev_done", true):
		return
	var z := zoom_k
	var sppc := ppc * z
	for i in range(2, MAXP + 1):
		if not sim.p_alive(i) or sim.p_look(i) != rl:
			continue
		var hp := head_pos(i)
		var hs := head_scale() * BALL_SCALE
		var c := Vector2(view_ox, view_oy) + hp * sppc - Vector2(0, (3.1 + 0.25 * sin(frames_60() * 0.08)) * sppc * hs)
		var u := ppc * hs * 1.15 * z
		var dk := Color("#3A3F4B"); var bone := Color("#FFF8EE")
		skull.draw_circle(c + Vector2(0, -u * 0.15), u * 0.95, dk, true, -1.0, true)
		skull.draw_rect(Rect2(c + Vector2(-u * 0.56, u * 0.3), Vector2(u * 1.12, u * 0.68)), dk)
		skull.draw_circle(c + Vector2(0, -u * 0.15), u * 0.78, bone, true, -1.0, true)
		skull.draw_rect(Rect2(c + Vector2(-u * 0.4, u * 0.3), Vector2(u * 0.8, u * 0.52)), bone)
		skull.draw_circle(c + Vector2(-u * 0.31, -u * 0.1), u * 0.21, dk, true, -1.0, true)
		skull.draw_circle(c + Vector2(u * 0.31, -u * 0.1), u * 0.21, dk, true, -1.0, true)
		skull.draw_colored_polygon(PackedVector2Array([c + Vector2(0, u * 0.14), c + Vector2(-u * 0.1, u * 0.36), c + Vector2(u * 0.1, u * 0.36)]), dk)
		skull.draw_rect(Rect2(c + Vector2(-u * 0.17, u * 0.52), Vector2(u * 0.07, u * 0.3)), dk)
		skull.draw_rect(Rect2(c + Vector2(u * 0.1, u * 0.52), Vector2(u * 0.07, u * 0.3)), dk)


## v5.2 counts frames at 60 fps for its wobbles; at 120 Hz this keeps the same speed
func frames_60() -> float:
	return Time.get_ticks_msec() * 0.06


func _draw_ring() -> void:
	if sim == null or not sim.p_alive(1) or sim.get_combo() <= 0:
		return
	var a: float = sim.combo_left()
	if a <= 0.01:
		return
	var c := head_pos(1) * ppc
	var col := Color(pal.glow[1] if dark else pal.edge[1], 0.6)
	var a1 := -PI / 2 + TAU * minf(a, 1.0)
	var rr := RING_R * ppc * HEAD_VR / HEAD_VR0 * head_scale()
	ring.draw_arc(c, rr, -PI / 2, a1, 64, col, 0.45 * ppc, true)
	ring.draw_circle(c + Vector2(cos(-PI / 2), sin(-PI / 2)) * rr, 0.225 * ppc, col, true, -1.0, true)
	ring.draw_circle(c + Vector2(cos(a1), sin(a1)) * rr, 0.225 * ppc, col, true, -1.0, true)


func _draw_body(i: int) -> void:
	var h: Dictionary = head_nodes[i]
	var r: float = h.r
	var b: Node2D = h.body
	var e := r * 1.3 + 2.0
	b.draw_rect(Rect2(-e, -e, 2 * e, 2 * e), Color.WHITE)


func _draw_sym(i: int) -> void:
	var h: Dictionary = head_nodes[i]
	var r: float = h.r
	var look: int = 1 if i == 1 else (sim.p_look(i) if sim != null else i)
	Symbols.paint(h.sym, look, Vector2.ZERO, r * SYM_R, pal.sym, pal.sym_out, maxf(1.0, r * 0.085))


func _draw_eye(i: int) -> void:
	var h: Dictionary = head_nodes[i]
	var r: float = h.er
	var e: Node2D = h.eye
	e.draw_circle(Vector2.ZERO, r * EYE_R, Color.WHITE, true, -1.0, true)
	e.draw_circle(Vector2(r * EYE_R * 0.34, 0), r * EYE_R * 0.52, Color(Palette.INK), true, -1.0, true)


func _draw_stick() -> void:
	if not (stick and touch_id != -1 and state == "playing") or bench_on:
		return
	var c := Color(Palette.PALE) if dark else Color(Palette.INK)
	stick_node.draw_arc(st_o, STICK_R * css, 0, TAU, 64, Color(c, 0.25 if dark else 0.16), 3 * css, true)
	stick_node.draw_circle(st_j, 13 * css, Color(c, 0.34 if dark else 0.22), true, -1.0, true)


# ---------------------------------------------------------------- benchmark: a 15 s auto-drive with the frame times

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		steer_ease = clampf(float(cf.get_value("feel", "steer_ease", steer_ease)), 0.0, 1.0)
	ease_button.text = "Ease %d%%" % roundi(steer_ease * 100)


func _on_ease_pressed() -> void:
	if not OS.is_debug_build(): return
	var k := 0
	for j in EASE_STEPS.size():
		if absf(EASE_STEPS[j] - steer_ease) < 0.01: k = j
	steer_ease = EASE_STEPS[(k + 1) % EASE_STEPS.size()]
	ease_button.text = "Ease %d%%" % roundi(steer_ease * 100)
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("feel", "steer_ease", steer_ease)
	cf.save("user://settings.cfg")


func _on_test_pressed() -> void:
	if not OS.is_debug_build(): return
	if bench_on:
		return
	info_label.visible = false
	info_label.add_theme_font_size_override("font_size", int(round(14 * css)))
	test_button.text = "…"; bench_button.text = "Testing"
	diag.start()


var diag_late := false            # the Test's late-Chaos run: 5 minutes in, 22 rivals, the player driven by the bot brain


func diag_restart() -> void:
	bench_on = true
	drv_rng.seed = 12345
	var gm := game_mode
	if diag_late: game_mode = 1
	start_game()
	game_mode = gm
	if diag_late:
		# fast-forward a Chaos game to 5 minutes (a dying player bot starts again until one lasts)
		var t0 := Time.get_ticks_msec()
		sim.set_ai(1, true)
		while sim.seconds() < 300.0 and Time.get_ticks_msec() - t0 < 60000:
			sim.step()
			sim.take_events()
			if sim.is_over():
				sim.reset(randi(), {"mode": 1, "respawn": 1, "speed": GAME_SPEED}); sim.set_ai(1, true)
		notes += "[late Chaos: %d rivals, fast-forward %d ms] " % [int(sim.run_info().max_bots), Time.get_ticks_msec() - t0]
		apply_palette(); build_assets()
		cam = Vector2(sim.p_x(1), sim.p_y(1))
		last_us = Time.get_ticks_usec(); acc = 0.0
	sim.clear_timing()


func diag_done(txt: String) -> void:
	bench_on = false
	test_button.text = "Test"; bench_button.text = "Benchmark"
	show_home()
	info_label.add_theme_font_size_override("font_size", int(round(10 * css)))
	info_label.text = txt + "
(tap to close)"
	info_label.visible = true
	if OS.get_cmdline_user_args().has("--diag") and OS.get_name() != "Android":
		get_tree().quit()


func _on_bench_pressed() -> void:
	if not OS.is_debug_build(): return
	if bench_on:
		return
	info_label.visible = false
	bench_on = true
	bench_work.clear(); bench_rcpu.clear(); bench_gpu.clear(); bench_iv.clear()
	shape_us_max = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	drv_rng.seed = 12345
	start_game()
	sim.clear_timing()
	bench_t0 = Time.get_ticks_usec()
	bench_button.text = "Running…"


func bench_sample(t0: int, iv: float) -> void:
	var vp := get_viewport().get_viewport_rid()
	bench_work.append((Time.get_ticks_usec() - t0) / 1000.0)
	bench_rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
	bench_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	bench_iv.append(iv)
	if (Time.get_ticks_usec() - bench_t0) / 1e6 >= BENCH_SECS:
		bench_finish()


static func stats(a: PackedFloat64Array, skip: int) -> Array:
	var b := a.slice(mini(skip, a.size()))
	if b.is_empty():
		return [0.0, 0.0]
	var s := 0.0
	var m := 0.0
	for v in b:
		s += v; m = maxf(m, v)
	return [s / b.size(), m]


func bench_finish() -> void:
	bench_on = false
	bench_button.text = "Benchmark"
	var skip := 10     # the first frames after a restart rebuild everything once
	var w := stats(bench_work, skip)
	var rc := stats(bench_rcpu, skip)
	var gp := stats(bench_gpu, skip)
	var ivs := bench_iv.slice(mini(skip, bench_iv.size()))
	var sorted := ivs.duplicate(); sorted.sort()
	var med: float = sorted[sorted.size() / 2] if sorted.size() > 0 else 0.0
	var late := 0
	var worst_iv := 0.0
	for v in ivs:
		worst_iv = maxf(worst_iv, v)
		if v > med * 1.5: late += 1
	var tm: Dictionary = sim.timing()
	var worst_frame := 0.0
	var sum_frame := 0.0
	for k in range(mini(skip, bench_work.size()), bench_work.size()):
		var f := bench_work[k] + bench_rcpu[k]
		worst_frame = maxf(worst_frame, f); sum_frame += f
	var nf := maxi(1, bench_work.size() - mini(skip, bench_work.size()))
	var txt := "Benchmark (%d frames, %.0f s auto-drive, %s)\n" % [ivs.size(), BENCH_SECS, OS.get_name()]
	txt += "Worst frame (CPU): %.2f ms   Average frame (CPU): %.2f ms\n" % [worst_frame, sum_frame / nf]
	txt += "   (game work %.2f / %.2f ms, drawing CPU %.2f / %.2f ms, GPU %.2f / %.2f ms — average / worst)\n" % [w[0], w[1], rc[0], rc[1], gp[0], gp[1]]
	txt += "Worst capture: %.3f ms (%d captures)   Worst step: %.3f ms\n" % [float(tm.max_capture_us) / 1000.0, int(tm.captures), float(tm.max_step_us) / 1000.0]
	txt += "Worst outline build: %.3f ms\n" % (shape_us_max / 1000.0)
	var cc := capture_cases()
	txt += "Big captures (worst of 5): whole arena %.3f ms, small loop with 2/3 of the map %.3f ms\n" % [cc[0], cc[1]]
	txt += "Screen refresh: median %.2f ms between frames (%.0f Hz), worst %.1f ms, %d late frames\n" % [med, 1000.0 / maxf(med, 0.001), worst_iv, late]
	txt += "Land at the end: %.1f%% of the map\n(tap to close)" % sim.percent()
	info_label.text = txt
	info_label.visible = true
	print("MUNCH_BENCH: " + txt.replace("\n", " | "))
	show_home()


## two costly captures (A: the whole arena, C: a small loop with a big land), timed by the C++ capture timer: worst of 5, ms
func capture_cases() -> Array:
	var out := []
	var t: Object = ClassDB.instantiate("MunchSim")
	for which in ["A", "C"]:
		var worst := 0.0
		for rep in 5:
			t.reset(1, {"empty": true})
			if which == "A":
				t.set_rect(1, 20, 20, 363, 22); t.set_rect(1, 20, 361, 363, 363); t.set_rect(1, 20, 20, 22, 363)
				t.set_rect(1, 361, 20, 363, 170); t.set_rect(1, 361, 200, 363, 363)
				t.place(1, 362.5, 169.5, PI / 2, false)
			else:
				t.set_rect(1, 20, 20, 363, 270)
				t.place(1, 200.5, 268.5, PI / 2, false)
			var leg := 0
			for k in 4000:
				if not t.p_alive(1) or t.get_captures() > 0:
					break
				if which == "C":
					if leg == 0 and t.p_y(1) >= 282: leg = 1
					elif leg == 1 and t.p_x(1) >= 215: leg = 2
					t.set_steer(1, [PI / 2, 0.0, -PI / 2][leg])
				t.step()
			worst = maxf(worst, float(t.timing()["last_capture_us"]) / 1000.0)
		out.append(worst)
	return out


## auto-drive for the benchmark: rectangular loops out of the land and back, rotating round it
func drive() -> void:
	var p := Vector2(sim.p_x(1), sim.p_y(1))
	var own: bool = sim.owner_at(int(floor(p.x)), int(floor(p.y))) == 1
	match drv_phase:
		0:  # at home: pick a direction with room for a loop
			for tries in 4:
				drv_d = (drv_k % 4) * PI / 2
				drv_l1 = drv_rng.randf_range(14, 38)
				drv_l2 = drv_rng.randf_range(16, 34)
				var dv := Vector2(cos(drv_d), sin(drv_d))
				var side := drv_d + PI / 2
				var sv := Vector2(cos(side), sin(side))
				if not in_arena(p + dv * (drv_l1 + 30)) or not in_arena(p + dv * (drv_l1 + 30) + sv * (drv_l2 + 12)):
					side = drv_d - PI / 2
					sv = Vector2(cos(side), sin(side))
				if in_arena(p + dv * (drv_l1 + 30)) and in_arena(p + dv * (drv_l1 + 30) + sv * (drv_l2 + 12)):
					drv_side = side
					break
				drv_k += 1
			drv_phase = 1
		1:  # heading out until off the land
			if not own:
				drv_p0 = p
				drv_exit = p
				drv_phase = 2
		2:  # out leg
			if p.distance_to(drv_p0) >= drv_l1 or not in_arena(p + Vector2(cos(drv_d), sin(drv_d)) * 12):
				drv_p0 = p
				drv_phase = 3
		3:  # side leg
			if p.distance_to(drv_p0) >= drv_l2 or not in_arena(p + Vector2(cos(drv_side), sin(drv_side)) * 12):
				drv_phase = 4
		4:  # back home
			if own:
				drv_k += 1
				drv_phase = 0
	var want := drv_d
	if drv_phase == 3: want = drv_side
	elif drv_phase == 4:
		# straight back until level with the exit, then into the land just behind it (never across the out-going trail)
		var dv := Vector2(cos(drv_d), sin(drv_d))
		if (p - drv_exit).dot(dv) > -3.0:
			want = drv_d + PI
		else:
			var tg := drv_exit - dv * 5.0
			want = atan2(tg.y - p.y, tg.x - p.x)
	sim.set_steer(1, want)


func in_arena(q: Vector2) -> bool:
	var m := 10.0
	return q.x > CX - HALF + m and q.x < CX + HALF - m and q.y > CY - HALF + m and q.y < CY + HALF - m
