class_name Palette
extends RefCounted
## v5.2's colours (index.html "colours" and applyPalette): light and dark themes, eight hues, one per slot.

const PAL_LIGHT_FILL := ["#FB607B", "#FF9B5A", "#FDC000", "#2DE69C", "#25BEBD", "#1B92E0", "#C7B8FC", "#EC1E80"]
const PAL_LIGHT_EDGE := ["#B1003F", "#A35C00", "#5C4A00", "#005D3B", "#008181", "#0064A0", "#8632FF", "#D1006E"]
## Dark theme: "the same paper world, lights off". The light theme's sticker structure is kept,
## not inverted: the outer line is DARKER than the fill (the fill mixed 60 % into the ground), the thin inner line is
## cream (the light theme's white), fills are dimmed pastels (saturation <= 0.72; fill separation dE2000 25.3 normal,
## 12.6 deuteranopia, 12.8 protanopia, measured before yellow and teal were dimmed ~7 % against glare). Warm near-black ground (never pure black: no smear while scrolling); the area
## outside the arena is darker still, so the arena reads as a floor.
const PAL_DARK_FILL := ["#CD3E42", "#D78B47", "#D1B93A", "#5ACC8D", "#39BBCB", "#7999F2", "#9B4AD9", "#E980B1"]
## light tints of the dark fills (fill 40 % to white): small symbols on chips, the capture flash, particles
const PAL_DARK_EDGE := ["#E18B8E", "#E7B991", "#E3D589", "#9CE0BB", "#88D6E0", "#AFC2F7", "#C392E8", "#F2B3D0"]
const DARK_CREAM := "#F2E6CF"
const NPAL := 8
const LOOK_HUE := [3, 1, 6, 5, 7, 2, 0, 4]   # look -> hue; look 1 is the player (mint)
const MAXP := 23

const INK := "#2E3440"
const WHITE := "#FFFFFF"
const NIGHT := "#14110E"
const PALE := "#F3EBDD"
const SHADOW_L := "#7A6A55"

var dark := false
var ground: Color
var out: Color
var foam: Color
var rim: Color
var rim_hi: Color
var shadow: Color
var trail_case: Color
var cases: Array[Color] = []    # per slot: the thin line between edge and fill (white in light, a deep shade of the hue in dark)
var rimline: Color
var sym: Color
var sym_out: Color
var fill: Array[Color] = []
var edge: Array[Color] = []
var deep: Array[Color] = []
var lip: Array[Color] = []
var hi: Array[Color] = []
var body: Array[Color] = []
var glow: Array[Color] = []


static func hue_of_look(look: int) -> int:
	return LOOK_HUE[(look - 1) % NPAL]


## hexMix: per channel Math.round(x + (y - x) * t), i.e. floor(v + 0.5)
static func hex_mix(a: String, b: String, t: float) -> Color:
	var r := PackedFloat32Array()
	for i in 3:
		var x := a.substr(1 + i * 2, 2).hex_to_int()
		var y := b.substr(1 + i * 2, 2).hex_to_int()
		r.append(floorf(x + (y - x) * t + 0.5) / 255.0)
	return Color(r[0], r[1], r[2])


static func hex_str(a: String, b: String, t: float) -> String:
	return hex_mix(a, b, t).to_html(false)


## looks[i] = look of slot i (1..MAXP); slot 1 is the player
func apply(is_dark: bool, looks: PackedInt32Array) -> void:
	dark = is_dark
	ground = Color(NIGHT if dark else "#FBF6EC")
	out = Color("#0A0807" if dark else "#D6E4EC")
	foam = Color("#1A1612" if dark else "#EAF2F6")
	rim = Color("#2A231C" if dark else "#8FAABC")
	rim_hi = Color("#3F352B" if dark else "#F4F9FB")
	shadow = Color("#000000" if dark else "#7A6A55")
	trail_case = Color(DARK_CREAM if dark else WHITE)
	rimline = Color("#A89C8A" if dark else INK)
	sym = Color(WHITE)
	sym_out = Color(NIGHT if dark else INK)
	var FILL: Array = PAL_DARK_FILL if dark else PAL_LIGHT_FILL
	var EDGE: Array = PAL_DARK_EDGE if dark else PAL_LIGHT_EDGE
	# hues: the player's mint first; every rival takes the hue of its look, or the next free one
	var ph := hue_of_look(1)
	var used_h := PackedByteArray()
	used_h.resize(NPAL)
	used_h[ph] = 1
	var used := 1
	var slot_hue := PackedInt32Array()
	slot_hue.resize(MAXP + 1)
	slot_hue[0] = ph
	slot_hue[1] = ph
	for i in range(2, MAXP + 1):
		var h := hue_of_look(looks[i] if i < looks.size() and looks[i] > 0 else i)
		if used >= NPAL:
			used_h.fill(0)
			used_h[ph] = 1
			used = 1
		while used_h[h] != 0:
			h = (h + 1) % NPAL
		used_h[h] = 1
		used += 1
		slot_hue[i] = h
	cases.clear(); fill.clear(); edge.clear(); deep.clear(); lip.clear(); hi.clear(); body.clear(); glow.clear()
	for i in MAXP + 1:
		var f: String = FILL[slot_hue[i]]
		var e: String = EDGE[slot_hue[i]]
		if not dark:
			cases.append(Color(WHITE))
			fill.append(Color(f)); edge.append(Color(e)); deep.append(Color(e)); glow.append(Color(e))
			lip.append(hex_mix(f, e, 0.62)); hi.append(hex_mix(f, WHITE, 0.62)); body.append(hex_mix(f, e, 0.3))
		else:
			# outer line darker than the fill, cream inner line, light tint (e) only for small marks and glints
			cases.append(Color(DARK_CREAM))
			fill.append(Color(f)); edge.append(hex_mix(f, NIGHT, 0.6)); deep.append(Color(e)); glow.append(Color(e))
			lip.append(hex_mix(f, NIGHT, 0.45)); hi.append(Color(e)); body.append(hex_mix(f, NIGHT, 0.18))


## the colour for a player's small symbol on a chip (leaderboard, feed, results): its outer line in light, its light
## tint in dark (the dark theme's outer line is too dark to read there)
func ink(i: int) -> Color:
	return glow[i] if dark else edge[i]


## one hue's land colours for the menus (fill, outer line, inner line, ball body), either theme
static func hue_colors(h: int, is_dark: bool) -> Array:
	if not is_dark:
		var f := Color(PAL_LIGHT_FILL[h])
		return [f, Color(PAL_LIGHT_EDGE[h]), Color(WHITE), f]
	return [Color(PAL_DARK_FILL[h]), hex_mix(PAL_DARK_FILL[h], NIGHT, 0.6), Color(DARK_CREAM), hex_mix(PAL_DARK_FILL[h], NIGHT, 0.18)]
