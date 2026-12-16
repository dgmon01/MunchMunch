class_name AndroidDisplay
extends RefCounted
## Asks Android for the phone's fastest screen mode.
## Godot has no setting for this, and Android picks 60 Hz for an app that doesn't ask.
## Two requests, both needed:
##   - the window's preferred display mode (must be set on Android's UI thread)
##   - the frame rate of the surface Godot draws into
## Uses Godot's AndroidRuntime singleton and JavaClassWrapper, so no Gradle build is needed.

static var asked_hz := 0.0
static var log_lines: PackedStringArray = []


static func request_max() -> void:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return
	var rt = Engine.get_singleton("AndroidRuntime")
	var act = rt.getActivity()
	if act == null:
		log_lines.append("no activity")
		return
	var win = act.getWindow()
	var ver = JavaClassWrapper.wrap("android.os.Build$VERSION")
	var sdk: int = ver.SDK_INT if ver != null else 0
	var run = rt.createRunnableFromGodotCallable(func() -> void:
		# Context.getDisplay() is API 30+; older phones (Android 7-10) use the window manager's default display
		var disp = act.getDisplay() if sdk >= 30 else act.getWindowManager().getDefaultDisplay()
		if disp == null:
			log_lines.append("no display")
			return
		var cur = disp.getMode()
		var modes = disp.getSupportedModes()
		var best := -1
		var best_hz := 0.0
		for m in modes:
			# only modes at the current resolution: never switch the phone's resolution to get a faster rate
			if cur != null and (m.getPhysicalWidth() != cur.getPhysicalWidth() or m.getPhysicalHeight() != cur.getPhysicalHeight()):
				continue
			if m.getRefreshRate() > best_hz + 0.5:
				best_hz = m.getRefreshRate(); best = m.getModeId()
		if best < 0:
			log_lines.append("no display modes")
			return
		var lp = win.getAttributes()
		lp.getClass().getField("preferredDisplayModeId").setInt(lp, best)
		win.setAttributes(lp)
		var sv = _find_view(win.getDecorView(), 0)
		var gte := ""
		if sv != null and sdk >= 30:    # Surface.setFrameRate is API 30+
			sv.getHolder().getSurface().setFrameRate(best_hz, 0)
			# Android 15+ (API 35): "at least this rate" (FRAME_RATE_COMPATIBILITY_GTE = 2), to help keep
			# the fast rate while the finger is held still.
			if sdk >= 35:
				sv.getHolder().getSurface().setFrameRate(best_hz, 2, 0)
				gte = ", at-least request (API %d)" % sdk
		asked_hz = best_hz
		log_lines.append("asked for mode %d (%.0f Hz), surface %s%s, API %d" % [best, best_hz, "set" if sv != null and sdk >= 30 else "not set", gte, sdk]))
	act.runOnUiThread(run)


static func _find_view(v, depth: int):
	if v == null or depth > 12:
		return null
	var cname: String = v.getClass().getName()
	if cname.find("Godot") >= 0 and cname.find("View") >= 0 and v.has_java_method("getHolder"):
		return v
	if v.has_java_method("getChildCount"):
		for i in v.getChildCount():
			var r = _find_view(v.getChildAt(i), depth + 1)
			if r != null:
				return r
	return null
