class_name Hud
extends CanvasLayer
## The play HUD and the menus of v5.2, built from Controls: the score chip with the streak pop, the kill feed, the
## top-five board, the pause button, the first-steer hint, and the home, results and pause screens.
## Sizes are v5.2's CSS pixels times the screen density (m.css). Colours are v5.2's light and dark sets.

signal play_pressed
signal again_pressed
signal home_pressed
signal quit_pressed
signal pause_pressed
signal resume_pressed
signal mode_pressed(mode: int)
signal haptic_pressed
signal sound_pressed
signal dark_pressed

const NAMES := ["", "You", "Pistachio", "Mochi", "Biscotti", "Truffle", "Praline", "Macaron", "Churro", "Waffle", "Nougat", "Sorbet",
	"Cannoli", "Brioche", "Fudge", "Tiramisu", "Crumpet", "Pretzel", "Baklava", "Sundae", "Toffee", "Marzipan", "Strudel", "Crumble"]
const FEED_MS := 2800
const BOARD_MS := 300
const FEED_REV := "Revenge on "
const KILL_PTS := 100
const REVENGE_BONUS := 200

const LIGHT := {"ink": "#2E3440", "chip": "ffffffeb", "chipSh": "7a6a5542", "ov": "fbf6ece6", "mut": "#5B6472", "acc": "#005D3B",
	"accT": "#005D3B", "gold": "#B26A00", "bad": "#B1003F", "b2": "#EDE5D6", "b2s": "#D8CDB9", "b2t": "#4C5764", "mid": "#2E3440",
	"sm": "#56616D", "row": "fffdf8db", "go": "#2DE69C", "goT": "#0B5B3C", "goS": "#17A56D", "goA": "#25D08C",
	"hintR": "2e344038", "hintD": "2e344057",
	# land-style menus
	"line": "#0B5B3C", "goF": "#2FE89B", "case": "#FFFFFF", "paper": "#FFFDF8", "off": "#EFE6D6", "offT": "#4C5764",
	"big": "#2B2F3A", "ground": "#FBF6EC", "ovP": "fbf6ec8c", "tableLine": "#E6DCCA", "txt": "#FFFFFF",
	"lgF": "#2FE89B", "lgE": "#0B5B3C", "lgC": "#FFFFFF", "lyF": "#FDC000", "lyE": "#5C4A00", "lyC": "#FFFFFF",
	"greyF": "#D9D2C4", "greyE": "#4C5764", "shade": "7a6a5538",
	"selLine": "#0B5B3C", "cardLine": "#0B5B3C", "togOn": "#FFFDF8", "togRing": "#2B2F3A", "togIcon": "#2B2F3A",
	"togOff": "#EFE6D6", "togOffRing": "00000000", "togOffIcon": "2b2f3a66", "bigNum": "#0B5B3C"}
## dark: "the same paper world, lights off": warm near-black, cream text and lines,
## dark outer lines, the mint accent only on PLAY, the score and the picked state; no bright borders, no glows
const DARK := {"ink": "#F3EBDD", "chip": "1e1812eb", "chipSh": "00000080", "ov": "14110ee6", "mut": "#A89C8A", "acc": "#8CDBAF",
	"accT": "#8CDBAF", "gold": "#F0C24B", "bad": "#F28B82", "b2": "#352B20", "b2s": "#0A0807", "b2t": "#E9DCC3", "mid": "#F3EBDD",
	"sm": "#A89C8A", "row": "1e1812db", "go": "#5ACC8D", "goT": "#0C2E1F", "goS": "#2E5C44", "goA": "#4FB87E",
	"hintR": "f3ebdd40", "hintD": "f3ebdd73",
	"line": "#2E5C44", "goF": "#5ACC8D", "case": "#F2E6CF", "paper": "#1E1812", "off": "#2C241B", "offT": "#E9DCC3",
	"big": "#F3EBDD", "ground": "#14110E", "ovP": "14110e8c", "tableLine": "#332A20", "txt": "#F4F1E8",
	"lgF": "#5ACC8D", "lgE": "#2E5C44", "lgC": "#F2E6CF", "lyF": "#D1B93A", "lyE": "#605420", "lyC": "#F2E6CF",
	"greyF": "#2F2924", "greyE": "#5A4E40", "shade": "00000059",
	"selLine": "#E9DCC3", "cardLine": "#3A3026", "togOn": "#2A2219", "togRing": "#E9DCC3", "togIcon": "#E9DCC3",
	"togOff": "#1C1611", "togOffRing": "#5A4E40", "togOffIcon": "#8C8172", "bigNum": "#8CDBAF"}

var m: Node                       # the main scene (sim, pal, bw, bh)
var dark := false
var k := 1.0                      # device px per CSS px
var top := 0.0                    # safe-area top inset, device px
var col := {}
var fonts := {}

# screens
var hud: Control
var start_ov: Control
var over_ov: Control
var pause_ov: Control
var hint: Control
# the logo and its intro, the home screen's moving parts
var logo: Control
var logo_g: Array = []            # land shapes of the green (top) blob, the yellow (bottom) blob
var logo_y: Array = []
var logo_loop := PackedVector2Array()   # the intro ball's path round the top blob
var logo_trail := PackedVector2Array()  # the trail from the top blob to the ball's resting place
var logo_sc := 1.0
var logo_buzzed := false
var intro_t := 0.0                # seconds since the app opened; the intro runs to INTRO_END
const INTRO_END := 1.3
var intro_rest: Array = []
var intro_freeze := -1.0          # debug screenshots: --intro=ms holds the intro at that moment        # home controls that fade in at the end of the intro
var skipper: Control
var best_box: Control
var btn_haptic2: Button
var title_blob: Control
var title_fill := Color("#D9D2C4")
var title_edge := Color("#4C5764")
const RIVAL_ROW := [[6, 2], [5, 0], [9, 5], [7, 7], [11, 6]]    # [look, hue]: Praline, Truffle, Waffle, Macaron, Sorbet

# HUD parts
var score_lbl: Label
var combo_lbl: Label
var pause_btn: Button
var feed_rows: Array = []         # [panel, sym_a, text_a, sym_b, text_b]
var board_rows: Array = []        # [wrap, rank, sym, name, score, [separator parts]]
var board_panel: PanelContainer

# menu parts (refreshed by update_menu / show_over)
var best_line: Label
var mode_n: Button
var mode_c: Button
var mode_hint: Label
var btn_haptic: Button
var btn_sound: Button
var btn_dark: Button
var btn_sound2: Button
var btn_dark2: Button
var over_title: Label
var over_why_sym: Control
var over_why: Label
var final_score: Label
var new_best: Label
var st_v := {}
var st_b := {}

# feed state (v5.2 feedPush / feedTick)
var feed_txt: Array = []
var feed_cls: Array = []
var feed_end: Array = []
var feed_a: Array = []
var feed_b: Array = []
var feed_dirty := false

