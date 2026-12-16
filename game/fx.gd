class_name Fx
extends RefCounted
## Vibration and sound for the game screen (v5.2 vibrate / snd*). Two separate settings, as in v5.2:
## "Vibration off" (store.muted) stops the buzzes, "Sound off" stops the sounds.

static var vib_on := true
static var audio: Node = null      # the Sound node, set by the main scene


## one buzz of ms milliseconds (v5.2 navigator.vibrate(ms))
static func vibrate(ms: int) -> void:
	if not vib_on:
		return
	Input.vibrate_handheld(ms)


## v5.2 pattern [on, off, on, ...] in ms
static func vibrate_pattern(pat: Array) -> void:
	if not vib_on or pat.is_empty():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var t := 0
	for k in pat.size():
		if k % 2 == 0:
			var ms: int = pat[k]
			if t == 0:
				Input.vibrate_handheld(ms)
			else:
				tree.create_timer(t / 1000.0).timeout.connect(func() -> void: if vib_on: Input.vibrate_handheld(ms))
		t += int(pat[k])


## a named sound: pop (arg = combo), crunch, death, good
static func snd(name: String, arg: int = 0) -> void:
	if audio == null:
		return
	audio.play(name, arg)
