class_name BeforeDraw
extends RefCounted
## What the GPU has to work out for a frame, asked for only when that frame is drawn (#449): for [GpuLists] and [TreeLists].
##
## While the window is minimised, the game goes on but Godot draws nothing. What is asked of the [RenderingDevice] goes to the
## GPU only with the next frame that is drawn, so what each _process() asks for piles up until then. After some
## minutes that was 4 GB of commands, more than Godot can count, and it aborted.

var _work := Callable()


func _init() -> void:
	RenderingServer.frame_pre_draw.connect(_do)


## Has [param work] done on the renderer's thread right before the next frame that is drawn, in place of what was asked for since the last.
func ask(work: Callable) -> void:
	_work = work


## Takes back what was asked for.
func forget() -> void:
	_work = Callable()


func _do() -> void:
	var work := _work
	_work = Callable()
	if work.is_valid():
		RenderingServer.call_on_render_thread(work)