# board state (v5.2 rankBoard / updateBoard)
var lb_ids := PackedInt32Array([0, 0, 0, 0, 0, 0])
var lb_ranks := PackedInt32Array([0, 0, 0, 0, 0, 0])
var lb_n := 0
var lb_of := 0
var lb_sc := PackedInt32Array()
var board_at := -1000000000
var hud_at := -1000000000
var last_rank := 0
var last_of := 0
var best_rank := 0
var best_of := 0

# animations
var combo_t := -1.0               # seconds since the streak pop started (-1 = none)
var punch_t := -1.0
var hint_on := false
var hint_t := 0.0
var s_score := ""


func _init(main: Node) -> void:
	m = main
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--intro=") and OS.is_debug_build(): intro_freeze = float(a.substr(8)) / 1000.0
	layer = 1
	lb_sc.resize(24)


func c(key: String) -> Color:
	return col[key]


func font(weight: int) -> Font:
	# Outfit (open font licence, bundled): one variable font, its weight axis set per use; tabular figures for scores
	if not fonts.has(weight):
		var fv := FontVariation.new()
		fv.base_font = load(UiArt.BODY_FONT)
		fv.opentype_features = {"tnum": 1}
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): clampi(weight, 100, 900)}
		fonts[weight] = fv
	return fonts[weight]


## Bagel Fat One (open font licence, bundled): the logo, big numbers and the main buttons
func dsp() -> Font:
	if not fonts.has("dsp"):
		fonts["dsp"] = load(UiArt.DISPLAY_FONT)
	return fonts["dsp"]


func dlabel(text: String, size: float, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := label(text, size, color, 400, align)
	l.add_theme_font_override("font", dsp())
	return l


func _empty(top_m: float, bottom_m: float) -> StyleBoxEmpty:
	var e := StyleBoxEmpty.new()
	e.content_margin_top = top_m; e.content_margin_bottom = bottom_m
	return e


## a land slab button (PLAY, PLAY AGAIN, Resume): drawn behind the button's own text; pressed, it sinks onto its lip
func slab_button(text: String, h: float, size: float) -> Button:
	var lip := 6.0
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, px(h))
	b.add_theme_font_override("font", dsp())
	b.add_theme_font_size_override("font_size", int(round(px(size))))
	for st in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, c("goT"))
	var n := _empty(0, px(lip)); var pr := _empty(px(lip * 0.7), px(lip * 0.3))
	for st in ["normal", "hover", "focus", "disabled"]: b.add_theme_stylebox_override(st, n)
	for st in ["pressed", "hover_pressed"]: b.add_theme_stylebox_override(st, pr)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var bg := Control.new(); b.add_child(bg); full_rect(bg)
	bg.show_behind_parent = true
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.draw.connect(func() -> void:
		var down := b.get_draw_mode() == BaseButton.DRAW_PRESSED or b.get_draw_mode() == BaseButton.DRAW_HOVER_PRESSED
		UiArt.slab(bg, Rect2(Vector2.ZERO, bg.size), c("goF"), c("line"), c("case"), px(28), px(lip), px(3), px(1.5), down))
	b.button_down.connect(bg.queue_redraw); b.button_up.connect(bg.queue_redraw)
	return b


## a plain chip button (Home): flat, no line
func chip_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, px(54))
	b.add_theme_font_override("font", font(700))
	b.add_theme_font_size_override("font_size", int(round(px(16))))
	for st in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, c("offT"))
	var n := box(c("off"), 18, [0, 0, 0, 0])
	var pr := box(c("off").darkened(0.06), 18, [2, 0, 0, 0])
	for st in ["normal", "hover", "disabled"]: b.add_theme_stylebox_override(st, n)
	for st in ["pressed", "hover_pressed"]: b.add_theme_stylebox_override(st, pr)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## a mode chip: the picked one is paper with the dark land line and a green dot, the other is bare
func mode_chip(name: String, note: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(1, px(72))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.set_meta("on", false)
	b.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, b.size)
		if b.get_meta("on"):
			UiArt.slab(b, r, c("paper"), c("selLine"), c("paper"), px(20), 0.0, px(2 if dark else 3), 0.0)
			b.draw_circle(Vector2(px(19), r.size.y * 0.5), px(5), c("goF"), true, -1.0, true)
			b.draw_arc(Vector2(px(19), r.size.y * 0.5), px(5), 0, TAU, 24, c("line"), px(1.5), true)
		else:
			UiArt.slab(b, r, c("off"), c("off"), c("off"), px(20), 0.0, 0.0, 0.0))
	var cc := CenterContainer.new(); b.add_child(cc); full_rect(cc)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new(); cc.add_child(v)
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(label(name, 19, c("big"), 800))
	v.add_child(label(note, 13, c("mut"), 500))
	return b


## a round toggle (Sound, Vibration, Dark) with its label under it; returns [holder, button, label]
func toggle(kind: String) -> Array:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(px(6)))
	v.custom_minimum_size = Vector2(px(84), 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(px(56), px(56))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.set_meta("on", true)
	b.draw.connect(func() -> void:
		var ctr := b.size * 0.5
		var on: bool = b.get_meta("on")
		var bg := c("togOn") if on else c("togOff")
		b.draw_circle(ctr, px(28), bg, true, -1.0, true)
		var ring := c("togRing") if on else c("togOffRing")
		if ring.a > 0.0: b.draw_arc(ctr, px(27), 0, TAU, 48, ring, px(2 if on else 1.5), true)
		UiArt.icon(b, kind, ctr, px(26), c("togIcon") if on else c("togOffIcon"), bg, not on))
	var l := label("", 12, c("mut"), 600)
	v.add_child(b); v.add_child(l)
	return [v, b, l]

func px(v: float) -> float:
	return v * k


func label(text: String, size: float, color: Color, weight: int = 800, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", int(round(px(size))))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func box(bg: Color, radius: float, pad: Array, shadow: float = 0.0, shadow_col := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(int(round(px(radius))))
	s.content_margin_top = px(pad[0]); s.content_margin_right = px(pad[1]); s.content_margin_bottom = px(pad[2]); s.content_margin_left = px(pad[3])
	if shadow > 0.0:
		# CSS "box-shadow: 0 Npx 0 colour": a hard band under the box
		s.border_width_bottom = int(round(px(shadow))); s.border_color = shadow_col
		s.expand_margin_bottom = px(shadow)
	s.anti_aliasing = true
	return s


## a v5.2 button: background, text colour, a hard shadow band; pressed, it sinks onto its shadow
func button(text: String, size: float, weight: int, bg: String, fg: String, sh: String, sh_px: float, pad_v: float, radius: float, act_bg := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font(weight))
	b.add_theme_font_size_override("font_size", int(round(px(size))))
	for st in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, c(fg))
	var n := box(c(bg), radius, [pad_v, 0, pad_v, 0], sh_px, c(sh))
	var sink := minf(sh_px, 3.0)
	var p := box(c(act_bg if act_bg != "" else bg), radius, [pad_v + sink, 0, pad_v - sink, 0], sh_px - sink, c(sh))
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("hover_pressed", p)
	return b


func gap(h: float) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, px(h))
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


