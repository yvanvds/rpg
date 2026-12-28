extends RefCounted
## Times what the GPU takes for a frame, for the tools that measure what something costs (#421; docs/design/settings.md,
## "Measuring what a frame costs").
##
## The clock of a GPU follows its load. Frames that are shown wait for the display, under Xvfb some 50 ms each, so the GPU
## rests in between: the same frame then takes up to four times as long as at other times, and the cheaper of two settings can
## come out as the dearer. So this shows none, and draws one right after another, which keeps the GPU at work.
##
## Nothing of the scene moves on meanwhile: after a change, await some process frames before.

## Frames that get the GPU to its pace, and those that are timed after them.
const SETTLE := 60
const TIMED := 150
const STEP := 1.0 / 60.0
## The part of the time that the GPU has to be at work, or its times can't be compared.
const BUSY := 0.8
## Medium with the effects that the owner plays with.
const OWNER := {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
	"contact_shadows": "medium", "screen_aa": "fxaa"}


## Milliseconds a frame, the mean of [param timed] frames: gpu, what the GPU takes for the 3D of [param viewport]; cpu, what the
## CPU takes to draw it; whole, from one frame to the next.
static func of(viewport: RID, timed := TIMED, settle := SETTLE) -> Dictionary:
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in settle:
		RenderingServer.force_draw(false, STEP)
	var spent := {"gpu": 0.0, "cpu": 0.0, "whole": 0.0}
	var start := Time.get_ticks_usec()
	for frame in timed:
		RenderingServer.force_draw(false, STEP)
		spent.gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport) / timed
		spent.cpu += (RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu()) / timed
	spent.whole = (Time.get_ticks_usec() - start) / 1000.0 / timed
	return spent


## Why the times in [param spent], as [method of] has them, can't be compared with others, or "" if they can.
static func doubt(spent: Dictionary) -> String:
	var busy: float = spent.gpu / maxf(spent.whole, 0.001)
	if busy >= BUSY:
		return ""
	return "the GPU was at work for only %.0f %% of the time, so its clock may have been low: don't compare this" % (100.0 * busy)


## The middle one of the [param times] of some turns, in milliseconds, and between which they lie. When they lie far apart, something
## else drew for a part of the time, which can double a turn.
static func told(times: Array) -> String:
	var sorted := times.duplicate()
	sorted.sort()
	return "%.2f ms (%.2f to %.2f)" % [sorted[sorted.size() / 2], sorted[0], sorted[-1]]


## The settings that [param text] names, id -> value: a preset or "owner" ([constant OWNER]), and after it, if any, others of the
## settings, as in "low,msaa=4x,render_scale=1". Empty if there is no such preset or setting.
static func settings_in(text: String) -> Dictionary:
	var parts := text.split(",")
	var found: Dictionary = (OWNER if parts[0] == "owner" else SettingsCatalog.PRESETS.get(parts[0], {})).duplicate()
	if found.is_empty():
		return {}
	for part in parts.slice(1):
		var id := part.get_slice("=", 0)
		var value: Variant = part.get_slice("=", 1)
		match SettingsCatalog.find(id).get("kind"):
			SettingsCatalog.RANGE:
				value = value.to_float() if value.is_valid_float() else null
			SettingsCatalog.TOGGLE:
				value = {"true": true, "false": false}.get(value)
		if SettingsCatalog.clean(id, value) == null:
			return {}
		found[id] = value
	return found