## a horizontal gap; when it belongs to a symbol it hides with it
func gap_w(w: float, owner_sym: Control) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(px(w), 0)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if owner_sym != null:
		owner_sym.visibility_changed.connect(func() -> void: g.visible = owner_sym.visible)
		g.visible = owner_sym.visible
	return g


## a small symbol holder (v5.2 .sy): the look's symbol in the slot's ink colour (svg viewBox 2.2 units wide)
func sym_holder(size: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(px(size), px(size))
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.set_meta("look", 0); s.set_meta("col", Color.BLACK)
	s.visible = false
	s.draw.connect(func() -> void:
		var lk: int = s.get_meta("look")
		if lk > 0:
			var sz := s.size.x
			Symbols.paint(s, lk, Vector2(sz, sz) * 0.5, sz / 2.2, s.get_meta("col"), Color.BLACK, 0.0))
	return s


func set_sym(s: Control, look: int, ink: Color) -> void:
	if s.get_meta("look") == look and s.get_meta("col") == ink:
		return
	s.set_meta("look", look); s.set_meta("col", ink)
	s.visible = look > 0
	s.queue_redraw()


# ------------------------------------------------------------------ build

func build(is_dark: bool, css: float, inset_top: float) -> void:
	dark = is_dark; k = css; top = inset_top
	col.clear()
	var src: Dictionary = DARK if dark else LIGHT
	for key in src:
		col[key] = Color(src[key])
	var vis := {"hud": hud != null and hud.visible, "start": start_ov == null or start_ov.visible,
		"over": over_ov != null and over_ov.visible, "pause": pause_ov != null and pause_ov.visible}
	var keep := {}
	if over_ov != null:
		keep = {"title": over_title.text, "why": over_why.text, "wl": over_why_sym.get_meta("look"), "wc": over_why_sym.get_meta("col"),
			"score": final_score.text, "best": new_best.text, "bc": new_best.get_theme_color("font_color")}
		for key2 in st_v: keep["v" + key2] = [(st_v[key2] as Label).text, (st_b[key2] as Label).text, (st_b[key2] as Label).get_theme_color("font_color") == c_old("gold")]
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	feed_rows.clear(); board_rows.clear(); st_v.clear(); st_b.clear()
	build_hud()
	build_hint()
	build_start()
	build_over()
	build_pause()
	hud.visible = vis.hud; start_ov.visible = vis.start; over_ov.visible = vis.over; pause_ov.visible = vis.pause
	hint.visible = hint_on
	if not keep.is_empty():
		over_title.text = keep.title; over_why.text = keep.why; set_sym(over_why_sym, keep.wl, keep.wc)
		final_score.text = keep.score; new_best.text = keep.best
		new_best.add_theme_color_override("font_color", c("gold") if keep.bc == c_old("gold") else c("mut"))
		apply_title()
		for key3 in st_v:
			var kv: Array = keep["v" + key3]
			stat(key3, kv[0], kv[1], kv[2])
	s_score = ""
	feed_dirty = true
	board_at = -1000000000
	old_col = col.duplicate()


var old_col := {}


## the colour of the theme the screens were last built in (to carry "gold = new best" across a theme switch)
func c_old(key: String) -> Color:
	return old_col.get(key, Color.TRANSPARENT)


func full_rect(ctl: Control) -> void:
	ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	ctl.offset_left = 0; ctl.offset_top = 0; ctl.offset_right = 0; ctl.offset_bottom = 0


func build_hud() -> void:
	hud = Control.new(); hud.name = "Hud"; add_child(hud); full_rect(hud)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var y0 := top + px(14)
	# left: score chip, streak pop, kill feed
	var left := VBoxContainer.new(); hud.add_child(left)
	left.position = Vector2(px(12), y0)
	left.add_theme_constant_override("separation", 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top_row := HBoxContainer.new(); left.add_child(top_row)
	top_row.add_theme_constant_override("separation", int(px(8)))
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip := PanelContainer.new(); top_row.add_child(chip)
	chip.add_theme_stylebox_override("panel", box(c("chip"), 14, [5, 12, 6, 12]))
	chip.custom_minimum_size = Vector2(px(44), 0)
	chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cv := VBoxContainer.new(); chip.add_child(cv)
	cv.add_theme_constant_override("separation", 0)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_lbl = dlabel("0", 26, c("accT"), HORIZONTAL_ALIGNMENT_LEFT); cv.add_child(score_lbl)
	cv.add_child(label("SCORE", 10, c("sm"), 800, HORIZONTAL_ALIGNMENT_LEFT))
	var cb := VBoxContainer.new(); top_row.add_child(cb)
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.add_child(gap(5))
	combo_lbl = label("", 18, c("gold"), 900, HORIZONTAL_ALIGNMENT_LEFT); cb.add_child(combo_lbl)
	combo_lbl.modulate.a = 0.0
	left.add_child(gap(8))
	var feed_box := VBoxContainer.new(); left.add_child(feed_box)
	feed_box.add_theme_constant_override("separation", int(px(3)))
	feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var pnl := PanelContainer.new(); feed_box.add_child(pnl)
		pnl.add_theme_stylebox_override("panel", StyleBoxEmpty.new())    # no chip: text with a paper outline
		pnl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hb := HBoxContainer.new(); pnl.add_child(hb)
		hb.add_theme_constant_override("separation", 0)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sa := sym_holder(10); var ta := label("", 11, c("mid"), 700, HORIZONTAL_ALIGNMENT_LEFT)
		var sb := sym_holder(10); var tb := label("", 11, c("mid"), 700, HORIZONTAL_ALIGNMENT_LEFT)
		for tl in [ta, tb]:
			(tl as Label).add_theme_constant_override("outline_size", int(round(px(4))))
			(tl as Label).add_theme_color_override("font_outline_color", c("ground"))
		sa.size_flags_vertical = Control.SIZE_SHRINK_CENTER; sb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(sa); hb.add_child(gap_w(4, sa)); hb.add_child(ta); hb.add_child(sb); hb.add_child(gap_w(4, sb)); hb.add_child(tb)
		pnl.visible = false
		feed_rows.append([pnl, sa, ta, sb, tb])
	# the pause button: centre line, under the camera hole
	pause_btn = Button.new(); hud.add_child(pause_btn)
	pause_btn.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		pause_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	pause_btn.size = Vector2(px(44), px(44))
	pause_btn.position = Vector2(m.bw / 2 - px(22), y0 - px(9))
	pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	pause_btn.draw.connect(func() -> void:
		var ctr := pause_btn.size * 0.5
		pause_btn.draw_circle(ctr + Vector2(0, px(2)), px(13), c("chipSh"), true, -1.0, true)
		pause_btn.draw_circle(ctr, px(13), c("chip"), true, -1.0, true)
		for sx in [-1.0, 1.0]:
			pause_btn.draw_rect(Rect2(ctr + Vector2(sx * px(3.5) - px(1.5), -px(5)), Vector2(px(3), px(10))), c("sm")))
	# right: the top five
	board_panel = PanelContainer.new(); hud.add_child(board_panel)
	board_panel.add_theme_stylebox_override("panel", box(c("chip"), 14, [6, 10, 6, 10]))
	board_panel.custom_minimum_size = Vector2(px(146), 0)
	board_panel.position = Vector2(m.bw - px(12) - px(146), y0)
	board_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bv := VBoxContainer.new(); board_panel.add_child(bv)
	bv.add_theme_constant_override("separation", 0)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 6:
		var wrap := VBoxContainer.new(); bv.add_child(wrap)
		wrap.add_theme_constant_override("separation", 0)
		wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sep := ColorRect.new(); sep.color = c("b2s"); sep.custom_minimum_size = Vector2(0, maxf(1.0, px(1)))
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var g1 := gap(2); var g2 := gap(1)
		wrap.add_child(g1); wrap.add_child(sep); wrap.add_child(g2)
		var row := HBoxContainer.new(); wrap.add_child(row)
		row.add_theme_constant_override("separation", 0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rk := label("", 11, c("mid"), 700, HORIZONTAL_ALIGNMENT_LEFT); rk.custom_minimum_size = Vector2(px(14), 0)
		var sy := sym_holder(10); sy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nm := label("", 11, c("mid"), 700, HORIZONTAL_ALIGNMENT_LEFT)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var sc := label("", 11, c("sm"), 700, HORIZONTAL_ALIGNMENT_RIGHT)
		row.add_child(rk); row.add_child(sy); row.add_child(gap_w(5, sy)); row.add_child(nm); row.add_child(gap_w(6, null)); row.add_child(sc)
		wrap.visible = false
		for q in [g1, sep, g2]: (q as Control).visible = false
		board_rows.append([wrap, rk, sy, nm, sc, [g1, sep, g2]])


func build_hint() -> void:
	hint = Control.new(); hint.name = "Hint"; add_child(hint); full_rect(hint)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring := Control.new(); hint.add_child(ring)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var txt := label("Drag anywhere to steer", 15, c("ink"), 800)
	txt.add_theme_stylebox_override("normal", box(c("row"), 10, [5, 12, 5, 12]))
	hint.add_child(txt)
	var bottom: float = m.bh - m.bh * 0.16
	var tsz := txt.get_combined_minimum_size()
	txt.size = tsz
	txt.position = Vector2((m.bw - tsz.x) / 2, bottom - tsz.y)
	ring.position = Vector2(m.bw / 2 - px(43), bottom - tsz.y - px(12) - px(86))
	ring.size = Vector2(px(86), px(86))
	ring.draw.connect(func() -> void:
		var ctr := Vector2(px(43), px(43))
		ring.draw_arc(ctr, px(41.5), 0, TAU, 64, c("hintR"), px(3), true)
		# the thumb dot drags itself side to side (1.4 s each way, ease in and out)
		var u := fmod(hint_t / 1.4, 2.0)
		var s := u if u < 1.0 else 2.0 - u
		s = s * s * (3.0 - 2.0 * s)
		ring.draw_circle(ctr + Vector2(lerpf(-px(30), px(30), s), 0), px(13), c("hintD"), true, -1.0, true))
	hint.visible = false


func overlay(nm: String, ov_key := "ov") -> Control:
	var ov := ColorRect.new(); ov.name = nm; add_child(ov); full_rect(ov)
	ov.color = c(ov_key)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	var cc := CenterContainer.new(); ov.add_child(cc); full_rect(cc)
	cc.offset_top = top + px(16); cc.offset_bottom = -px(16)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new(); cc.add_child(v)
	v.add_theme_constant_override("separation", 0)
	v.custom_minimum_size = Vector2(col_w(), 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.set_meta("col", v)
	return ov

func col_w() -> float:
	return minf(px(364), m.bw - px(48))

func sub(text: String) -> Label:
	var l := label(text, 13, c("mut"), 600)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(col_w(), 0)
	return l


func pill_row(names: Array) -> Array:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(px(8)))
	var out := [hb]
	for t in names:
		var b := button(t, 12, 700, "b2", "b2t", "b2s", 3, 9, 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(1, 0)
		hb.add_child(b); out.append(b)
	return out


func build_start() -> void:
	start_ov = overlay("Start")
	# other players' land creeping in at the corners: the arena goes on past the menu
	var deco := Control.new(); start_ov.add_child(deco); start_ov.move_child(deco, 0); full_rect(deco)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hues := [[6, Vector2(m.bw + px(22), top + px(18)), Vector2(px(108), px(92)), 4.1],
		[2, Vector2(-px(46), m.bh + px(26)), Vector2(px(124), px(82)), 1.3],
		[5, Vector2(-px(74), m.bh * 0.47), Vector2(px(84), px(62)), 2.6]]
	var corner: Array = []
	for h in hues:
		corner.append([UiArt.land_shapes(UiArt.blob(h[1], h[2].x, h[2].y, h[3]), px(3), px(1.6)), h[0]])
	deco.draw.connect(func() -> void:
		for cs in corner:
			var hue: int = cs[1]
			var hc := Palette.hue_colors(hue, dark)
			UiArt.land(deco, cs[0], hc[0], hc[1], hc[2], c("shade"), px(4)))
	var v: VBoxContainer = start_ov.get_meta("col")
	build_logo(); v.add_child(logo)
	intro_rest.clear()
	var parts: Array = []
	parts.append(gap(10))
	parts.append(label("Loop out. Come home. Keep the land.", 17, c("mut"), 500))
	parts.append(gap(20))
	parts.append(build_rivals())
	parts.append(gap(24))
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", int(px(12)))
	mode_n = mode_chip("Normal", "5 rivals to start"); mode_c = mode_chip("Chaos", "10 rivals, faster")
	hb.add_child(mode_n); hb.add_child(mode_c)
	mode_n.pressed.connect(func() -> void: mode_pressed.emit(0))
	mode_c.pressed.connect(func() -> void: mode_pressed.emit(1))
	parts.append(hb)
	parts.append(gap(20))
	var play := slab_button("PLAY", 96, 44)
	play.pressed.connect(func() -> void: play_pressed.emit())
	parts.append(play)
	parts.append(gap(14))
	var bb := HBoxContainer.new(); bb.alignment = BoxContainer.ALIGNMENT_CENTER
	bb.add_theme_constant_override("separation", int(px(8)))
	bb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bl := label("Best", 15, c("mut"), 600); bl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	best_line = dlabel("", 28, c("big"))
	bb.add_child(bl); bb.add_child(best_line)
	bb.custom_minimum_size = Vector2(0, px(40))
	best_box = bb
	parts.append(bb)
	parts.append(gap(22))
	var tr := HBoxContainer.new(); tr.alignment = BoxContainer.ALIGNMENT_CENTER
	tr.add_theme_constant_override("separation", int(px(10)))
	var ts := toggle("sound"); var th := toggle("vibe"); var td := toggle("dark")
	for t in [ts, th, td]: tr.add_child(t[0])
	btn_sound = ts[1]; btn_haptic = th[1]; btn_dark = td[1]
	btn_sound.set_meta("lbl", ts[2]); btn_haptic.set_meta("lbl", th[2]); btn_dark.set_meta("lbl", td[2])
	btn_haptic.pressed.connect(func() -> void: haptic_pressed.emit())
	btn_sound.pressed.connect(func() -> void: sound_pressed.emit())
	btn_dark.pressed.connect(func() -> void: dark_pressed.emit())
	parts.append(tr)
	for q in parts:
		v.add_child(q); intro_rest.append(q)
	# short screens: drop the rival row first, then shrink the whole column to fit
	var avail: float = m.bh - top - px(28)
	if v.get_combined_minimum_size().y > avail:
		parts[3].visible = false; parts[4].visible = false
	var need := v.get_combined_minimum_size().y
	if need > avail:
		v.scale = Vector2.ONE * (avail / need)
		v.pivot_offset = Vector2(col_w() / 2, need / 2)
	# during the intro a tap anywhere skips it (and is not taken as a press on a half-shown button)
	skipper = Control.new(); start_ov.add_child(skipper); full_rect(skipper)
	skipper.mouse_filter = Control.MOUSE_FILTER_STOP
	skipper.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			intro_t = INTRO_END
			intro_apply())
	intro_apply()


## the logo: two captured lands, one word each, the player's ball resting where its trail ends
func build_logo() -> void:
	var w := minf(m.bw * 0.86, px(360))
	var s := w / 360.0
	logo_sc = s
	logo = Control.new()
	logo.custom_minimum_size = Vector2(w, 216 * s)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gb := UiArt.blob(Vector2(176, 64) * s, 150 * s, 50 * s, 0.4, 0.07, 96, 3.0)
	logo_g = UiArt.land_shapes(gb, 3.2 * s, 1.6 * s)
	logo_y = UiArt.land_shapes(UiArt.blob(Vector2(194, 152) * s, 150 * s, 50 * s, 2.2, 0.07, 96, 3.0), 3.2 * s, 1.6 * s)
	logo_trail = UiArt.curve([Vector2(318, 88) * s, Vector2(352, 92) * s, Vector2(364, 122) * s, Vector2(354, 158) * s, Vector2(342, 190) * s])
	# the intro loop: just outside the top blob, starting and ending where the trail starts
	var loop := UiArt.blob(Vector2(176, 64) * s, 164 * s, 64 * s, 0.4, 0.07, 120, 3.0)
	var st := 0
	for i in loop.size():
		if loop[i].distance_to(logo_trail[0]) < loop[st].distance_to(logo_trail[0]): st = i
	logo_loop = PackedVector2Array()
	for i in loop.size() + 1:
		logo_loop.append(loop[(st + i) % loop.size()])
	logo_loop[0] = logo_trail[0]; logo_loop[logo_loop.size() - 1] = logo_trail[0]
	logo.draw.connect(paint_logo)


func _word(ci: CanvasItem, ctr: Vector2, scl: float, alpha: float, edge: Color) -> void:
	var f := dsp()
	var sz := int(round(60 * logo_sc))
	var wd := f.get_string_size("MUNCH", HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	ci.draw_set_transform(ctr, 0.0, Vector2(scl, scl))
	var base := Vector2(-wd / 2, (f.get_ascent(sz) - f.get_descent(sz)) / 2)
	ci.draw_string_outline(f, base, "MUNCH", HORIZONTAL_ALIGNMENT_LEFT, -1, sz, int(round(9 * logo_sc)), Color(edge, alpha))
	ci.draw_string(f, base, "MUNCH", HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(c("txt"), alpha))
	ci.draw_set_transform(Vector2.ZERO)


func paint_logo() -> void:
	var t := intro_t * 1000.0
	var s := logo_sc
	var gctr := Vector2(176, 62) * s
	var yctr := Vector2(194, 150) * s
	var no_sh := Color.TRANSPARENT
	# yellow (bottom) land slides in under the green one, 800-1100 ms
	if t >= 800.0:
		var u := clampf((t - 800.0) / 300.0, 0.0, 1.0)
		var dy := (1.0 - UiArt.ease_out_back(u)) * 34.0 * s
		logo.draw_set_transform(Vector2(0, dy))
		var a := minf(1.0, u * 2.5)
		UiArt.land(logo, logo_y, Color(c("lyF"), a), Color(c("lyE"), a), Color(c("lyC"), a), Color(c("shade"), c("shade").a * a), 4 * s)
		logo.draw_set_transform(Vector2.ZERO)
		_word(logo, yctr + Vector2(0, dy), 1.0, a, c("lyE"))
	# green (top) land: captured when the loop closes, 650 ms, with a flash and a punch on its word
	if t >= 650.0:
		var u2 := clampf((t - 650.0) / 150.0, 0.0, 1.0)
		UiArt.land(logo, logo_g, c("lgF"), c("lgE"), c("lgC"), c("shade"), 4 * s)
		if u2 < 1.0:
			var fl := PackedVector2Array(logo_g[0])
			logo.draw_colored_polygon(fl, Color(1, 1, 1, 0.75 * (1.0 - u2)))
		_word(logo, gctr, lerpf(1.15, 1.0, u2), 1.0, c("lgE"))
		if not logo_buzzed and t < 1000.0:
			logo_buzzed = true
			Fx.vibrate(12)
	var gF := c("lgF"); var gE := c("lgE"); var gC := c("lgC")
	var ball_at := logo_trail[logo_trail.size() - 1]
	var br := 15.0 * s
	var bscale := 1.0
	if t < 150.0:
		ball_at = logo_loop[0]
		var u0 := t / 150.0
		bscale = lerpf(0.0, 1.1, u0 / 0.7) if u0 < 0.7 else lerpf(1.1, 1.0, (u0 - 0.7) / 0.3)
	elif t < 650.0:
		# the ball draws its loop round the top word
		var u1 := (t - 150.0) / 500.0
		u1 = u1 * u1 * (3.0 - 2.0 * u1)
		var n := logo_loop.size()
		var fpos := u1 * (n - 1)
		var i0 := int(floor(fpos))
		var part := logo_loop.slice(0, i0 + 1)
		var head := logo_loop[i0].lerp(logo_loop[mini(i0 + 1, n - 1)], fpos - i0)
		part.append(head)
		UiArt.trail(logo, part, gF, gE, gC, 9.0 * s)
		ball_at = head
	elif t < 1100.0:
		if t < 900.0:
			UiArt.trail(logo, logo_loop, gF, gE, gC, 9.0 * s, 1.0 - (t - 650.0) / 250.0)
		ball_at = logo_loop[0]
	elif t < 1300.0:
		# then it runs down to its resting place, laying the trail that joins the two words
		var u3 := (t - 1100.0) / 200.0
		var n2 := logo_trail.size()
		var f2 := u3 * (n2 - 1)
		var j0 := int(floor(f2))
		var part2 := logo_trail.slice(0, j0 + 1)
		var head2 := logo_trail[j0].lerp(logo_trail[mini(j0 + 1, n2 - 1)], f2 - j0)
		part2.append(head2)
		UiArt.trail(logo, part2, gF, gE, gC, 9.0 * s)
		ball_at = head2
	else:
		UiArt.trail(logo, logo_trail, gF, gE, gC, 9.0 * s)
	if bscale > 0.0:
		UiArt.ball(logo, ball_at, br * bscale, gF, gC if dark else gE, 1, Color.WHITE)


## the rivals you'll meet: five dessert players in their colours and symbols
func build_rivals() -> Control:
	var r := Control.new()
	r.custom_minimum_size = Vector2(col_w(), px(64))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.draw.connect(func() -> void:
		var sp := r.size.x / RIVAL_ROW.size()
		var f := font(600)
		var fs := int(round(px(13)))
		for i in RIVAL_ROW.size():
			var look: int = RIVAL_ROW[i][0]; var hue: int = RIVAL_ROW[i][1]
			var hc := Palette.hue_colors(hue, dark)
			var x := sp * (i + 0.5)
			# a ball: body, then its ring (cream in dark, as the in-game heads)
			UiArt.ball(r, Vector2(x, px(20)), px(19), hc[3], hc[2] if dark else hc[1], look, Color.WHITE)
			r.draw_string(f, Vector2(sp * i, px(58)), NAMES[look], HORIZONTAL_ALIGNMENT_CENTER, sp, fs, c("big")))
	return r


## the intro's state on screen: the logo's frame, and the rest of the home screen fading in at the end
func intro_apply() -> void:
	var a := clampf((intro_t - 1.1) / 0.2, 0.0, 1.0)
	for q in intro_rest:
		if is_instance_valid(q): (q as CanvasItem).modulate.a = a
	if skipper != null and is_instance_valid(skipper): skipper.visible = intro_t < INTRO_END
	if logo != null and is_instance_valid(logo): logo.queue_redraw()

func build_over() -> void:
	over_ov = overlay("Over")
	var v: VBoxContainer = over_ov.get_meta("col")
	# the title sits on a blob: the killer's colours when eaten, grey otherwise
	title_blob = CenterContainer.new(); v.add_child(title_blob)
	title_blob.custom_minimum_size = Vector2(0, px(88))
	title_blob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_blob.draw.connect(func() -> void:
		var sz := title_blob.size
		var w := minf(sz.x * 0.84, px(300))
		var sh := UiArt.land_shapes(UiArt.blob(sz * 0.5, w * 0.5, sz.y * 0.44, 1.7, 0.06, 80, 3.0), px(3), px(1.6))
		var case := title_fill.lerp(Color.BLACK, 0.62) if dark else Color.WHITE
		UiArt.land(title_blob, sh, title_fill, title_edge, case, c("shade"), px(4)))
	over_title = dlabel("Oops!", 34, c("txt"))
	over_title.add_theme_constant_override("outline_size", int(round(px(8))))
	title_blob.add_child(over_title)
	v.add_child(gap(10))
	var why := HBoxContainer.new(); why.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(why)
	why.add_theme_constant_override("separation", 0)
	why.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_why_sym = sym_holder(12); over_why_sym.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	over_why = label("", 14, c("mut"), 500)    # one line, hugging its symbol
	why.add_child(over_why_sym); why.add_child(gap_w(4, over_why_sym)); why.add_child(over_why)
	v.add_child(gap(6))
	final_score = dlabel("0", 72, c("bigNum")); v.add_child(final_score)
	new_best = label("", 15, c("mut"), 700); new_best.custom_minimum_size = Vector2(0, px(20)); v.add_child(new_best)
	v.add_child(gap(16))
	var pnl := PanelContainer.new(); v.add_child(pnl)
	var tb := box(c("paper"), 20, [12, 18, 14, 18])
	tb.set_border_width_all(int(round(px(2)))); tb.border_color = c("tableLine")
	pnl.add_theme_stylebox_override("panel", tb)
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := GridContainer.new(); g.columns = 3; pnl.add_child(g)
	g.add_theme_constant_override("v_separation", int(px(5))); g.add_theme_constant_override("h_separation", 0)
	var hk := label("", 15, c("mut"), 600, HORIZONTAL_ALIGNMENT_LEFT); hk.size_flags_horizontal = Control.SIZE_EXPAND_FILL; g.add_child(hk)
	var hh1 := label("THIS RUN", 10, c("mut"), 800, HORIZONTAL_ALIGNMENT_RIGHT); hh1.custom_minimum_size = Vector2(px(88), 0); g.add_child(hh1)
	var hh2 := label("BEST", 10, c("mut"), 800, HORIZONTAL_ALIGNMENT_RIGHT); hh2.custom_minimum_size = Vector2(px(64), 0); g.add_child(hh2)
	hh1.size_flags_vertical = Control.SIZE_SHRINK_END; hh2.size_flags_vertical = Control.SIZE_SHRINK_END
	for key in ["Rank", "Kills", "Time", "Streak"]:
		g.add_child(label(key, 15, c("mut"), 500, HORIZONTAL_ALIGNMENT_LEFT))
		st_v[key] = label("", 16, c("big"), 800, HORIZONTAL_ALIGNMENT_RIGHT); g.add_child(st_v[key])
		st_b[key] = label("", 16, c("mut"), 700, HORIZONTAL_ALIGNMENT_RIGHT); g.add_child(st_b[key])
	v.add_child(gap(18))
	var again := slab_button("PLAY AGAIN", 88, 36); v.add_child(again)
	again.pressed.connect(func() -> void: again_pressed.emit())
	v.add_child(gap(12))
	var home := chip_button("Home"); v.add_child(home)
	home.pressed.connect(func() -> void: home_pressed.emit())
	apply_title()
	over_ov.visible = false


func apply_title() -> void:
	over_title.add_theme_color_override("font_outline_color", title_edge)
	title_blob.queue_redraw()

func build_pause() -> void:
	pause_ov = overlay("Pause", "ovP")
	var v: VBoxContainer = pause_ov.get_meta("col")
	# one paper card with the land line; a tap outside it resumes
	var card := PanelContainer.new(); v.add_child(card)
	var cb := box(c("paper"), 28, [22, 20, 22, 20])
	cb.set_border_width_all(int(round(px(1.5 if dark else 3)))); cb.border_color = c("cardLine")
	card.add_theme_stylebox_override("panel", cb)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var cv := VBoxContainer.new(); card.add_child(cv)
	cv.add_theme_constant_override("separation", 0)
	cv.add_child(dlabel("Paused", 36, c("big")))
	cv.add_child(gap(4))
	cv.add_child(label("Tap outside to resume", 13, c("mut"), 500))
	cv.add_child(gap(16))
	var res := slab_button("RESUME", 76, 30); cv.add_child(res)
	res.pressed.connect(func() -> void: resume_pressed.emit())
	cv.add_child(gap(18))
	var tr := HBoxContainer.new(); tr.alignment = BoxContainer.ALIGNMENT_CENTER
	tr.add_theme_constant_override("separation", int(px(4)))
	var ts := toggle("sound"); var th := toggle("vibe"); var td := toggle("dark")
	for t in [ts, th, td]: tr.add_child(t[0])
	btn_sound2 = ts[1]; btn_haptic2 = th[1]; btn_dark2 = td[1]
	btn_sound2.set_meta("lbl", ts[2]); btn_haptic2.set_meta("lbl", th[2]); btn_dark2.set_meta("lbl", td[2])
	btn_sound2.pressed.connect(func() -> void: sound_pressed.emit())
	btn_haptic2.pressed.connect(func() -> void: haptic_pressed.emit())
	btn_dark2.pressed.connect(func() -> void: dark_pressed.emit())
	cv.add_child(tr)
	cv.add_child(gap(14))
	var home := chip_button("Home"); cv.add_child(home)
	home.pressed.connect(func() -> void: quit_pressed.emit())
	pause_ov.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			resume_pressed.emit())
	pause_ov.visible = false


# ------------------------------------------------------------------ menus

func update_menu(st: Store) -> void:
	var r := st.rec_of(st.mode)
	best_line.text = str(r.bestScore)
	for ch in best_box.get_children():    # hidden, but keeping its space, until there is a best (the box itself fades with the intro)
		(ch as CanvasItem).modulate.a = 1.0 if r.bestScore > 0 else 0.0
	for pair in [[mode_n, st.mode == 0], [mode_c, st.mode == 1]]:
		(pair[0] as Button).set_meta("on", pair[1]); (pair[0] as Button).queue_redraw()
	var states := [[btn_haptic, not st.muted, "Vibration"], [btn_sound, st.sound, "Sound"], [btn_dark, st.dark, "Dark"],
		[btn_haptic2, not st.muted, "Vibration"], [btn_sound2, st.sound, "Sound"], [btn_dark2, st.dark, "Dark"]]
	for s3 in states:
		var b: Button = s3[0]
		b.set_meta("on", s3[1]); b.queue_redraw()
		(b.get_meta("lbl") as Label).text = "%s %s" % [s3[2], "on" if s3[1] else "off"]

func style_seg(b: Button, on: bool) -> void:
	b.set_meta("on", on); b.queue_redraw()

func show_screen(nm: String) -> void:
	start_ov.visible = nm == "start"
	over_ov.visible = nm == "over"
	hud.visible = nm == "play"
	if nm != "play":
		pause_ov.visible = false
		show_hint(false)


func show_pause(on: bool) -> void:
	pause_ov.visible = on


static func fmt_time(sec: float) -> String:
	var s := int(floor(sec)) if sec >= 0.0 else 0
	return "%d:%02d" % [s / 60, s % 60]


static func rank_text(rank: int, of: int) -> String:
	if rank <= 0:
		return "-"
	return "#%d" % rank + ((" of %d" % of) if of > 0 else "")


## one line on how the run ended (v5.2 causeText)
static func cause_text(cause: int, who: String, margin: float) -> String:
	var s := ""
	match cause:
		1: s = "You crossed your own line"
		2: s = "You hit the wall"
		3: s = (who + " cut your line") if who != "" else "Your line was cut"
		4: s = ("Head-on crash with " + who) if who != "" else "Head-on crash"
		5: s = (who + " closed you in") if who != "" else "You were closed in"
		6: s = (who + " took all your land") if who != "" else "You lost all your land"
	if s == "":
		return ""
	if margin >= 0.0 and margin < 60.0:
		return s + ", " + ("%.1f" % margin) + " s from home."
	return s + "."


func show_over(r: Dictionary, rec: Dictionary, eaten: bool, over_by: int, over_by_look: int, cause: int, margin: float) -> void:
	over_title.text = ("Munched" if eaten else "Oops") + (" in Chaos!" if r.mode == 1 else "!")
	if eaten and over_by > 1:
		title_fill = m.pal.fill[over_by]; title_edge = m.pal.edge[over_by]
	else:
		title_fill = c("greyF"); title_edge = c("greyE")
	apply_title()
	set_sym(over_why_sym, over_by_look if eaten else 0, m.pal.ink(over_by) if over_by > 1 else Color.BLACK)
	over_why.text = cause_text(cause, NAMES[over_by_look] if eaten else "", margin)
	final_score.text = str(r.sc)
	new_best.text = "New best!" if r.isBest else "Best %d" % r.oldBest
	new_best.add_theme_color_override("font_color", c("gold") if r.isBest else c("mut"))
	stat("Rank", rank_text(r.rank, r.of), rank_text(rec.bestRank, 0), r.nbRank)
	stat("Kills", str(r.kills), str(rec.bestKills), r.nbKills)
	stat("Time", fmt_time(r.secs), fmt_time(rec.bestTime), r.nbTime)
	stat("Streak", "x%d" % r.streak, "x%d" % rec.bestCombo, r.nbStreak)
	show_screen("over")


func stat(key: String, v: String, b: String, is_new: bool) -> void:
	(st_v[key] as Label).text = v
	(st_b[key] as Label).text = b
	(st_b[key] as Label).add_theme_color_override("font_color", c("gold") if is_new else c("mut"))


# ------------------------------------------------------------------ play HUD (v5.2 updateHud, feed, board)

func new_run() -> void:
	feed_txt.clear(); feed_cls.clear(); feed_end.clear(); feed_a.clear(); feed_b.clear(); feed_dirty = true
	combo_t = -1.0; punch_t = -1.0; combo_lbl.modulate.a = 0.0; combo_lbl.text = ""
	score_lbl.scale = Vector2.ONE
	hud_at = -1000000000; board_at = -1000000000; s_score = ""
	last_rank = 0; last_of = 0; best_rank = 0; best_of = 0


func feed_text(killer_look: int, victim_look: int, revenge: bool) -> String:
	if killer_look != 1:
		return NAMES[killer_look] + " ate " + ("you" if victim_look == 1 else NAMES[victim_look])
	if revenge:
		return FEED_REV + NAMES[victim_look] + "  +%d" % (KILL_PTS + REVENGE_BONUS)
	return "You ate " + NAMES[victim_look] + "  +%d" % KILL_PTS


func feed_push(text: String, cls: String, now: int, a: int, b: int) -> void:
	if feed_txt.size() == 3:
		for arr in [feed_txt, feed_cls, feed_end, feed_a, feed_b]: (arr as Array).pop_front()
	feed_txt.append(text); feed_cls.append(cls); feed_end.append(now + FEED_MS)
	feed_a.append(maxi(a, 0)); feed_b.append(maxi(b, 0))
	feed_dirty = true


func feed_tick(now: int) -> void:
	while feed_txt.size() > 0 and now >= int(feed_end[0]):
		for arr in [feed_txt, feed_cls, feed_end, feed_a, feed_b]: (arr as Array).pop_front()
		feed_dirty = true
	if not feed_dirty:
		return
	feed_dirty = false
	for i in 3:
		var r: Array = feed_rows[i]
		var pnl: PanelContainer = r[0]
		if i >= feed_txt.size():
			pnl.visible = false
			continue
		# "<symbol> Praline ate <symbol> Mochi": each name carries the symbol and the colour its player wears
		var t: String = feed_txt[i]
		var a: int = feed_a[i]
		var b: int = feed_b[i]
		var cut := 0
		if b > 0:
			cut = FEED_REV.length() if t.begins_with(FEED_REV) else ((t.find(" ate ") + 5) if a > 0 else 0)
		if cut == FEED_REV.length() and t.begins_with(FEED_REV): a = 0
		if cut < 5:
			cut = t.length(); b = 0
		set_sym(r[1], m.sim.p_look(a) if a > 0 else 0, m.pal.ink(a) if a > 0 else Color.BLACK)
		set_sym(r[3], m.sim.p_look(b) if b > 0 else 0, m.pal.ink(b) if b > 0 else Color.BLACK)
		var cl: String = feed_cls[i]
		var fc := c("accT") if cl == "me" else (c("bad") if cl == "bad" else c("mid"))
		var la: Label = r[2]
		var lb: Label = r[4]
		la.text = t.substr(0, cut); lb.text = t.substr(cut)
		la.add_theme_color_override("font_color", fc); lb.add_theme_color_override("font_color", fc)
		lb.visible = cut < t.length()
		pnl.visible = true
		# v5.2 caps a feed line at 164 CSS px (.fl max-width), so long lines never reach the top five: a smaller font
		for fs in [11.0, 10.0, 9.0, 8.0]:
			la.add_theme_font_size_override("font_size", int(round(px(fs)))); lb.add_theme_font_size_override("font_size", int(round(px(fs))))
			if pnl.get_combined_minimum_size().x <= px(164):
				break
		pnl.reset_size()


func update_hud(now: int, force: bool, score: int, punch: bool) -> void:
	if not force and now - hud_at < 250:
		return
	hud_at = now
	var s := str(score)
	if s != s_score:
		s_score = s; score_lbl.text = s
		if punch and not force: punch_t = 0.0


func combo_pop(n: int) -> void:
	combo_lbl.text = "x%d" % n
	combo_t = 0.0


## top five by score among the living; ties go to the player, then to the lower slot. Returns the player's rank (0 when
## dead) and leaves the number of the living in lb_of. (v5.2 rankBoard)
func rank_board() -> int:
	var sim: Object = m.sim
	var rank := 0
	lb_n = 0; lb_of = 0
	for i in range(1, 24):
		lb_sc[i] = sim.score_of(i) if sim.p_alive(i) else 0
	var h_alive: bool = sim.p_alive(1)
	var hs := lb_sc[1]
	for i in range(1, 24):
		if not sim.p_alive(i):
			continue
		lb_of += 1
		var sc := lb_sc[i]
		if i != 1 and h_alive and sc > hs: rank += 1
		var j := lb_n
		while j > 0 and lb_sc[lb_ids[j - 1]] < sc: j -= 1
		if j >= 5: continue
		var q := lb_n if lb_n < 5 else 4
		while q > j:
			lb_ids[q] = lb_ids[q - 1]; q -= 1
		lb_ids[j] = i
		if lb_n < 5: lb_n += 1
	for i in lb_n: lb_ranks[i] = i + 1
	if not h_alive:
		return 0
	rank += 1
	for i in lb_n:
		if lb_ids[i] == 1: return rank
	lb_ids[lb_n] = 1; lb_ranks[lb_n] = rank; lb_n += 1    # not in the top five: his own line goes underneath
	return rank


func update_board(now: int, force: bool, rank_from: int) -> void:
	if not force and now - board_at < BOARD_MS:
		return
	board_at = now
	var rank := rank_board()
	for i in 6:
		var r: Array = board_rows[i]
		var wrap: Control = r[0]
		if i >= lb_n:
			wrap.visible = false
			continue
		var id := lb_ids[i]
		var me := id == 1
		var look: int = m.sim.p_look(id)
		(r[1] as Label).text = str(lb_ranks[i])
		(r[3] as Label).text = NAMES[look]
		(r[4] as Label).text = str(lb_sc[id])
		set_sym(r[2], look, m.pal.ink(id))
		var fc := c("accT") if me else c("mid")
		for q in [1, 3]:
			(r[q] as Label).add_theme_color_override("font_color", fc)
			(r[q] as Label).add_theme_font_override("font", font(900 if me else 700))
		(r[4] as Label).add_theme_color_override("font_color", c("accT") if me else c("sm"))
		for s in r[5]: (s as Control).visible = i == 5
		wrap.visible = true
	board_panel.reset_size()
	if rank > 0:
		var age: int = m.sim.get_tick() - m.sim.p_spawn_tick(1)    # ticks since the run's clock started (it waits for the first steer)
		if rank == 1 and last_rank > 1 and age > 300 * m.TK: feed_push("You lead!", "me", now, 0, 0)
		last_rank = rank; last_of = lb_of
		if age >= rank_from and (best_rank == 0 or rank < best_rank):
			best_rank = rank; best_of = lb_of


func show_hint(on: bool) -> void:
	if hint_on != on:
		hint_on = on
		hint.visible = on
		hint_t = 0.0
		hint.modulate.a = 0.0


## animations, once a frame: the streak pop (v5.2 mmPop, 0.8 s), the score punch (mmPunch, 0.18 s), the hint
func tick(dt: float) -> void:
	if intro_freeze >= 0.0:
		intro_t = intro_freeze; intro_apply()
	elif intro_t < INTRO_END and start_ov != null and start_ov.visible:
		intro_t = minf(intro_t + minf(dt, 1.0 / 30.0), INTRO_END)
		intro_apply()
	if combo_t >= 0.0:
		combo_t += dt
		var u := combo_t / 0.8
		var op := 0.0
		var sc := 1.0
		if u < 0.2:
			op = u / 0.2; sc = lerpf(0.6, 1.15, u / 0.2)
		elif u < 0.4:
			op = 1.0; sc = lerpf(1.15, 1.0, (u - 0.2) / 0.2)
		elif u < 0.7:
			op = 1.0
		elif u < 1.0:
			op = 1.0 - (u - 0.7) / 0.3
		else:
			combo_t = -1.0
		combo_lbl.pivot_offset = Vector2(0, combo_lbl.size.y * 0.6)
		combo_lbl.modulate.a = op; combo_lbl.scale = Vector2(sc, sc)
	if punch_t >= 0.0:
		punch_t += dt
		var u2 := punch_t / 0.18
		var s2 := 1.0
		if u2 < 0.35:
			s2 = lerpf(1.0, 1.2, u2 / 0.35)
		elif u2 < 1.0:
			s2 = lerpf(1.2, 1.0, (u2 - 0.35) / 0.65)
		else:
			punch_t = -1.0
		score_lbl.pivot_offset = Vector2(0, score_lbl.size.y * 0.6)
		score_lbl.scale = Vector2(s2, s2)
	if hint_on:
		hint_t += dt
		hint.modulate.a = clampf((hint_t - 0.5) / 0.4, 0.0, 1.0)    # fades in after half a second
		(hint.get_child(0) as Control).queue_redraw()


## the pause button's rectangle, so a touch there never steers
func pause_rect() -> Rect2:
	return Rect2(pause_btn.global_position, pause_btn.size) if hud.visible else Rect2()
